# Connections

## One connection for each call

`GRPCHTTP2Transport` opens a connection for each call and closes it afterwards.
This is simple, and it is enough for calls that come now and then. A
[streaming call](streaming.md) keeps its connection until it ends.

## Several calls on one connection

A connection of your own saves the time to connect. It runs one call after the
other, never two at the same time, so use it from one process:

```smalltalk
connection := transport connectTo: (GRPCEndpoint fromString: 'http://127.0.0.1:4317').
[
	requests do: [ :each |
		connection
			executeUnaryRequest: each
			defaultMetadata: GRPCMetadata new
			userAgent: nil ]
] ensure: [ connection close ].
```

`openStream:defaultMetadata:userAgent:` opens a streaming call on it. The
connection takes no other call until this one has ended.

`connection isUsable` says if it takes another call. The table is for unary calls,
and [the one for streaming calls](streaming.md#errors) is with them:

| After | The connection is |
|---|---|
| a response, with any status | usable |
| a reset of the call by the server | usable |
| an error about the message of a response that arrived whole: it is damaged, it grows too large when it is decompressed, or there is not exactly one | usable |
| a GOAWAY | closed by an error, or not usable once the call has its response |
| any other error, or a deadline | closed |

This is already so in the handler of the error, so a handler can ask
`isUsable`, connect again when the answer is false, and make a new call.

## Flow control

In HTTP/2 each side says how many bytes the other may send, for each call and for
the connection. The client keeps to both numbers. When it may send no more, it
waits for the server, and a deadline can end this wait. While it sends, it also
reads what the server says, so a server that refuses a large request early stops
it.

The client gives its own credit back to the server while it reads a response. A
response can be larger than the window. In a streaming call the credit of the call
comes back when the program receives, see [Memory](streaming.md#memory).

All of this is the work of [pharo-http2](https://github.com/Gabriel-Darbord/pharo-http2),
which this library loads. Each connection has two processes of it: one reads, and one
writes. So the server gets its answers also while your program does something else.

## TLS

This is about the client. For the other side, see [TLS in the server](server-tls.md).

An `https` endpoint is reached with TLS 1.2 or 1.3. The transport needs no setting
for it:

```smalltalk
channel := GRPCChannel
	endpoint: (GRPCEndpoint fromString: 'https://example.com')
	transport: GRPCHTTP2Transport new.
```

### What is checked

Before anything of a call is sent, the client checks that:

- an authority that the system trusts has signed the certificate of the server;
- the certificate is valid today;
- the certificate is for the host of the endpoint. A `*` stands for exactly one part
  of a name: `*.example.com` is good for `a.example.com`, and not for
  `a.b.example.com`. When the host is an IP address, the certificate must have this
  address. Only the subject alternative names count, not the common name;
- the server chooses HTTP/2 in the handshake (ALPN, `h2`).

If one of them is not so, the call signals a `GRPCTransportError`, and its message
says which one: "The certificate of the server is refused for example.com:
certificate has expired". Nothing is ever sent without the check because a file or a
library is missing: this is an error too.

A certificate that was revoked is not noticed. Neither OCSP nor lists of revoked
certificates are read.

### Settings

`tlsSettings` of the transport has them. All files are PEM.

| Message | What it does |
|---|---|
| `certificateAuthoritiesFile: file` | trusts the certificates in this file, and no longer those of the system. It can also hold the certificate of the server itself |
| `serverName: 'name'` | expects this name in the certificate, and tells it to the server, when the endpoint has another one, such as an address |
| `clientCertificateFile: file keyFile: file` | shows the server a certificate of the client |
| `clientCertificateFile: file keyFile: file password: 'secret'` | the same, with a key that is encrypted |
| `acceptAnyServerCertificate` | turns the check of the certificate off |

```smalltalk
transport := GRPCHTTP2Transport new.
transport tlsSettings
	certificateAuthoritiesFile: '/etc/my-service/ca.pem';
	clientCertificateFile: '/etc/my-service/client.pem'
		keyFile: '/etc/my-service/client.key'.
```

The files are read when a connection first needs them, and again when one of them
has changed. So a certificate can be renewed while the image runs. The password is
in no error, no inspector, no log and no image that you save. After such an image is
started again, give the password again.

With `acceptAnyServerCertificate` the bytes are still encrypted, but anybody on the
way can pretend to be the server, read the calls and change them. A server with a
certificate that it signed itself does not need it: give that certificate to
`certificateAuthoritiesFile:`.

A server can ask for a certificate that the client does not have. With TLS 1.3 it
says so only after the handshake, so the error is "The connection to ... failed: TLS
failed: ... certificate required". No headers of the call were sent then either.

### Which OpenSSL

The library calls OpenSSL through the FFI of Pharo, with the classes of pharo-http2. The virtual machine of Pharo
brings it, so there is nothing to install:

| Platform | Library | Authorities of the system |
|---|---|---|
| macOS | the one of the virtual machine: OpenSSL 1.1 with Pharo 12 and 13, OpenSSL 3 with Pharo 14 and 15. Without it, the one of Homebrew | `/etc/ssl/cert.pem` |
| Linux | OpenSSL 3 of the system. Without it, OpenSSL 1.1, which is in the virtual machine for x86-64 of each Pharo version | the file of the distribution, such as `/etc/ssl/certs/ca-certificates.crt` |
| Windows | OpenSSL 1.1, in the directory of the virtual machine | the `ROOT` store of Windows |

`H2LibSSL uniqueInstance libraryName` answers the file that is used.

- On Windows only the tests of the library about TLS have run, in Pharo 14, with the
  client and the server in the same image. OpenSSL is found and the authorities of
  Windows are read, and these tests pass. The [interoperability cases](interoperability.md) were not run on
  Windows, nor a call to a server of somebody else, nor another version of Pharo.
- On Linux, a container can have no certificates at all. Install the package
  `ca-certificates`, or give a file.
- On macOS, a certificate that you added to the keychain is not in
  `/etc/ssl/cert.pem`. Give it with `certificateAuthoritiesFile:`.
- Windows fetches some authorities only when one of its own programs needs them.
  Those that are not there yet are not trusted.
- The environment variables `SSL_CERT_FILE` and `SSL_CERT_DIR` come before the places
  of the system, as with OpenSSL and Go.
- OpenSSL 1.1 gets no more fixes from its authors. On macOS, Pharo 14 or later has
  OpenSSL 3.

When no OpenSSL is found, the first `https` call signals an error with the files that
were looked for. Calls to `http` endpoints need no OpenSSL.

OpenSSL adds little time, see [the measurements](../interop/TIMINGS.md).

## A stream of your own

Give the transport a block to open the stream another way:

```smalltalk
transport streamFactory: [ :endpoint |
	(ZdcSocketStream on: GRPCHTTP2Socket newTCP)
		connectTo: (NetNameResolver addressForName: 'proxy.local') port: 8080;
		yourself ].
```

`tlsSettings` is not used then: a block that wants TLS does it itself, as below. The
transport closes the stream. The stream is binary, and understands:

| Message | What it does |
|---|---|
| `next: anInteger` | answers this many bytes, and waits for them; fewer at the end |
| `nextPut:`, `nextPutAll:`, `flush` | write |
| `isDataAvailable` | says if there is something to read, without a wait |
| `timeout: seconds` | limits each wait |
| `socket` | answers the socket, or `nil` |
| `close` | closes the stream; it can come more than once |

The streams of Zodiac understand all of them.

One process reads the stream while another one writes it. A `Socket` of Pharo cannot
do both at once, because the virtual machine keeps only one wait for each socket. The
library then lets only one of the two use the stream at a time. Nothing is read while a
write waits for the network, so a streaming call can stop when both sides send much. Use
a `GRPCHTTP2Socket`, as above. For the same reason use `GRPCHTTP2SecureStream` for TLS:
`ZdcSecureSocketStream` has one buffer for both directions. It also does not check
the certificate, and does not offer `h2`, so that grpc-go closes the connection.

```smalltalk
transport streamFactory: [ :endpoint |
	(GRPCHTTP2SecureStream
		 on: GRPCHTTP2Socket newTCP
		 settings: transport tlsSettings
		 host: endpoint host)
		connectTo: (NetNameResolver addressForName: 'proxy.local') port: 8443;
		connect;
		yourself ].
```

`GRPCHTTP2SecureStream on: socket` signals an error, for it does not say which server
to accept.

A library that uses this one can bring a factory of its own. Then its `https` is that of
the factory, and the settings above change nothing. This is so for the OTLP exporters of
[opentelemetry-pharo](https://github.com/Gabriel-Darbord/opentelemetry-pharo): they open
a `ZdcSecureSocketStream`. As long as they do, they check no certificate, and an
OpenTelemetry Collector whose receiver uses TLS closes their connection.

A stream whose `socket` is `nil` works too. The library then has only `close` to end a
wait in `next:`, so your `close` must wake up the process that waits there.
