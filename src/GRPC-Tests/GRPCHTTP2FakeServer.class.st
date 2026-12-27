"
I am an HTTP/2 server without a socket, for the tests of the client. The client talks with me through my stream.

I act when the client waits for bytes and there are none: I do the next step a test gave me, send what I can of the response, or give credit for the rest of a request. When there is nothing to do, the client has to write first. The test fails when that takes too long.

I also fail the test when the client sends more than its windows allow. By default I answer the message of a request with the same message.

	server := GRPCHTTP2FakeServer new.
	server initialWindowSize: 10; credit: 7.
	connection := GRPCHTTP2Connection endpoint: aGRPCEndpoint stream: server stream timeoutSeconds: 30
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
		'windows',
		'responseWindowSize'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'acting' }
GRPCHTTP2FakeServer >> act [
	"The client waits for me. Answers false when I wait for the client."

	steps ifNotEmpty: [
			steps removeFirst value: self.
			^ true ].
	self canSendResponse ifTrue: [
			self sendResponse.
			^ true ].
	self isClientOutOfCredit ifTrue: [
			self grant.
			^ true ].
	^ false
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
		send: (GRPCHTTP2TestFrames settings: { 4 -> anInteger })
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> credit: anInteger [
	"How much I give each time the client has used up a window"

	credit := anInteger
]

{ #category : 'accessing' }
GRPCHTTP2FakeServer >> dataFrames [

	^ self framesOf: H2DataFrame
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> endConnection [

	stream end
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> firstFrame: anH2Frame [
	"In place of my SETTINGS"

	steps at: 1 put: [ :peer | peer send: anH2Frame ]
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
	self send: (H2WindowUpdateFrame streamId: streamId increment: anInteger)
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
	settings := Dictionary new.
	windows := GRPCHTTP2FakeWindows new.
	responseWindowSize := 65535.
	credit := 65535.
	steps := OrderedCollection with: [ :peer | peer send: (GRPCHTTP2TestFrames settings: settings associations) ].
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
GRPCHTTP2FakeServer >> receiveData: anH2DataFrame [

	windows spendRequest: anH2DataFrame bytes size.
	call receiveData: anH2DataFrame.
	dataBlock cull: self
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveGoAway: anH2GoAwayFrame [
	"The client leaves."

	self endConnection
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveHeaders: anH2HeadersFrame [

	call := GRPCHTTP2FakeCall streamId: anH2HeadersFrame streamId windowSize: self initialWindowSize.
	call windows extendResponseBy: responseWindowSize - call windows responseSize
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receivePing: anH2PingFrame [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receivePingAcknowledgment: anH2PingFrame [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveReset: anH2ResetFrame [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveSettings: anH2SettingsFrame [
	"They come before the first call, so no open stream changes its window."

	responseWindowSize := (Dictionary newFrom: anH2SettingsFrame entries) at: 4 ifAbsent: [ 65535 ]
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveSettingsAcknowledgment [
	"I change nothing before the client knows it."

	
]

{ #category : 'receiving' }
GRPCHTTP2FakeServer >> receiveWindowUpdate: anH2WindowUpdateFrame [

	(self windowsOfStream: anH2WindowUpdateFrame streamId) extendResponseBy: anH2WindowUpdateFrame increment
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
GRPCHTTP2FakeServer >> send: anH2Frame [

	stream send: anH2Frame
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
		self send: (GRPCHTTP2TestFrames headers: responseHeaders streamId: call streamId endStream: false) ].
	part := call nextResponsePart: (windows responseSize min: 16384).
	windows spendResponse: part size.
	part ifNotEmpty: [ self send: (H2DataFrame streamId: call streamId bytes: part endStream: false) ].
	call hasNothingLeftToSend ifTrue: [ self sendTrailers: { ('grpc-status' -> '0') } ]
]

{ #category : 'steps' }
GRPCHTTP2FakeServer >> sendTrailers: associations [

	call finish.
	self send: (GRPCHTTP2TestFrames headers: associations streamId: call streamId endStream: true)
]

{ #category : 'configuring' }
GRPCHTTP2FakeServer >> setting: idInteger to: anInteger [
	"For the SETTINGS I start with"

	settings at: idInteger put: anInteger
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
