"
I stand between the connection under test and its socket stream. I pass every byte on unchanged, and remember what went by, in the order the client wrote and read it.

	wire := GRPCInteropWire on: socketStream.
	wire nextPutAll: bytes; flush.
	wire frames.
	wire bytesBeyondWindow

While the call runs I only keep the bytes, so that the client is not slower between two writes. #frames cuts them into frames afterwards. One process may read while another one writes.

After #holdWrites I pass on what the client writes in one piece, when it flushes. The bytes and their order stay the same. Only the pieces that TCP is given differ, and no HTTP/2 peer may depend on them.

For me, a frame is received when the client has read it. I cannot see what the server sent and the client left in the socket.
"
Class {
	#name : 'GRPCInteropWire',
	#superclass : 'Object',
	#instVars : [
		'socketStream',
		'chunks',
		'heldBytes',
		'mutex'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropWire class >> on: aSocketStream [

	^ self new
		  setSocketStream: aSocketStream;
		  yourself
]

{ #category : 'evidence' }
GRPCInteropWire >> bytesBeyondWindow [

	| windows |
	windows := GRPCInteropWindows new.
	self frames do: [ :each | windows follow: each ].
	^ windows bytesBeyond
]

{ #category : 'stream' }
GRPCInteropWire >> close [

	socketStream close
]

{ #category : 'evidence' }
GRPCInteropWire >> dataBytesRead [

	^ self sizeOfDataIn: (self frames reject: [ :each | each isSent ])
]

{ #category : 'evidence' }
GRPCInteropWire >> dataBytesSent [

	^ self sizeOfDataIn: (self frames select: [ :each | each isSent ])
]

{ #category : 'stream' }
GRPCInteropWire >> flush [

	heldBytes ifNotNil: [
		socketStream nextPutAll: heldBytes contents.
		heldBytes reset ].
	socketStream flush
]

{ #category : 'evidence' }
GRPCInteropWire >> frames [
	"The complete frames, each at the place of its last byte"

	| pending |
	pending := Dictionary new.
	^ Array streamContents: [ :frames | chunks do: [ :each | self writeFramesOf: each after: pending on: frames ] ]
]

{ #category : 'accessing' }
GRPCInteropWire >> headersSent [

	^ self frames count: [ :each | each isSent and: [ each isHeaders ] ]
]

{ #category : 'initialization' }
GRPCInteropWire >> holdWrites [

	heldBytes := WriteStream on: ByteArray new
]

{ #category : 'initialization' }
GRPCInteropWire >> initialize [

	super initialize.
	chunks := OrderedCollection new.
	mutex := Mutex new
]

{ #category : 'stream' }
GRPCInteropWire >> isDataAvailable [

	^ socketStream isDataAvailable
]

{ #category : 'stream' }
GRPCInteropWire >> next: anInteger [

	| bytes |
	bytes := socketStream next: anInteger.
	self noteReceived: bytes.
	^ bytes
]

{ #category : 'stream' }
GRPCInteropWire >> nextPut: aByte [

	self noteSent: (ByteArray with: aByte).
	(heldBytes ifNil: [ socketStream ]) nextPut: aByte
]

{ #category : 'stream' }
GRPCInteropWire >> nextPutAll: aByteArray [

	self noteSent: aByteArray.
	(heldBytes ifNil: [ socketStream ]) nextPutAll: aByteArray
]

{ #category : 'recording' }
GRPCInteropWire >> noteReceived: aByteArray [

	mutex critical: [ chunks add: false -> aByteArray ]
]

{ #category : 'recording' }
GRPCInteropWire >> noteSent: aByteArray [

	mutex critical: [ chunks add: true -> aByteArray ]
]

{ #category : 'initialization' }
GRPCInteropWire >> setSocketStream: aSocketStream [

	socketStream := aSocketStream
]

{ #category : 'private' }
GRPCInteropWire >> sizeOfDataIn: frames [

	^ (frames select: [ :each | each isData ]) sumNumbers: [ :each | each size ]
]

{ #category : 'stream' }
GRPCInteropWire >> socket [

	^ socketStream socket
]

{ #category : 'stream' }
GRPCInteropWire >> timeout: seconds [

	socketStream timeout: seconds
]

{ #category : 'private' }
GRPCInteropWire >> writeFramesOf: aChunk after: pending on: frames [
	"For each direction, pending holds the bytes that do not make a whole frame yet."

	| isSent bytes stream preface |
	isSent := aChunk key.
	bytes := (pending at: isSent ifAbsent: [ #[  ] ]) , aChunk value.
	stream := bytes readStream.
	preface := GRPCHTTP2FrameWriter connectionPreface asByteArray.
	(bytes beginsWith: preface) ifTrue: [ stream skip: preface size ].
	[ GRPCInteropFrame isWholeIn: stream ] whileTrue: [ frames nextPut: (GRPCInteropFrame readFrom: stream sent: isSent) ].
	pending at: isSent put: stream upToEnd
]
