"
I am one stream of HTTP/2 that a client opened: the bytes of one call in both directions. The process of the call uses me through a GRPCServerCall, and the connection fills me and empties me.

	stream receiveFrameWith: aGRPCMessageAssembler. ""waits for a message, nil when there is none left""
	stream sendHeaders: associations.
	stream send: bytes waking: true. ""waits while the client does not read""
	stream endWithHeaders: trailers

Both waits have a limit. What the client sent and nobody took stays within my window, and what it did not read yet within GRPCServerLimits>>#sendBufferSize and one message.

I change only while the lock of my connection is held. Once I have ended, because the client or a deadline said so, a process that uses me gets a GRPCCallEnded.
"
Class {
	#name : 'GRPCHTTP2ServerStream',
	#superclass : 'Object',
	#instVars : [
		'connection',
		'streamId',
		'request',
		'sendWindow',
		'receiveWindow',
		'incoming',
		'receivedSize',
		'isRequestEnded',
		'headersFrame',
		'outgoing',
		'lastFrame',
		'isQueued',
		'isEnded',
		'isHandlerDone',
		'finishedAt',
		'process',
		'deadlineEntry',
		'readable',
		'isWaitingToRead',
		'writable',
		'isWaitingToWrite',
		'areHeadersSent'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'instance creation' }
GRPCHTTP2ServerStream class >> connection: aGRPCHTTP2ServerConnection streamId: anInteger request: aGRPCHTTP2RequestHeaders sendWindowSize: sizeInteger [

	^ self new
		  setConnection: aGRPCHTTP2ServerConnection
		  streamId: anInteger
		  request: aGRPCHTTP2RequestHeaders
		  sendWindowSize: sizeInteger
]

{ #category : 'ending' }
GRPCHTTP2ServerStream >> abort [
	"Nothing more comes in or goes out. The handler, if it still runs, is ended. Send me with the lock held."

	self noteEnded.
	headersFrame := lastFrame := nil.
	outgoing removeAll.
	connection endHandlerOf: self
]

{ #category : 'testing' }
GRPCHTTP2ServerStream >> areHeadersSent [

	^ areHeadersSent
]

{ #category : 'private' }
GRPCHTTP2ServerStream >> checkReceivedSize: isEnd [
	"content-length, when the client gives it, has to be true (RFC 9113, 8.1.1)."

	| expected |
	expected := request contentLength ifNil: [ ^ self ].
	(receivedSize > expected or: [ isEnd and: [ receivedSize < expected ] ]) ifTrue: [
		self signalErrorCode: GRPCHTTP2ErrorCode protocolError message: 'The request does not have the size that content-length says' ]
]

{ #category : 'accessing' }
GRPCHTTP2ServerStream >> clientCertificate [

	^ connection clientCertificate
]

{ #category : 'accessing' }
GRPCHTTP2ServerStream >> deadlineEntry: aGRPCServerTimerEntry [

	deadlineEntry := aGRPCServerTimerEntry
]

{ #category : 'ending' }
GRPCHTTP2ServerStream >> endRequest [
	"The client sends nothing more."

	isRequestEnded := true.
	self checkReceivedSize: true.
	self wakeReader
]

{ #category : 'ending' }
GRPCHTTP2ServerStream >> endWithFrame: aGRPCHTTP2Frame [
	"What is still to write goes first. Send me with the lock held."

	self noteEnded.
	lastFrame := aGRPCHTTP2Frame.
	connection
		schedule: self;
		wakeWriter
]

{ #category : 'ending' }
GRPCHTTP2ServerStream >> endWithHeaders: associations [
	"The answer is complete with these trailers. Does nothing when the call has ended before."

	connection critical: [
		isEnded ifFalse: [ self endWithFrame: (GRPCHTTP2HeadersFrame streamId: streamId headers: associations endStream: true) ] ]
]

{ #category : 'ending' }
GRPCHTTP2ServerStream >> endWithoutHeaders [
	"For an answer that is not gRPC, and has no trailers"

	connection critical: [
		isEnded ifFalse: [ self endWithFrame: (GRPCHTTP2DataFrame streamId: streamId payload: #[  ] endStream: true) ] ]
]

{ #category : 'private' }
GRPCHTTP2ServerStream >> fill: aGRPCMessageAssembler [
	"Gives the assembler what it still needs, and lets the client send as much again."

	| credit |
	[ aGRPCMessageAssembler isComplete or: [ incoming isEmpty ] ] whileFalse: [
		receiveWindow release: (aGRPCMessageAssembler takeFrom: incoming) ].
	credit := isRequestEnded
		          ifTrue: [ 0 ]
		          ifFalse: [ receiveWindow takeCredit ].
	connection sendCredit: credit onStream: streamId
]

{ #category : 'testing' }
GRPCHTTP2ServerStream >> hasFramesToWrite [
	"Whether the window of the stream allows something. The window of the connection is not my matter."

	^ headersFrame isNotNil or: [
			  outgoing isEmpty
				  ifTrue: [ lastFrame isNotNil ]
				  ifFalse: [ sendWindow available > 0 ] ]
]

{ #category : 'initialization' }
GRPCHTTP2ServerStream >> initialize [

	super initialize.
	receiveWindow := GRPCHTTP2ReceiveWindow new.
	incoming := GRPCByteQueue new.
	outgoing := GRPCByteQueue new.
	readable := Semaphore new.
	writable := Semaphore new.
	receivedSize := 0.
	isRequestEnded := areHeadersSent := isQueued := isEnded := isHandlerDone := isWaitingToRead := isWaitingToWrite := false
]

{ #category : 'ending' }
GRPCHTTP2ServerStream >> interruptWith: aBlock [
	"Ends the call from outside its handler, with the trailers that the block answers. A message that is only partly written cannot be followed by them, so the stream is then reset."

	connection critical: [
			isEnded ifFalse: [
					outgoing isEmpty
						ifTrue: [
								self endWithFrame: (GRPCHTTP2HeadersFrame streamId: streamId headers: aBlock value endStream: true).
								connection endHandlerOf: self ]
						ifFalse: [ connection resetStream: streamId code: GRPCHTTP2ErrorCode cancel ] ] ]
]

{ #category : 'testing' }
GRPCHTTP2ServerStream >> isEnded [
	"Whether the handler can no longer use the call"

	^ isEnded
]

{ #category : 'testing' }
GRPCHTTP2ServerStream >> isHandlerDone [

	^ isHandlerDone
]

{ #category : 'accessing' }
GRPCHTTP2ServerStream >> isHandlerDone: aBoolean [

	isHandlerDone := aBoolean
]

{ #category : 'testing' }
GRPCHTTP2ServerStream >> isQueued [
	"Whether the process that writes will come to me"

	^ isQueued
]

{ #category : 'accessing' }
GRPCHTTP2ServerStream >> isQueued: aBoolean [

	isQueued := aBoolean
]

{ #category : 'testing' }
GRPCHTTP2ServerStream >> isRequestEnded [

	^ isRequestEnded
]

{ #category : 'testing' }
GRPCHTTP2ServerStream >> isUnreadFor: milliseconds at: now [
	"Whether the answer was complete that long ago, and the client has still not read it"

	^ finishedAt isNotNil and: [ now - finishedAt > milliseconds ]
]

{ #category : 'private' }
GRPCHTTP2ServerStream >> noteEnded [

	isEnded := true.
	finishedAt := GRPCServerTimer now.
	incoming removeAll.
	deadlineEntry ifNotNil: [ deadlineEntry cancel ].
	self
		wakeReader;
		wakeSender
]

{ #category : 'accessing' }
GRPCHTTP2ServerStream >> process [
	"The one that runs the handler"

	^ process
]

{ #category : 'accessing' }
GRPCHTTP2ServerStream >> process: aProcess [

	process := aProcess
]

{ #category : 'receiving' }
GRPCHTTP2ServerStream >> receiveData: aGRPCHTTP2DataFrame [
	"The padding is of no use to anyone, so the client gets it back. What comes once the call has ended is dropped."

	isRequestEnded ifTrue: [ self signalErrorCode: GRPCHTTP2ErrorCode streamClosed message: 'DATA after the end of the request' ].
	aGRPCHTTP2DataFrame flowControlledSize > receiveWindow available ifTrue: [
		self signalErrorCode: GRPCHTTP2ErrorCode flowControlError message: 'More DATA than the window of the stream allows' ].
	receiveWindow
		hold: aGRPCHTTP2DataFrame flowControlledSize;
		release: aGRPCHTTP2DataFrame flowControlledSize - aGRPCHTTP2DataFrame payload size.
	receivedSize := receivedSize + aGRPCHTTP2DataFrame payload size.
	self checkReceivedSize: false.
	isEnded ifFalse: [ incoming nextPutAll: aGRPCHTTP2DataFrame payload ].
	aGRPCHTTP2DataFrame endStream
		ifTrue: [ self endRequest ]
		ifFalse: [ self wakeReader ]
]

{ #category : 'receiving' }
GRPCHTTP2ServerStream >> receiveFrameWith: aGRPCMessageAssembler [
	"Waits for the next message, for the process of the call. Answers a GRPCMessageFrame, or nil when the client has ended its side."

	[
		connection critical: [
				isEnded ifFalse: [
						self fill: aGRPCMessageAssembler.
						aGRPCMessageAssembler isComplete ifTrue: [ ^ aGRPCMessageAssembler removeFrame ].
						isRequestEnded ifTrue: [ ^ nil ].
						isWaitingToRead := true ] ].
		self waitFor: readable ] repeat
]

{ #category : 'receiving' }
GRPCHTTP2ServerStream >> receiveTrailers: aGRPCHTTP2HeadersFrame [

	isRequestEnded ifTrue: [ self signalErrorCode: GRPCHTTP2ErrorCode streamClosed message: 'HEADERS after the end of the request' ].
	GRPCHTTP2RequestHeaders streamId: streamId trailers: aGRPCHTTP2HeadersFrame headers.
	aGRPCHTTP2HeadersFrame endStream ifFalse: [
		self signalErrorCode: GRPCHTTP2ErrorCode protocolError message: 'Trailers must end the request' ].
	self endRequest
]

{ #category : 'accessing' }
GRPCHTTP2ServerStream >> request [

	^ request
]

{ #category : 'sending' }
GRPCHTTP2ServerStream >> send: aByteArray waking: aBoolean [
	"Waits while the client leaves too much unread. Without waking, the bytes wait for what follows them, and go out together with it."

	[
		connection critical: [
				isEnded ifFalse: [
						outgoing size < connection limits sendBufferSize ifTrue: [
								outgoing nextPutAll: aByteArray.
								connection schedule: self.
								aBoolean ifTrue: [ connection wakeWriter ].
								^ self ].
						connection wakeWriter.
						isWaitingToWrite := true ] ].
		self waitFor: writable ] repeat
]

{ #category : 'sending' }
GRPCHTTP2ServerStream >> sendHeaders: associations waking: aBoolean [

	connection critical: [
			isEnded ifFalse: [
					areHeadersSent := true.
					headersFrame := GRPCHTTP2HeadersFrame streamId: streamId headers: associations endStream: false.
					connection schedule: self.
					aBoolean ifTrue: [ connection wakeWriter ] ] ]
]

{ #category : 'accessing' }
GRPCHTTP2ServerStream >> sendWindow [

	^ sendWindow
]

{ #category : 'initialization' }
GRPCHTTP2ServerStream >> setConnection: aGRPCHTTP2ServerConnection streamId: anInteger request: aGRPCHTTP2RequestHeaders sendWindowSize: sizeInteger [

	connection := aGRPCHTTP2ServerConnection.
	streamId := anInteger.
	request := aGRPCHTTP2RequestHeaders.
	sendWindow := GRPCHTTP2FlowWindow size: sizeInteger
]

{ #category : 'signalling' }
GRPCHTTP2ServerStream >> signalErrorCode: anInteger message: aString [

	GRPCHTTP2StreamError signalCode: anInteger onStream: streamId message: aString
]

{ #category : 'receiving' }
GRPCHTTP2ServerStream >> skipRequestUpTo: anInteger [
	"Waits for the end of the request without keeping it, or for that many bytes."

	[
		connection critical: [
				isEnded ifFalse: [
						(isRequestEnded or: [ receivedSize > anInteger ]) ifTrue: [ ^ self ].
						receiveWindow release: incoming size.
						incoming removeAll.
						connection sendCredit: receiveWindow takeCredit onStream: streamId.
						isWaitingToRead := true ] ].
		self waitFor: readable ] repeat
]

{ #category : 'accessing' }
GRPCHTTP2ServerStream >> streamId [

	^ streamId
]

{ #category : 'private' }
GRPCHTTP2ServerStream >> waitFor: aSemaphore [
	"The lock is free here, and the state can have changed before the wait, which then ends at once."

	| limit |
	isEnded ifTrue: [ GRPCCallEnded signalCode: 1 message: 'The call has ended' ].
	limit := connection limits clientWaitSeconds ifNil: [ ^ aSemaphore wait ].
	(aSemaphore waitTimeoutMilliseconds: (limit * 1000) asInteger) ifTrue: [
		GRPCStatusError signalCode: 4 message: ('The server has waited {1} seconds for the client' format: { limit }) ]
]

{ #category : 'private' }
GRPCHTTP2ServerStream >> wakeReader [

	isWaitingToRead ifFalse: [ ^ self ].
	isWaitingToRead := false.
	readable signal
]

{ #category : 'private' }
GRPCHTTP2ServerStream >> wakeSender [

	isWaitingToWrite ifFalse: [ ^ self ].
	isWaitingToWrite := false.
	writable signal
]

{ #category : 'writing' }
GRPCHTTP2ServerStream >> writeOn: aCollection atMost: anInteger [
	"Adds my next frames, with no more DATA than given. Answers how many bytes of DATA that is."

	| size |
	headersFrame ifNotNil: [
			aCollection add: headersFrame.
			headersFrame := nil ].
	size := (outgoing size min: sendWindow available) min: anInteger.
	size > 0 ifTrue: [
			aCollection add: (GRPCHTTP2DataFrame streamId: streamId payload: (outgoing next: size) endStream: false).
			sendWindow spend: size.
			outgoing size < connection limits sendBufferSize ifTrue: [ self wakeSender ] ].
	(outgoing isEmpty and: [ lastFrame isNotNil ]) ifTrue: [
			aCollection add: lastFrame.
			lastFrame := nil.
			connection noteAnswered: self on: aCollection ].
	^ size
]
