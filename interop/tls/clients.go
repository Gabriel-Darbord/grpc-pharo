package main

import (
	"context"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"path/filepath"
	"regexp"
	"strings"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials"
	"google.golang.org/grpc/mem"
	"google.golang.org/grpc/status"
)

// The Pharo server listens three times over TLS: one listener asks for no
// certificate, one asks, and one requires it.
const notAsked, asked, required = "not asked", "asked", "required"

// callerCase is a client of grpc-go that calls the Pharo server over TLS.
type callerCase struct {
	Name     string `json:"name"`
	Server   string `json:"server"` // which of the three
	Expected string `json:"expected"`
	Client   string `json:"client"` // what the client got
	Says     string `json:"says"`   // what the server says of a handshake that failed
	Passed   bool   `json:"passed"`

	certificate *tls.Certificate
	change      func(*tls.Config)
	handshake   bool   // a client of TLS alone, for grpc-go always offers h2
	reason      string // is in what the server says; empty when the call passes
	alert       string // is in what the client gets
}

func (c *callerCase) run(address, driver string, authorities *x509.CertPool) {
	get(driver + "/refusal?wait=0") // forgets those of before
	config := &tls.Config{ServerName: "localhost", RootCAs: authorities}
	if c.certificate != nil {
		// Shown whatever authorities the server names, for Go would hold back one of another authority.
		config.GetClientCertificate = func(*tls.CertificateRequestInfo) (*tls.Certificate, error) { return c.certificate, nil }
	}
	if c.change != nil {
		c.change(config)
	}
	who, err := "", error(nil)
	if c.handshake {
		err = shakeHands(address, config)
	} else {
		who, err = askWho(address, config)
	}
	if c.reason == "" && c.handshake {
		c.Expected, c.Client, c.Passed = "passes", "passes, and speaks HTTP/2", err == nil
		if err != nil {
			c.Client = err.Error()
		}
		return
	}
	if c.reason == "" {
		want := "nobody"
		if c.certificate != nil && c.Server != notAsked {
			want = identity(c.certificate)
		}
		c.Expected = "passes"
		c.Client = "passes, called by " + strings.Split(who, ",")[0]
		c.Passed = err == nil && who == want
		if !c.Passed {
			c.Client = fmt.Sprintf("%v, called by %q instead of %q", err, who, want)
		}
		return
	}
	c.Expected = "refused"
	c.Says = get(driver + "/refusal?wait=1")
	c.Client = "passes"
	if err != nil {
		c.Client = reasonIn(err)
	}
	c.Passed = err != nil && strings.Contains(c.Client, c.alert) && strings.Contains(c.Says, c.reason)
}

// identity is what the method Who of the echo service answers.
func identity(certificate *tls.Certificate) string {
	leaf, err := x509.ParseCertificate(certificate.Certificate[0])
	check(err)
	return fmt.Sprintf("%s, %s, %x", leaf.Subject, strings.Join(leaf.DNSNames, " "), sha256.Sum256(leaf.Raw))
}

var reasons = regexp.MustCompile(`(remote error: tls: |tls: |x509: ).*`)

// reasonIn leaves out what differs from run to run, such as a port.
func reasonIn(err error) string {
	if text := reasons.FindString(err.Error()); text != "" {
		return strings.TrimRight(text, `"`)
	}
	return err.Error()
}

type bytesCodec struct{}

func (bytesCodec) Marshal(v any) (mem.BufferSlice, error) {
	return mem.BufferSlice{mem.SliceBuffer(*v.(*[]byte))}, nil
}
func (bytesCodec) Unmarshal(data mem.BufferSlice, v any) error {
	*v.(*[]byte) = data.Materialize()
	return nil
}
func (bytesCodec) Name() string { return "proto" }

func askWho(address string, config *tls.Config) (string, error) {
	conn, err := grpc.NewClient("passthrough:///"+address, grpc.WithTransportCredentials(credentials.NewTLS(config)),
		grpc.WithDefaultCallOptions(grpc.ForceCodecV2(bytesCodec{})))
	check(err)
	defer conn.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	request, answer := []byte{}, []byte{}
	if err := conn.Invoke(ctx, "/grpcpharo.interop.Echo/Who", &request, &answer); err != nil {
		return "", errors.New(status.Convert(err).Message())
	}
	return string(answer), nil
}

// shakeHands succeeds only when the server then speaks HTTP/2.
func shakeHands(address string, config *tls.Config) error {
	conn, err := tls.DialWithDialer(&net.Dialer{Timeout: 5 * time.Second}, "tcp", address, config)
	if err != nil {
		return err
	}
	defer conn.Close()
	conn.SetDeadline(time.Now().Add(5 * time.Second))
	if _, err := io.ReadFull(conn, make([]byte, 9)); errors.Is(err, io.EOF) {
		return errors.New("the server says that it ends, and sends nothing")
	} else {
		return err
	}
}

func get(url string) string {
	response, err := http.Get(url)
	check(err)
	defer response.Body.Close()
	body, err := io.ReadAll(response.Body)
	check(err)
	return string(body)
}

// callers are the clients that the Pharo server meets. Each one that has to be
// refused stands beside one that passes and differs from it in this one point.
type callers struct {
	directory string
	cases     []*callerCase
}

func newCallers(directory string, ca, other *authority) *callers {
	valid := func(a *authority) *tls.Certificate {
		c := a.issue(-time.Hour, time.Hour, "client.example.test")
		return &c
	}
	at := func(from, to time.Duration) *tls.Certificate {
		c := ca.issue(from, to, "client.example.test")
		return &c
	}
	client := valid(ca)
	forServers := ca.issueFor([]x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth}, -time.Hour, time.Hour, "client.example.test")
	only := func(version uint16) func(*tls.Config) {
		return func(c *tls.Config) { c.MinVersion, c.MaxVersion = version, version }
	}
	offers := func(names ...string) func(*tls.Config) {
		return func(c *tls.Config) { c.NextProtos = names }
	}
	writeServerCertificate(directory, ca.issue(-time.Hour, time.Hour, "localhost", "127.0.0.1"))

	return &callers{directory, []*callerCase{
		{Name: "no certificate", Server: notAsked},
		{Name: "a certificate that nobody asks for", Server: notAsked, certificate: client},
		{Name: "TLS 1.2 only", Server: notAsked, change: only(tls.VersionTLS12)},
		{Name: "TLS 1.1 only", Server: notAsked, change: only(tls.VersionTLS11), reason: "unsupported protocol", alert: "protocol version not supported"},
		{Name: "a client that expects another server name", Server: notAsked, change: func(c *tls.Config) { c.ServerName = "other.example.test" },
			reason: "bad certificate", alert: "x509: certificate is valid for localhost, not other.example.test"},
		{Name: "a client that trusts another authority", Server: notAsked, change: func(c *tls.Config) { c.RootCAs = poolOf(filepath.Join(directory, "unknown-authority.pem")) },
			reason: "bad certificate", alert: "x509: certificate signed by unknown authority"},
		{Name: "TLS without ALPN", Server: notAsked, handshake: true, reason: "did not offer HTTP/2", alert: "the server says that it ends"},
		{Name: "TLS that offers http/1.1 only", Server: notAsked, handshake: true, change: offers("http/1.1"), reason: "no application protocol", alert: "no application protocol"},
		{Name: "TLS that offers http/1.1 and h2", Server: notAsked, handshake: true, change: offers("http/1.1", "h2"), reason: ""},
		{Name: "no certificate", Server: asked},
		{Name: "a good certificate", Server: asked, certificate: client},
		{Name: "a certificate of another authority", Server: asked, certificate: valid(other), reason: "unable to get local issuer certificate", alert: "unknown certificate authority"},
		{Name: "a good certificate", Server: required, certificate: client},
		{Name: "a good certificate, TLS 1.2", Server: required, certificate: client, change: only(tls.VersionTLS12)},
		{Name: "no certificate", Server: required, reason: "peer did not return a certificate", alert: "certificate required"},
		{Name: "no certificate, TLS 1.2", Server: required, change: only(tls.VersionTLS12), reason: "peer did not return a certificate", alert: "handshake failure"},
		{Name: "a certificate of another authority", Server: required, certificate: valid(other), reason: "unable to get local issuer certificate", alert: "unknown certificate authority"},
		{Name: "an expired certificate", Server: required, certificate: at(-2*time.Hour, -time.Hour), reason: "certificate has expired", alert: "expired certificate"},
		{Name: "a certificate that is not valid yet", Server: required, certificate: at(time.Hour, 2*time.Hour), reason: "certificate is not yet valid", alert: "bad certificate"},
		{Name: "a certificate made for servers only", Server: required, certificate: &forServers, reason: "purpose", alert: "unsupported certificate"},
	}}
}

// run asks the servers, whose addresses are found by their kind.
func (c *callers) run(addresses map[string]string, driver string) []*callerCase {
	authorities := poolOf(filepath.Join(c.directory, "authority.pem"))
	for _, each := range c.cases {
		each.run(addresses[each.Server], driver, authorities)
	}
	return c.cases
}
