package main

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/pem"
	"math/big"
	"net"
	"os"
	"path/filepath"
	"time"
)

// authority signs certificates. They live for the run only.
type authority struct {
	certificate *x509.Certificate
	key         *ecdsa.PrivateKey
}

func newSerial() *big.Int {
	serial, err := rand.Int(rand.Reader, new(big.Int).Lsh(big.NewInt(1), 100))
	check(err)
	return serial
}

func newAuthority(directory, file string) *authority {
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	check(err)
	template := &x509.Certificate{
		SerialNumber:          newSerial(),
		Subject:               pkix.Name{CommonName: "grpc-pharo test authority, " + file},
		NotBefore:             time.Now().Add(-48 * time.Hour),
		NotAfter:              time.Now().Add(48 * time.Hour),
		IsCA:                  true,
		BasicConstraintsValid: true,
		KeyUsage:              x509.KeyUsageCertSign,
	}
	der, err := x509.CreateCertificate(rand.Reader, template, template, &key.PublicKey, key)
	check(err)
	certificate, err := x509.ParseCertificate(der)
	check(err)
	writePEM(filepath.Join(directory, file), &pem.Block{Type: "CERTIFICATE", Bytes: der})
	return &authority{certificate, key}
}

// valid is how long before and after the start the certificates are good. A
// long run ends before that.
const valid = 6 * time.Hour

func writePEM(file string, blocks ...*pem.Block) {
	f, err := os.OpenFile(file, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o600)
	check(err)
	for _, block := range blocks {
		check(pem.Encode(f, block))
	}
	check(f.Close())
}

// issue makes a certificate that is valid between the two times, counted from
// now. A name that is an IP address is written as one.
func (a *authority) issue(from, to time.Duration, names ...string) tls.Certificate {
	return a.issueFor([]x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth, x509.ExtKeyUsageClientAuth}, from, to, names...)
}

func (a *authority) issueFor(usages []x509.ExtKeyUsage, from, to time.Duration, names ...string) tls.Certificate {
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	check(err)
	template := &x509.Certificate{
		SerialNumber: newSerial(),
		Subject:      pkix.Name{CommonName: "grpc-pharo test"},
		NotBefore:    time.Now().Add(from),
		NotAfter:     time.Now().Add(to),
		KeyUsage:     x509.KeyUsageDigitalSignature,
		ExtKeyUsage:  usages,
	}
	for _, name := range names {
		if ip := net.ParseIP(name); ip != nil {
			template.IPAddresses = append(template.IPAddresses, ip)
		} else {
			template.DNSNames = append(template.DNSNames, name)
		}
	}
	der, err := x509.CreateCertificate(rand.Reader, template, a.certificate, &key.PublicKey, a.key)
	check(err)
	return tls.Certificate{Certificate: [][]byte{der}, PrivateKey: key}
}

func blocksOf(certificate tls.Certificate) (*pem.Block, *pem.Block) {
	key, err := x509.MarshalPKCS8PrivateKey(certificate.PrivateKey)
	check(err)
	return &pem.Block{Type: "CERTIFICATE", Bytes: certificate.Certificate[0]}, &pem.Block{Type: "PRIVATE KEY", Bytes: key}
}

func writeClientCertificate(file string, certificate tls.Certificate) {
	block, key := blocksOf(certificate)
	writePEM(file, block, key)
}

// writeServerCertificate writes a new one for the Pharo server, and answers its
// serial number. Each file replaces the one before at once, but the two do not
// change together.
func writeServerCertificate(directory string, ca *authority) string {
	certificate := ca.issue(-valid, valid, "localhost", "127.0.0.1")
	block, key := blocksOf(certificate)
	replace := func(name string, block *pem.Block) {
		file := filepath.Join(directory, name)
		writePEM(file+".new", block)
		check(os.Rename(file+".new", file))
	}
	replace("server.pem", block)
	replace("server.key", key)
	parsed, err := x509.ParseCertificate(certificate.Certificate[0])
	check(err)
	return parsed.SerialNumber.String()
}

// makeCases starts the servers. Each case that has to be refused stands beside
// one that passes and differs from it in this one point.
func makeCases(directory string) ([]*clientCase, *pieces, *callers) {
	const known, unknown = "authority.pem", "unknown-authority.pem"
	ca, other := newAuthority(directory, known), newAuthority(directory, unknown)
	now := func(names ...string) tls.Certificate { return ca.issue(-valid, valid, names...) }
	with := func(certificate tls.Certificate) *tls.Config {
		return &tls.Config{Certificates: []tls.Certificate{certificate}}
	}
	writeClientCertificate(filepath.Join(directory, "client.pem"), now("client"))
	writeClientCertificate(filepath.Join(directory, "unknown-client.pem"), other.issue(-valid, valid, "client"))

	good := serveGRPC(with(now("localhost")))
	unknownCA := serveGRPC(with(other.issue(-valid, valid, "localhost")))
	otherName := serveGRPC(with(now("other.example.test")))
	wildcard := serveGRPC(with(now("*.example.test")))
	address := serveGRPC(with(now("127.0.0.1")))
	asking := with(now("localhost"))
	asking.ClientAuth = tls.RequireAndVerifyClientCert
	asking.ClientCAs = poolOf(filepath.Join(directory, known))
	mutual := serveGRPC(asking)
	asking12 := asking.Clone()
	asking12.MaxVersion = tls.VersionTLS12
	mutual12 := serveGRPC(asking12)
	tls12 := with(now("localhost"))
	tls12.MaxVersion = tls.VersionTLS12
	tls11 := with(now("localhost"))
	tls11.MinVersion, tls11.MaxVersion = tls.VersionTLS10, tls.VersionTLS11
	http1 := with(now("localhost"))
	http1.NextProtos = []string{"http/1.1"}
	middle := new(pieces)
	middle.size.Store(1)

	return []*clientCase{
		{Name: "all is right", server: good, ServerName: "localhost", Authorities: known, Passes: true},
		{Name: "unknown authority", server: unknownCA, ServerName: "localhost", Authorities: known},
		{Name: "the same authority, given to the client", server: unknownCA, ServerName: "localhost", Authorities: unknown, Passes: true},
		{Name: "expired", server: serveGRPC(with(ca.issue(-2*time.Hour, -time.Hour, "localhost"))), ServerName: "localhost", Authorities: known},
		{Name: "not valid yet", server: serveGRPC(with(ca.issue(valid, 2*valid, "localhost"))), ServerName: "localhost", Authorities: known},
		{Name: "another name", server: otherName, ServerName: "localhost", Authorities: known},
		{Name: "that name, given to the client", server: otherName, ServerName: "other.example.test", Authorities: known, Passes: true},
		{Name: "wildcard", server: wildcard, ServerName: "a.example.test", Authorities: known, Passes: true},
		{Name: "wildcard, one level too high", server: wildcard, ServerName: "a.b.example.test", Authorities: known},
		{Name: "IP address in the certificate", server: address, ServerName: "127.0.0.1", Authorities: known, Passes: true},
		{Name: "IP address not in the certificate", server: good, ServerName: "127.0.0.1", Authorities: known},
		{Name: "server without ALPN", server: serveOther(with(now("localhost"))), ServerName: "localhost", Authorities: known},
		{Name: "server that chooses http/1.1 only", server: serveOther(http1), ServerName: "localhost", Authorities: known},
		{Name: "client certificate asked, none given", server: mutual, ServerName: "localhost", Authorities: known},
		{Name: "client certificate asked, of an unknown authority", server: mutual, ServerName: "localhost", Authorities: known, Certificate: "unknown-client.pem"},
		{Name: "client certificate asked and given", server: mutual, ServerName: "localhost", Authorities: known, Certificate: "client.pem", Passes: true},
		{Name: "client certificate asked, none given, TLS 1.2", server: mutual12, ServerName: "localhost", Authorities: known},
		{Name: "client certificate asked and given, TLS 1.2", server: mutual12, ServerName: "localhost", Authorities: known, Certificate: "client.pem", Passes: true},
		{Name: "TLS 1.2 only", server: serveGRPC(tls12), ServerName: "localhost", Authorities: known, Passes: true},
		{Name: "TLS 1.1 only", server: serveGRPC(tls11), ServerName: "localhost", Authorities: known},
		{Name: "pieces", server: middle.serve(good), ServerName: "localhost", Authorities: known, Passes: true},
	}, middle, newCallers(directory, ca, other)
}
