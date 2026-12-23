# Requests and responses

## The channel

A `GRPCChannel` knows a server and how to reach it. It keeps no connection
open, so you do not close it.

```smalltalk
channel := GRPCChannel
	endpoint: (GRPCEndpoint fromString: 'https://api.example.com')
	transport: GRPCHTTP2Transport new.
```

An `https` endpoint is reached with TLS, an `http` endpoint without. The port
is the default one of the scheme when the address has none.

## The request

A `GRPCRequest` names a service and a method, as the `.proto` file does, with
the package of the service in front of its name. Its payload is a `ByteArray`,
the encoded message.

```smalltalk
request := GRPCRequest
	service: 'my.package.Greeter'
	method: 'Hello'
	payload: aByteArray.
response := channel executeUnaryRequest: request.
```

This is a unary call, with one message in each direction. For the others, see
[Streaming calls](streaming.md).

The library adds the envelope that gRPC puts around a message. Do not add it
yourself.

## The response

Look at the status first. A server that refuses a call still answers it, so
there is a response and no Pharo error:

```smalltalk
response status isOk
	ifTrue: [ response payload ]
	ifFalse: [ response status codeName , ': ' , response status message asString ].
```

- `payload` is the bytes of the message, without its envelope. It is `nil` when
  the call failed, even if the server also sent a message.
- `status` is a `GRPCStatus`, with a `code`, a `codeName` such as `NOT_FOUND`, a
  `message` that can be `nil`, and `details`.

A server that does not speak gRPC, such as a proxy that is in front of it, gives
no gRPC status. The status is then made from the HTTP status, as gRPC asks. The
body of such a response, often a web page, is not read. It still counts for
`maxResponseSize:`, and a larger one signals `GRPCMessageTooLarge`.

When there is no response at all, the call signals an error. See
[Deadlines and errors](errors.md).

## Metadata

Metadata are keys and values that go with a call, such as a token:

```smalltalk
request metadata
	addKey: 'authorization' value: 'Bearer abc';
	addKey: 'x-trace-bin' value: #[ 1 2 3 ].
```

A key is in lowercase. When a key ends in `-bin`, its value is a `ByteArray`,
which the library encodes. Any other value is printable ASCII. A key can be
there more than once.

`channel defaultMetadata` goes with every request of the channel.

The server sends metadata before and after its message:

```smalltalk
response initialMetadata valueAt: 'x-served-by' ifAbsent: [ nil ].
response trailingMetadata allValuesAt: 'x-warning'.
```
