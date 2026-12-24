# Development

## Packages and groups

| Package | What it has |
|---|---|
| `GRPC-Core` | requests, responses, metadata, status, errors, and the envelope of messages |
| `GRPC-HTTP2` | the transport: connections, frames, flow control, and HPACK |
| `GRPC-Server` | the server: its side of HTTP/2, calls and handlers, health and reflection |
| `GRPC-Tests` | the tests of the first two |
| `GRPC-Server-Tests` | the tests of the server |

The baseline has these groups:

- `default`, which is also named `core`: the client;
- `server`: the server, with what it needs of the client's packages;
- `tests`: the tests, with what they test;
- `all`: everything.

```smalltalk
Metacello new
	baseline: 'GRPC';
	repository: 'tonel:///path/to/grpc-pharo/src';
	load: 'all'.
```

## Tests

Run the packages `GRPC-Tests` and `GRPC-Server-Tests`. The tests need no network,
only sockets of the same machine.

Three classes stand for a server without TLS, in the tests of the client:

- `GRPCHTTP2FakeServer` answers in memory what the client does. Its `stream` is
  the one to give to the client. It counts the windows of flow control, and fails
  the test when the client goes past them or waits for something that will never
  come.
- `GRPCHTTP2SocketPeer` is a server on a real socket, for streaming calls. The test
  tells it what to send and when to read, so it can pause each direction. It counts
  the windows too, in both directions.
- `GRPCHTTP2MockStream` gives bytes that were written beforehand.

Two more are for TLS. `GRPCTLSTestServer` is the server side of OpenSSL on a real
socket, with certificates that the test makes in the image, right or wrong ones.
`GRPCHTTP2SecureSocketPeer` is `GRPCHTTP2SocketPeer` over it: `GRPCHTTP2SecureStreamingTest`
runs all tests of streaming calls again over TLS. `GRPCTLSSessionTest` needs no socket: it
carries the bytes between the two sides itself.

`GRPCHTTP2SocketTest` uses real sockets, for what only a socket shows, such as a
wait that a deadline stops.

The tests of the server have two clients. One is the client of this library. The
other one, `GRPCHTTP2RawClient`, sends HTTP/2 frame by frame, also wrong ones, and
shows what comes back. Subclasses of `GRPCServerTestCase` start a server of their own
for each test. A test fails when its server leaves a connection, a call or a process
behind.

A fix comes with a test that fails without it. When the fault was found with a
real server, [the interoperability cases](interoperability.md) are the place to
show that it is gone, and a fake server or client the place to keep it so.

## Descriptions inside the server

`GRPCHealthService` and `GRPCReflectionService` hold the descriptions of their own
services, as `protoc` writes them, for reflection to show. The comment of each method
`fileDescriptorSet` names the file it was made from and its version.

## OpenSSL

Only `GRPCTLSSession` and `GRPCTLSContext` use OpenSSL, through `GRPCLibSSL` and
`GRPCLibCrypto`. `GRPCHTTP2SecureStream` moves the bytes and knows nothing of it. To
use another TLS, replace these four, and keep the messages of the first two.

A block given to `GRPCOpenSSLLibrary class>>critical:` has OpenSSL for itself. It never
waits for the network and signals no error. The comments of these classes say why.
The lock is a `GRPCHTTP2Mutex`, not a `Mutex` of Pharo: a deadline can stop a process that
waits for it, and a `Mutex` would then let two processes in.

The tests run with the OpenSSL that the library finds. On macOS, Pharo 12 and 13 show
OpenSSL 1.1, and Pharo 14 and 15 show OpenSSL 3. An error can have another text, or none,
in the older one.

## CI

`ci.yml` runs the tests on every version of Pharo that the badge of the README
names, except the one in development. It also runs
[the interoperability cases](interoperability.md): the Go client, h2spec and a short
load against the server, and the client against both servers. The check
`All jobs passed` is the one a merge waits for.

`optional.yml` runs the tests on the Pharo in development, which can break for
reasons outside of this repository, and the tests of TLS on Windows. No merge waits
for it.

`changes.yml` decides if a change needs these jobs. A change that touches only
documentation does not.

## Changelog

Write what users of the library will notice under "Unreleased" in the
[changelog](../CHANGELOG.md).
