"
I am the stream of one gRPC call, on a GRPCHTTP2Connection. H2ClientStream sends and receives the bytes, and keeps to the windows. I add what gRPC wants:

- What the server sent before it reset me, or before the connection was lost, can still be received.
- The answer of the server ends the call, also when the client is not done. An answer that is not gRPC, such as the page of a proxy, ends it with its headers.
- A message goes into my queue as a whole, so a process that is terminated leaves none cut in two. The one who sends it waits until it is written.
- When my deadline passes, the whole connection ends.

	stream := connection newStreamOf: aGRPCRequest.
	stream sendHeaders: headers endStream: false.
	stream sendMessage: framedBytes. ""true""
	stream endSending

- resetCode: the error code with which the server has reset me, or nil;
- isHeadersOnly: the first headers of the answer were also its last ones;
- isExpired: my deadline has ended me;
- writtenSize: how many bytes of DATA are written.
"
Class {
	#name : 'GRPCHTTP2ClientStream',
	#superclass : 'H2ClientStream',
	#instVars : [
		'request',
		'deadline',
		'resetCode',
		'isHeadersOnly',
		'isExpired',
		'writtenSize'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'receiving' }
GRPCHTTP2ClientStream >> check: anInteger against: anIntegerOrNil [

	(anIntegerOrNil isNotNil and: [ anInteger > anIntegerOrNil ]) ifTrue: [
		GRPCMessageTooLarge signal: 'gRPC response exceeds its maximum message size' ]
]

{ #category : 'accessing' }
GRPCHTTP2ClientStream >> deadline: aGRPCDeadline [
	"For a call that stays open. A unary call is stopped by the process that waits for it."

	deadline := aGRPCDeadline
]

{ #category : 'receiving' }
GRPCHTTP2ClientStream >> dropMessages [
	"The lock is held."

	receiveQueue removeAll
]

{ #category : 'frames' }
GRPCHTTP2ClientStream >> endRemote [
	"The rest of the request is of no use to a server that has answered."

	super endRemote.
	isLocalEnded ifFalse: [ self resetAfterAnswer ]
]

{ #category : 'sending' }
GRPCHTTP2ClientStream >> endSending [
	"No message follows those in my queue. Does not wait."

	connection lock critical: [
			(isSendingDone or: [ self isClosed ]) ifFalse: [
					isSendingDone := true.
					connection streamCanWrite: self ] ]
]

{ #category : 'errors' }
GRPCHTTP2ClientStream >> error [
	"Why there is no answer, as an error of gRPC that nobody has signalled yet"

	isExpired ifTrue: [ ^ deadline exceededError ].
	^ self isResetByServer
		  ifTrue: [ self resetError ]
		  ifFalse: [ connection errorOf: self ]
]

{ #category : 'ending' }
GRPCHTTP2ClientStream >> expire [
	"The client said that the answer has no use after the deadline, so what it has not taken has none either. An answer that is complete came in time. The lock is held."

	self isClosed ifTrue: [ ^ self ].
	isExpired := true.
	self dropMessages.
	connection breakOff
]

{ #category : 'ending' }
GRPCHTTP2ClientStream >> expireAtDeadline [
	"Waits until I have ended, or until the deadline ends me."

	changed
		when: [ self isClosed ]
		do: [ ]
		within: deadline remainingMilliseconds
		ifTimedOut: [ connection lock critical: [ self expire ] ]
]

{ #category : 'frames' }
GRPCHTTP2ClientStream >> failWith: aFailure [
	"What came before can still be received."

	| kept |
	failure ifNotNil: [ ^ self ].
	kept := receiveQueue.
	receiveQueue := H2ByteQueue new.
	super failWith: aFailure.
	receiveQueue := kept
]

{ #category : 'receiving' }
GRPCHTTP2ClientStream >> fill: aGRPCMessageAssembler [
	"Gives it what it needs for one message, as far as that is here. The server may then send as much again. The lock is held."

	[ aGRPCMessageAssembler isComplete or: [ receiveQueue isEmpty ] ] whileFalse: [
		self giveCredit: (aGRPCMessageAssembler takeFrom: receiveQueue) ]
]

{ #category : 'testing' }
GRPCHTTP2ClientStream >> hasFailed [
	"Whether I ended without an answer of the server. The lock is held."

	^ self hasLostBytes
]

{ #category : 'initialization' }
GRPCHTTP2ClientStream >> initialize [

	super initialize.
	writtenSize := 0.
	isHeadersOnly := isExpired := false
]

{ #category : 'testing' }
GRPCHTTP2ClientStream >> isExpired [

	^ isExpired
]

{ #category : 'testing' }
GRPCHTTP2ClientStream >> isGRPC [
	"Whether the headers can start an answer of gRPC. A server that leaves out the type is given the benefit of the doubt."

	^ answer status = 200 and: [ (answer at: 'content-type' ifAbsent: [ 'application/grpc' ]) beginsWith: 'application/grpc' ]
]

{ #category : 'testing' }
GRPCHTTP2ClientStream >> isHeadersOnly [
	"Whether the first headers of the answer were also its last ones"

	^ isHeadersOnly
]

{ #category : 'testing' }
GRPCHTTP2ClientStream >> isResetByServer [

	^ resetCode isNotNil
]

{ #category : 'accessing' }
GRPCHTTP2ClientStream >> metadataFrom: anH2HeaderList [

	^ GRPCMetadata fromHttpHeaderAssociations: (GRPCHTTP2HeaderFields associationsFrom: anH2HeaderList fields)
]

{ #category : 'accessing' }
GRPCHTTP2ClientStream >> newResponse [
	"What the server has said about the call, without its messages. Headers that also end the answer are the trailers too, when they have a 'grpc-status'."

	| metadata response |
	metadata := self metadataFrom: answer.
	response := GRPCResponse new
		            httpStatus: answer status;
		            contentType: (metadata valueAt: 'content-type' ifAbsent: [ nil ]);
		            initialMetadata: metadata;
		            yourself.
	trailers ifNotNil: [ response trailingMetadata: (self metadataFrom: trailers) ].
	(isHeadersOnly and: [ (metadata allValuesAt: 'grpc-status') isNotEmpty ]) ifTrue: [ response trailingMetadata: metadata ].
	^ response
]

{ #category : 'sending' }
GRPCHTTP2ClientStream >> queueMessage: framedBytes [
	"Answers how much is written when this message is, or nil when it cannot be sent. The lock is held."

	(isSendingDone or: [ self isClosed ]) ifTrue: [ ^ nil ].
	sendQueue isEmpty ifTrue: [ sent restart ].
	sendQueue nextPutAll: framedBytes startingAt: 1 count: framedBytes size.
	connection streamCanWrite: self.
	^ writtenSize + sendQueue size
]

{ #category : 'receiving' }
GRPCHTTP2ClientStream >> readBodyOfAtMost: anIntegerOrNil [
	"Waits for the end of the answer. Signals H2StreamEnded when it does not come. nil sets no limit."

	| body |
	body := H2Buffer new.
	[ self readPieceInto: body ] whileFalse: [ self check: body size against: anIntegerOrNil ].
	self check: body size against: anIntegerOrNil.
	^ body contents
]

{ #category : 'receiving' }
GRPCHTTP2ClientStream >> readPieceInto: anH2Buffer [
	"Waits until there is something. Answers whether the answer is complete then."

	^ self whenReceived: [ receiveQueue isNotEmpty or: [ isRemoteEnded ] ] do: [
			  | count |
			  count := receiveQueue size.
			  anH2Buffer next: count from: receiveQueue.
			  self giveCredit: count.
			  isRemoteEnded ]
]

{ #category : 'frames' }
GRPCHTTP2ClientStream >> receiveHeaders: headers endStream: aBoolean [
	"Nobody waits for the end of a page that is not gRPC."

	| isFirst |
	isFirst := answer isNil.
	super receiveHeaders: headers endStream: aBoolean.
	(isFirst and: [ answer isNotNil ]) ifFalse: [ ^ self ].
	isHeadersOnly := aBoolean.
	(aBoolean or: [ self isGRPC ]) ifTrue: [ ^ self ].
	isRemoteEnded := true.
	self resetAfterAnswer
]

{ #category : 'frames' }
GRPCHTTP2ClientStream >> receiveReset: aFrame [
	"A server that counts the deadline too can cancel the call just before the client does."

	(aFrame code = H2ErrorCode cancel and: [ deadline isNotNil and: [ deadline isNearlyOver ] ]) ifTrue: [ ^ self expire ].
	resetCode := aFrame code.
	super receiveReset: aFrame
]

{ #category : 'initialization' }
GRPCHTTP2ClientStream >> request: aGRPCRequest [

	request := aGRPCRequest
]

{ #category : 'frames' }
GRPCHTTP2ClientStream >> resetAfterAnswer [

	connection reset: self because: (H2StreamEnded code: H2ErrorCode cancel text: 'The server has answered')
]

{ #category : 'errors' }
GRPCHTTP2ClientStream >> resetError [

	^ GRPCTransportError new
		  messageText: (String streamContents: [ :text |
						   text
							   nextPutAll: 'The server reset the call ';
							   nextPutAll: request path;
							   nextPutAll: ' (RST_STREAM) with ';
							   nextPutAll: (GRPCHTTP2Connection describeCode: resetCode).
						   resetCode = H2ErrorCode refusedStream ifTrue: [ text nextPutAll: ', before it started on the call' ] ]);
		  yourself
]

{ #category : 'sending' }
GRPCHTTP2ClientStream >> sendHeaders: headers message: framedBytes [
	"The whole request, in one write when it is small. A server can answer before it has all of it. Then the answer says how the call ended, and not the rest that was not sent."

	[
		self sendTogether: [
				self sendHeaders: headers endStream: false.
				self write: framedBytes.
				self finishSending ] ]
		on: H2StreamEnded
		do: [ :error | error return ]
]

{ #category : 'sending' }
GRPCHTTP2ClientStream >> sendMessage: framedBytes [
	"Waits until it is written. Answers false when I end before that, or when the client has said that no message follows."

	| end |
	end := connection lock critical: [ self queueMessage: framedBytes ].
	end ifNil: [ ^ false ].
	^ self waitUntil: [ writtenSize >= end or: [ self isClosed ] ] do: [ writtenSize >= end ]
]

{ #category : 'receiving' }
GRPCHTTP2ClientStream >> waitUntil: conditionBlock do: aBlock [
	"Both blocks run with the lock held."

	^ changed
		  when: conditionBlock
		  do: aBlock
		  within: nil
		  ifTimedOut: [ nil ]
]

{ #category : 'frames' }
GRPCHTTP2ClientStream >> writeData: aByteArray endStream: aBoolean [

	super writeData: aByteArray endStream: aBoolean.
	writtenSize := writtenSize + aByteArray size
]
