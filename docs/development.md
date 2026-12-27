# Development

## Packages and groups

| Package | What it has |
|---|---|
| `GRPC-Core` | requests, responses, metadata, status, errors, and the envelope of messages |
| `GRPC-HTTP2` | the transport: calls over a client connection of pharo-http2, their errors and deadlines, and streams of the user |
| `GRPC-Server` | the server: calls and handlers over a server connection of pharo-http2, limits, health and reflection |
| `GRPC-Tests` | the tests of the first two |
| `GRPC-Server-Tests` | the tests of the server |

The baseline has these groups:

- `default`, which is also named `core`: the client;
- `server`: the server, with what it needs of the client's packages;
- `tests`: the tests, with what they test;
- `all`: everything.

HTTP/2 itself is in [pharo-http2](https://github.com/Gabriel-Darbord/pharo-http2): frames,
HPACK, flow control, the processes of a connection, and TLS. Each group loads only what it
needs of it:

| Group here | Group of pharo-http2 |
|---|---|
| `default` | `client`, which has TLS and HPACK too |
| `server` | also `server` |
| `tests` | also `tests`, whose helpers make certificates and wrong peers |

```smalltalk
Metacello new
	baseline: 'GRPC';
	repository: 'tonel:///path/to/grpc-pharo/src';
	load: 'all'.
```

## What belongs where

What HTTP/2 or TLS asks for belongs in pharo-http2, with its test, so that one repair serves
both libraries. Here is only what gRPC adds: messages and their compression, status,
metadata, deadlines, and how a call or a connection ends.

- `GRPCHTTP2Connection` is an `H2ClientConnection`, and `GRPCHTTP2ClientStream` an
  `H2ClientStream`. They keep the rule of one call at a time, and turn what goes wrong into
  the errors of gRPC.
- `GRPCHTTP2ServerConnection` is an `H2ServerConnection`. `GRPCServer` accepts the
  connections itself, and does not use `H2Server`: that one is made for the requests of
  Zinc, and gRPC ends an answer with trailers that depend on the handler.
- `GRPCHTTP2StreamTransport` lets a stream of a `streamFactory:` carry a connection of
  pharo-http2.

`BaselineOfGRPC>>http2Repository` names the commit of pharo-http2. To take another one,
change it there, load the group `all` in a new image, run the tests on each version of
Pharo, then run [the interoperability cases](interoperability.md). To change both libraries
together, load pharo-http2 from your checkout, lock it, then load this library, which
leaves a locked project as it is:

```smalltalk
Metacello new
	baseline: 'HTTP2';
	repository: 'tonel:///path/to/pharo-http2/src';
	load: #( client server tests ).
Metacello new
	baseline: 'HTTP2';
	repository: 'tonel:///path/to/pharo-http2/src';
	lock.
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
runs all tests of streaming calls again over TLS, and `GRPCHTTP2SecureStreamFactoryTest`
once more with a `GRPCHTTP2SecureStream` from a `streamFactory:`.

The tests of frames, HPACK, flow control, and of TLS without a call, are in pharo-http2.

`GRPCHTTP2SocketTest` uses real sockets, for what only a socket shows, such as a
wait that a deadline stops.

The tests of the server have two clients. One is the client of this library. The
other one, `GRPCHTTP2RawClient`, sends HTTP/2 frame by frame, also wrong ones, and
shows what comes back. Subclasses of `GRPCServerTestCase` start a server of their own
for each test. A test fails when its server leaves a connection, a call or a process
behind.

The trait `TGRPCSecureServer` gives this server a certificate, and the client the authority
to trust. A class that uses it runs the tests of its superclass again over TLS. A server over TLS must also leave no session of OpenSSL behind. The
certificates are made in the image, by `H2TestCertificate`, which is in the tests of
pharo-http2. No certificate and no key is in the repository.

`GRPCTestClock` takes the place of the clock of Pharo for the time of a block, for what
happens only after days.

A fix comes with a test that fails without it. When the fault was found with a
real server, [the interoperability cases](interoperability.md) are the place to
show that it is gone, and a fake server or client the place to keep it so.

## Descriptions inside the server

`GRPCHealthService` and `GRPCReflectionService` hold the descriptions of their own
services, as `protoc` writes them, for reflection to show. The comment of each method
`fileDescriptorSet` names the file it was made from and its version.

## OpenSSL

The classes that use OpenSSL are in pharo-http2, in its package `HTTP2-TLS`, and their
comments say what to watch. Here are:

- `GRPCTLSSettings` and `GRPCTLSServerSettings`, the settings that a user of this library
  sees. The superclasses do the work.
- `GRPCHTTP2SecureStream`, for a `streamFactory:`. It moves the bytes of an
  `H2TLSTransport`.
- `GRPCTLSError`, which such a stream and the server signal.

A method that has a key or a password among its arguments signals no error: Pharo writes
the stack of an error to `PharoDebug.log`, with the arguments. Such a method keeps what
went wrong, and the start of the server tells it later.

The tests run with the OpenSSL that the library finds. On macOS, Pharo 12 and 13 show
OpenSSL 1.1, and Pharo 14 and 15 show OpenSSL 3. An error can have another text, or none,
in the older one.

## CI

`ci.yml` runs the tests on every version of Pharo that the badge of the README
names, except the one in development. It also runs
[the interoperability cases](interoperability.md): the Go client, h2spec and a short
load against the server, all with and without TLS, and the client against both servers. The check
`All jobs passed` is the one a merge waits for.

`optional.yml` runs the tests on the Pharo in development, which can break for
reasons outside of this repository, and the tests of TLS on Windows. No merge waits
for it.

`changes.yml` decides if a change needs these jobs. A change that touches only
documentation does not.

## Changelog

Write what users of the library will notice under "Unreleased" in the
[changelog](../CHANGELOG.md).
