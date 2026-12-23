"
I am a call that stays open on an HTTP/2 connection.

	call := aGRPCHTTP2Connection openStream: aGRPCRequest defaultMetadata: GRPCMetadata new userAgent: nil.
	call send: #[ 1 2 3 ].
	call receive.
	call cancel.
	aGRPCHTTP2Connection isUsable ""true""

Three processes work for me, so that the client may do as it likes. They have a higher priority than the one that opened me.

- The reader takes the frames of the server. It answers PING and SETTINGS also while nobody receives.
- The writer writes the frames that answer the server first, and one frame of a message at a time otherwise.
- The keeper waits for my end or for the deadline, whichever comes first, and stops the other two.

The client and these processes share the connection and the exchange, and hold my lock while they use them. Nobody waits for the network with the lock held.

I end in two steps. First I am ended: the server has answered, the client has cancelled, or something failed. The first of these that comes decides. The keeper then lets the reader and the writer finish their frame, for a short time. The writer leaves last, because it may still have to answer the last frame of the reader. When they do, the connection can take another call. When they do not, it is closed. Only then am I settled, and only then does the client learn how I ended. So a program that handles my error can already ask the connection whether it is usable.

The answer of the server only counts once its messages are taken. Until then the client can still cancel, and a message can still turn out to be damaged.
"
Class {
	#name : 'GRPCHTTP2StreamingCall',
	#superclass : 'GRPCStreamingCall',
	#instVars : [
		'connection',
		'exchange',
		'request',
		'deadline',
		'closeAtEnd',
		'lock',
		'controlFrames',
		'reader',
		'writer',
		'isReading',
		'isWriting',
		'isEnded',
		'isCancelled',
		'isBroken',
		'isSettled',
		'failure'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'constants' }
GRPCHTTP2StreamingCall class >> millisecondsToFinish [
	"How long the reader and the writer may take to finish their frame"

	^ 500
]

{ #category : 'instance creation' }
GRPCHTTP2StreamingCall class >> startOn: aGRPCHTTP2Connection exchange: aGRPCHTTP2StreamExchange request: aGRPCRequest deadline: aGRPCDeadline closeAtEnd: aBoolean [

	^ self new
		  setConnection: aGRPCHTTP2Connection
		  exchange: aGRPCHTTP2StreamExchange
		  request: aGRPCRequest
		  deadline: aGRPCDeadline
		  closeAtEnd: aBoolean;
		  start;
		  yourself
]

{ #category : 'processes' }
GRPCHTTP2StreamingCall >> breakConnectionWith: anError [
	"When the client has closed the connection, all that fails afterwards comes from that."

	| reason |
	reason := connection isClosed
		          ifTrue: [ GRPCTransportError new messageText: connection closedText ]
		          ifFalse: [ self unsignalledCopyOf: anError ].
	lock critical: [ self breakWithError: reason ]
]

{ #category : 'processes' }
GRPCHTTP2StreamingCall >> breakWhenFailing: aBlock [
	"An error that nobody foresaw must not stop a process in silence while the client waits."

	[
		aBlock
			on: GRPCTransportError , GRPCProtocolError
			do: [ :error | self breakConnectionWith: error ] ]
		on: Error
		do: [ :error |
				self breakConnectionWith: (GRPCTransportError new messageText: ('The call {1} failed: {2}' format: {
								  request path.
								  error description })) ]
]

{ #category : 'ending - private' }
GRPCHTTP2StreamingCall >> breakWithError: anError [
	"The connection cannot go on."

	isBroken := true.
	self endWithError: anError
]

{ #category : 'ending' }
GRPCHTTP2StreamingCall >> cancel [
	"After the call has failed, or has told its status, there is nothing left to cancel."

	lock critical: [
			(failure isNotNil or: [ isCancelled or: [ self hasStatus ] ]) ifFalse: [
					isCancelled := true.
					exchange dropMessages.
					self end ] ].
	self waitUntilSettled
]

{ #category : 'receiving' }
GRPCHTTP2StreamingCall >> decompress: aGRPCMessageFrame [
	"Without the lock, for it can take a while. Answers nil when the client has cancelled the call meanwhile."

	[ ^ (self messageDecoder decode: aGRPCMessageFrame) payload ]
		on: GRPCProtocolError
		do: [ :error | lock critical: [ self refuseMessagesWith: (self unsignalledCopyOf: error) ] ].
	self waitUntilSettled.
	self signalFailure.
	^ nil
]

{ #category : 'ending - private' }
GRPCHTTP2StreamingCall >> end [
	"The writer still tells the server, when it does not know yet."

	isEnded ifTrue: [ ^ self ].
	isEnded := true.
	isBroken ifFalse: [ connection abandonStream ]
]

{ #category : 'ending - private' }
GRPCHTTP2StreamingCall >> endIfAnswered [

	isEnded ifTrue: [ ^ self ].
	exchange isReset ifTrue: [ ^ self endWithReset ].
	exchange isAnswered ifTrue: [ self end ]
]

{ #category : 'sending' }
GRPCHTTP2StreamingCall >> endSending [

	lock critical: [ exchange endRequest ]
]

{ #category : 'ending - private' }
GRPCHTTP2StreamingCall >> endWithError: anError [
	"The first end that comes decides."

	isEnded ifTrue: [ ^ self ].
	failure := anError.
	self end
]

{ #category : 'ending - private' }
GRPCHTTP2StreamingCall >> endWithReset [
	"A server that counts the deadline too can cancel the call just before the keeper does."

	(exchange isCancelledByServer and: [ deadline isNearlyOver ])
		ifTrue: [ self expire ]
		ifFalse: [ self endWithError: exchange resetError ]
]

{ #category : 'ending - private' }
GRPCHTTP2StreamingCall >> expire [
	"The client said that the answer has no use after the deadline, so what it has not taken has none either."

	isEnded ifTrue: [ ^ self ].
	exchange dropMessages.
	self breakWithError: deadline exceededError
]

{ #category : 'testing' }
GRPCHTTP2StreamingCall >> hasFailedForGood [
	"Whether the client has taken the messages that came before the error"

	^ lock critical: [ isSettled and: [ failure isNotNil and: [ self hasMessage not ] ] ]
]

{ #category : 'processes' }
GRPCHTTP2StreamingCall >> hasFramesToWrite [

	^ controlFrames isNotEmpty or: [ isEnded not and: [ connection hasDataToSend ] ]
]

{ #category : 'testing' }
GRPCHTTP2StreamingCall >> hasMessage [
	"Whether a whole message is here to take. Can find out that a message is wrong."

	[ exchange assembleMessage ]
		on: GRPCProtocolError
		do: [ :error |
				self refuseMessagesWith: (self unsignalledCopyOf: error).
				^ false ].
	isEnded ifFalse: [ connection sendStreamCredit ].
	^ exchange hasMessage
]

{ #category : 'testing' }
GRPCHTTP2StreamingCall >> hasStatus [
	"Whether the client may know the status. A message that was cut does not go with OK."

	isSettled ifFalse: [ ^ false ].
	self hasMessage ifTrue: [ ^ false ].
	(failure isNil and: [ isCancelled not and: [ exchange hasPartOfMessage and: [ exchange status isOk ] ] ]) ifTrue: [
			self refuseMessagesWith: (GRPCProtocolError new
					 messageText: 'The server ended the call with OK in the middle of a message';
					 yourself) ].
	^ failure isNil
]

{ #category : 'testing' }
GRPCHTTP2StreamingCall >> hasStatusOrFailure [
	"Whether nothing is left to receive"

	^ isSettled and: [ self hasMessage not and: [ self hasStatus or: [ failure isNotNil ] ] ]
]

{ #category : 'accessing' }
GRPCHTTP2StreamingCall >> initialMetadata [

	lock
		critical: [ exchange hasResponseHeaders ifTrue: [ ^ exchange initialMetadata ] ]
		when: [ exchange hasResponseHeaders or: [ isSettled ] ].
	self signalFailure.
	^ GRPCMetadata new
]

{ #category : 'initialization' }
GRPCHTTP2StreamingCall >> initialize [

	super initialize.
	lock := GRPCHTTP2StateLock new.
	isReading := isWriting := true.
	isEnded := isCancelled := isBroken := isSettled := false
]

{ #category : 'processes' }
GRPCHTTP2StreamingCall >> keepUntilEnd [

	[
		lock
			critical: [ ]
			when: [ isEnded ]
			within: deadline remainingMilliseconds
			ifTimedOut: [ self expire ].
		connection stopWaiting.
		lock
			critical: [ ]
			when: [ isBroken or: [ (isReading or: [ isWriting ]) not ] ]
			within: self millisecondsToFinish
			ifTimedOut: [ isBroken := true ] ] ensure: [ self settle ]
]

{ #category : 'processes' }
GRPCHTTP2StreamingCall >> mayRead [
	"Waits while many answers to the server are still to write."

	^ lock critical: [ isEnded not ] when: [ isEnded or: [ controlFrames isFull not ] ]
]

{ #category : 'receiving' }
GRPCHTTP2StreamingCall >> messageDecoder [

	^ GRPCMessageDecoder
		  encoding: (exchange initialMetadata valueAt: 'grpc-encoding' ifAbsent: [ 'identity' ])
		  maximumSize: request maxDecompressedSize
]

{ #category : 'processes' }
GRPCHTTP2StreamingCall >> millisecondsToFinish [

	^ deadline remainingMilliseconds
		  ifNil: [ self class millisecondsToFinish ]
		  ifNotNil: [ :remaining | remaining min: self class millisecondsToFinish ]
]

{ #category : 'initialization' }
GRPCHTTP2StreamingCall >> newProcess: aBlock named: aString [

	^ aBlock newProcess
		  name: ('gRPC {1} of {2}' format: {
						   aString.
						   request path });
		  priority: (Processor activePriority + 1 min: Processor highIOPriority);
		  yourself
]

{ #category : 'processes' }
GRPCHTTP2StreamingCall >> nextFramesToWrite [
	"What answers the server goes first. Answers nothing when I have ended and the reader has left, for the last frame it reads can still ask for an answer. Without it the server could lack the credit for the next call."

	^ lock
		  critical: [
				  controlFrames isNotEmpty
					  ifTrue: [ controlFrames removeAll ]
					  ifFalse: [
							  isEnded
								  ifTrue: [ #(  ) ]
								  ifFalse: [ { connection nextStreamDataFrame } ] ] ]
		  when: [ self hasFramesToWrite or: [ isEnded and: [ isReading not ] ] ]
]

{ #category : 'processes' }
GRPCHTTP2StreamingCall >> readFrames [
	"Stops between two frames, so that the connection can go on without me."

	[
		self breakWhenFailing: [
				[ self mayRead ] whileTrue: [
						connection isReadyToRead
							ifTrue: [ self receiveFrame: connection readFrame ]
							ifFalse: [ connection waitToReadAtMost: 1000 ] ] ] ] ensure: [ lock critical: [ isReading := false ] ]
]

{ #category : 'receiving' }
GRPCHTTP2StreamingCall >> receive [

	| frame |
	frame := lock
		         critical: [ self hasMessage ifTrue: [ exchange removeMessageFrame ] ]
		         when: [ self hasMessage or: [ self hasStatusOrFailure ] ].
	frame ifNil: [
			self signalFailure.
			^ nil ].
	frame isCompressed ifFalse: [ ^ frame payload ].
	^ self decompress: frame
]

{ #category : 'processes' }
GRPCHTTP2StreamingCall >> receiveFrame: aGRPCHTTP2Frame [

	lock critical: [
			aGRPCHTTP2Frame receivedBy: connection.
			self endIfAnswered ]
]

{ #category : 'ending - private' }
GRPCHTTP2StreamingCall >> refuseMessagesWith: anError [
	"A message of the server is wrong, so those behind it have no use either. That also counts when the server has answered, for the client does not know the status yet. A failure that came before stays the one the client learns."

	exchange dropMessages.
	(failure isNotNil or: [ isCancelled ]) ifTrue: [ ^ self ].
	failure := anError.
	self end
]

{ #category : 'accessing' }
GRPCHTTP2StreamingCall >> resolvedStatus [

	^ isCancelled
		  ifTrue: [ GRPCStatus code: 1 message: 'The client cancelled the call' details: nil ]
		  ifFalse: [ exchange status ]
]

{ #category : 'sending' }
GRPCHTTP2StreamingCall >> send: aByteArray [

	| message |
	(aByteArray isKindOf: ByteArray) ifFalse: [ GRPCProtocolError signal: 'gRPC messages must be ByteArrays' ].
	message := self startMessage: aByteArray.
	(message isNotNil and: [ self waitUntilWritten: message ]) ifTrue: [ ^ true ].
	(lock critical: [ isEnded ]) ifFalse: [ GRPCProtocolError signal: 'The client sends a message after it said that none follows' ].
	self waitUntilSettled.
	self signalFailure.
	^ false
]

{ #category : 'initialization' }
GRPCHTTP2StreamingCall >> setConnection: aGRPCHTTP2Connection exchange: aGRPCHTTP2StreamExchange request: aGRPCRequest deadline: aGRPCDeadline closeAtEnd: aBoolean [

	connection := aGRPCHTTP2Connection.
	exchange := aGRPCHTTP2StreamExchange.
	request := aGRPCRequest.
	deadline := aGRPCDeadline.
	closeAtEnd := aBoolean
]

{ #category : 'processes' }
GRPCHTTP2StreamingCall >> settle [
	"The two processes go first, for they use the buffers of the connection."

	reader terminate.
	writer terminate.
	(isBroken or: [ closeAtEnd ]) ifTrue: [ connection close ].
	lock critical: [
			connection endStreaming.
			isSettled := true ]
]

{ #category : 'ending - private' }
GRPCHTTP2StreamingCall >> signalFailure [
	"A new error each time, so that each process that asks can handle its own."

	failure ifNotNil: [ (self unsignalledCopyOf: failure) signal ]
]

{ #category : 'initialization' }
GRPCHTTP2StreamingCall >> start [

	controlFrames := connection beginStreamingWithLock: lock.
	reader := self newProcess: [ self readFrames ] named: 'reader'.
	writer := self newProcess: [ self writeFrames ] named: 'writer'.
	reader resume.
	writer resume.
	(self newProcess: [ self keepUntilEnd ] named: 'keeper') resume
]

{ #category : 'sending' }
GRPCHTTP2StreamingCall >> startMessage: aByteArray [
	"Waits until the message of another process is written. Answers nil when this one can no longer be sent."

	^ lock
		  critical: [ self takesMessages ifTrue: [ exchange startMessage: aByteArray ] ]
		  when: [ self takesMessages not or: [ exchange isSending not ] ]
]

{ #category : 'accessing' }
GRPCHTTP2StreamingCall >> status [

	lock critical: [ self hasStatus ifTrue: [ ^ self resolvedStatus ] ].
	self hasFailedForGood ifTrue: [ self signalFailure ].
	^ nil
]

{ #category : 'testing' }
GRPCHTTP2StreamingCall >> takesMessages [

	^ (isEnded or: [ exchange isEndRequested ]) not
]

{ #category : 'accessing' }
GRPCHTTP2StreamingCall >> trailingMetadata [

	lock critical: [
			self hasStatus ifTrue: [
					^ isCancelled
						  ifTrue: [ GRPCMetadata new ]
						  ifFalse: [ exchange trailingMetadata ] ] ].
	self hasFailedForGood ifTrue: [ self signalFailure ].
	^ nil
]

{ #category : 'ending - private' }
GRPCHTTP2StreamingCall >> unsignalledCopyOf: anError [

	^ anError class new messageText: anError messageText
]

{ #category : 'ending - private' }
GRPCHTTP2StreamingCall >> waitUntilSettled [

	lock critical: [ ] when: [ isSettled ]
]

{ #category : 'sending' }
GRPCHTTP2StreamingCall >> waitUntilWritten: aReadStream [
	"Answers false when the call ends first."

	^ lock critical: [ (exchange isSending: aReadStream) not ] when: [ isEnded or: [ (exchange isSending: aReadStream) not ] ]
]

{ #category : 'processes' }
GRPCHTTP2StreamingCall >> writeFrames [
	"When the write fails, the reader may still find out why: the server can have said it before it closed the connection."

	[
		self breakWhenFailing: [
				[
					| frames |
					[ (frames := self nextFramesToWrite) isEmpty ] whileFalse: [
							connection writeFrames: frames.
							lock critical: [ exchange noteWritten ] ] ]
					on: Error
					do: [ :error |
							lock
								critical: [ ]
								when: [ isEnded or: [ isReading not ] ]
								within: self class millisecondsToFinish
								ifTimedOut: [ ].
							error pass ] ] ] ensure: [ lock critical: [ isWriting := false ] ]
]
