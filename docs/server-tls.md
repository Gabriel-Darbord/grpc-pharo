# TLS in the server

With a certificate, clients in any language can reach a `GRPCServer` directly. They
check who the server is, and nobody on the way can read or change a call. The server
can also ask its clients for a certificate, and tell the handler of a call who calls.

```smalltalk
server tlsSettings: (GRPCTLSServerSettings certificateFile: 'server.pem' keyFile: 'server.key').
```

A server with this setting speaks TLS only. A client that does not is disconnected. The
TLS is that of [the OpenSSL that the library finds](connections.md#which-openssl). When
there is none, or when the certificate cannot be used, `start` signals an error and
nothing listens. The server never falls back to a connection without TLS.

## Try it

This makes an authority for tests, a certificate for the server, and one for a client.
It needs the program `openssl`:

```sh
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj '/CN=Test authority' -keyout ca.key -out ca.pem

openssl req -newkey rsa:2048 -nodes -subj '/CN=localhost' -keyout server.key -out server.csr
printf 'subjectAltName=DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth\n' > server.ext
openssl x509 -req -in server.csr -CA ca.pem -CAkey ca.key -CAcreateserial \
	-days 30 -extfile server.ext -out server.pem

openssl req -newkey rsa:2048 -nodes -subj '/O=Example/CN=billing' -keyout client.key -out client.csr
printf 'subjectAltName=DNS:billing.example.com\nextendedKeyUsage=clientAuth\n' > client.ext
openssl x509 -req -in client.csr -CA ca.pem -CAkey ca.key -CAcreateserial \
	-days 30 -extfile client.ext -out client.pem
```

Start a server in the same directory. It writes who calls to the Transcript:

```smalltalk
| settings server |
settings := GRPCTLSServerSettings certificateFile: 'server.pem' keyFile: 'server.key'.
settings requireClientCertificatesOf: 'ca.pem'.
server := GRPCServer new.
server
	service: 'demo.Echo' method: 'Say' unary: [ :message :call |
		Transcript show: call clientCertificate subject; cr.
		message ];
	tlsSettings: settings;
	port: 50051;
	start.
```

Then call it, with the `echo.proto` of the [README](../README.md#example-offer-a-service):

```sh
grpcurl -cacert ca.pem -cert client.pem -key client.key \
	-proto echo.proto -d '{"text": "Hello"}' localhost:50051 demo.Echo/Say
```

The Transcript shows `CN=billing,O=Example`. Without `-cert` and `-key`, the server
refuses the call.

These certificates are for tests. In production, take the certificate of the server from
an authority that the clients trust, and keep the key where only the image can read it.

## The certificate of the server

| Message to `GRPCTLSServerSettings` | Where the certificate and the key are |
|---|---|
| `certificateFile: file keyFile: file` | in two files, or twice the same one |
| `certificateFile: file keyFile: file password: 'secret'` | the same, with a key that is encrypted |
| `certificatePem: text keyPem: text` | in memory, for example from a vault |
| `certificatePem: text keyPem: text password: 'secret'` | the same, with a key that is encrypted |

All of them are PEM. The certificate of the server comes first, and then the ones between
it and the authority. Most clients need these. The same text can also be given twice, when
it has both the certificates and the key. The server keeps only the certificates of it.

These messages signal no error when a file, a key or a password is wrong. `start` does, and
so does `reloadCertificate`. The reason is `PharoDebug.log`: when nobody handles an error,
Pharo writes the variables of the methods on the stack there, and the key and the password
would be among them.

## Certificates of clients

By default the server asks no client who it is. These messages change that. Each takes a
file with the authorities to trust. The ones that end in `Pem:`, such as
`requireClientCertificatesOfPem:`, take the text instead.

| Message to `GRPCTLSServerSettings` | A client without a certificate |
|---|---|
| `askForNoClientCertificate`, the default | is welcome, and so is any other |
| `askForClientCertificatesOf: file` | is welcome. The handler decides |
| `requireClientCertificatesOf: file` | is refused in the handshake |

A certificate that a client shows after one of the last two is always checked. The server
refuses it when another authority has signed it, when it has expired or is not valid yet,
and when it was made for another use, such as for servers only.

The authorities of the system are never trusted for clients, only those in your file.

The handler asks the call who it is:

```smalltalk
service: 'demo.Orders' method: 'Cancel' unary: [ :message :call |
	| caller |
	caller := call clientCertificate.
	(caller isNotNil and: [ caller dnsNames includes: 'billing.example.com' ]) ifFalse: [
		GRPCStatusError signalCode: 7 message: 'Only billing can cancel an order' ].
	self cancel: message ]
```

`clientCertificate` is `nil` when the client showed none. Otherwise it is a
`H2TLSCertificate`, of pharo-http2:

| Message | Answer |
|---|---|
| `subject` | the name in the certificate, such as `'CN=billing,O=Example'` |
| `dnsNames`, `uris`, `emailAddresses`, `ipAddresses` | the alternative names of each kind |
| `alternativeNames` | all of them, in their order |
| `fingerprint` | the SHA-256 of the certificate |
| `bytes` | the certificate itself (DER) |

A certificate says only that its authority has signed this name. When the authority signs
for others too, check the name.

## A new certificate while the server runs

Replace the files. The server looks at them every second, and takes the new ones when
they have stayed the same between two looks. New connections then get the new
certificate. The open ones go on with the old one, until they end.

For a certificate from memory, change the settings of the server that runs:

```smalltalk
server tlsSettings certificatePem: newCertificate keyPem: newKey password: nil.
```

A change of the authorities for clients, or of what is asked of them, works in the same
way.

When the new files cannot be used, the server keeps the certificate that it has. It gives
the error to the block of `onError:`, or writes it to the Transcript, once for each state
of the files. To know at once, ask for it:

```smalltalk
server reloadCertificate. "signals a GRPCTLSError when the files cannot be used"
```

The files should not be half written for long. The usual way is to write a new file beside
the old one and to rename it.

A server with a certificate that has expired goes on. Its clients refuse it. The library
does not warn before that day.

## What is protected

- Only TLS 1.2 and 1.3 are spoken, with forward secrecy and authenticated encryption.
  Keys and signatures need 112 bits of security or more, so RSA has at least 2048 bits,
  and SHA-1 signs nothing.
- The client has to offer HTTP/2 (ALPN, `h2`), as RFC 9113 asks. The handshake with one
  that offers only something else ends with the alert `no_application_protocol`. One that
  offers nothing is disconnected after the handshake.
- A client can take up a session again with a ticket, which saves time. The server makes
  a new key for the tickets each day, and with each new certificate. A server that asks
  for certificates gives no tickets, so the certificate is checked on every connection.
- The library keeps no key and no password in an object of the image. So they are in no
  error, no inspector, no log and no image that you save. After such an image is started
  again, the server reads its key file again, but a key from memory and a password have to
  be given again before `start`. What your own program holds is yours to protect: a text
  with a key in one of your variables can be in all of these.
- A handshake has the time `handshakeSeconds` of the [limits](server.md#limits), together
  with the first frames of HTTP/2. One that takes longer, or that sends something else
  than TLS, costs its own connection and no other.
- A client can send messages of TLS that carry no data, for example to change its keys
  again and again. The server ends the connection after about a hundred of them. A
  connection that carries much data may have more.

Errors of a handshake are silent, because anybody can cause as many as they like. To see
them, for example while you set up a client:

```smalltalk
server onHandshakeError: [ :error :connection |
	Transcript show: error messageText; cr ].
```

## What is not protected

- **Revocation.** A certificate that its authority has taken back is accepted until it
  expires. The server reads no list of revoked certificates (CRL) and asks no OCSP
  server, and it staples no OCSP answer for its own certificate. Use certificates that
  are valid for a short time, or keep a list of fingerprints and look at it in the
  handler.
- **A connection that is open.** The certificate of the client is checked in the
  handshake. The connection goes on when the certificate expires later, or when its
  authority is no longer trusted. `stopAfterCalls` and `start` end all of them.
- **Many silent clients.** Clients that connect and say nothing each take one of the
  `maximumConnections` for `handshakeSeconds`. While they take all of them, others are
  turned away. When the server is open to the internet, limit the connections of each
  address in a firewall.
- **Many clients that send small frames.** PING of HTTP/2 is an example. The server ends a
  connection with too many of them, see `resetAllowance` in the [limits](server.md#limits).
  Many connections that each stay below it can still hold up the calls of the others. It is
  so without TLS too. A certificate that each client must have keeps strangers from doing it.
- **What a caller may do.** The library tells the handler who calls. What this caller may
  do is for your program to decide.
- **The names of services.** With reflection, everybody who can connect can read them.

There is one certificate for each server. It cannot choose another one by the name that
the client asks for (SNI). A certificate can hold several names.

## Speed

Once a connection is open, TLS costs little. Opening one takes about four times as long
as without TLS, or more, so keep connections open.

This is an Apple laptop with Pharo 14 in December 2026. The client was grpc-go, on the
same computer, which was also doing other work. The times are those that half of the
calls or connections stayed within:

| What | Per second, without TLS | with TLS | Time, without TLS | with TLS |
|---|---:|---:|---:|---:|
| calls with 100 bytes, one at a time | 8,900 | 8,000 | 0.11 ms | 0.12 ms |
| calls with 100 bytes, 100 at once on 1 connection | 26,700 | 26,400 | 3.8 ms | 3.8 ms |
| calls with 100 bytes, 100 at once on 20 connections | 19,300 | 18,900 | 4.7 ms | 5.1 ms |
| calls with 1 MB, one at a time | 108 | 93 | 4.0 ms | 5.8 ms |
| calls with 1 MB, 20 at once on 5 connections | 131 | 103 | 0.13 s | 0.18 s |
| new connections, one at a time | 6,200 | 1,580 | 0.16 ms | 0.59 ms |
| new connections, 20 at once | 13,900 | 2,770 | 1.4 ms | 6.4 ms |

The kind of key in the certificate of the server decides what a new connection costs. A
client that takes up its session again with a ticket saves the signature of that key:

| Connections, one at a time | New | Taken up again |
|---|---:|---:|
| ECDSA with P-256, as in the table above | 0.59 ms | 0.54 ms |
| RSA with 2048 bits | 1.3 ms | 0.77 ms |

Now and then the image collects all its garbage, and everything waits for about 45 ms.
That is so with and without TLS.

To measure on your computer, see [Interoperability](interoperability.md#load).

## Platforms

The [interoperability cases](interoperability.md) run over TLS on Linux and macOS, and
the tests of the library in Pharo 12 to 15. On Windows, only the tests about TLS run,
in CI with Pharo 14, those of the server too. There the server was not called by a client
of somebody else.
