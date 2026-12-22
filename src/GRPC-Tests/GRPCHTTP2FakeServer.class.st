"
I am an HTTP/2 server without a socket, for the tests of the client. The client uses me as its stream.

I act when the client waits for bytes and there are none: I do the next step a test gave me, send what I can of the response, or give credit for the rest of a request. When there is nothing to do, a real client would wait forever, so I fail the test at once.

I also fail the test when the client sends more than its windows allow. By default I answer the message of a request with the same message.

	server := GRPCHTTP2FakeServer new.
	server initialWindowSize: 10; credit: 7.
	connection := GRPCHTTP2Connection endpoint: anEndpoint stream: server
"
Class {
	#name : 'GRPCHTTP2FakeServer',
	#superclass : 'Object',
	#instVars : [
		'output',
		'buffer',
		'input',
		'reader',
		'writer',
		'settings',
		'settingsSent',
		'steps',
		'frames',
		'credit',
		'initialWindowSize',
		'connectionWindow',
		'streamWindow',
		'clientConnectionWindow',
		'clientStreamWindow',
		'streamId',
		'requestBytes',
		'requestEnded',
		'responseBytes',
		'responseHeaders',
		'answerBlock',
		'endsConnection',
		'farewell',
		'firstFrame',
		'dataBlock',
		'closed'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'private' }
GRPCHTTP2FakeServer >> act [
	"Answers whether the client may find something to read."

	settingsSent ifFalse: [
		settingsSent := true.
		self send: (firstFrame ifNil: [ GRPCHTTP2SettingsFrame settings: settings ]).
		^ true ].
	endsConnection ifTrue: [ ^ false ].
	steps ifNotEmpty: [
		steps removeFirst value: self.
		^ true ].
	self canSendResponse ifTrue: [
		self sendResponse.
		^ true ].
	self isStarvingClient ifTrue: [
		self grant.
		^ true ].
	TestResult failure signal: 'The client waits, but the server has nothing to send'
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> answer: aBlock [
	"The block takes the message of a request, and answers the gRPC frames of the response."

	answerBlock := aBlock
]

{ #category : 'private' }
GRPCHTTP2FakeServer >> canSendResponse [

	requestEnded ifFalse: [ ^ false ].
	responseBytes ifNil: [ ^ true ].
	^ responseBytes atEnd or: [ (clientConnectionWindow min: clientStreamWindow) > 0 ]
]

{ #category : 'stream' }
GRPCHTTP2FakeServer >> close [

	closed := true
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> credit: anInteger [
	"How much I give each time the client has used up a window"

	credit := anInteger
]

{ #category : 'accessing' }
GRPCHTTP2FakeServer >> dataFrames [

	^ self framesOf: GRPCHTTP2DataFrame
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> endConnection [

	endsConnection := true
]

{ #category : 'stream' }
GRPCHTTP2FakeServer >> flush [

	input := input , buffer contents.
	buffer reset.
	self processInput.
	(farewell isNotNil and: [ streamId isNotNil ]) ifTrue: [
		self send: farewell.
		ConnectionClosed signal: 'Cannot write data' ]
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> farewell: aGRPCHTTP2Frame [
	"I send it when I get a call, and close. The client learns it from a write that fails."

	farewell := aGRPCHTTP2Frame
]

{ #category : 'accessing' }
GRPCHTTP2FakeServer >> frames [
	"What the client sent"

	^ frames
]

{ #category : 'accessing' }
GRPCHTTP2FakeServer >> framesOf: aClass [

	^ frames select: [ :each | each class = aClass ]
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> grant [

	self
		grant: credit onStream: 0;
		grant: credit onStream: streamId
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> grant: anInteger onStream: anId [

	anId = 0 ifTrue: [ connectionWindow := connectionWindow + anInteger ].
	anId = streamId ifTrue: [ streamWindow := streamWindow + anInteger ].
	self send: (GRPCHTTP2WindowUpdateFrame streamId: anId increment: anInteger)
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> initialWindowSize: anInteger [

	initialWindowSize := anInteger.
	self setting: 4 to: anInteger
]

{ #category : 'initialization' }
GRPCHTTP2FakeServer >> initialize [

	super initialize.
	output := #[  ] readStream.
	buffer := WriteStream on: ByteArray new.
	input := #[  ].
	reader := GRPCHTTP2FrameReader new.
	writer := GRPCHTTP2FrameWriter new.
	settings := GRPCHTTP2Settings new.
	steps := OrderedCollection new.
	frames := OrderedCollection new.
	responseHeaders := {
		                   (':status' -> '200').
		                   ('content-type' -> 'application/grpc+proto') }.
	answerBlock := [ :message | GRPCMessageFramer frameMessage: message compressed: false ].
	dataBlock := [  ].
	credit := 65535.
	initialWindowSize := connectionWindow := clientConnectionWindow := 65535.
	settingsSent := requestEnded := endsConnection := closed := false
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> firstFrame: aGRPCHTTP2Frame [
	"In place of my SETTINGS"

	firstFrame := aGRPCHTTP2Frame
]

{ #category : 'testing' }
GRPCHTTP2FakeServer >> isClosed [

	^ closed
]

{ #category : 'stream' }
GRPCHTTP2FakeServer >> isDataAvailable [

	^ output atEnd not
]

{ #category : 'private' }
GRPCHTTP2FakeServer >> isStarvingClient [

	^ streamId isNotNil and: [ requestEnded not and: [ (connectionWindow min: streamWindow) <= 0 ] ]
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> onData: aBlock [
	"The block takes me each time DATA arrives, while the client may still be sending."

	dataBlock := aBlock
]

{ #category : 'stream' }
GRPCHTTP2FakeServer >> next: anInteger [

	| bytes |
	bytes := output next: anInteger.
	[ bytes size < anInteger and: [ self act ] ] whileTrue: [
		bytes := bytes , (output next: anInteger - bytes size) ].
	^ bytes
]

{ #category : 'stream' }
GRPCHTTP2FakeServer >> nextPut: aByte [

	buffer nextPut: aByte
]

{ #category : 'stream' }
GRPCHTTP2FakeServer >> nextPutAll: aByteArray [
	"As a socket stream, I pass on what does not fit in the buffer. A small rest waits for a flush."

	buffer nextPutAll: aByteArray.
	buffer position > 4096 ifTrue: [ self flush ]
]

{ #category : 'private' }
GRPCHTTP2FakeServer >> processInput [

	| length preface |
	preface := GRPCHTTP2FrameWriter connectionPreface asByteArray.
	(input beginsWith: preface) ifTrue: [ input := input allButFirst: preface size ].
	[
	input size >= 9 and: [
		length := ((input at: 1) bitShift: 16) + ((input at: 2) bitShift: 8) + (input at: 3).
		input size >= (9 + length) ] ] whileTrue: [
		| frame |
		frame := reader readNextFrameFrom: (input first: 9 + length) readStream.
		input := input allButFirst: 9 + length.
		frames add: frame.
		frame receivedBy: self ]
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveData: aGRPCHTTP2DataFrame [

	connectionWindow := connectionWindow - aGRPCHTTP2DataFrame payload size.
	streamWindow := streamWindow - aGRPCHTTP2DataFrame payload size.
	(aGRPCHTTP2DataFrame payload notEmpty and: [ (connectionWindow min: streamWindow) < 0 ]) ifTrue: [
		TestResult failure signal: 'The client sent DATA past its window' ].
	requestBytes nextPutAll: aGRPCHTTP2DataFrame payload.
	requestEnded := aGRPCHTTP2DataFrame endStream.
	dataBlock cull: self
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveGoAway: aGRPCHTTP2GoAwayFrame [
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveHeaders: aGRPCHTTP2HeadersFrame [

	streamId := aGRPCHTTP2HeadersFrame streamId.
	streamWindow := initialWindowSize.
	clientStreamWindow := 65535.
	requestBytes := WriteStream on: ByteArray new.
	requestEnded := false.
	responseBytes := nil
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receivePing: aGRPCHTTP2PingFrame [
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveReset: aGRPCHTTP2RstStreamFrame [
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveSettings: aGRPCHTTP2SettingsFrame [
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveWindowUpdate: aGRPCHTTP2WindowUpdateFrame [

	aGRPCHTTP2WindowUpdateFrame streamId = 0
		ifTrue: [ clientConnectionWindow := clientConnectionWindow + aGRPCHTTP2WindowUpdateFrame increment ]
		ifFalse: [ clientStreamWindow := clientStreamWindow + aGRPCHTTP2WindowUpdateFrame increment ]
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> responseHeaders: associations [

	responseHeaders := associations
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> send: aGRPCHTTP2Frame [

	self sendBytes: (ByteArray streamContents: [ :stream | writer writeFrame: aGRPCHTTP2Frame on: stream ])
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> sendBytes: aByteArray [

	output := (output upToEnd , aByteArray) readStream
]

{ #category : 'private' }
GRPCHTTP2FakeServer >> sendResponse [
	"The headers with the first part, and the trailers after the last one"

	| part |
	responseBytes ifNil: [
		| framer |
		framer := GRPCMessageFramer readFramesFromBytes: requestBytes contents.
		responseBytes := (answerBlock value: framer first payload) readStream.
		self send: (GRPCHTTP2HeadersFrame streamId: streamId headers: responseHeaders endStream: false) ].
	part := responseBytes next: ((clientConnectionWindow min: clientStreamWindow) min: 16384).
	part ifNotEmpty: [
		clientConnectionWindow := clientConnectionWindow - part size.
		clientStreamWindow := clientStreamWindow - part size.
		self send: (GRPCHTTP2DataFrame streamId: streamId payload: part endStream: false) ].
	responseBytes atEnd ifTrue: [
		self sendTrailers: { ('grpc-status' -> '0') } ]
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> sendTrailers: associations [

	requestEnded := false.
	self send: (GRPCHTTP2HeadersFrame streamId: streamId headers: associations endStream: true)
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> setting: anId to: anInteger [
	"For the SETTINGS I start with"

	settings at: anId put: anInteger.
	anId = 5 ifTrue: [ reader maxFrameSize: anInteger ]
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> changeInitialWindowSizeTo: anInteger [

	streamWindow := streamWindow + anInteger - initialWindowSize.
	initialWindowSize := anInteger.
	self send: (GRPCHTTP2SettingsFrame settings: (GRPCHTTP2Settings withAssociation: 4 -> anInteger))
]

{ #category : 'stream' }
GRPCHTTP2FakeServer >> socket [

	^ nil
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> step: aBlock [
	"The block takes me, once, when the client waits and all steps before it are done."

	steps add: aBlock
]

{ #category : 'accessing' }
GRPCHTTP2FakeServer >> streamId [
	"The stream of the last call"

	^ streamId
]

{ #category : 'stream' }
GRPCHTTP2FakeServer >> timeout: seconds [
]
