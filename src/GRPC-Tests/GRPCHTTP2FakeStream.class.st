"
I am the stream that a client uses to talk with a GRPCHTTP2FakeServer, in place of a socket.

What the client writes stays in my buffer until it is flushed or grows large, as with a real one. I then give the server each frame that is whole. When the client waits for bytes and there are none, I let the server act. When the server has nothing to do either, the client has to write first, in its other process.

	server := GRPCHTTP2FakeServer new.
	connection := GRPCHTTP2Connection endpoint: aGRPCEndpoint stream: server stream timeoutSeconds: 30

- lock: held while the server receives or acts, for the client writes and reads in two processes;
- arrived: signaled when the client has written something or has closed me.
"
Class {
	#name : 'GRPCHTTP2FakeStream',
	#superclass : 'Object',
	#instVars : [
		'server',
		'frames',
		'buffer',
		'output',
		'ended',
		'closed',
		'codec',
		'lock',
		'arrived',
		'isStarted'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'instance creation' }
GRPCHTTP2FakeStream class >> server: aGRPCHTTP2FakeServer [

	^ self new setServer: aGRPCHTTP2FakeServer
]

{ #category : 'private' }
GRPCHTTP2FakeStream >> canGive: anInteger [

	^ lock critical: [ ended or: [ closed or: [ output size - output position >= anInteger ] ] ]
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> close [

	closed := true.
	arrived signal
]

{ #category : 'server' }
GRPCHTTP2FakeStream >> end [
	"Nothing follows what the client can already read."

	ended := true
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> flush [

	lock critical: [
			| input |
			input := buffer contents readStream.
			buffer reset.
			(isStarted or: [ input atEnd ]) ifFalse: [
					isStarted := true.
					codec skipPrefaceFrom: input ].
			[ self hasWholeFrame: input ] whileTrue: [ self receiveFrame: (codec nextFrom: input) ].
			buffer nextPutAll: input upToEnd ].
	arrived signal
]

{ #category : 'server' }
GRPCHTTP2FakeStream >> frames [
	"What the client has sent"

	^ frames
]

{ #category : 'private' }
GRPCHTTP2FakeStream >> hasWholeFrame: aReadStream [

	| header start |
	start := aReadStream position.
	header := aReadStream next: H2Frame headerSize.
	aReadStream position: start.
	^ header size = H2Frame headerSize and: [ aReadStream size - start - header size >= (codec sizeIn: header) ]
]

{ #category : 'initialization' }
GRPCHTTP2FakeStream >> initialize [

	super initialize.
	codec := GRPCHTTP2TestFrames new.
	lock := Mutex new.
	arrived := Semaphore new.
	frames := OrderedCollection new.
	buffer := WriteStream on: #[  ].
	output := #[  ] readStream.
	ended := closed := isStarted := false
]

{ #category : 'testing' }
GRPCHTTP2FakeStream >> isClosed [

	^ closed
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> isDataAvailable [

	^ output atEnd not
]

{ #category : 'client' }
GRPCHTTP2FakeStream >> next: anInteger [
	"Waits as a socket does."

	[ self canGive: anInteger ] whileFalse: [ (lock critical: [ server act ]) ifFalse: [ self waitForClient ] ].
	^ lock critical: [ output next: anInteger ]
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
GRPCHTTP2FakeStream >> receiveFrame: anH2Frame [

	frames add: anH2Frame.
	anH2Frame receivedBy: server
]

{ #category : 'server' }
GRPCHTTP2FakeStream >> send: anH2Frame [

	self sendBytes: (codec bytesOf: anH2Frame)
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
	"I wait as long as I like."

	
]

{ #category : 'private' }
GRPCHTTP2FakeStream >> waitForClient [

	(arrived waitTimeoutSeconds: 5) ifTrue: [ TestResult failure signal: 'The client waits, but the server has nothing to send' ]
]
