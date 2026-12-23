# Development

## Packages and groups

| Package | What it has |
|---|---|
| `GRPC-Core` | requests, responses, metadata, status, errors, and the envelope of messages |
| `GRPC-HTTP2` | the transport: connections, frames, flow control, and HPACK |
| `GRPC-Tests` | the tests |

The baseline has the groups `default`, which is also named `core`, `tests`, and
`all`, which is both.

```smalltalk
Metacello new
	baseline: 'GRPC';
	repository: 'tonel:///path/to/grpc-pharo/src';
	load: 'all'.
```

## Tests

Run the package `GRPC-Tests`. The tests need no network, only sockets of the same
machine.

Three classes stand for a server:

- `GRPCHTTP2FakeServer` answers in memory what the client does. Its `stream` is
  the one to give to the client. It counts the windows of flow control, and fails
  the test when the client goes past them or waits for something that will never
  come.
- `GRPCHTTP2SocketPeer` is a server on a real socket, for streaming calls. The test
  tells it what to send and when to read, so it can pause each direction. It counts
  the windows too, in both directions.
- `GRPCHTTP2MockStream` gives bytes that were written beforehand.

`GRPCHTTP2SocketTest` uses real sockets, for what only a socket shows, such as a
wait that a deadline stops.

A fix comes with a test that fails without it. When the fault was found with a
real server, [the interoperability cases](interoperability.md) are the place to
show that it is gone, and a fake server the place to keep it so.

## CI

`ci.yml` runs the tests on every version of Pharo that the badge of the README
names, except the one in development, and the interoperability cases. The check
`All jobs passed` is the one a merge waits for.

`optional.yml` runs the tests on the Pharo in development, which can break for
reasons outside of this repository. No merge waits for it.

`changes.yml` decides if a change needs these jobs. A change that touches only
documentation does not.

## Changelog

Write what users of the library will notice under "Unreleased" in the
[changelog](../CHANGELOG.md).
