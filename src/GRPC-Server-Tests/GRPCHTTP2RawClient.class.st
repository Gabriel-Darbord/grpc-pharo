"
I am an HTTP/2 client that a test drives frame by frame. I also send what no good client sends.

	client := GRPCHTTP2RawClient connectTo: server port.
	client
		greet;
		openStream: 1 path: '/demo.Echo/Say' endStream: true;
		next: GRPCHTTP2HeadersFrame.
	client close

I answer nothing on my own, so a test sees each frame of the server, and frames keeps them all.
"
Class {
	#name : 'GRPCHTTP2RawClient',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'reader',
		'writer',
		'frames'
	],
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'accessing' }
GRPCHTTP2RawClient class >> bytesOfType: typeInteger flags: flagsInteger streamId: streamInteger payload: aByteArray [
	"The length has three bytes, and the number of the stream four (RFC 9113, 4.1)."

	^ (aByteArray size asByteArrayOfSize: 3) , {
		  typeInteger.
		  flagsInteger } asByteArray , (streamInteger asByteArrayOfSize: 4) , aByteArray
]

{ #category : 'instance creation' }
GRPCHTTP2RawClient class >> connectTo: portInteger [

	^ self new connectTo: portInteger
]

{ #category : 'reading' }
GRPCHTTP2RawClient >> answerNextPing [

	| frame |
	frame := self next: GRPCHTTP2PingFrame.
	self send: (GRPCHTTP2PingFrame ack: true payload1: frame payload1 payload2: frame payload2)
]

{ #category : 'connecting' }
GRPCHTTP2RawClient >> close [

	stream socket destroy
]

{ #category : 'connecting' }
GRPCHTTP2RawClient >> closeWithReset [
	"As a program that crashes. The system then forgets what is still on its way."

	stream socket
		setOption: 'SO_LINGER' value: #[ 1 0 0 0 0 0 0 0 ];
		destroy
]

{ #category : 'connecting' }
GRPCHTTP2RawClient >> connectTo: portInteger [

	| socket |
	socket := Socket newTCP.
	socket connectTo: #[ 127 0 0 1 ] port: portInteger waitForConnectionFor: 5.
	stream := (ZdcSocketStream on: socket)
		          timeout: 5;
		          yourself
]

{ #category : 'accessing' }
GRPCHTTP2RawClient >> frames [
	"What the server has sent so far"

	^ frames
]

{ #category : 'accessing' }
GRPCHTTP2RawClient >> framesOf: aClass [

	^ frames select: [ :each | each class = aClass ]
]

{ #category : 'sending' }
GRPCHTTP2RawClient >> greet [
	"The start of every connection"

	self greetWith: {  }
]

{ #category : 'sending' }
GRPCHTTP2RawClient >> greetWith: associations [
	"The settings are a number and a value each (RFC 9113, 6.5.2)."

	writer writeClientConnectionPrefaceOn: stream.
	self send: (GRPCHTTP2SettingsFrame settings: (GRPCHTTP2Settings withAssociations: associations))
]

{ #category : 'accessing' }
GRPCHTTP2RawClient >> headersFor: aString [

	^ {
		  (':method' -> 'POST').
		  (':scheme' -> 'http').
		  (':path' -> aString).
		  (':authority' -> 'localhost').
		  ('content-type' -> 'application/grpc').
		  ('te' -> 'trailers') }
]

{ #category : 'initialization' }
GRPCHTTP2RawClient >> initialize [

	super initialize.
	reader := GRPCHTTP2FrameReader new.
	writer := GRPCHTTP2FrameWriter new.
	frames := OrderedCollection new
]

{ #category : 'reading' }
GRPCHTTP2RawClient >> lastFrame [
	"Waits until the server closes the connection, and answers what it sent last."

	[ self nextFrame isNotNil ] whileTrue.
	^ frames last
]

{ #category : 'reading' }
GRPCHTTP2RawClient >> next: aClass [
	"Waits for the next frame of a type, past the others."

	| frame |
	[ (frame := self nextFrame) class = aClass ] whileFalse: [
		frame ifNil: [ TestResult failure signal: 'The server has closed the connection, and sent no ' , aClass name ] ].
	^ frame
]

{ #category : 'reading' }
GRPCHTTP2RawClient >> nextFrame [
	"Waits for the server. Answers nil when it has closed the connection."

	| frame |
	frame := [ reader readNextFrameFrom: stream ]
		         on: ConnectionClosed , GRPCProtocolError
		         do: [ nil ].
	frame ifNotNil: [ frames add: frame ].
	^ frame
]

{ #category : 'sending' }
GRPCHTTP2RawClient >> openStream: streamInteger headers: associations endStream: aBoolean [

	self send: (GRPCHTTP2HeadersFrame streamId: streamInteger headers: associations endStream: aBoolean)
]

{ #category : 'sending' }
GRPCHTTP2RawClient >> openStream: streamInteger path: aString endStream: aBoolean [

	self openStream: streamInteger headers: (self headersFor: aString) endStream: aBoolean
]

{ #category : 'reading' }
GRPCHTTP2RawClient >> ping [
	"Returns once the server has read all that I sent before."

	self send: (GRPCHTTP2PingFrame ack: false payload1: 1 payload2: 2).
	[ (self next: GRPCHTTP2PingFrame) acknowledgment ] whileFalse
]

{ #category : 'reading' }
GRPCHTTP2RawClient >> readFor: milliseconds [
	"Whatever comes in this time, for a test that expects nothing more"

	| start |
	start := Time millisecondClockValue.
	[ (Time millisecondsSince: start) < milliseconds ] whileTrue: [
			stream isDataAvailable
				ifTrue: [ self nextFrame ]
				ifFalse: [ (Delay forMilliseconds: 5) wait ] ]
]

{ #category : 'sending' }
GRPCHTTP2RawClient >> send: aGRPCHTTP2Frame [

	writer writeFrame: aGRPCHTTP2Frame on: stream.
	stream flush
]

{ #category : 'sending' }
GRPCHTTP2RawClient >> sendBytes: aByteArray [

	stream
		nextPutAll: aByteArray;
		flush
]

{ #category : 'sending' }
GRPCHTTP2RawClient >> sendFrameOfType: typeInteger flags: flagsInteger streamId: streamInteger payload: aByteArray [
	"Any frame at all, also a wrong one"

	self sendBytes: (self class
			 bytesOfType: typeInteger
			 flags: flagsInteger
			 streamId: streamInteger
			 payload: aByteArray)
]

{ #category : 'sending' }
GRPCHTTP2RawClient >> sendMessage: aByteArray onStream: streamInteger endStream: aBoolean [

	self send: (GRPCHTTP2DataFrame
			 streamId: streamInteger
			 payload: (GRPCMessageFramer frameMessage: aByteArray compressed: false)
			 endStream: aBoolean)
]
