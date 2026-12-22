# grpc-pharo against the Go interoperability server

Written by `interop/run.sh`; run it again instead of editing this file.

- Library: grpc-pharo at `c32efa5`
- Server: `google.golang.org/grpc/interop/server` v1.86.0, without TLS
- Image: Pharo14.0-SNAPSHOT.build.830.sha.869e4afb96.arch.64bit
- Each case: 100 calls, one after the other, each on a connection of its own, stopped after 3 seconds. A case ends at its first call that hangs.

**12 of 29 cases pass.** A case passes when all its calls do.

## Standard cases

The last column is the Go client of the same version against the same server, run once for each case. In its `custom_metadata` it sends and asks for one byte, with a binary value of its own, instead of the sizes and the value of the description: so it says nothing of the first of the two cases here, and stands beside the second, which copies it. Its `custom_metadata` and `status_code_and_message` also cover the streaming half.

`large_unary` and `custom_metadata` send too much to get an answer; the size of their answer is the last line of the downloads. They write past the window, so their error is one of two: see the upload sizes.

| Case | Expected | Happened | Result | Go client |
|---|---|---|---|---|
| empty_unary | status `'OK'`, messages 1, message bytes 0 | As expected | pass | pass |
| large_unary | status `'OK'`, messages 1, payload body bytes 314,159 | Signals `GRPCProtocolError`: Unexpected HTTP/2 frame in gRPC response: GRPCHTTP2WindowUpdateFrame, the more frequent ending of the race | **FAIL** A | pass |
| custom_metadata | status `'OK'`, messages 1, payload body bytes 314,159, initial metadata `'test_initial_metadata_value'`, trailing metadata `#[171 171 171]` | Signals `GRPCProtocolError`: Unexpected HTTP/2 frame in gRPC response: GRPCHTTP2WindowUpdateFrame, the more frequent ending of the race | **FAIL** A | no such call |
| custom_metadata, as the Go client sends it | status `'OK'`, messages 1, payload body bytes 1, initial metadata `'test_initial_metadata_value'`, trailing metadata `#[10 11 10 11 10 11]` | As expected | pass | pass |
| status_code_and_message | status `'UNKNOWN'`, messages 0, status message `'test status message'` | As expected | pass | pass |
| special_status_message | status `'UNKNOWN'`, messages 0, status message `'\t\ntest with whitespace\r\nand Unicode BMP ☺ and non-BMP 😈\t\n'` | As expected | pass | pass |
| unimplemented_method | status `'UNIMPLEMENTED'`, messages 0 | As expected | pass | pass |
| unimplemented_service | status `'UNIMPLEMENTED'`, messages 0 | As expected | pass | pass |

## Upload size

A request with a body of the size given, whose answer is empty. "Past the window" counts the bytes written beyond the 65,535 the server had allowed. "In one write" gives TCP the same bytes in one piece instead of several, which makes the server see all of them sooner.

Past the window a call has two possible endings, by a race in the server (cause B). Only the one that came more often is given, or both when they came as often, for whether the other comes at all is not repeatable; `run.sh` prints the counts. Any other ending is always given.

| Enveloped | Message | Body | Past the window | Expected | Happened | Result |
|---:|---:|---:|---:|---|---|---|
| 1,000 | 995 | 989 | 0 | status `'OK'`, messages 1, payload body bytes 0 | As expected | pass |
| 16,382 | 16,377 | 16,371 | 0 | status `'OK'`, messages 1, payload body bytes 0 | As expected | pass |
| 16,383 | 16,378 | 16,372 | 0 | status `'OK'`, messages 1, payload body bytes 0 | Signals `GRPCProtocolError`: Unexpected HTTP/2 frame in gRPC response: GRPCHTTP2WindowUpdateFrame | **FAIL** A |
| 16,384 | 16,379 | 16,373 | 0 | status `'OK'`, messages 1, payload body bytes 0 | Signals `GRPCProtocolError`: Unexpected HTTP/2 frame in gRPC response: GRPCHTTP2WindowUpdateFrame | **FAIL** A |
| 16,385 | 16,380 | 16,374 | 0 | status `'OK'`, messages 1, payload body bytes 0 | Signals `GRPCProtocolError`: Unexpected HTTP/2 frame in gRPC response: GRPCHTTP2WindowUpdateFrame | **FAIL** A |
| 65,534 | 65,529 | 65,521 | 0 | status `'OK'`, messages 1, payload body bytes 0 | Signals `GRPCProtocolError`: Unexpected HTTP/2 frame in gRPC response: GRPCHTTP2WindowUpdateFrame | **FAIL** A |
| 65,535 | 65,530 | 65,522 | 0 | status `'OK'`, messages 1, payload body bytes 0 | Signals `GRPCProtocolError`: Unexpected HTTP/2 frame in gRPC response: GRPCHTTP2WindowUpdateFrame | **FAIL** A |
| 65,536 | 65,531 | 65,523 | 1 | status `'OK'`, messages 1, payload body bytes 0 | Signals `GRPCProtocolError`: Unexpected HTTP/2 frame in gRPC response: GRPCHTTP2WindowUpdateFrame, the more frequent ending of the race | **FAIL** A |
| 65,540 | 65,535 | 65,527 | 5 | status `'OK'`, messages 1, payload body bytes 0 | Signals `GRPCProtocolError`: Unexpected HTTP/2 frame in gRPC response: GRPCHTTP2WindowUpdateFrame, the more frequent ending of the race | **FAIL** A |
| 131,071 | 131,066 | 131,058 | 65,536 | status `'OK'`, messages 1, payload body bytes 0 | Signals `GRPCProtocolError`: Unexpected HTTP/2 frame in gRPC response: GRPCHTTP2WindowUpdateFrame, the more frequent ending of the race | **FAIL** A |
| 271,841 | 271,836 | 271,828 | 206,306 | status `'OK'`, messages 1, payload body bytes 0 | Signals `GRPCProtocolError`: Unexpected HTTP/2 frame in gRPC response: GRPCHTTP2WindowUpdateFrame, the more frequent ending of the race | **FAIL** A |
| 65,536, in one write | 65,531 | 65,523 | 1 | status `'OK'`, messages 1, payload body bytes 0 | Signals `GRPCTransportError`: Received RST_STREAM for stream 1 with error code 3, the more frequent ending of the race | **FAIL** B |
| 271,841, in one write | 271,836 | 271,828 | 206,306 | status `'OK'`, messages 1, payload body bytes 0 | Signals `GRPCTransportError`: Received RST_STREAM for stream 1 with error code 3, the more frequent ending of the race | **FAIL** B |

## Download size

A request of a few bytes that asks for a body of the size given.

| Enveloped | Message | Body | Expected | Happened | Result |
|---:|---:|---:|---|---|---|
| 1,000 | 995 | 989 | status `'OK'`, messages 1, payload body bytes 989 | As expected | pass |
| 16,384 | 16,379 | 16,373 | status `'OK'`, messages 1, payload body bytes 16,373 | As expected | pass |
| 65,534 | 65,529 | 65,521 | status `'OK'`, messages 1, payload body bytes 65,521 | As expected | pass |
| 65,535 | 65,530 | 65,522 | status `'OK'`, messages 1, payload body bytes 65,522 | As expected | pass |
| 65,536 | 65,531 | 65,523 | status `'OK'`, messages 1, payload body bytes 65,523 | Hangs. The server stopped, at the end of the 65,535-byte window; the client waits for its next frame and never extends the window. | **FAIL** C |
| 65,540 | 65,535 | 65,527 | status `'OK'`, messages 1, payload body bytes 65,527 | Hangs. The server stopped, at the end of the 65,535-byte window; the client waits for its next frame and never extends the window. | **FAIL** C |
| 131,071 | 131,066 | 131,058 | status `'OK'`, messages 1, payload body bytes 131,058 | Hangs. The server stopped, at the end of the 65,535-byte window; the client waits for its next frame and never extends the window. | **FAIL** C |
| 314,172 | 314,167 | 314,159 | status `'OK'`, messages 1, payload body bytes 314,159 | Hangs. The server stopped, at the end of the 65,535-byte window; the client waits for its next frame and never extends the window. | **FAIL** C |

## Causes

A failure is given its cause by the frames that went by, not by its size.

### A. A WINDOW_UPDATE for the call's own stream ends the call

The server reads the request and gives the bytes back with a WINDOW_UPDATE on the stream, as HTTP/2 intends. The connection knows two kinds of frame on a stream: RST_STREAM, and everything else, which it hands to the response accumulator. The accumulator takes HEADERS and DATA and signals on any other. The server did nothing wrong. It has often run the method by then, so a caller that tries again has it run twice.

grpc-go sends this frame once it has read a quarter of the window, 16,383 bytes, so the limit on a request is there and not at the window. Past the window it sends one as soon as it has read the envelope, for the whole message.

- [`GRPCHTTP2ResponseAccumulator >> consume: aGRPCHTTP2Frame`, line 69](../src/GRPC-HTTP2/GRPCHTTP2ResponseAccumulator.class.st#L69): signals on anything but HEADERS and DATA
- [`GRPCHTTP2Connection >> readUnaryResponseForStreamId: streamId`, line 190](../src/GRPC-HTTP2/GRPCHTTP2Connection.class.st#L190): hands it every frame of the stream but RST_STREAM

### B. The client writes past the server's window

The client writes the whole request before it reads a frame, cut only by the largest frame size. It keeps no count of the window, so past 65,535 bytes it sends what it was not allowed to. The server may answer with RST_STREAM and FLOW_CONTROL_ERROR (3).

Whether it does is a race inside grpc-go. If the server reads the envelope before the bytes past the window arrive, it has widened the window for the whole message, forgives the overrun, and the call ends by cause A instead. Which of the two a call meets changes from call to call, and how often with the load of the computer. As the client writes, most calls end by A; the same bytes in one write are reset in most calls. Every call with bytes past the window has this fault, also where the result says A: mending A alone would leave calls that fail now and then.

- [`GRPCHTTP2Connection >> writeRequest: aGRPCRequest streamId: streamId defaultMetadata: aGRPCMetadata userAgent: aStringOrNil`, line 238](../src/GRPC-HTTP2/GRPCHTTP2Connection.class.st#L238): writes the whole request; the first read comes after
- [`GRPCHTTP2FrameWriter >> writeDataFrame: aGRPCHTTP2DataFrame on: aWriteStream`, line 47](../src/GRPC-HTTP2/GRPCHTTP2FrameWriter.class.st#L47): the only limit on a DATA frame; the window is not one
- [`GRPCHTTP2Connection >> handleConnectionFrame: aGRPCHTTP2Frame`, line 128](../src/GRPC-HTTP2/GRPCHTTP2Connection.class.st#L128): drops the window updates of the connection
- [`GRPCHTTP2Connection >> applyPeerSettings: aGRPCHTTP2Settings`, line 51](../src/GRPC-HTTP2/GRPCHTTP2Connection.class.st#L51): applies settings 1 and 5; SETTINGS_INITIAL_WINDOW_SIZE (4) is dropped

### C. The client never extends its receive window

The server may send 65,535 bytes of DATA, on the stream and on the connection, until the client grants more. The client takes the bytes out of the socket and never grants any: no WINDOW_UPDATE leaves it, and its SETTINGS do not ask for a larger window. The server stops at the last byte it may send; the client waits for the next frame. Neither can move.

The five bytes of the envelope count: a message of 65,530 bytes arrives, one of 65,531 does not.

Without the time limit of this report the wait ends with `ConnectionTimedOut`, after the socket timeout of the transport: the deadline of the request, or 30 seconds.

- [`GRPCHTTP2Connection >> readUnaryResponseForStreamId: streamId`, line 177](../src/GRPC-HTTP2/GRPCHTTP2Connection.class.st#L177): where the client waits; the loop reads DATA and writes nothing back
- [`GRPCHTTP2ResponseAccumulator >> consumeDataFrame: aGRPCHTTP2DataFrame`, line 28](../src/GRPC-HTTP2/GRPCHTTP2ResponseAccumulator.class.st#L28): keeps the bytes, and tells nobody they were consumed
- [`GRPCHTTP2Connection >> writeInitialSettings`, line 214](../src/GRPC-HTTP2/GRPCHTTP2Connection.class.st#L214): the only setting sent; SETTINGS_INITIAL_WINDOW_SIZE (4) is not
- [`GRPCHTTP2FrameWriter >> writeWindowUpdateFrame: aGRPCHTTP2WindowUpdateFrame on: aWriteStream`, line 226](../src/GRPC-HTTP2/GRPCHTTP2FrameWriter.class.st#L226): can write the missing frame, but the connection never asks it to
- [`GRPCHTTP2Transport >> initialize`, line 56](../src/GRPC-HTTP2/GRPCHTTP2Transport.class.st#L56): how long the caller waits when the request has no deadline

## The suspicion

| Suspected of `GRPCHTTP2Connection` | Seen in all calls | Verdict |
|---|---|---|
| It writes before it reads | Frames read between the first and the last DATA frame of a request: 0. Calls that wrote past the window: some. Of these, reset by the server for it: some | Confirmed: cause B |
| It ignores the window updates of the connection | Calls that read one for the connection: some, and went on: some. Calls that ended on one for their stream: some | Confirmed, but it is not what stops a call: with one call to a connection they only matter to a client that counts. Those of the call's stream are the trouble, for they are refused: cause A |
| It never extends its receive window | Window updates sent: 0. Calls that hung after 65,535 bytes: some | Confirmed: cause C |

## Not covered

- The streaming half of `custom_metadata` and `status_code_and_message`: the client is unary only.
- The other standard cases: they need streaming, compression, credentials, or a load balancer.
- Two calls on one connection: the transport opens one for each call.
- TLS.

## Next

- A. Accept a WINDOW_UPDATE on the stream of the call. Mends uploads from 16,383 to 65,535 bytes. The first to do: the server has often run the method when the client gives up.
- B. Keep to the send window of the server: count the window of the connection and of the stream, apply SETTINGS_INITIAL_WINDOW_SIZE, and read frames while a request waits for room. Mends uploads past 65,535 bytes, once A is mended.
- C. Extend the receive window: send a WINDOW_UPDATE for the stream and for the connection as DATA is read, within `maxResponseSize`. Mends downloads past 65,535 bytes.
