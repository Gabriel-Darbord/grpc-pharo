// Command tls runs the servers that show what a gRPC client accepts over TLS and
// what it refuses, and asks the client of grpc-go about each of them.
//
//	tls DIRECTORY
//
// It makes its certificates in the directory, writes cases.json there, and then
// prints the port that drives it. Each case names a server on 127.0.0.1, the name
// that the certificate has to have, the files for the client, and what the client
// of grpc-go did. Every server has the health service of grpc-go, and the ones
// that speak HTTP/2 also echo each message of a call to Echo/Both.
//
// The driving port takes plain HTTP requests:
//
//	/seen?case=NAME      waits until the clients of the case have left, and
//	                     answers how many calls and bytes came through TLS since
//	                     the last question, and how many connections are open
//	/pieces?size=NUMBER  the peer in the middle, which is the case "pieces", now
//	                     passes on at most that many bytes at a time
//	/callers?not-asked=ADDRESS&asked=ADDRESS&required=ADDRESS&driver=URL
//	                     calls the three listeners of the Pharo server as clients
//	                     that it has to accept or refuse, and answers how that
//	                     went. The certificate of that server is server.pem in the
//	                     directory, with server.key.
//	/renew               writes a new certificate and key into these two files,
//	                     and answers its serial number
package main

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"sync/atomic"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials"
	"google.golang.org/grpc/health"
	healthpb "google.golang.org/grpc/health/grpc_health_v1"
	"google.golang.org/protobuf/types/known/wrapperspb"
)

// clientCase is one line of cases.json.
type clientCase struct {
	Name        string `json:"name"`
	Port        int    `json:"port"`
	ServerName  string `json:"serverName"`
	Authorities string `json:"authorities"`
	Certificate string `json:"certificate"` // of the client, with its key; may be empty
	Passes      bool   `json:"passes"`
	GoClient    string `json:"goClient"`

	server *server
}

// server counts what comes through TLS from its clients.
type server struct {
	listener           net.Listener
	calls, bytes, open atomic.Int64
}

func (s *server) port() int { return s.listener.Addr().(*net.TCPAddr).Port }

// Accept makes the server a net.Listener that knows its open connections.
func (s *server) Accept() (net.Conn, error) {
	conn, err := s.listener.Accept()
	if err != nil {
		return nil, err
	}
	s.open.Add(1)
	return &openConn{Conn: conn, server: s}, nil
}
func (s *server) Close() error   { return s.listener.Close() }
func (s *server) Addr() net.Addr { return s.listener.Addr() }

type openConn struct {
	net.Conn
	server *server
	closed atomic.Bool
}

func (c *openConn) Close() error {
	if !c.closed.Swap(true) {
		c.server.open.Add(-1)
	}
	return c.Conn.Close()
}

// countingCredentials counts the bytes that grpc-go reads after the handshake.
type countingCredentials struct {
	credentials.TransportCredentials
	server *server
}

func (c countingCredentials) ServerHandshake(raw net.Conn) (net.Conn, credentials.AuthInfo, error) {
	conn, info, err := c.TransportCredentials.ServerHandshake(raw)
	if err != nil {
		return nil, nil, err
	}
	return countingConn{conn, c.server}, info, nil
}

type countingConn struct {
	net.Conn
	server *server
}

func (c countingConn) Read(p []byte) (int, error) {
	n, err := c.Conn.Read(p)
	c.server.bytes.Add(int64(n))
	return n, err
}

func listen() net.Listener {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	check(err)
	return listener
}

// echo sends each message back, while others still come.
func echo(_ any, stream grpc.ServerStream) error {
	for {
		message := new(wrapperspb.BytesValue)
		if err := stream.RecvMsg(message); errors.Is(err, io.EOF) {
			return nil
		} else if err != nil {
			return err
		}
		if err := stream.SendMsg(message); err != nil {
			return err
		}
	}
}

// serveGRPC starts a server that is as strict as grpc-go is by default.
func serveGRPC(config *tls.Config) *server {
	s := &server{listener: listen()}
	count := func(ctx context.Context, request any, _ *grpc.UnaryServerInfo, handler grpc.UnaryHandler) (any, error) {
		s.calls.Add(1)
		return handler(ctx, request)
	}
	g := grpc.NewServer(
		grpc.Creds(countingCredentials{credentials.NewTLS(config), s}),
		grpc.UnaryInterceptor(count),
		grpc.UnknownServiceHandler(echo))
	healthpb.RegisterHealthServer(g, health.NewServer())
	go func() { log.Fatal(g.Serve(s)) }()
	return s
}

// serveOther starts a server of TLS that does not know HTTP/2, and only counts
// what it is sent. grpc-go cannot be one, for it always chooses h2.
func serveOther(config *tls.Config) *server {
	s := &server{listener: listen()}
	go func() {
		for {
			conn, err := s.Accept()
			check(err)
			go func() {
				defer conn.Close()
				_, _ = io.Copy(io.Discard, countingConn{tls.Server(conn, config), s})
			}()
		}
	}()
	return s
}

// pieces passes everything on between its clients and a server, at most size
// bytes at a time, in both directions.
type pieces struct{ size atomic.Int64 }

func (p *pieces) serve(target *server) *server {
	s := &server{listener: listen()}
	go func() {
		for {
			client, err := s.Accept()
			check(err)
			behind, err := net.Dial("tcp", target.Addr().String())
			check(err)
			go p.copy(client, behind)
			go p.copy(behind, client)
		}
	}()
	return s
}

func (p *pieces) copy(to, from net.Conn) {
	defer to.Close()
	defer from.Close()
	buffer := make([]byte, 65536)
	for {
		n, err := from.Read(buffer[:p.size.Load()])
		if n > 0 {
			if _, err := to.Write(buffer[:n]); err != nil {
				return
			}
		}
		if err != nil {
			return
		}
	}
}

// askGoClient makes one call with the client of grpc-go, and says how it went.
func (c *clientCase) askGoClient(directory string) string {
	config := &tls.Config{ServerName: c.ServerName, RootCAs: poolOf(filepath.Join(directory, c.Authorities))}
	if c.Certificate != "" {
		file := filepath.Join(directory, c.Certificate)
		pair, err := tls.LoadX509KeyPair(file, file)
		check(err)
		config.Certificates = []tls.Certificate{pair}
	}
	conn, err := grpc.NewClient(fmt.Sprintf("127.0.0.1:%d", c.Port), grpc.WithTransportCredentials(credentials.NewTLS(config)))
	check(err)
	defer conn.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if _, err = healthpb.NewHealthClient(conn).Check(ctx, &healthpb.HealthCheckRequest{}); err != nil {
		log.Printf("Go client, %s: %v", c.Name, err)
		return "refuses"
	}
	return "passes"
}

func (s *server) waitForClients() {
	for limit := time.Now().Add(2 * time.Second); s.open.Load() > 0 && time.Now().Before(limit); {
		time.Sleep(time.Millisecond)
	}
}

func poolOf(file string) *x509.CertPool {
	pem, err := os.ReadFile(file)
	check(err)
	pool := x509.NewCertPool()
	if !pool.AppendCertsFromPEM(pem) {
		log.Fatalf("no certificate in %s", file)
	}
	return pool
}

func check(err error) {
	if err != nil {
		log.Fatal(err)
	}
}

func main() {
	if len(os.Args) != 2 {
		log.Fatal("usage: tls DIRECTORY")
	}
	directory := os.Args[1]
	cases, middle, callers := makeCases(directory)

	byName := map[string]*clientCase{}
	for _, c := range cases {
		c.Port = c.server.port()
		c.GoClient = c.askGoClient(directory)
		byName[c.Name] = c
	}
	// Some cases share a server, so the calls of the Go client are forgotten last.
	for _, c := range cases {
		c.server.waitForClients()
		c.server.calls.Store(0)
		c.server.bytes.Store(0)
	}
	text, err := json.MarshalIndent(cases, "", "\t")
	check(err)
	check(os.WriteFile(filepath.Join(directory, "cases.json"), text, 0o644))

	http.HandleFunc("/seen", func(w http.ResponseWriter, r *http.Request) {
		c := byName[r.FormValue("case")]
		if c == nil {
			http.Error(w, "no such case", http.StatusNotFound)
			return
		}
		c.server.waitForClients()
		check(json.NewEncoder(w).Encode(map[string]int64{
			"calls": c.server.calls.Swap(0),
			"bytes": c.server.bytes.Swap(0),
			"open":  c.server.open.Load()}))
	})
	http.HandleFunc("/pieces", func(w http.ResponseWriter, r *http.Request) {
		size, err := strconv.Atoi(r.FormValue("size"))
		if err != nil || size < 1 || size > 65536 {
			http.Error(w, "size is a number from 1 to 65536", http.StatusBadRequest)
			return
		}
		middle.size.Store(int64(size))
		fmt.Fprint(w, "set")
	})
	http.HandleFunc("/callers", func(w http.ResponseWriter, r *http.Request) {
		addresses := map[string]string{notAsked: r.FormValue("not-asked"), asked: r.FormValue("asked"), required: r.FormValue("required")}
		encoder := json.NewEncoder(w)
		encoder.SetIndent("", "\t")
		check(encoder.Encode(callers.run(addresses, r.FormValue("driver"))))
	})
	http.HandleFunc("/renew", func(w http.ResponseWriter, r *http.Request) {
		fmt.Fprint(w, writeServerCertificate(callers.directory, callers.ca))
	})
	control := listen()
	fmt.Printf("driven on %d\n", control.Addr().(*net.TCPAddr).Port)
	log.Fatal(http.Serve(control, nil))
}
