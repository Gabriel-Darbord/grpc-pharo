// Command load puts a server under load and checks every answer. It calls the
// echo service of GRPCInteropServer, in four parts:
//
//  1. Many calls at once for a while. Prints the calls per second and how long
//     they took. Other rounds make one call at a time, for the time of a
//     small call, and send large messages. Then connections that are only
//     opened, over TLS also those that resume an earlier session.
//  2. Many connections, each cut at a random moment of a call. A few other
//     clients go on calling, for the server must not make them pay for it. Over
//     TLS, half of the cuts come early, when the handshake runs.
//  3. Clients that send one byte and then nothing, and clients that send random
//     bytes, in place of a handshake or after a good one. The server has to end
//     each of these connections on its own, while the others go on calling.
//  4. With -renew, a new certificate for the server again and again. The open
//     connections go on calling, and the new ones have to see the new one.
//
// With -ca the server is called over TLS, and its certificate has to be of that
// authority and for the name of -name. With -certificate and -key the clients
// show one too.
//
// It fails on a wrong answer, on an error that no cut explains, and when the
// server still has a connection or a call afterwards.
package main

import (
	"bytes"
	"context"
	cryptorand "crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"math/rand/v2"
	"net"
	"net/http"
	"os"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/mem"
	"google.golang.org/grpc/peer"
)

const (
	service   = "/grpcpharo.interop.Echo/"
	cutWithin = 500 * time.Millisecond
	// When a handshake is over, also with many of them at once.
	handshakeWithin = 50 * time.Millisecond
	// The server gives a handshake 10 seconds, see GRPCServerLimits.
	endsWithin = 15 * time.Second
	// The server looks at its files every second, and takes what it saw twice.
	seenWithin = 5 * time.Second
)

// tlsConfig is nil without TLS.
var tlsConfig *tls.Config

func readTLSConfig(authorities, name, certificate, key string) *tls.Config {
	pem, err := os.ReadFile(authorities)
	if err != nil {
		log.Fatal(err)
	}
	config := &tls.Config{RootCAs: x509.NewCertPool(), ServerName: name, NextProtos: []string{"h2"}}
	if !config.RootCAs.AppendCertsFromPEM(pem) {
		log.Fatalf("no certificate in %s", authorities)
	}
	if certificate != "" {
		pair, err := tls.LoadX509KeyPair(certificate, key)
		if err != nil {
			log.Fatal(err)
		}
		config.Certificates = []tls.Certificate{pair}
	}
	return config
}

// bytesCodec sends and receives the bytes as they are.
type bytesCodec struct{}

func (bytesCodec) Marshal(v any) (mem.BufferSlice, error) {
	return mem.BufferSlice{mem.SliceBuffer(*v.(*[]byte))}, nil
}
func (bytesCodec) Unmarshal(data mem.BufferSlice, v any) error {
	*v.(*[]byte) = data.Materialize()
	return nil
}
func (bytesCodec) Name() string { return "proto" }

func connect(address string, options ...grpc.DialOption) *grpc.ClientConn {
	security := insecure.NewCredentials()
	if tlsConfig != nil {
		security = credentials.NewTLS(tlsConfig)
	}
	options = append(options,
		grpc.WithTransportCredentials(security),
		grpc.WithDefaultCallOptions(grpc.ForceCodecV2(bytesCodec{})))
	conn, err := grpc.NewClient("passthrough:///"+address, options...)
	if err != nil {
		log.Fatal(err)
	}
	return conn
}

func randomMessage(size int) []byte {
	message := make([]byte, size)
	cryptorand.Read(message)
	return message
}

var wrong, failed atomic.Int64

func report(counter *atomic.Int64, format string, args ...any) {
	if counter.Add(1) <= 10 {
		log.Printf(format, args...)
	}
}

// say makes one call and checks its answer.
func say(ctx context.Context, conn *grpc.ClientConn, message []byte) error {
	var answer []byte
	if err := conn.Invoke(ctx, service+"Say", &message, &answer); err != nil {
		return err
	}
	if !bytes.Equal(answer, message) {
		report(&wrong, "Say: %d bytes came back wrong", len(message))
	}
	return nil
}

// steady calls from many goroutines, which share a few connections.
func steady(address string, calls, connections, size int, duration time.Duration) {
	conns := make([]*grpc.ClientConn, connections)
	for i := range conns {
		conns[i] = connect(address)
		defer conns[i].Close()
	}
	times := make([][]time.Duration, calls)
	var all sync.WaitGroup
	start := time.Now()
	for i := range calls {
		all.Go(func() {
			for time.Since(start) < duration {
				message := randomMessage(size)
				before := time.Now()
				if err := say(context.Background(), conns[i%connections], message); err != nil {
					report(&failed, "Say: %v", err)
					continue
				}
				times[i] = append(times[i], time.Since(before))
			}
		})
	}
	all.Wait()
	describe(fmt.Sprintf("%d at once on %d connections, %d bytes", calls, connections, size), "calls", times, time.Since(start))
}

// handshakes opens connections until the server speaks HTTP/2 on them, many at
// once. The resumed ones come back with a ticket of the one before.
func handshakes(address, name string, resumed bool, atOnce int, duration time.Duration) {
	times := make([][]time.Duration, atOnce)
	var all sync.WaitGroup
	start := time.Now()
	for i := range atOnce {
		all.Go(func() {
			config := tlsConfig
			if resumed {
				config = tlsConfig.Clone()
				config.ClientSessionCache = tls.NewLRUClientSessionCache(1)
				shakeHands(address, config)
			}
			for time.Since(start) < duration {
				before := time.Now()
				didResume, err := shakeHands(address, config)
				if err != nil || didResume != resumed {
					report(&failed, "A handshake, %s: resumed is %v, %v", name, didResume, err)
					continue
				}
				times[i] = append(times[i], time.Since(before))
			}
		})
	}
	all.Wait()
	describe(fmt.Sprintf("%s, %d at once", name, atOnce), "connections", times, time.Since(start))
}

// shakeHands answers whether an earlier session was resumed.
func shakeHands(address string, config *tls.Config) (bool, error) {
	var conn net.Conn
	conn, err := net.Dial("tcp", address)
	if err != nil {
		return false, err
	}
	// The end is a reset, for thousands of ports would wait for the last packets otherwise.
	conn.(*net.TCPConn).SetLinger(0)
	resumed := false
	if config != nil {
		secure := tls.Client(conn, config)
		conn = secure
		if err := secure.Handshake(); err != nil {
			conn.Close()
			return false, err
		}
		resumed = secure.ConnectionState().DidResume
	}
	defer conn.Close()
	// The preface, with empty SETTINGS. The header of the first frame is the answer, and
	// with TLS 1.3 the ticket comes before it.
	if _, err := io.WriteString(conn, "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n\x00\x00\x00\x04\x00\x00\x00\x00\x00"); err != nil {
		return resumed, err
	}
	_, err = io.ReadFull(conn, make([]byte, 9))
	return resumed, err
}

// describe prints how many there were each second, and how long they took.
func describe(what, units string, times [][]time.Duration, took time.Duration) {
	sorted := slices.Concat(times...)
	slices.Sort(sorted)
	if len(sorted) == 0 {
		fmt.Printf("%s: none\n", what)
		return
	}
	at := func(share float64) time.Duration {
		return sorted[int(share*float64(len(sorted)-1))].Round(10 * time.Microsecond)
	}
	fmt.Printf("%s: %d %s, %.0f per second, half within %v, 99%% within %v\n",
		what, len(sorted), units, float64(len(sorted))/took.Seconds(), at(0.5), at(0.99))
}

// cutOne makes calls on a connection of its own, and closes the connection
// under them. Half of the time the system then resets it, instead of ending it.
func cutOne(address string) {
	raw, err := net.Dial("tcp", address)
	if err != nil {
		report(&failed, "The server took no connection: %v", err)
		return
	}
	var isCut atomic.Bool
	if rand.IntN(2) == 0 {
		raw.(*net.TCPConn).SetLinger(0)
	}
	within := cutWithin
	if tlsConfig != nil && rand.IntN(2) == 0 {
		within = handshakeWithin
	}
	timer := time.AfterFunc(rand.N(within), func() {
		isCut.Store(true)
		raw.Close()
	})
	defer timer.Stop()
	var once sync.Once
	conn := connect(address, grpc.WithContextDialer(func(context.Context, string) (net.Conn, error) {
		var dialled net.Conn
		once.Do(func() { dialled = raw })
		if dialled == nil {
			return nil, errors.New("it was cut")
		}
		return dialled, nil
	}))
	defer conn.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	method := []string{"Say", "Talk", "Repeat"}[rand.IntN(3)]
	err = callUntilCut(ctx, conn, method, randomMessage(rand.IntN(50000)))
	if !isCut.Load() || ctx.Err() != nil {
		report(&failed, "%s: ended, but not with its connection: %v", method, err)
	}
}

func callUntilCut(ctx context.Context, conn *grpc.ClientConn, method string, message []byte) error {
	if method == "Say" {
		for {
			if err := say(ctx, conn, message); err != nil {
				return err
			}
		}
	}
	stream, err := conn.NewStream(ctx, &grpc.StreamDesc{ServerStreams: true, ClientStreams: true}, service+method)
	if err != nil {
		return err
	}
	for first := true; ; first = false {
		if first || method == "Talk" {
			// The error of a send is only that there is one. Receiving says which.
			stream.SendMsg(&message)
		}
		if first && method == "Repeat" {
			stream.CloseSend()
		}
		var answer []byte
		if err := stream.RecvMsg(&answer); err != nil {
			return err
		}
		if !bytes.Equal(answer, message) {
			report(&wrong, "%s: %d bytes came back wrong", method, len(message))
		}
	}
}

// attack runs one attack for each connection, many at once, while a few clients
// that do nothing wrong go on calling.
func attack(address, name string, connections, atOnce int, one func(string)) {
	var others, attacks sync.WaitGroup
	done := make(chan struct{})
	var good, slowest atomic.Int64
	for range 5 {
		others.Go(func() {
			conn := connect(address)
			defer conn.Close()
			for {
				select {
				case <-done:
					return
				default:
				}
				ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
				before := time.Now()
				if err := say(ctx, conn, randomMessage(100)); err != nil {
					report(&failed, "A client that does nothing wrong: %v", err)
				}
				for took := int64(time.Since(before)); ; {
					if slow := slowest.Load(); took <= slow || slowest.CompareAndSwap(slow, took) {
						break
					}
				}
				cancel()
				good.Add(1)
			}
		})
	}
	start := time.Now()
	var next atomic.Int64
	for range min(atOnce, connections) {
		attacks.Go(func() {
			for next.Add(1) <= int64(connections) {
				one(address)
			}
		})
	}
	attacks.Wait()
	close(done)
	others.Wait()
	fmt.Printf("%d connections %s, %d at once, in %v, while 5 other clients made %d calls, the slowest in %v\n",
		connections, name, min(atOnce, connections), time.Since(start).Round(time.Second), good.Load(),
		time.Duration(slowest.Load()).Round(time.Millisecond))
}

func dial(address string) net.Conn {
	raw, err := net.Dial("tcp", address)
	if err != nil {
		report(&failed, "The server took no connection: %v", err)
		return nil
	}
	return raw
}

// silent sends the first byte of a handshake and then nothing.
func silent(address string) {
	if raw := dial(address); raw != nil {
		raw.Write([]byte{22})
		waitForEnd(raw, "A client that sends one byte")
	}
}

// noise sends random bytes: at once, as the content of a TLS record, or as
// such a record after a good handshake.
func noise(address string) {
	raw := dial(address)
	if raw == nil {
		return
	}
	record := func(kind byte) []byte {
		content := randomMessage(1 + rand.IntN(16000))
		return append([]byte{kind, 3, 3, byte(len(content) >> 8), byte(len(content))}, content...)
	}
	kind := rand.IntN(3)
	switch {
	case kind == 0:
		// 5 bytes tell the length of a record, so fewer than those would only be slow.
		raw.Write(randomMessage(5 + rand.IntN(50000)))
	case kind == 1 || tlsConfig == nil:
		raw.Write(record(22))
	default:
		if err := tls.Client(raw, tlsConfig).Handshake(); err != nil {
			report(&failed, "A handshake before random bytes: %v", err)
		}
		raw.Write(record(23))
	}
	waitForEnd(raw, "A client that sends random bytes")
}

func waitForEnd(raw net.Conn, who string) {
	defer raw.Close()
	raw.SetReadDeadline(time.Now().Add(endsWithin))
	if _, err := io.Copy(io.Discard, raw); errors.Is(err, os.ErrDeadlineExceeded) {
		report(&failed, "%s: the server still holds the connection after %v", who, endsWithin)
	}
}

// renewals gives the server a new certificate every so often. Meanwhile clients
// call on connections that stay open, one of them on one stream, and others on
// a connection of their own for each call. No call may fail.
func renewals(address, url string, every, duration time.Duration) {
	var all sync.WaitGroup
	var calls, connections atomic.Int64
	var current, seen atomic.Pointer[string]
	var changed atomic.Int64
	done := make(chan struct{})
	untilDone := func(pause time.Duration, one func()) {
		all.Go(func() {
			for {
				one()
				select {
				case <-done:
					return
				case <-time.After(pause):
				}
			}
		})
	}
	within := func() (context.Context, context.CancelFunc) {
		return context.WithTimeout(context.Background(), 10*time.Second)
	}
	sayOn := func(conn *grpc.ClientConn, options ...grpc.CallOption) {
		ctx, cancel := within()
		defer cancel()
		message, answer := randomMessage(100), []byte(nil)
		if err := conn.Invoke(ctx, service+"Say", &message, &answer, options...); err != nil {
			report(&failed, "A call while the certificate changes: %v", err)
		} else if !bytes.Equal(answer, message) {
			report(&wrong, "A call while the certificate changes: a wrong answer")
		}
		calls.Add(1)
	}
	for range 5 {
		conn := connect(address)
		defer conn.Close()
		untilDone(10*time.Millisecond, func() { sayOn(conn) })
	}
	for range 2 {
		untilDone(50*time.Millisecond, func() {
			conn := connect(address)
			defer conn.Close()
			var who peer.Peer
			expected, since := current.Load(), changed.Load()
			sayOn(conn, grpc.Peer(&who))
			connections.Add(1)
			info, isSecure := who.AuthInfo.(credentials.TLSInfo)
			if !isSecure {
				return
			}
			serial := info.State.PeerCertificates[0].SerialNumber.String()
			seen.Store(&serial)
			if expected != nil && serial != *expected && time.Since(time.Unix(0, since)) > seenWithin && current.Load() == expected {
				report(&failed, "A new connection got an old certificate, %v after the new one", time.Since(time.Unix(0, since)))
			}
		})
	}
	long := connect(address)
	defer long.Close()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	stream, err := long.NewStream(ctx, &grpc.StreamDesc{ServerStreams: true, ClientStreams: true}, service+"Talk")
	if err != nil {
		log.Fatal(err)
	}
	var messages int
	untilDone(100*time.Millisecond, func() {
		message, answer := randomMessage(100), []byte(nil)
		stream.SendMsg(&message)
		if err := stream.RecvMsg(&answer); err != nil {
			report(&failed, "The stream that stays open: %v", err)
		} else if !bytes.Equal(answer, message) {
			report(&wrong, "The stream that stays open: a wrong answer")
		}
		messages++
	})

	made, arrived := 0, 0
	for start := time.Now(); time.Since(start) < duration; {
		serial := ask(url)
		changed.Store(time.Now().UnixNano())
		current.Store(&serial)
		made++
		time.Sleep(every)
		if last := seen.Load(); last != nil && *last == serial {
			arrived++
		} else {
			report(&failed, "Certificate %d was never seen", made)
		}
	}
	close(done)
	all.Wait()
	fmt.Printf("%d new certificates, one every %v, %d of them seen: %d calls, of which %d on a connection of their own, and %d messages on one stream\n",
		made, every, arrived, calls.Load(), connections.Load(), messages)
}

func ask(url string) string {
	response, err := http.Get(url)
	if err != nil {
		log.Fatal(err)
	}
	defer response.Body.Close()
	body, _ := io.ReadAll(response.Body)
	return string(body)
}

func main() {
	address := flag.String("address", "", "where the server listens")
	driver := flag.String("driver", "", "the URL that tells what the server has left")
	duration := flag.Duration("for", time.Minute, "how long the calls go on")
	calls := flag.Int("calls", 100, "how many calls at once")
	cuts := flag.Int("cuts", 10000, "how many connections to cut")
	silents := flag.Int("silent", 200, "how many connections send one byte and then nothing")
	noises := flag.Int("noise", 1000, "how many connections send random bytes")
	authorities := flag.String("ca", "", "the authorities of the server; with it, all calls are over TLS")
	name := flag.String("name", "localhost", "the name in the certificate of the server")
	certificate := flag.String("certificate", "", "what the clients show")
	key := flag.String("key", "", "the key of that certificate")
	renew := flag.String("renew", "", "the URL that gives the server a new certificate, and answers its serial number")
	every := flag.Duration("every", time.Minute, "the time from one new certificate to the next")
	renewFor := flag.Duration("renew-for", time.Hour, "how long to go on with new certificates")
	only := flag.Bool("renew-only", false, "leave out the other parts")
	flag.Parse()
	if *authorities != "" {
		tlsConfig = readTLSConfig(*authorities, *name, *certificate, *key)
	}

	idle := ask(*driver + "/left")
	if !*only {
		steady(*address, 1, 1, 100, *duration/6)
		steady(*address, *calls, 1, 100, *duration)
		steady(*address, *calls, 20, 100, *duration/6)
		steady(*address, 1, 1, 1_000_000, *duration/6)
		steady(*address, 20, 5, 1_000_000, *duration/6)
		handshakes(*address, "New connections", false, 1, *duration/6)
		handshakes(*address, "New connections", false, 20, *duration/6)
		if tlsConfig != nil {
			handshakes(*address, "Resumed connections", true, 1, *duration/6)
			handshakes(*address, "Resumed connections", true, 20, *duration/6)
		}
		if *cuts > 0 {
			attack(*address, "cut", *cuts, 100, cutOne)
		}
		if *silents > 0 {
			attack(*address, "sent one byte", *silents, *silents, silent)
		}
		if *noises > 0 {
			attack(*address, "sent random bytes", *noises, 50, noise)
		}
	}
	if *renew != "" {
		renewals(*address, *renew, *every, *renewFor)
	}

	// A connection that was cut is gone as soon as the server reads its end. A
	// system can lose this end when it has many of them. Then the server asks the
	// silent client after 60 seconds, and leaves it 20 more to answer.
	var left string
	for range 900 {
		if left = ask(*driver + "/left"); left == idle {
			break
		}
		time.Sleep(100 * time.Millisecond)
	}
	fmt.Printf("Wrong answers: %d. Failed calls: %d\n", wrong.Load(), failed.Load())
	fmt.Printf("Left before: %s. Left after: %s\n", idle, left)
	if wrong.Load() > 0 || failed.Load() > 0 || left != idle || !strings.HasPrefix(left, "0 connections, 0 calls") {
		os.Exit(1)
	}
}
