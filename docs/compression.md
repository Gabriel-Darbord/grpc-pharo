# Compression and size limits

## Responses

Each request tells the server that it can compress its response with gzip. The
library decompresses such a response, so `payload` is always the plain message.

To ask for responses that are not compressed:

```smalltalk
request acceptedMessageEncodings: #( 'identity' ).
```

The library refuses other names than `identity` and `gzip`, since it could not
read the response.

## Requests

The library does not compress requests. When your bytes are already compressed,
name the encoding, and the server will decompress them:

```smalltalk
request
	payload: gzippedBytes;
	messageEncoding: 'gzip'.
```

A server that does not know the encoding answers with the status
`UNIMPLEMENTED`.

## The size of a response

`maxResponseSize:` is the number of bytes a response message may have, without
its envelope:

```smalltalk
request maxResponseSize: 4 * 1024 * 1024.
```

A larger one signals `GRPCMessageTooLarge`. The limit is checked before the bytes
are read, so they never take memory. The connection is then closed, because the
rest of the response is still on its way.

The limit counts twice for a compressed response: for the bytes that arrive, and
for the message they become. A few bytes can become a very large message, so the
second check is always there. When only this check fails, the response has
arrived whole, and the connection stays usable.

Without `maxResponseSize:`, a compressed message may grow to
`GRPCRequest defaultMaxDecompressedSize`, and one that is not compressed has no
limit.

## In a streaming call

All of this counts for each message of a [streaming call](streaming.md), and not
for all of them together. A message that is too large is dropped as it comes, so
the connection stays usable after this error too.
