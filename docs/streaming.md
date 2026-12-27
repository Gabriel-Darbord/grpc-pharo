# Streaming calls

A streaming call stays open. The client and the server send messages when they
have one, and each side says when it has no more. gRPC has three kinds of
streaming methods: the client sends many messages, the server does, or both do.
One object, a `GRPCStreamingCall`, serves all of them.

## Open a call

```smalltalk
request := GRPCRequest service: 'grpc.health.v1.Health' method: 'Watch'.
channel openStream: request during: [ :call |
	call
		send: aByteArray;
		endSending.
	call messagesDo: [ :bytes | Transcript show: bytes printString; cr ].
	call status isOk ifFalse: [ Transcript show: call status codeName; cr ] ].
```

The request has no payload, because the messages are sent one by one. Its
metadata, its deadline and its limits work as they do for
[a unary call](requests.md).

The call ends with the block. When the block returns, fails, or its process is
terminated, the call is cancelled if it is still open. Nothing of it is left
running, and its socket is closed.

`channel openStream: request` answers the call without a block. The call then
keeps a connection and two processes until it ends, and a third one with a deadline. Send it `cancel` when you
stop before the end, for the garbage collector does not do it.

## Receive

| Message | What it does |
|---|---|
| `receive` | waits for the next message and answers its bytes, or `nil` when there is none left |
| `messagesDo: aBlock` | gives each message to the block as soon as it is there, until there is none left |
| `initialMetadata` | waits for what the server sends before its first message |
| `status` | answers how the call ended, or `nil` as long as it goes on or a message is left to receive |
| `trailingMetadata` | answers what the server sent after its last message, and is `nil` as long as `status` is |

A message can be empty, so compare the answer of `receive` with `nil`.

A status that is not OK is an answer of the server and not an error, as in a
unary call. Read `status` after the last message.

Messages that the server compressed with gzip are decompressed.

## Send

`send: aByteArray` waits until the message is written to the socket. It answers
`true` then. This does not tell you that the server has read it.

A server can end the call before the client has sent everything. `send:` then
answers `false`. Receive what is left, and `status` says why.

`endSending` says that no message follows. It does not wait, and the server can
still send. Many servers answer only after it.

The library does not compress messages. When yours are gzipped, say so with
`messageEncoding: 'gzip'` on the request. This then counts for every message of
the call.

## Send and receive at the same time

One process can receive while another one sends:

```smalltalk
channel openStream: request during: [ :call |
	[
		messages do: [ :each | call send: each ].
		call endSending ] forkNamed: 'sender'.
	call messagesDo: [ :bytes | self handle: bytes ] ].
```

In a program, handle the errors of the forked block too: when the call fails,
`send:` signals the error in the process that sends.

When several processes send, each message is written whole, one after the other.
When several processes receive, each message goes to one of them.

## Stop early

`cancel` ends the call and tells the server. Any process can send it. Processes
that wait in `receive` or `send:` go on: `receive` answers `nil`, and `send:`
answers `false`. Messages that nobody received are dropped, and the status is
`CANCELLED`.

`cancel` returns when nothing of the call is left running. After the call has
ended, it does nothing.

## Memory

A slow program slows the server down, and does not fill the image:

- **Messages that wait to be received.** The server may send as many bytes as the
  window of HTTP/2 allows, 262,144, and it gets room for more only when the program
  receives. So a call holds at most this many bytes, and besides them the one
  message that is being put together.
- **One message** has no limit of its own, unless the request has one. Set
  `maxResponseSize:` when you do not trust the server. In a streaming call it
  counts for each message. See [the size of a response](compression.md#the-size-of-a-response).
- **Messages to send.** `send:` keeps the process that sends until the message is
  written. So each process that sends holds one message, and there is no longer queue.
- **Answers that HTTP/2 asks for**, such as the one to a PING, are written before
  the messages, and also while the program neither sends nor receives. A server that
  asks for too many ends its connection (`ENHANCE_YOUR_CALM`): it may ask for 1,000 at
  once, and for 100 more in each second.

## Deadline

The deadline of the request covers the whole call: the connection, each wait for
a message or for room, and the end. When it passes, every process that waits gets
a `GRPCDeadlineExceeded`, and what was not received is dropped.

Without a deadline, `receive` waits as long as the server says nothing, which is
what a watch needs. `send:` waits as long as the server gives no room. Only the
connection, a frame that has started, and a write that the network does not take
are limited, by `defaultSocketTimeoutSeconds:` of the transport.

A connection can be lost without a sign, for example when a router forgets it. The
library sends no PING of its own to find out. Give a long call a deadline and open
it again.

## Errors

`receive` and `send:` signal an error when the call has no answer. The messages
that came before the error are still received first, except after a deadline or a
damaged message. The classes of the errors are those of
[every call](errors.md).

| What happens | What the program sees | The connection afterwards |
|---|---|---|
| the server ends the call, with any status | `receive` answers `nil`, and `status` is there | usable |
| the program cancels | `receive` answers `nil`, and the status is `CANCELLED` | usable |
| the server resets the call | `GRPCTransportError` with the name of the reason | usable |
| a message is larger than the request accepts | `GRPCMessageTooLarge` | usable |
| a message is damaged, or is cut by an end with OK | `GRPCProtocolError` | usable |
| a GOAWAY that accepts the call | nothing, the call goes on | takes no new call |
| a GOAWAY that does not accept the call | `GRPCTransportError` | closed |
| the connection is lost | `GRPCTransportError` | closed |
| the server breaks the rules of HTTP/2 | `GRPCProtocolError` | closed |
| the deadline passes | `GRPCDeadlineExceeded` | closed |

A call ends once, and the first reason counts. Every later `receive` or `send:`
signals the same error again.

The last column is for [a connection of your own](connections.md). A connection
that is usable in this table is closed all the same when the server does not read
the end of the call within half a second.
The call only tells how it ended once its connection has settled. So a handler of
the error, or the code after the last message, can ask `connection isUsable`, and
make the next call when it answers `true`.
