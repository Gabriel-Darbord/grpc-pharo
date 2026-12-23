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

## TLS

An `https` endpoint is reached with the TLS of the platform. Know its limits:

- **The certificate of the server is not checked.** The bytes are encrypted, but
  another machine on the way can pretend to be the server. Do not rely on `https`
  alone on a network you do not trust.
- The client does not say in the handshake that it speaks HTTP/2 (ALPN), because
  the streams of Pharo have no way to do it. Some servers then close the
  connection, grpc-go among them. A proxy that accepts it can stand in front of
  such a server.
- There is no setting for a certificate of the client.

## A stream of your own

Give the transport a block to open the stream another way:

```smalltalk
transport streamFactory: [ :endpoint |
	(ZdcSocketStream on: GRPCHTTP2Socket newTCP)
		connectTo: (NetNameResolver addressForName: 'proxy.local') port: 8080;
		yourself ].
```

The transport closes the stream. The stream is binary, and understands:

| Message | What it does |
|---|---|
| `next: anInteger` | answers this many bytes, and waits for them; fewer at the end |
| `nextPut:`, `nextPutAll:`, `flush` | write |
| `isDataAvailable` | says if there is something to read, without a wait |
| `timeout: seconds` | limits each wait |
| `socket` | answers the socket, or `nil` |
| `close` | closes the stream; it can come more than once |

The streams of Zodiac understand all of them.

In a streaming call one process reads the stream while another one writes it. A
`Socket` of Pharo can then leave the one that writes waiting without end, because
the virtual machine keeps only one wait for each socket. Use a `GRPCHTTP2Socket`,
as above. For the same reason use `GRPCHTTP2SecureStream` for TLS:
`ZdcSecureSocketStream` has one buffer for both directions.

A stream whose `socket` is `nil` works too, but `cancel` cannot wake it while it
waits for the server. The connection is then closed.
