# grpc-pharo

`grpc-pharo` is a pure-Pharo gRPC client library.

Current scope:

- client-side only
- unary RPC only
- protobuf payloads
- HTTP/2 transport
- request framing
- response parsing
- metadata headers
- trailers handling
- `grpc-status` / `grpc-message`
- deadline / timeout header support
- optional gzip request framing support

This project exists to provide a small, reusable gRPC transport for Pharo
without depending on native `libgrpc` bindings.

## Status

This is early but real software.

It is already good enough to back OpenTelemetry OTLP/gRPC trace export and
related unary gRPC integrations. It is not yet a full general-purpose gRPC
implementation.

Not supported yet:

- server support
- client / server / bidi streaming
- resolver / load balancer / service config machinery
- generated stubs

## Packages

- `GRPC-Core`: request, response, metadata, status, endpoint, transport, unary call
- `GRPC-HTTP2`: pure-Pharo HTTP/2 transport and HPACK support
- `GRPC-Tests`: focused unit tests

## Loading

Supports Pharo 12–15. Releases use semantic versioning; pin an exact release
tag for reproducible dependency loads. See [VERSIONING.md](VERSIONING.md) and
the [changelog](CHANGELOG.md).

```smalltalk
Metacello new
  baseline: 'GRPC';
  repository: 'github://Gabriel-Darbord/grpc-pharo:v0.1.0/src';
  load.
```

To load tests too:

```smalltalk
Metacello new
  baseline: 'GRPC';
  repository: 'github://Gabriel-Darbord/grpc-pharo:v0.1.0/src';
  load: 'all'.
```

## Example

```smalltalk
| endpoint request channel response |
endpoint := GRPCEndpoint fromString: 'http://127.0.0.1:4317'.
request := GRPCRequest
  service: 'opentelemetry.proto.collector.trace.v1.TraceService'
  method: 'Export'
  payload: #[ ].
channel := GRPCChannel
  endpoint: endpoint
  transport: GRPCHTTP2Transport new.
response := channel executeUnaryRequest: request.
response status isOk.
```

## Response size limit

`GRPCRequest>>maxResponseSize:` sets the maximum unary response message size in
bytes. It defaults to `nil`, preserving unlimited responses for existing callers;
OTLP callers explicitly configure their 4 MiB default. The five-byte gRPC message envelope is excluded from that
limit. The HTTP/2 reader checks the remaining DATA budget across frames before
reading each payload. An oversized response signals `GRPCMessageTooLarge`, and
the transport closes its stream. Callers should treat this as non-retryable.

Compressed responses remain unsupported.

## Interoperability

[interop/REPORT.md](interop/REPORT.md) says how the client behaves against the
Go interoperability server of gRPC, and where in the code each failure comes
from. `interop/run.sh` writes it again: it builds the server at a pinned
version, runs the cases in a fresh Pharo image, and removes both. It needs Go,
Git, curl and unzip. The harness has its own baseline, in `interop/src`, which
the library's does not load.
