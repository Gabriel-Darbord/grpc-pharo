# grpc-pharo

[![Pharo](https://img.shields.io/badge/Pharo-12--15-%23aac9ff.svg)](https://github.com/pharo-project/Pharo)
[![CI](https://github.com/Gabriel-Darbord/grpc-pharo/actions/workflows/ci.yml/badge.svg?branch=main&event=push)](https://github.com/Gabriel-Darbord/grpc-pharo/actions/workflows/ci.yml?query=branch%3Amain+event%3Apush)

grpc-pharo is a [gRPC](https://grpc.io) client and server written in Pharo. The
client calls a method of a server with one message and gets one message back, or
keeps the call open and streams messages in both directions. The server lets clients
in any language call a Pharo image in the same ways. HTTP/2 is that of
[pharo-http2](https://github.com/Gabriel-Darbord/pharo-http2), which is written in Pharo
too and is loaded with this library. TLS is the one of OpenSSL, which the virtual
machine of Pharo brings, so there is no native library to install.

The messages are bytes. A protobuf library makes them and reads them.

## Load

```smalltalk
Metacello new
	baseline: 'GRPC';
	repository: 'github://Gabriel-Darbord/grpc-pharo:v0.1.0/src';
	load.
```

This loads a release. The [changelog](CHANGELOG.md) says what each release
changed, and what is on `main` but in no release yet. Streaming calls, the server and
the checked TLS below are not in a release yet: replace `v0.1.0` with `main` to have
them.

This loads the client only. For the server, end with `load: 'server'`. From `main`, both
also load the part of pharo-http2 that they need, and nothing else of it.

An image that already has an older version needs
[one more step](docs/versioning.md#upgrade-an-image-that-has-an-older-version).

## Example: offer a service

Load the server from `main`, then start one that sends back what it gets:

```smalltalk
| server |
server := GRPCServer new.
server
	service: 'demo.Echo' method: 'Say' unary: [ :message | message ];
	port: 50051;
	start.
```

Describe the service in a file `echo.proto`, for the clients:

```proto
syntax = "proto3";
package demo;

message Text { string text = 1; }

service Echo { rpc Say(Text) returns (Text); }
```

Then call it, here with [grpcurl](https://github.com/fullstorydev/grpcurl):

```sh
grpcurl -plaintext -proto echo.proto -d '{"text": "Hello"}' 127.0.0.1:50051 demo.Echo/Say
```

It prints the message that came back:

```json
{
  "text": "Hello"
}
```

`server stop` ends it. The server listens on this computer only, unless you tell it
otherwise. See [Server](docs/server.md) for streams, metadata, errors, health,
reflection and limits, and [TLS](#tls) for a certificate.

## Example: call a service

Start a server. This one is an OpenTelemetry collector:

```sh
docker run --rm -p 127.0.0.1:4317:4317 ghcr.io/open-telemetry/opentelemetry-collector-releases/opentelemetry-collector-contrib:0.157.0
```

Then call it from Pharo. An empty payload is a valid message for this method:

```smalltalk
| channel request response |
channel := GRPCChannel
	endpoint: (GRPCEndpoint fromString: 'http://127.0.0.1:4317')
	transport: GRPCHTTP2Transport new.
request := GRPCRequest
	service: 'opentelemetry.proto.collector.trace.v1.TraceService'
	method: 'Export'
	payload: #[ ].
request timeoutNanos: 5 * 1000 * 1000 * 1000.
response := channel executeUnaryRequest: request.
response status codeName. "'OK'"
```

## Example: watch a service

A streaming call stays open. This one asks a server to say each time the health of
a service changes. Start the health service of grpc-go, which needs
[Go](https://go.dev):

```sh
git clone https://github.com/Gabriel-Darbord/grpc-pharo
cd grpc-pharo/interop/health
go run . -port 50051 -control-port 50052
```

Then watch the service `demo` from Pharo. The program changes the health itself,
through the second port, to have something to see:

```smalltalk
| channel request |
channel := GRPCChannel
	endpoint: (GRPCEndpoint fromString: 'http://127.0.0.1:50051')
	transport: GRPCHTTP2Transport new.
request := GRPCRequest service: 'grpc.health.v1.Health' method: 'Watch'.
channel openStream: request during: [ :watch |
	watch
		send: #[ 10 4 ] , 'demo' asByteArray;
		endSending.
	watch receive. "#[ 8 3 ], the server does not know the service"
	ZnClient new get: 'http://127.0.0.1:50052/set?service=demo&status=SERVING'.
	watch receive "#[ 8 1 ], the service is ready" ].
```

The end of the block cancels the watch, and the server learns it. See
[Streaming calls](docs/streaming.md).

## TLS

A server with a certificate can be reached directly. It can also ask its clients for
theirs, and the handler of a call reads who calls:

```smalltalk
settings := GRPCTLSServerSettings certificateFile: 'server.pem' keyFile: 'server.key'.
settings requireClientCertificatesOf: 'ca.pem'.
server tlsSettings: settings.
```

[TLS in the server](docs/server-tls.md) makes certificates to try this, calls the server
with grpcurl, and says what is protected and what is not. A new certificate needs no
restart.

In the client, an `https` endpoint works without a setting. The certificate of the server is
checked against the authorities that the system trusts. For a server with an
authority of its own, and to show it a certificate of the client:

```smalltalk
transport := GRPCHTTP2Transport new.
transport tlsSettings
	certificateAuthoritiesFile: 'ca.pem';
	clientCertificateFile: 'client.pem' keyFile: 'client.key'.
```

See [TLS](docs/connections.md#tls), also for what is known of each platform.

## What it does not cover

- Code made from `.proto` files.
- Several calls of the client at the same time on one connection. The server runs
  them.
- Noticing that a certificate was revoked, of a server or of a client.
- Windows is hardly tried, see [Which OpenSSL](docs/connections.md#which-openssl).
- Load balancing, retries, and service configuration.

## Documentation

- [Requests and responses](docs/requests.md): messages, metadata, and the
  status of a call.
- [Streaming calls](docs/streaming.md): how a call that stays open lives and ends,
  and what it keeps in memory.
- [Deadlines and errors](docs/errors.md): how a call ends when it does not
  succeed.
- [Server](docs/server.md): offer services, end a call with a status, stop, health,
  reflection, and the limits for clients.
- [TLS in the server](docs/server-tls.md): its certificate, those of its clients, a new
  one without a stop, and what is not protected.
- [Compression and size limits](docs/compression.md): gzip, and how large a
  response may be.
- [Connections](docs/connections.md): TLS in the client, flow control, several calls on one
  connection, and streams of your own.
- [Interoperability](docs/interoperability.md): the checks against the client and
  the server of Go, with and without TLS, h2spec, and a load of calls, with their
  [report](interop/REPORT.md).
- [Development](docs/development.md): the packages, the tests and the CI.
- [Versioning](docs/versioning.md): what a version number promises, and how to upgrade an
  image that has an older version.

## Related projects

- [pharo-http2](https://github.com/Gabriel-Darbord/pharo-http2) is the HTTP/2 under this
  library: frames, HPACK, flow control and TLS. Use it alone for requests that are not
  gRPC.
- [PharoProtoBuf](https://github.com/NicolasAnquetil/PharoProtoBuf) encodes and
  decodes protobuf messages, which are the bytes this library sends. Connect and
  gRPC-Web over HTTP/1.1 are on its
  [roadmap](https://github.com/NicolasAnquetil/PharoProtoBuf#roadmap). grpc-pharo
  does not do them.
- [pharo-protobuf](https://github.com/zecke/pharo-protobuf) has protobuf messages,
  and unary calls through the C library of gRPC, which it calls work in progress.
- [grpc-st](https://github.com/psvensson/grpc-st) is an earlier attempt at gRPC.
  Its author says that it does not work.
- [HTTP-2](https://github.com/hpi-swa-teaching/HTTP-2) is a web client for HTTP/2
  in Smalltalk.
- [pharo-openssl](https://github.com/pharo-cig/pharo-openssl) has generated bindings
  for all of OpenSSL, and [OpenSSL-Pharo](https://github.com/PierceNg/OpenSSL-Pharo)
  wraps parts of it. grpc-pharo depends on neither: pharo-http2 has bindings of its own
  for the few dozen functions that TLS needs.

## Licence

[MIT](LICENSE)

The descriptions of the health and reflection services inside `GRPC-Server` come from
the gRPC authors, under the [Apache License 2.0](licenses/Apache-2.0.txt).
