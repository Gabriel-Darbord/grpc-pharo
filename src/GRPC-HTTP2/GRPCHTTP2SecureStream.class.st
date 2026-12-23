"
I am a stream with TLS that one process can read while another one writes. My superclass uses the same buffers for both, and a write that waits for the network would lose what it holds as soon as something is read.

	stream := GRPCHTTP2SecureStream on: aSocket.
	stream connect
"
Class {
	#name : 'GRPCHTTP2SecureStream',
	#superclass : 'ZdcSecureSocketStream',
	#instVars : [
		'outgoing'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'private - out' }
GRPCHTTP2SecureStream >> flushBytes: bytes startingAt: offset count: count [
	"Encrypts and writes, as my superclass does, but with a buffer that only a write uses."

	self isConnected ifFalse: [ ConnectionClosed signal: 'Cannot write data' ].
	offset to: offset + count - 1 by: 4096 do: [ :start |
			| encryptedCount |
			encryptedCount := self sslSession
				                  encrypt: bytes
				                  from: start
				                  to: (start + 4095 min: offset + count - 1)
				                  into: outgoing.
			encryptedCount < 0 ifTrue: [ self sslException: 'encrypt failed' code: encryptedCount ].
			self flushEncryptedBytes: outgoing startingAt: 1 count: encryptedCount ]
]

{ #category : 'initialization' }
GRPCHTTP2SecureStream >> initializeBuffers [
	"The margin is for what TLS adds to a record."

	super initializeBuffers.
	outgoing := ByteArray new: 8192
]
