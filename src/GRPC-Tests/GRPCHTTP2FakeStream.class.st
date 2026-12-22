"
I am the stream that a client uses to talk with a GRPCHTTP2FakeServer, in place of a socket.

What the client writes stays in my buffer until it is flushed or grows large, as with a real one. I then give the server each frame that is whole. When the client waits for bytes and there are none, I let the server act.

	server := GRPCHTTP2FakeServer new.
	connection := GRPCHTTP2Connection endpoint: aGRPCEndpoint stream: server stream
"
Class {
	#name : 'GRPCHTTP2FakeStream',
	#superclass : 'Object',
	#instVars : [
		'server',
		'reader',
		'writer',
		'frames',
		'buffer',
		'output',
		'ended',
		'closed'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'instance creation' }
GRPCHTTP2FakeStream class >> server: aGRPCHTTP2FakeServer [

	^ self new setServer: aGRPCHTTP2FakeServer
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> close [

	closed := true
]

{ #category : 'server' }
GRPCHTTP2FakeStream >> end [
	"Nothing follows what the client can already read."

	ended := true
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> flush [

	| bytes input preface |
	preface := GRPCHTTP2FrameWriter connectionPreface asByteArray.
	bytes := buffer contents.
	(bytes beginsWith: preface) ifTrue: [ bytes := bytes allButFirst: preface size ].
	input := bytes readStream.
	buffer reset.
	[ self hasWholeFrame: input ] whileTrue: [ self receiveFrame: (reader readNextFrameFrom: input) ].
	buffer nextPutAll: input upToEnd
]

{ #category : 'server' }
GRPCHTTP2FakeStream >> frames [
	"What the client has sent"

	^ frames
]

{ #category : 'private' }
GRPCHTTP2FakeStream >> hasWholeFrame: aReadStream [

	| headerBytes start |
	start := aReadStream position.
	headerBytes := aReadStream next: GRPCHTTP2FrameHeader byteCount.
	aReadStream position: start.
	^ headerBytes size = GRPCHTTP2FrameHeader byteCount and: [
		  aReadStream size - start - headerBytes size >= (GRPCHTTP2FrameHeader fromBytes: headerBytes) length ]
]

{ #category : 'initialization' }
GRPCHTTP2FakeStream >> initialize [

	super initialize.
	reader := GRPCHTTP2FrameReader new.
	writer := GRPCHTTP2FrameWriter new.
	frames := OrderedCollection new.
	buffer := WriteStream on: #[  ].
	output := #[  ] readStream.
	ended := closed := false
]

{ #category : 'testing' }
GRPCHTTP2FakeStream >> isClosed [

	^ closed
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> isDataAvailable [

	^ output atEnd not
]

{ #category : 'server' }
GRPCHTTP2FakeStream >> maxFrameSize: anInteger [
	"The largest frame that the client may send"

	reader maxFrameSize: anInteger
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> next: anInteger [

	| bytes |
	bytes := output next: anInteger.
	[ bytes size = anInteger or: [ ended and: [ output atEnd ] ] ] whileFalse: [
		server act.
		bytes := bytes , (output next: anInteger - bytes size) ].
	^ bytes
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> nextPut: aByte [

	buffer nextPut: aByte
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> nextPutAll: aByteArray [
	"As a socket stream, I pass on what does not fit in the buffer. A small rest waits for a flush."

	buffer nextPutAll: aByteArray.
	buffer position > 4096 ifTrue: [ self flush ]
]

{ #category : 'private' }
GRPCHTTP2FakeStream >> receiveFrame: aGRPCHTTP2Frame [

	frames add: aGRPCHTTP2Frame.
	aGRPCHTTP2Frame receivedBy: server
]

{ #category : 'server' }
GRPCHTTP2FakeStream >> send: aGRPCHTTP2Frame [

	self sendBytes: (ByteArray streamContents: [ :stream | writer writeFrame: aGRPCHTTP2Frame on: stream ])
]

{ #category : 'server' }
GRPCHTTP2FakeStream >> sendBytes: aByteArray [

	output := (output upToEnd , aByteArray) readStream
]

{ #category : 'initialization' }
GRPCHTTP2FakeStream >> setServer: aGRPCHTTP2FakeServer [

	server := aGRPCHTTP2FakeServer
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> socket [

	^ nil
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> timeout: anInteger [
	"Nobody waits in these tests."

	
]
