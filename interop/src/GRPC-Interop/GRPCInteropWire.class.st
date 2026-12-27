"
I stand between the connection under test and the transport that carries its bytes. I pass every byte on unchanged, and remember what went by, in the order the client wrote and read it.

	wire := GRPCInteropWire on: (H2SocketTransport on: socket).
	wire send: bytes count: bytes size within: 10.
	wire frames.
	wire bytesBeyondWindow

While the call runs I only keep the bytes, so that the client is not slower between two writes. #frames cuts them into frames afterwards. One process may read while another one writes.

For me, a frame is received when the client has read it. I cannot see what the server sent and the client left in the socket.
"
Class {
	#name : 'GRPCInteropWire',
	#superclass : 'H2Transport',
	#instVars : [
		'chunks',
		'mutex',
		'transport'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropWire class >> on: anH2Transport [

	^ self new
		  setTransport: anH2Transport;
		  yourself
]

{ #category : 'accessing' }
GRPCInteropWire class >> preface [
	"What a client sends before its first frame (RFC 9113, 3.4)"

	^ ByteArray readHexFrom: '505249202a20485454502f322e300d0a0d0a534d0d0a0d0a'
]

{ #category : 'evidence' }
GRPCInteropWire >> bytesBeyondWindow [

	| windows |
	windows := GRPCInteropWindows new.
	self frames do: [ :each | windows follow: each ].
	^ windows bytesBeyond
]

{ #category : 'transport' }
GRPCInteropWire >> close [

	transport close
]

{ #category : 'transport' }
GRPCInteropWire >> closeSoon [

	transport closeSoon
]

{ #category : 'evidence' }
GRPCInteropWire >> dataBytesRead [

	^ self sizeOfDataIn: (self frames reject: [ :each | each isSent ])
]

{ #category : 'evidence' }
GRPCInteropWire >> dataBytesSent [

	^ self sizeOfDataIn: (self frames select: [ :each | each isSent ])
]

{ #category : 'transport' }
GRPCInteropWire >> description [

	^ transport description
]

{ #category : 'transport' }
GRPCInteropWire >> destroy [

	transport destroy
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
GRPCInteropWire >> initialize [

	super initialize.
	chunks := OrderedCollection new.
	mutex := Mutex new
]

{ #category : 'transport' }
GRPCInteropWire >> isOpen [

	^ transport isOpen
]

{ #category : 'transport' }
GRPCInteropWire >> isSecure [

	^ transport isSecure
]

{ #category : 'recording' }
GRPCInteropWire >> noteReceived: aByteArray [

	mutex critical: [ chunks add: false -> aByteArray ]
]

{ #category : 'recording' }
GRPCInteropWire >> noteSent: aByteArray [

	mutex critical: [ chunks add: true -> aByteArray ]
]

{ #category : 'transport' }
GRPCInteropWire >> peerCertificate [

	^ transport peerCertificate
]

{ #category : 'transport' }
GRPCInteropWire >> prepare [

	^ transport prepare
]

{ #category : 'transport' }
GRPCInteropWire >> receiveInto: aByteArray startingAt: anInteger [

	| count |
	count := transport receiveInto: aByteArray startingAt: anInteger.
	count > 0 ifTrue: [ self noteReceived: (aByteArray copyFrom: anInteger to: anInteger + count - 1) ].
	^ count
]

{ #category : 'transport' }
GRPCInteropWire >> remoteAddress [

	^ transport remoteAddress
]

{ #category : 'transport' }
GRPCInteropWire >> send: aByteArray count: count within: seconds [

	self noteSent: (aByteArray first: count).
	transport send: aByteArray count: count within: seconds
]

{ #category : 'initialization' }
GRPCInteropWire >> setTransport: anH2Transport [

	transport := anH2Transport
]

{ #category : 'private' }
GRPCInteropWire >> sizeOfDataIn: frames [

	^ (frames select: [ :each | each isData ]) sumNumbers: [ :each | each size ]
]

{ #category : 'transport' }
GRPCInteropWire >> stallBytes: anInteger [

	transport stallBytes: anInteger
]

{ #category : 'transport' }
GRPCInteropWire >> takenAt [

	^ transport takenAt
]

{ #category : 'transport' }
GRPCInteropWire >> waitForInput: milliseconds [

	transport waitForInput: milliseconds
]

{ #category : 'transport' }
GRPCInteropWire >> wakeReader [

	transport wakeReader
]

{ #category : 'private' }
GRPCInteropWire >> writeFramesOf: aChunk after: pending on: frames [
	"For each direction, pending holds the bytes that do not make a whole frame yet."

	| isSent bytes stream preface |
	isSent := aChunk key.
	bytes := (pending at: isSent ifAbsent: [ #[  ] ]) , aChunk value.
	stream := bytes readStream.
	preface := self class preface.
	(bytes beginsWith: preface) ifTrue: [ stream skip: preface size ].
	[ GRPCInteropFrame isWholeIn: stream ] whileTrue: [ frames nextPut: (GRPCInteropFrame readFrom: stream sent: isSent) ].
	pending at: isSent put: stream upToEnd
]
