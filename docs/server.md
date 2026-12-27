# Server

A `GRPCServer` offers services that clients in every language can call. It listens
on a port, and runs a block or an object of yours for each call.

```smalltalk
Metacello new
	baseline: 'GRPC';
	repository: 'github://Gabriel-Darbord/grpc-pharo:main/src';
	load: 'server'.
```

The server has a package of its own, `GRPC-Server`. Who loads the default group
gets only the client.

## Offer a method

A method has the name of its service, its own name, and a handler. There are four
shapes, which say how many messages each side sends:

```smalltalk
server := GRPCServer new.
server
	service: 'demo.Numbers' method: 'Double'
		unary: [ :message :call | message , message ];
	service: 'demo.Numbers' method: 'Count'
		clientStreaming: [ :call |
			| count |
			count := 0.
			call messagesDo: [ :message | count := count + 1 ].
			ByteArray with: count ];
	service: 'demo.Numbers' method: 'Repeat'
		serverStreaming: [ :message :call | 3 timesRepeat: [ call send: message ] ];
	service: 'demo.Numbers' method: 'Echo'
		bidirectional: [ :call | call messagesDo: [ :message | call send: message ] ];
	port: 50051;
	start.
```

| Shape | The handler gets | The handler answers |
|---|---|---|
| `unary:` | the message and the call | the message of the response |
| `clientStreaming:` | the call | the message of the response |
| `serverStreaming:` | the message and the call | nothing, it sends |
| `bidirectional:` | the call | nothing, it sends |

A block can leave out the arguments at the end that it does not need. An object
that understands `cull:` or `cull:cull:`, such as a `MessageSend`, can stand for
the block.

A message is a `ByteArray`. A protobuf library reads it and writes it, as on the
side of [the client](requests.md).

To keep the methods of a service together, make a subclass of
`GRPCServerService` and give an instance to `addService:`. Its comment has an
example.

## The call

The handler talks with the caller through a `GRPCServerCall`:

| Message | What it does |
|---|---|
| `metadata` | the metadata that the caller sent |
| `initialMetadata` | metadata that goes out before the first message |
| `sendInitialMetadata` | sends it now, and not with the first message |
| `trailingMetadata` | metadata that goes out with the status, after the last message |
| `receive` | waits for the next message, and answers `nil` when the caller has no more |
| `messagesDo:` | gives each message to a block as soon as it is there |
| `send:` | sends a message |
| `remainingMilliseconds` | how long the caller still waits, or `nil` without a deadline |

One process can receive while another one sends.

## End with a status

A handler that returns ends its call with the status OK. To end with another
status, signal it:

```smalltalk
GRPCStatusError signalCode: 5 message: 'No such user'.
```

The caller gets this code and this message. The metadata in `trailingMetadata` goes
out too.

Any other error in a handler becomes the status `UNKNOWN` with a fixed message. The
caller learns nothing about the image: not the class of the error, not its text,
not the stack. The error goes to the Transcript, or to a block of yours:

```smalltalk
server onError: [ :error | Transcript show: error messageText; cr ].
```

The block runs before the stack unwinds, so it can write the stack too. With a
second argument it also gets the call.

A `Halt` that was forgotten in a handler, or an `Exception` that is not an `Error`,
does the same in an image without a window. There, it would otherwise end the
virtual machine and all calls with it. In an image with a window it opens the
debugger, so breakpoints work.

## Deadline and cancel

The server ends a handler whose call is over: the deadline of the caller has
passed, the caller has cancelled, or the connection is lost. It terminates the
process of the handler. The `ensure:` blocks of the handler run, and nothing after
them. So clean up in an `ensure:` block:

```smalltalk
serverStreaming: [ :message :call |
	| file |
	file := 'numbers.bin' asFileReference binaryReadStream.
	[ [ file atEnd ] whileFalse: [ call send: (file next: 1000) ] ]
		ensure: [ file close ] ]
```

A process that the handler has started goes on. It gets a `GRPCCallEnded` when it
uses the call, and can ask `call isEnded`.

When the deadline passes, the caller gets the status `DEADLINE_EXCEEDED`, or a
reset of the stream when a message is only half sent.

## A slow caller

`send:` puts the message in a buffer of the call, and another process writes it.
When the caller does not read, the buffer fills up, and `send:` waits. The buffer
has at most `sendBufferSize` bytes and one message.

In the other direction, the caller may send as many bytes as the window of HTTP/2
allows, 262,144 for each call. It gets room for more when the handler receives. So a
call holds at most this much, and the one message that is being put together. To hold
less in all calls together, lower `maximumCalls`.

## Compression

A message that the caller compressed with gzip arrives decompressed. The limit for
the size of a message counts for the bytes that arrive, and for the message they
become.

The library does not compress messages. When your bytes are already compressed, say
so before the first message:

```smalltalk
(call acceptsEncoding: 'gzip') ifTrue: [
	call messageEncoding: 'gzip'.
	call send: gzippedBytes ].
```

This is the same as [on the side of the client](compression.md).

## Start and stop

- `port:` takes the number of a port. `0`, or no `port:` at all, takes a free one.
  `port` answers which one after the start.
- `start` returns when the server listens. It signals `GRPCTransportError` when
  the port is taken.
- `stop` ends all calls at once. Their callers get an error.
- `stopAfterCalls` takes no new call, and lets those that run finish. After 30
  seconds it ends what still runs. `stopAfterCallsWithin: aDuration` sets this time.

Both ways to stop return when no process, no socket and no port of the server is
left. There is one exception: they wait at most `cleanupSeconds` for the `ensure:`
blocks of the handlers.

A server that has stopped can start again. While `stopAfterCalls` still waits,
`start` signals an error. Send `stop` first when you do not want to wait: it ends
the calls that are left.

### Who can connect

The server listens on this computer only, on the address `127.0.0.1`.
`listenOnAllInterfaces` opens it to the network, and `interface:` takes one address
of this computer.

Without a certificate, the server does not encrypt and does not ask who calls. Before
others can reach the port, give it one with `tlsSettings:`, see
[TLS in the server](server-tls.md), or put a proxy before it that does this.

### When the image is saved

- **Saved, and it goes on.** The server goes on too, with its connections and
  its calls.
- **Started again from the file.** The server is stopped: `isRunning` answers
  `false`, and nothing listens. The calls that ran when the image was saved are
  ended within a second or two, and their `ensure:` blocks run. Send `start` to
  serve again, on the port that you gave to `port:`.

The server does not start on its own, because an image that someone else opens
should not open a port. When you want this, send `start` from the script that
starts the image.

## Health

Tools and load balancers ask a server whether it is ready, with the service
`grpc.health.v1.Health`. Add it, and say how your services are:

```smalltalk
health := GRPCHealthService new.
server addService: health.
health beServing: 'demo.Numbers'.
"later"
health beNotServing: 'demo.Numbers'.
```

It has the methods `Check`, `List` and `Watch`. The empty name stands for the whole
server, and is ready from the start. Other names are unknown until you set them.
During `stopAfterCalls`, everything is not serving.

## Reflection

With reflection, a tool such as [grpcurl](https://github.com/fullstorydev/grpcurl)
asks the server what it offers, so it needs no `.proto` file. The names of the
services are known to the server. Their messages are not, because the server only
sees bytes. You give them in a file that `protoc` writes:

```sh
protoc --include_imports --descriptor_set_out=echo.binpb echo.proto
```

```smalltalk
server
	addFileDescriptorSet: 'echo.binpb' asFileReference binaryReadStream upToEnd;
	addService: GRPCReflectionService new.
```

Then, without the `.proto` file:

```sh
grpcurl -plaintext 127.0.0.1:50051 list
grpcurl -plaintext 127.0.0.1:50051 describe demo.Echo
grpcurl -plaintext -d '{"text": "Hello"}' 127.0.0.1:50051 demo.Echo/Say
```

The library brings the descriptions of its own health and reflection services. A
service that has none is in the list, and nothing more is known of it.

The service is `grpc.reflection.v1.ServerReflection`. Some tools, such as
[Evans](https://github.com/ktr0731/evans) and `grpc_cli`, ask only for its older name,
which has `v1alpha` in the place of `v1`. The server has both. Everybody who can call the server can read all of this, so leave reflection
out when that is too much.

## Limits

The server does not trust its clients. Every size, count and wait has a limit:

```smalltalk
server limits
	maximumMessageSize: 16 * 1024 * 1024;
	clientWaitSeconds: nil.
```

Set them before the start.

| Limit | Default | What happens beyond |
|---|---:|---|
| `maximumConnections` | 1,000 | a new connection is closed at once |
| `maximumCalls` | 1,000 | a new call is refused (`REFUSED_STREAM`), which tells the client that nothing was done. A call counts until its handler has ended and the client has taken the answer |
| `maximumCallsPerConnection` | 100 | the same. The client is told the number when it connects |
| `maximumMessageSize` | 4 MiB | the call ends with `RESOURCE_EXHAUSTED` |
| `maximumHeaderListSize` | 64 KiB | the call ends with `RESOURCE_EXHAUSTED`. The connection ends when the headers go on without an end |
| `sendBufferSize` | 64 KiB | `send:` waits |
| `resetAllowance` | 1,000 | frames of a client that lead to nothing: a stream that it opens and resets, a stream with an error, an empty frame, more PINGs than answers. The connection ends with `ENHANCE_YOUR_CALM` |
| `resetsPerSecond` | 100 | how fast this allowance comes back |
| `handshakeSeconds` | 10 | the client has not said hello in HTTP/2, which comes after the handshake of TLS: the connection is closed |
| `transferSeconds` | 20 | a frame does not end, or the client does not read what the server writes: the connection is closed |
| `clientWaitSeconds` | 600 | a call waits for its client, to send a message or to read one. It ends with `DEADLINE_EXCEEDED`, or a reset. `nil` sets no limit |
| `idleSeconds` | 300 | a connection without a call is closed with a GOAWAY |
| `keepAliveSeconds` | 60 | a client that says nothing gets a PING |
| `keepAliveAnswerSeconds` | 20 | it has not answered the PING: the connection is closed |
| `cleanupSeconds` | 10 | `stop` does not wait longer for the handlers |

`maximumWaitingFrames` is deprecated and has no effect. A client that asks for answers
and does not read them now meets `resetAllowance`.

With TLS, the connection of a client that says nothing counts too, for at most
`handshakeSeconds`.

The server looks at these times once per second.

A stream that is open for long and on which neither side has anything to say needs
a larger `clientWaitSeconds`, but only when the handler waits in `receive`. A
handler that waits for something else, as a watch does, is not concerned.

What a client does wrong in HTTP/2 ends its stream or its connection with the error
that [RFC 9113](https://www.rfc-editor.org/rfc/rfc9113) names. It never reaches the
other connections. [pharo-http2](https://github.com/Gabriel-Darbord/pharo-http2) checks
this, and has [some more limits](https://github.com/Gabriel-Darbord/pharo-http2/blob/main/docs/limits.md),
such as how many frames the headers of a call can have. These always have their defaults.

A handler has no limit of its own when the caller gave no deadline.

The system has limits of its own:

- A process may open only so many files, and each connection is one. When there are too
  many, the system refuses new connections. The server then gives an error to the block
  of `onError:`, and listens again on the same port as soon as it can. Let the process
  have more files than `maximumConnections` (`ulimit -n`).
- Connections wait in a queue of the system until the server takes them. On macOS it has
  128 places, unless `kern.ipc.somaxconn` says more. When very many clients connect in the
  same moment, some can be refused there, and have to try again.

## Processes

Each call runs in a process of its own, with the priority `handlerPriority`. It is
the one of user processes, unless you change it. Each connection has two processes, one
that reads and one that writes. They have the next priority, and the timer and the process
that accepts connections have the one after that.

A Pharo image runs one process at a time. A handler that computes for long, without
waiting for anything, slows the others down: they share its priority. Let it send
`Processor yield` now and then.

## Checks and speed

The checks against grpc-go and h2spec are in [Interoperability](interoperability.md).
h2spec was written for RFC 7540, which RFC 9113 replaced. No case of it contradicts
the newer RFC, so none is left out. One is about a rule that the newer RFC no longer
has: a stream that depends on itself (h2spec `http2/5.3.1`). RFC 9113, 5.3.2, says:
"This update to HTTP/2 deprecates the priority signaling defined in RFC 7540". It
does not forbid the older rule, so the server still refuses such a stream.

The program `interop/load` measured this, on an Apple laptop with Pharo 14, in
December 2026. The client was grpc-go, on the same computer, and each message had 100
bytes:

| Calls | Per second | Half of the calls within | 99% within |
|---|---:|---:|---:|
| one at a time | 8,900 | 0.11 ms | 0.2 ms |
| 100 at once, on 1 connection | 26,700 | 3.8 ms | 4.6 ms |
| 100 at once, on 20 connections | 19,300 | 4.7 ms | 6.5 ms |

[TLS in the server](server-tls.md#speed) has the same with TLS, and with large messages.

It then opened 10,000 connections and cut each at a random moment, 100 at once.
This took 26 seconds. In all of this, no answer was wrong and no call failed that
was not cut. Afterwards the server had no connection, no call and no process left
of them.

To measure on your computer, see [Interoperability](interoperability.md#load).
