# Changelog

## Unreleased

There is now a server, which clients in every language can call. The client now
streams calls in both directions, and checks the certificate of a server. Both work
with the interoperability programs of grpc-go, with and without TLS.
`interop/REPORT.md` has the cases.

### Added

- `GRPCServer` offers services, with one message or a stream in each direction. A
  method is a block. The handler reads the metadata of the caller, sends its own, and
  ends with a status. The deadline and the cancel of the caller end it. Every size,
  count and wait of a client has a limit. It is in the group `server` of the
  baseline, so who loads the client does not get it. See `docs/server.md`.
- The server speaks TLS with `GRPCServer>>tlsSettings:`, which takes a
  `GRPCTLSServerSettings`: a certificate and its key, from files or from memory. It can
  ask its clients for a certificate, or require one. `GRPCServerCall>>clientCertificate`
  tells the handler who calls. New files are taken for new connections while the server
  runs. See `docs/server-tls.md`.
- `GRPCHealthService` and `GRPCReflectionService`, the services that tools such as
  grpcurl ask. Reflection also has its older name `v1alpha`, for tools that ask only for
  that one.
- `https` works with servers that ask for HTTP/2 in the TLS handshake (ALPN), such as
  those of grpc-go. The TLS is that of OpenSSL, which the virtual machine brings. See
  `docs/connections.md`.
- `GRPCHTTP2Transport>>tlsSettings`, a `GRPCTLSSettings`: a file with certificate
  authorities, the name to expect in the certificate, and a certificate of the client
  with its key.
- Streaming calls. `GRPCChannel>>openStream:during:` gives a `GRPCStreamingCall` to
  a block, and ends the call with the block. The client and the server send their
  messages when they have them, also at the same time. A slow program slows the
  server down. `cancel` ends a call from any process. See `docs/streaming.md`.
- `GRPCRequest class>>service:method:` makes a request without a payload, for a
  streaming call.
- `GRPCHTTP2Socket` and `GRPCHTTP2SecureStream`, a socket and a TLS stream that one
  process can read while another one writes. A `streamFactory:` needs them for
  streaming calls.
- Responses compressed with gzip are read. Before, the request said that it
  accepts them, and the response was refused. A compressed message may grow to
  `maxResponseSize:`, or to `GRPCRequest defaultMaxDecompressedSize` without one,
  and signals `GRPCMessageTooLarge` beyond.
  A gzip message made of several parts is read whole.
- `GRPCDeadlineExceeded`, a `GRPCTransportError`, is signalled when the deadline of
  a request passes.
- `GRPCHTTP2Transport>>connectTo:` answers a connection that runs several calls,
  one after the other. `GRPCHTTP2Connection>>isUsable` says if it takes another.
- Documentation in `docs/`, comments with an example in the classes, and the MIT
  licence.

### Changed

These can need a change in a program:

- **HTTP/2 now comes from [pharo-http2](https://github.com/Gabriel-Darbord/pharo-http2)**,
  which the baseline loads at a fixed commit. A program that uses the messages of the
  documentation changes nothing. But:
  - Loading the library now also reads the repository of pharo-http2. A build without a
    network, or with a mirror, needs that one too.
  - In an image that already has an older grpc-pharo, `onConflictUseIncoming; load` is not
    enough: Metacello keeps the old baseline and does not load pharo-http2, and each call
    then fails. Load the new version in a new image, or as
    [Upgrade an image](docs/versioning.md#upgrade-an-image-that-has-an-older-version) shows.
  - The classes for frames, HPACK and flow control are gone, such as `GRPCHPACKDecoder`,
    `GRPCHTTP2FrameReader`, `GRPCHTTP2DataFrame` and `GRPCHTTP2ResponseAccumulator`. They
    were never public. pharo-http2 has the same as `HPACKDecoder`, `H2FrameReader` and
    `H2DataFrame`.
  - For who used `main`: `GRPCLibSSL` is deprecated, use `H2LibSSL`.
    `GRPCServerLimits>>maximumWaitingFrames:` is deprecated and has no effect, because
    `resetAllowance` now also counts frames that only cost time, such as PING.
    `GRPCServerCall>>clientCertificate` answers an `H2TLSCertificate`, which understands
    the same messages. The other classes for TLS now have names with `H2`, except
    `GRPCTLSSettings`, `GRPCTLSServerSettings`, `GRPCTLSError` and
    `GRPCHTTP2SecureStream`.
- **`https` checks the certificate of the server**: its authority, its dates and its
  name. Before, any certificate was accepted. When a server has an authority of its
  own, or signed its certificate itself, give the file to
  `transport tlsSettings certificateAuthoritiesFile:`. When the certificate has another
  name than the endpoint, use `serverName:`. `acceptAnyServerCertificate` brings back
  what was before, and is not safe.
- `https` refuses a server that does not choose HTTP/2 in the handshake (ALPN), and one
  that has only TLS 1.1 or older. Before, it tried to speak HTTP/2 anyway.
- `https` needs OpenSSL 1.1 or 3. The virtual machines of Pharo 12 to 15 bring it for
  macOS, for Linux on x86-64 and for Windows.
- A `streamFactory:` decides about TLS itself, and one that was written for v0.1.0
  stays as it was. This also means that it gets nothing of the above: one that opens a
  `ZdcSecureSocketStream` still checks no certificate and still does not ask for
  HTTP/2, so grpc-go closes the connection. The OTLP exporters of
  [opentelemetry-pharo](https://github.com/Gabriel-Darbord/opentelemetry-pharo) have
  such a factory. See
  [A stream of your own](docs/connections.md#a-stream-of-your-own).
- `GRPCHTTP2SecureStream` is in no release yet, but a `streamFactory:` that took it from
  `main` needs a change. `GRPCHTTP2SecureStream on: socket` now signals an error: use
  `on:settings:host:`, which says which server to accept. `sslSession` is gone, for the
  stream no longer uses the TLS of Zodiac.
- On Linux, a call no longer waits 40 ms or more, often several times, for the server to
  confirm a small write.
- A deadline covers the whole call, from the search of the address on. Before, it
  limited each wait of the socket, so a call could take much longer.
- Errors of the network are signalled as `GRPCTransportError`. Before, the errors
  of the sockets came through, such as `ConnectionTimedOut`. A handler for `Error`
  still catches them.
- A stream of a `streamFactory:` has to understand `isDataAvailable`, and `socket`,
  which can answer `nil`. The streams of Zodiac do.
- `acceptedMessageEncodings:` refuses an encoding that the library cannot read.
- A response with the status OK has exactly one message. Several messages, or none,
  signal `GRPCProtocolError`. Before, the first message was answered, or `nil`.
- The `payload` of a call that failed is `nil`, even if the server also sent a
  message.
- The messages of `GRPCMessageFramer` that wrote a number are gone.
- The headers of a response are checked as RFC 9113 asks. A name with a capital letter, or
  a header that belongs to HTTP/1.1, such as `connection`, signals `GRPCProtocolError`.
- The server may send 262,144 bytes before the program has read them, and not 65,535. So
  large messages are faster, and a streaming call can hold more in memory.
- Some errors have another text. Their classes are the same.

### Fixed

- `https` with a server that sends very much at once. The client could take full records of
  TLS for records without data, and close the connection after about a hundred of them.
  This was so on `main` only.
- Flow control. The client sent requests past the window of the server, which
  could end the connection or make a call wait until its timeout. A response
  larger than the window never arrived. The client now respects the windows of the call and of the
  connection, reads while it sends, gives credit back while it reads, and follows a
  change of the initial window of the server.
- A deadline also stops a call that waits to send, and closes its socket.
- A deadline no longer goes wrong when the clock of the virtual machine starts at 0
  again, which it does after about six days. A call that ran over this moment could wait
  for days, or end at once.
- A reset, a GOAWAY and a closed connection each give an error that says which it
  was, and the reason the server gave.
- A response that is not gRPC, such as the web page of a proxy, gives the status
  made from its HTTP status. A call that failed gives its gRPC status, also when
  its message is damaged. Before, both were an error about the message.
- After a reset or an early response, the client stops sending the request.
- A status message with a character that the server did not encode, such as `€`, is
  kept as it is. Before, it made the whole call fail.
- Frames with padding or priority are read, and frames of an unknown type are
  skipped, as HTTP/2 asks.
- A response that breaks the order of HTTP/2 is refused: trailers that do not end
  it, or headers without a status. A status from 100 to 199 is skipped, and the
  response after it is read.
- A setting that the server gives twice in one frame takes effect twice.
- An empty value of binary metadata is kept. Before, it was lost when it was read.
- HPACK: wrong padding of Huffman codes and a change of the table size inside a
  block are refused, sizes are counted in bytes, the server learns when the table
  of the client changes, and the table size a server sets no longer changes how
  its own headers are read.

## v0.1.0 — 2026-10-26

First tagged release of the existing pure-Pharo unary gRPC client, supporting
Pharo 12–15. Includes HTTP/2, HPACK, metadata/trailers, deadlines, optional gzip
requests, and graceful GOAWAY handling for active unary streams.

- Add `GRPCRequest>>maxResponseSize:`. The default is `nil` (unlimited),
  preserving existing clients; callers can opt into a non-negative byte limit.
- Exclude the five-byte message envelope from the configured message limit.
- Enforce the DATA budget across fragmented HTTP/2 frames before allocating or
  reading an oversized payload. Signal `GRPCMessageTooLarge` and close the stream
  on rejection.
- Add boundary, pre-read rejection, stream cleanup, and configuration tests.
- Establish semantic versioning, exact release-tag installation examples, and
  CI on Pharo 12, 13, 14, and 15.

Streaming RPCs, generated stubs, server support, and compressed responses remain
unsupported.
