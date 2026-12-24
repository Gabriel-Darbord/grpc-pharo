"
I read and write the frames of one connection, on the binary stream that goes to the server.

	frames := GRPCHTTP2FrameStream on: (ZdcSocketStream openConnectionToHostNamed: 'localhost' port: 4317).
	frames
		writeConnectionPreface;
		writeFrame: (GRPCHTTP2SettingsFrame settings: GRPCHTTP2Settings new);
		flush.
	frames nextFrame. ""the SETTINGS of the server""
	frames close

What I write stays in the buffer of the stream until I am flushed. I answer nil instead of a frame when the server has closed the connection.
"
Class {
	#name : 'GRPCHTTP2FrameStream',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'reader',
		'writer',
		'closed'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2FrameStream class >> on: aStream [
	"The stream understands what the comment of GRPCHTTP2Transport names."

	^ self new setStream: aStream
]

{ #category : 'initialization' }
GRPCHTTP2FrameStream >> close [
	"Closes the socket at once. All that was to be sent is flushed by then; what is left in the buffer is a frame a deadline cut, and flushing it would wait again for a server that does not read. The stream still flushes when it closes, which fails on the closed socket."

	closed ifTrue: [ ^ self ].
	closed := true.
	stream socket ifNotNil: [ :socket |
		socket isValid ifTrue: [ socket close ].
		socket destroy ].
	[ stream close ]
		on: NetworkError
		do: [ :error | error return ]
]

{ #category : 'writing' }
GRPCHTTP2FrameStream >> flush [

	stream flush
]

{ #category : 'settings' }
GRPCHTTP2FrameStream >> headerTableSizeSetting: anInteger [
	"The largest table of headers that the server keeps for what I write"

	writer headerTableSizeSetting: anInteger
]

{ #category : 'initialization' }
GRPCHTTP2FrameStream >> initialize [

	super initialize.
	reader := GRPCHTTP2FrameReader new.
	writer := GRPCHTTP2FrameWriter new.
	closed := false
]

{ #category : 'testing' }
GRPCHTTP2FrameStream >> isClosed [

	^ closed
]

{ #category : 'testing' }
GRPCHTTP2FrameStream >> isDataAvailable [
	"Whether the server has sent something that is still to read"

	^ stream isDataAvailable
]

{ #category : 'testing' }
GRPCHTTP2FrameStream >> isReadyToRead [
	"Whether to read now: a frame has started, or the connection has ended. A stream without a socket cannot say, and answers true."

	| socket |
	^ self isDataAvailable or: [
			  socket := stream socket.
			  socket isNil or: [ socket isConnected not or: [ socket isOtherEndClosed ] ] ]
]

{ #category : 'settings' }
GRPCHTTP2FrameStream >> maxFrameSize [

	^ writer maxFrameSize
]

{ #category : 'settings' }
GRPCHTTP2FrameStream >> maxFrameSize: anInteger [
	"The largest frame that the server reads"

	writer maxFrameSize: anInteger
]

{ #category : 'settings' }
GRPCHTTP2FrameStream >> maximumDataSize: anIntegerOrNil onStream: streamId [
	"How many bytes of DATA may still come on this HTTP/2 stream. nil sets no limit."

	reader maximumDataSize: anIntegerOrNil onStream: streamId
]

{ #category : 'reading' }
GRPCHTTP2FrameStream >> nextFrame [
	"Waits for the server. Answers nil when it has closed the connection."

	^ reader readNextFrameFrom: stream
]

{ #category : 'reading' }
GRPCHTTP2FrameStream >> nextFrameAlreadyHere [
	"Answers nil when nothing is here to read, or when the connection has failed. An error of TLS passes, for it is the last word of the server: it can say why it refuses the client."

	^ [ stream isDataAvailable ifTrue: [ self nextFrame ] ]
		  on: Error - GRPCTLSError
		  do: [ nil ]
]

{ #category : 'initialization' }
GRPCHTTP2FrameStream >> setStream: aStream [

	stream := aStream
]

{ #category : 'reading' }
GRPCHTTP2FrameStream >> stopWaiting [
	"Lets a process go on that is in waitToReadAtMost:. A process that reads a frame only finds that there is still nothing, and waits again."

	stream socket ifNotNil: [ :socket | socket readSemaphore ifNotNil: [ :semaphore | semaphore signal ] ]
]

{ #category : 'settings' }
GRPCHTTP2FrameStream >> timeout: anInteger [
	"In seconds, for each wait"

	stream timeout: anInteger
]

{ #category : 'reading' }
GRPCHTTP2FrameStream >> waitToReadAtMost: milliseconds [
	"Waits between two frames, where it does no harm to stop. Can answer before there is something to read. With TLS, bytes can be here that are not yet a whole record. More of it may be here too, and nothing announces that again."

	self isReadyToRead ifTrue: [ ^ self ].
	stream socket ifNotNil: [ :socket |
			socket dataAvailable ifTrue: [ ^ self ].
			socket readSemaphore ifNotNil: [ :semaphore | semaphore waitTimeoutMilliseconds: milliseconds ] ]
]

{ #category : 'writing' }
GRPCHTTP2FrameStream >> writeConnectionPreface [

	writer writeClientConnectionPrefaceOn: stream
]

{ #category : 'writing' }
GRPCHTTP2FrameStream >> writeFrame: aGRPCHTTP2Frame [

	writer writeFrame: aGRPCHTTP2Frame on: stream
]
