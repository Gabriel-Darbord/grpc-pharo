"
I am an HTTP/2 server without a socket, for the tests of the client. The client talks with me through my stream.

I act when the client waits for bytes and there are none: I do the next step a test gave me, send what I can of the response, or give credit for the rest of a request. When there is nothing to do, a real client would wait forever, so I fail the test at once.

I also fail the test when the client sends more than its windows allow. By default I answer the message of a request with the same message.

	server := GRPCHTTP2FakeServer new.
	server initialWindowSize: 10; credit: 7.
	connection := GRPCHTTP2Connection endpoint: aGRPCEndpoint stream: server stream
"
Class {
	#name : 'GRPCHTTP2FakeServer',
	#superclass : 'Object',
	#instVars : [
		'settings',
		'steps',
		'credit',
		'responseHeaders',
		'answerBlock',
		'dataBlock',
		'stream',
		'call',
		'windows'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'acting' }
GRPCHTTP2FakeServer >> act [
	"The client waits for me."

	steps ifNotEmpty: [ ^ steps removeFirst value: self ].
	self canSendResponse ifTrue: [ ^ self sendResponse ].
	self isClientOutOfCredit ifTrue: [ ^ self grant ].
	TestResult failure signal: 'The client waits, but the server has nothing to send'
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> answer: aBlock [
	"The block takes the message of a request, and answers the gRPC frames of the response."

	answerBlock := aBlock
]

{ #category : 'testing' }
GRPCHTTP2FakeServer >> canSendResponse [

	^ call isNotNil and: [ call isWaitingForResponse and: [ call hasAnswer not or: [ self responseCredit > 0 ] ] ]
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> changeInitialWindowSizeTo: anInteger [

	call windows extendRequestBy: anInteger - self initialWindowSize.
	self
		initialWindowSize: anInteger;
		send: (GRPCHTTP2SettingsFrame settings: (GRPCHTTP2Settings withAssociation: 4 -> anInteger))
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

	stream end
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> firstFrame: aGRPCHTTP2Frame [
	"In place of my SETTINGS"

	steps at: 1 put: [ :peer | peer send: aGRPCHTTP2Frame ]
]

{ #category : 'accessing' }
GRPCHTTP2FakeServer >> framesOf: aClass [
	"What the client has sent of one type"

	^ stream frames select: [ :each | each class = aClass ]
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> grant [

	self
		grant: credit onStream: 0;
		grant: credit onStream: call streamId
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> grant: anInteger onStream: streamId [

	(self windowsOfStream: streamId) extendRequestBy: anInteger.
	self send: (GRPCHTTP2WindowUpdateFrame streamId: streamId increment: anInteger)
]

{ #category : 'accessing' }
GRPCHTTP2FakeServer >> initialWindowSize [

	^ settings at: 4 ifAbsent: [ 65535 ]
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> initialWindowSize: anInteger [

	self setting: 4 to: anInteger
]

{ #category : 'initialization' }
GRPCHTTP2FakeServer >> initialize [

	super initialize.
	stream := GRPCHTTP2FakeStream server: self.
	settings := GRPCHTTP2Settings new.
	windows := GRPCHTTP2FakeWindows new.
	credit := 65535.
	steps := OrderedCollection with: [ :peer | peer send: (GRPCHTTP2SettingsFrame settings: settings) ].
	responseHeaders := {
		                   (':status' -> '200').
		                   ('content-type' -> 'application/grpc+proto') }.
	answerBlock := [ :message | GRPCMessageFramer frameMessage: message compressed: false ].
	dataBlock := [ ]
]

{ #category : 'testing' }
GRPCHTTP2FakeServer >> isClientOutOfCredit [

	^ call isNotNil and: [ call isWaitingForRequest and: [ (windows requestSize min: call windows requestSize) <= 0 ] ]
]

{ #category : 'testing' }
GRPCHTTP2FakeServer >> isClosed [
	"Whether the client has closed my stream"

	^ stream isClosed
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> onData: aBlock [
	"The block takes me each time DATA arrives, while the client may still be sending."

	dataBlock := aBlock
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveData: aGRPCHTTP2DataFrame [

	windows spendRequest: aGRPCHTTP2DataFrame payload size.
	call receiveData: aGRPCHTTP2DataFrame.
	dataBlock cull: self
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveGoAway: aGRPCHTTP2GoAwayFrame [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveHeaders: aGRPCHTTP2HeadersFrame [

	call := GRPCHTTP2FakeCall streamId: aGRPCHTTP2HeadersFrame streamId windowSize: self initialWindowSize
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receivePing: aGRPCHTTP2PingFrame [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveReset: aGRPCHTTP2RstStreamFrame [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveSettings: aGRPCHTTP2SettingsFrame [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveWindowUpdate: aGRPCHTTP2WindowUpdateFrame [

	(self windowsOfStream: aGRPCHTTP2WindowUpdateFrame streamId) extendResponseBy: aGRPCHTTP2WindowUpdateFrame increment
]

{ #category : 'accessing' }
GRPCHTTP2FakeServer >> responseCredit [

	^ windows responseSize min: call windows responseSize
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> responseHeaders: associations [

	responseHeaders := associations
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> send: aGRPCHTTP2Frame [

	stream send: aGRPCHTTP2Frame
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> sendBytes: aByteArray [

	stream sendBytes: aByteArray
]

{ #category : 'acting' }
GRPCHTTP2FakeServer >> sendResponse [
	"The headers with the first part, and the trailers after the last one"

	| part |
	call hasAnswer ifFalse: [
		call answerWith: answerBlock.
		self send: (GRPCHTTP2HeadersFrame streamId: call streamId headers: responseHeaders endStream: false) ].
	part := call nextResponsePart: (windows responseSize min: 16384).
	windows spendResponse: part size.
	part ifNotEmpty: [ self send: (GRPCHTTP2DataFrame streamId: call streamId payload: part endStream: false) ].
	call hasNothingLeftToSend ifTrue: [ self sendTrailers: { ('grpc-status' -> '0') } ]
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> sendTrailers: associations [

	call finish.
	self send: (GRPCHTTP2HeadersFrame streamId: call streamId headers: associations endStream: true)
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> setting: idInteger to: anInteger [
	"For the SETTINGS I start with"

	settings at: idInteger put: anInteger.
	idInteger = 5 ifTrue: [ stream maxFrameSize: anInteger ]
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> step: aBlock [
	"The block takes me, once, when the client waits and all steps before it are done."

	steps add: aBlock
]

{ #category : 'accessing' }
GRPCHTTP2FakeServer >> stream [
	"What the client uses in place of a socket"

	^ stream
]

{ #category : 'accessing' }
GRPCHTTP2FakeServer >> streamId [
	"The stream of the last call"

	^ call streamId
]

{ #category : 'accessing' }
GRPCHTTP2FakeServer >> windowsOfStream: streamId [

	^ streamId = 0
		  ifTrue: [ windows ]
		  ifFalse: [ call windows ]
]
