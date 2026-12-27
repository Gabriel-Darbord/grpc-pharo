# Deadlines and errors

A call ends in one of two ways:

- The server answered. There is a `GRPCResponse`, and its `status` says if the
  call succeeded.
- There is no usable answer. The call signals an error.

A [streaming call](streaming.md#errors) ends in the same two ways. Its messages can
come before the error.

## Errors

| Class | Signalled when |
|---|---|
| `GRPCTransportError` | The connection failed: it was refused, closed, or silent for too long, or the server reset the call or sent a GOAWAY. With `https`, also when the [certificate of the server is refused](connections.md#what-is-checked), a file of the settings cannot be used, or OpenSSL is not found. |
| `GRPCDeadlineExceeded` | The deadline of the request passed. It is a `GRPCTransportError`. |
| `GRPCMessageTooLarge` | The response, or a message of a stream, is larger than the request accepts. |
| `GRPCProtocolError` | The server broke the rules of HTTP/2 or gRPC, or the request asks for something they do not allow. |

The message of the error says what happened, and names the server or the call.
When the server gave a reason, the message has it: the name of the HTTP/2 error
code, and the text of a GOAWAY. When the server broke a rule of HTTP/2, the message has
the name of the error code that belongs to the rule. The texts can change in any
release, so let a program look at the class.

```smalltalk
[ channel executeUnaryRequest: request ]
	on: GRPCDeadlineExceeded
	do: [ :error | "too slow" ]
	on: GRPCTransportError
	do: [ :error | "no connection, or it was lost" ].
```

After an error you do not know if the server did its work. Send a request again
only when doing the work twice is harmless. There are two exceptions. When the
message says that the server did not take the call, or that it reset the call
before it started, the server did nothing.

## Deadlines

A deadline is the time the whole call may take, in nanoseconds:

```smalltalk
request timeoutNanos: 5 * 1000 * 1000 * 1000.
```

It covers the search of the address, the connection, TLS, the request and the
response. It stops the call wherever it waits, also when the server does not
read what is sent. The socket is then closed.

The server also gets the deadline. It can notice first that the time is over,
and answer. You then have a response with the status `DEADLINE_EXCEEDED`, and no
error. Handle both.

Without a deadline, a unary call can take any time as long as the server keeps
sending. Only each single wait is limited, by the transport:

```smalltalk
transport defaultSocketTimeoutSeconds: 10.
```

A streaming call without a deadline waits for its next message without a limit.
See [its deadline](streaming.md#deadline).
