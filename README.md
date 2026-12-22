# grpc-pharo

[![Pharo](https://img.shields.io/badge/Pharo-12--15-%23aac9ff.svg)](https://github.com/pharo-project/Pharo)
[![CI](https://github.com/Gabriel-Darbord/grpc-pharo/actions/workflows/ci.yml/badge.svg?branch=main&event=push)](https://github.com/Gabriel-Darbord/grpc-pharo/actions/workflows/ci.yml?query=branch%3Amain+event%3Apush)

grpc-pharo is a [gRPC](https://grpc.io) client written in Pharo. It calls a
method of a server with one message and gets one message back. HTTP/2 and the
compression of its headers are written in Pharo too, so there is no native
library to install.

The messages are bytes. A protobuf library makes them and reads them.

## Load

```smalltalk
Metacello new
	baseline: 'GRPC';
	repository: 'github://Gabriel-Darbord/grpc-pharo:v0.1.0/src';
	load.
```

This loads a release. The [changelog](CHANGELOG.md) says what each release
changed, and what is on `main` but in no release yet.

## Example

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

## What it does not cover

- Streaming calls, in any direction.
- A gRPC server.
- Code made from `.proto` files.
- Several calls at the same time on one connection.
- Checking the certificate of a server, see [TLS](docs/connections.md#tls).
- Load balancing, retries, and service configuration.

## Documentation

- [Requests and responses](docs/requests.md): messages, metadata, and the
  status of a call.
- [Deadlines and errors](docs/errors.md): how a call ends when it does not
  succeed.
- [Compression and size limits](docs/compression.md): gzip, and how large a
  response may be.
- [Connections](docs/connections.md): TLS, flow control, several calls on one
  connection, and streams of your own.
- [Interoperability](docs/interoperability.md): the checks against the Go
  server, with their [report](interop/REPORT.md).
- [Development](docs/development.md): the packages, the tests and the CI.
- [Versioning](docs/versioning.md): what a version number promises.

## Licence

[MIT](LICENSE)
