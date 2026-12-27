"
I carry the bytes of a connection over a stream of the user, the one that the block in streamFactory: of GRPCHTTP2Transport answers.

	GRPCHTTP2StreamTransport on: (ZdcSocketStream openConnectionToHostNamed: 'proxy' port: 8080)

H2Connection never waits when it reads, but such a stream waits until it has all the bytes that it was asked for. So I read a frame in parts, first its header and then its payload, and ask only for what the server has to send anyway.

A stream without a socket cannot always say whether there is something to read. Then I read when the block says that the server has something to say, and wait there.

- turns: lets either the process that reads or the one that writes use the stream. A plain socket does not work for both at the same time, and neither does the TLS of Zodiac. nil when the stream can do both;
- header: the bytes of the header that is being read;
- left: how many bytes of the header or of the payload are still to come;
- hasEnded: nothing more comes;
- wakeUp: ends the wait of the process that reads, when there is no socket;
- expectsInputBlock: whether the server has something to say.
"
Class {
	#name : 'GRPCHTTP2StreamTransport',
	#superclass : 'H2Transport',
	#instVars : [
		'stream',
		'turns',
		'hasEnded',
		'wakeUp',
		'header',
		'left',
		'expectsInputBlock'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2StreamTransport class >> on: aBinaryStream [
	"The stream is connected. It belongs to me from now on."

	^ self new setStream: aBinaryStream
]

{ #category : 'testing' }
GRPCHTTP2StreamTransport >> canReadWhileWriting [
	"A stream without a socket is one of the user, who knows. Taking turns could block it, for it waits when it reads."

	stream socket ifNil: [ ^ true ].
	^ (stream socket isKindOf: GRPCHTTP2Socket) and: [ (stream isKindOf: ZdcSecureSocketStream) not ]
]

{ #category : 'closing' }
GRPCHTTP2StreamTransport >> close [
	"The process that reads sends this last, so a stream that takes its time holds up nobody."

	hasEnded := true.
	[ stream close ]
		on: Error
		do: [ :error | error return ]
]

{ #category : 'closing' }
GRPCHTTP2StreamTransport >> destroy [
	"The other processes find a socket that is closed, and the one that reads then closes the stream. A stream without a socket can only be closed."

	hasEnded := true.
	stream socket ifNil: [ self close ] ifNotNil: [ :socket | socket destroy ].
	self wakeReader
]

{ #category : 'initialization' }
GRPCHTTP2StreamTransport >> expectsInput: aBlock [
	"Only asked when the stream has no socket"

	expectsInputBlock := aBlock
]

{ #category : 'testing' }
GRPCHTTP2StreamTransport >> hasSocketInput [
	"Another process can destroy the socket at any moment, which makes its primitives fail."

	^ [ stream socket isNotNil and: [ stream socket dataAvailable ] ]
		  on: NetworkError , SocketError , PrimitiveFailed
		  do: [ :error | error return: false ]
]

{ #category : 'initialization' }
GRPCHTTP2StreamTransport >> initialize [

	super initialize.
	wakeUp := Semaphore new.
	expectsInputBlock := [ true ].
	hasEnded := false.
	self startHeader
]

{ #category : 'testing' }
GRPCHTTP2StreamTransport >> isOpen [

	^ hasEnded not
]

{ #category : 'testing' }
GRPCHTTP2StreamTransport >> isReadyToRead [
	"When the server has closed the connection, reading finds out what came before."

	^ stream isDataAvailable or: [ stream socket ifNil: [ expectsInputBlock value ] ifNotNil: [ :socket | socket isConnected not ] ]
]

{ #category : 'receiving' }
GRPCHTTP2StreamTransport >> note: bytes [
	"The first three bytes of a header give the size of the payload (RFC 9113, 4.1)."

	left := left - bytes size.
	header ifNil: [
			left = 0 ifTrue: [ self startHeader ].
			^ self ].
	header := header , bytes.
	left > 0 ifTrue: [ ^ self ].
	left := ((header at: 1) bitShift: 16) + ((header at: 2) bitShift: 8) + (header at: 3).
	header := nil.
	left = 0 ifTrue: [ self startHeader ]
]

{ #category : 'receiving' }
GRPCHTTP2StreamTransport >> readInto: aByteArray startingAt: anInteger [

	| wanted bytes |
	wanted := left min: aByteArray size - anInteger + 1.
	bytes := stream next: wanted.
	bytes size < wanted ifTrue: [ hasEnded := true ].
	aByteArray
		replaceFrom: anInteger
		to: anInteger + bytes size - 1
		with: bytes
		startingAt: 1.
	self note: bytes.
	^ bytes size
]

{ #category : 'receiving' }
GRPCHTTP2StreamTransport >> readSemaphore [
	"A socket that is destroyed has none."

	^ (stream socket ifNotNil: [ :socket | socket readSemaphore ]) ifNil: [ wakeUp ]
]

{ #category : 'receiving' }
GRPCHTTP2StreamTransport >> receiveInto: aByteArray startingAt: anInteger [

	hasEnded ifTrue: [ ^ 0 ].
	^ [ self takeTurn: [ self receiveNowInto: aByteArray startingAt: anInteger ] ]
		  on: NetworkError , SocketError
		  do: [ :error | H2TransportError signal: error messageText ]
]

{ #category : 'receiving' }
GRPCHTTP2StreamTransport >> receiveNowInto: aByteArray startingAt: anInteger [

	^ [
		  self isReadyToRead
			  ifTrue: [ self readInto: aByteArray startingAt: anInteger ]
			  ifFalse: [ 0 ] ]
		  on: ConnectionClosed , PrimitiveFailed
		  do: [
				  hasEnded := true.
				  0 ]
]

{ #category : 'sending' }
GRPCHTTP2StreamTransport >> send: aByteArray count: count within: seconds [
	"The stream knows how long it may wait. Afterwards the process that reads looks again, for the server may have something to say now, and a write can take the place of its wait for the socket."

	[
		self takeTurn: [
				stream
					nextPutAll: (aByteArray first: count);
					flush ] ]
		on: NetworkError , SocketError , PrimitiveFailed
		do: [ :error | H2TransportError signal: error messageText ].
	taken add: count.
	self wakeReader
]

{ #category : 'initialization' }
GRPCHTTP2StreamTransport >> setStream: aBinaryStream [

	stream := aBinaryStream.
	self canReadWhileWriting ifFalse: [ turns := Semaphore forMutualExclusion ]
]

{ #category : 'receiving' }
GRPCHTTP2StreamTransport >> startHeader [

	header := #[  ].
	left := H2Frame headerSize
]

{ #category : 'private' }
GRPCHTTP2StreamTransport >> takeTurn: aBlock [

	^ turns ifNil: [ aBlock value ] ifNotNil: [ turns critical: aBlock ]
]

{ #category : 'receiving' }
GRPCHTTP2StreamTransport >> waitForInput: milliseconds [
	"The socket announces what comes only once, and TLS can take one record of it that has nothing for me."

	self hasSocketInput ifTrue: [ ^ self ].
	self readSemaphore waitTimeoutMilliseconds: milliseconds
]

{ #category : 'receiving' }
GRPCHTTP2StreamTransport >> wakeReader [

	self readSemaphore signal
]
