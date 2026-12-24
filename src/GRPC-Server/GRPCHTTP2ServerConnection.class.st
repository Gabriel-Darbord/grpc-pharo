"
I am the server side of one HTTP/2 connection (RFC 9113). I run the calls of one client, many at the same time.

	connection := GRPCHTTP2ServerConnection server: aGRPCServer stream: (ZdcSocketStream on: acceptedSocket).
	connection start.
	connection stop

I have two processes. One reads frames and hands them out. The other writes, and takes turns between the streams, so that a large answer does not hold up the small ones. Each call has a process of its own, which the server runs.

What a client does wrong ends its stream with RST_STREAM, or ends me with GOAWAY, with the error that the RFC names. Nothing of it reaches the other connections.

- I give the client no more than the limits of the server allow, and I read no more frames while it does not read my answers.
- drain lets the running calls finish, takes no other, and then closes me.
- stop ends everything at once.

All that changes in me and in my streams changes while my mutex is held, and nothing waits while it holds it.
"
Class {
	#name : 'GRPCHTTP2ServerConnection',
	#superclass : 'Object',
	#instVars : [
		'server',
		'limits',
		'frames',
		'mutex',
		'streams',
		'closedStreams',
		'runningCallCount',
		'lastStreamId',
		'sendWindow',
		'receiveWindow',
		'peerInitialWindowSize',
		'controlFrames',
		'readyStreams',
		'waitingStreams',
		'resets',
		'work',
		'isWriterIdle',
		'room',
		'isReaderWaiting',
		'writerDone',
		'reader',
		'writer',
		'openedAt',
		'lastReadAt',
		'frameStartedAt',
		'pingedAt',
		'isStarted',
		'isDraining',
		'lastAcceptedStreamId',
		'isClosing',
		'isBroken',
		'lastCallAt'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'constants' }
GRPCHTTP2ServerConnection class >> bytesPerBatch [
	"How much DATA is written before the frames that wait are looked at again, so that an answer to PING does not wait long"

	^ 65536
]

{ #category : 'constants' }
GRPCHTTP2ServerConnection class >> drainPingPayload [
	"Tells the PING that comes with a GOAWAY from the one that asks whether the client is there"

	^ 1
]

{ #category : 'instance creation' }
GRPCHTTP2ServerConnection class >> server: aGRPCServer stream: aStream [

	^ self new setServer: aGRPCServer stream: aStream
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> abortStreams [
	"Send me with the lock held."

	| aborted |
	aborted := streams values.
	aborted do: [ :each | each abort ].
	streams removeAll.
	aborted do: [ :each | self noteIfOver: each ]
]

{ #category : 'writing' }
GRPCHTTP2ServerConnection >> addStreamFramesTo: aCollection [
	"Each stream gives one frame of DATA in its turn."

	| budget |
	budget := self class bytesPerBatch.
	[ budget > 0 and: [ readyStreams isNotEmpty ] ] whileTrue: [
			| size stream |
			stream := readyStreams removeFirst.
			size := stream writeOn: aCollection atMost: (sendWindow available min: GRPCHTTP2FrameWriter defaultMaxFrameSize).
			sendWindow spend: size.
			"Frames without DATA cost something too."
			budget := budget - size - 100.
			self requeue: stream ]
]

{ #category : 'private' }
GRPCHTTP2ServerConnection >> applySetting: number value: value [
	"RFC 9113, 6.5.2. The table of headers belongs to the process that writes, see GRPCHTTP2AppliedSettings. My frames are never larger than the smallest size a client can set."

	(number = 2 and: [ value > 1 ]) ifTrue: [ self signalProtocolError: 'SETTINGS_ENABLE_PUSH is 0 or 1' ].
	number = 4 ifTrue: [ self peerInitialWindowSize: value ].
	(number = 5 and: [ (value between: GRPCHTTP2FrameWriter defaultMaxFrameSize and: 16rFFFFFF) not ]) ifTrue: [
		self signalProtocolError: 'SETTINGS_MAX_FRAME_SIZE is out of bounds' ]
]

{ #category : 'limits' }
GRPCHTTP2ServerConnection >> checkTimeAt: now [
	"The server sends me this every second."

	(self hasStalledAt: now) ifTrue: [ ^ self stopSoon ].
	self critical: [
			self resetUnreadStreamsAt: now.
			self pingQuietClientAt: now.
			(self hasCalls not and: [ now - lastCallAt > (limits idleSeconds * 1000) ]) ifTrue: [ self startDraining ] ]
]

{ #category : 'accessing' }
GRPCHTTP2ServerConnection >> clientCertificate [
	"Without TLS nobody says who calls. See my subclass."

	^ nil
]

{ #category : 'locking' }
GRPCHTTP2ServerConnection >> critical: aBlock [
	"Nothing in the block may wait."

	^ mutex critical: aBlock
]

{ #category : 'processes' }
GRPCHTTP2ServerConnection >> disconnect [
	"Leaves no process and no socket."

	self critical: [
			isBroken := true.
			self abortStreams ].
	writer ifNotNil: [ writer terminate ].
	frames close.
	server noteClosed: self
]

{ #category : 'stopping' }
GRPCHTTP2ServerConnection >> drain [
	"Lets the running calls finish, then closes. The first GOAWAY names no last stream, for the client may just have opened one. The answer to PING tells that it has read the GOAWAY (RFC 9113, 6.8)."

	self critical: [ self startDraining ]
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> endHandlerOf: aGRPCHTTP2ServerStream [
	"Terminates the process, which runs its ensure: blocks. A process of a higher priority does it: once it has had the lock, the handler cannot be in the middle of a change to me. Send me with the lock held."

	aGRPCHTTP2ServerStream isHandlerDone ifTrue: [ ^ self ].
	[
		self critical: [ ].
		aGRPCHTTP2ServerStream process terminate.
		self noteHandlerDone: aGRPCHTTP2ServerStream ] forkAt: self priority named: 'gRPC server end of call'
]

{ #category : 'private' }
GRPCHTTP2ServerConnection >> endingOnErrorDuring: aBlock [
	"The network can fail at any time, which is nobody's fault. An error that I do not expect is told to the server, and ends this connection only."

	[
		[
			aBlock
				on: GRPCHTTP2ConnectionError
				do: [ :error | self sendGoAway: error code text: error messageText ] ]
			on: GRPCTransportError , NetworkError , SocketError
			do: [ isBroken := true ] ]
		on: Error
		do: [ :error |
				server handleError: error of: self.
				self sendGoAway: GRPCHTTP2ErrorCode internalError text: 'Internal error' ]
]

{ #category : 'private' }
GRPCHTTP2ServerConnection >> finishWriting [
	"Lets the last frames go out, for a short time. Then waits for the client to close: a socket that is closed with bytes still to read makes the client lose what it has not read yet."

	self critical: [
			isClosing := true.
			self wakeWriter ].
	writerDone waitTimeoutMilliseconds: 2000.
	isBroken ifFalse: [ frames discardInputFor: 1000 ]
]

{ #category : 'testing' }
GRPCHTTP2ServerConnection >> hasCalls [
	"Whether a call runs, or has an answer to write"

	^ streams isNotEmpty or: [ runningCallCount > 0 ]
]

{ #category : 'testing' }
GRPCHTTP2ServerConnection >> hasStalledAt: now [
	"Whether the client takes too long, to say hello, to send the rest of a frame, or to answer a PING"

	| frameStart ping |
	isStarted ifFalse: [ ^ now - openedAt > (limits handshakeSeconds * 1000) ].
	frameStart := frameStartedAt.
	ping := pingedAt.
	^ (frameStart isNotNil and: [ now - frameStart > (limits transferSeconds * 1000) ]) or: [
		  ping isNotNil and: [ now - ping > (limits keepAliveAnswerSeconds * 1000) ] ]
]

{ #category : 'initialization' }
GRPCHTTP2ServerConnection >> initialize [

	super initialize.
	mutex := Mutex new.
	streams := Dictionary new.
	closedStreams := GRPCHTTP2ClosedStreams new.
	runningCallCount := lastStreamId := 0.
	sendWindow := GRPCHTTP2FlowWindow new.
	receiveWindow := GRPCHTTP2ReceiveWindow new.
	peerInitialWindowSize := GRPCHTTP2FlowWindow defaultSize.
	controlFrames := OrderedCollection new.
	readyStreams := OrderedCollection new.
	waitingStreams := OrderedCollection new.
	work := Semaphore new.
	room := Semaphore new.
	writerDone := Semaphore new.
	isWriterIdle := isReaderWaiting := isStarted := isDraining := isClosing := isBroken := false.
	openedAt := lastReadAt := lastCallAt := GRPCServerTimer now
]

{ #category : 'testing' }
GRPCHTTP2ServerConnection >> isIdle: streamId [
	"Whether the client has not opened this stream yet. The even ones would be mine, and I open none."

	^ streamId even or: [ streamId > lastStreamId ]
]

{ #category : 'testing' }
GRPCHTTP2ServerConnection >> isOver [
	"Whether there is nothing more to read"

	^ isBroken or: [ lastAcceptedStreamId isNotNil and: [ self hasCalls not ] ]
]

{ #category : 'accessing' }
GRPCHTTP2ServerConnection >> limits [

	^ limits
]

{ #category : 'writing' }
GRPCHTTP2ServerConnection >> nextBatch [
	"Waits for something to write. Answers nil when nothing more comes."

	[
		self critical: [
				| batch |
				batch := self takeFrames.
				batch ifNotEmpty: [ ^ batch ].
				isClosing ifTrue: [ ^ nil ].
				isWriterIdle := true ].
		work wait ] repeat
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> noteAnswered: aGRPCHTTP2ServerStream on: aCollection [
	"The last frame of the answer is on its way. A client that still sends is told that nobody needs it (RFC 9113, 8.1)."

	| streamId |
	streamId := aGRPCHTTP2ServerStream streamId.
	aGRPCHTTP2ServerStream isRequestEnded ifFalse: [
		aCollection add: (GRPCHTTP2RstStreamFrame streamId: streamId errorCode: GRPCHTTP2ErrorCode noError) ].
	self removeStream: streamId ignoring: aGRPCHTTP2ServerStream isRequestEnded not
]

{ #category : 'processes' }
GRPCHTTP2ServerConnection >> noteBroken [
	"The client is gone."

	isBroken := true
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> noteHandlerDone: aGRPCHTTP2ServerStream [
	"Comes from the process of the handler and from the one that ends it, and counts once."

	self critical: [
			aGRPCHTTP2ServerStream isHandlerDone ifTrue: [ ^ self ].
			aGRPCHTTP2ServerStream isHandlerDone: true.
			runningCallCount := runningCallCount - 1.
			self
				noteIfOver: aGRPCHTTP2ServerStream;
				noteProgress ].
	server noteHandlerDone
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> noteIfOver: aGRPCHTTP2ServerStream [
	"The handler ends and the stream goes in any order. After the second of them, the server has room for another call. Send me with the lock held."

	(aGRPCHTTP2ServerStream isHandlerDone and: [ (streams includesKey: aGRPCHTTP2ServerStream streamId) not ]) ifTrue: [
		server noteCallOver ]
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> noteProgress [
	"A call has ended, or is answered. When no other is left, the process that reads may have to close me."

	lastCallAt := GRPCServerTimer now.
	self isOver ifTrue: [ frames stopWaiting ]
]

{ #category : 'private' }
GRPCHTTP2ServerConnection >> open [
	"Each side starts with its SETTINGS (RFC 9113, 3.4)."

	| frame |
	self writeFrame: self settingsFrame.
	frames readConnectionPreface.
	frame := frames nextFrame ifNil: [ ^ self noteBroken ].
	(frame isServerPreface and: [ frame isGoAway not ]) ifFalse: [
		self signalProtocolError: 'The client did not start with SETTINGS' ].
	self critical: [ frame receivedBy: self ].
	lastReadAt := lastCallAt := GRPCServerTimer now.
	isStarted := true
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> openStream: aGRPCHTTP2HeadersFrame [

	| request streamId |
	streamId := aGRPCHTTP2HeadersFrame streamId.
	self registerStream: streamId.
	(self refusesStream: streamId) ifTrue: [ ^ self refuseStream: streamId ].
	request := GRPCHTTP2RequestHeaders streamId: streamId headers: aGRPCHTTP2HeadersFrame headers.
	self
		startStream: (GRPCHTTP2ServerStream
				 connection: self
				 streamId: streamId
				 request: request
				 sendWindowSize: peerInitialWindowSize)
		ended: aGRPCHTTP2HeadersFrame endStream
]

{ #category : 'private' }
GRPCHTTP2ServerConnection >> peerInitialWindowSize: anInteger [
	"The change also applies to the open streams, and can put a window below zero (RFC 9113, 6.9.2)."

	anInteger > GRPCHTTP2FlowWindow maximumSize ifTrue: [ self signalFlowControlError: 'SETTINGS_INITIAL_WINDOW_SIZE is too large' ].
	streams do: [ :each |
			[ each sendWindow extendBy: anInteger - peerInitialWindowSize ]
				on: GRPCProtocolError
				do: [ self signalFlowControlError: 'SETTINGS_INITIAL_WINDOW_SIZE makes a window too large' ].
			each hasFramesToWrite ifTrue: [ self schedule: each ] ].
	peerInitialWindowSize := anInteger
]

{ #category : 'limits' }
GRPCHTTP2ServerConnection >> pingQuietClientAt: now [

	(pingedAt isNotNil or: [ now - lastReadAt <= (limits keepAliveSeconds * 1000) ]) ifTrue: [ ^ self ].
	pingedAt := now.
	self writeFrame: (GRPCHTTP2PingFrame ack: false payload1: 0 payload2: 0)
]

{ #category : 'private' }
GRPCHTTP2ServerConnection >> prepare [
	"What comes before HTTP/2. Answers whether to go on."

	^ true
]

{ #category : 'accessing' }
GRPCHTTP2ServerConnection >> priority [
	"Above the handlers, so that a long one does not hold up the connection"

	^ server handlerPriority + 1
]

{ #category : 'reading' }
GRPCHTTP2ServerConnection >> readNextFrame [

	| frame |
	self
		waitForRoom;
		waitForFrame.
	self isOver ifTrue: [ ^ self ].
	frameStartedAt := GRPCServerTimer now.
	[
		frame := frames nextFrame ifNil: [ ^ self noteBroken ].
		self critical: [ frame receivedBy: self ] ]
		on: GRPCHTTP2StreamError
		do: [ :error | self critical: [ self rejectStream: error ] ].
	frameStartedAt := pingedAt := nil.
	lastReadAt := GRPCServerTimer now
]

{ #category : 'receiving' }
GRPCHTTP2ServerConnection >> receiveData: aGRPCHTTP2DataFrame [
	"The window of the connection is given back at once: what a stream keeps counts for that stream, and does not hold up the others."

	aGRPCHTTP2DataFrame flowControlledSize > receiveWindow available ifTrue: [
		self signalFlowControlError: 'More DATA than the window of the connection allows' ].
	receiveWindow spend: aGRPCHTTP2DataFrame flowControlledSize.
	self sendCredit: receiveWindow takeCredit onStream: 0.
	(aGRPCHTTP2DataFrame payload isEmpty and: [ aGRPCHTTP2DataFrame endStream not ]) ifTrue: [ self spendAllowance ].
	(streams at: aGRPCHTTP2DataFrame streamId ifAbsent: [ ^ self receiveLateData: aGRPCHTTP2DataFrame ]) receiveData:
		aGRPCHTTP2DataFrame
]

{ #category : 'receiving' }
GRPCHTTP2ServerConnection >> receiveGoAway: aGRPCHTTP2GoAwayFrame [
	"The client wants no stream of mine, and I open none. It still waits for its answers, and closes after them."

	
]

{ #category : 'receiving' }
GRPCHTTP2ServerConnection >> receiveHeaders: aGRPCHTTP2HeadersFrame [

	streams at: aGRPCHTTP2HeadersFrame streamId ifPresent: [ :stream | ^ stream receiveTrailers: aGRPCHTTP2HeadersFrame ].
	(self takesHeadersOn: aGRPCHTTP2HeadersFrame streamId) ifTrue: [ self openStream: aGRPCHTTP2HeadersFrame ]
]

{ #category : 'receiving' }
GRPCHTTP2ServerConnection >> receiveLateData: aGRPCHTTP2DataFrame [
	"The stream has ended. When I reset it, the client may not have known yet."

	| streamId |
	streamId := aGRPCHTTP2DataFrame streamId.
	(self isIdle: streamId) ifTrue: [ self signalProtocolError: 'DATA on a stream that is not open' ].
	(closedStreams isIgnored: streamId) ifTrue: [ ^ self ].
	GRPCHTTP2StreamError signalCode: GRPCHTTP2ErrorCode streamClosed onStream: streamId message: 'DATA on a stream that has ended'
]

{ #category : 'receiving' }
GRPCHTTP2ServerConnection >> receiveOversizedHeaders: aGRPCHTTP2OversizedHeadersFrame [
	"Says so in a gRPC status, for a reset would tell the caller nothing."

	| status streamId |
	streamId := aGRPCHTTP2OversizedHeadersFrame streamId.
	(streams includesKey: streamId) ifTrue: [
		GRPCHTTP2StreamError signalCode: GRPCHTTP2ErrorCode enhanceYourCalm onStream: streamId message: 'The trailers are too large' ].
	(self takesHeadersOn: streamId) ifFalse: [ ^ self ].
	self registerStream: streamId.
	self spendAllowance.
	status := GRPCStatus
		          code: 8
		          message:
		          ('The metadata is larger than the {1} bytes that this server accepts' format: { limits maximumHeaderListSize })
		          details: nil.
	self writeFrame:
		(GRPCHTTP2HeadersFrame
			 streamId: streamId
			 headers: GRPCServerCall responseHeaders , status httpTrailerAssociations
			 endStream: true).
	aGRPCHTTP2OversizedHeadersFrame endStream ifFalse: [
		self writeFrame: (GRPCHTTP2RstStreamFrame streamId: streamId errorCode: GRPCHTTP2ErrorCode noError) ].
	closedStreams remember: streamId ignoring: aGRPCHTTP2OversizedHeadersFrame endStream not
]

{ #category : 'receiving' }
GRPCHTTP2ServerConnection >> receivePing: aGRPCHTTP2PingFrame [

	aGRPCHTTP2PingFrame acknowledgment ifFalse: [
		^ self writeFrame: (GRPCHTTP2PingFrame ack: true payload1: aGRPCHTTP2PingFrame payload1 payload2: aGRPCHTTP2PingFrame payload2) ].
	(isDraining and: [ lastAcceptedStreamId isNil and: [ aGRPCHTTP2PingFrame payload2 = self class drainPingPayload ] ]) ifTrue: [
		self refuseNewStreams ]
]

{ #category : 'receiving' }
GRPCHTTP2ServerConnection >> receiveReset: aGRPCHTTP2RstStreamFrame [
	"The caller cancels. One who opens calls only to cancel them runs out of allowance."

	| stream |
	(self isIdle: aGRPCHTTP2RstStreamFrame streamId) ifTrue: [ self signalProtocolError: 'RST_STREAM on a stream that is not open' ].
	stream := streams at: aGRPCHTTP2RstStreamFrame streamId ifAbsent: [ ^ self ].
	self spendAllowance.
	stream abort.
	self removeStream: stream streamId ignoring: false
]

{ #category : 'receiving' }
GRPCHTTP2ServerConnection >> receiveSettings: aGRPCHTTP2SettingsFrame [

	aGRPCHTTP2SettingsFrame acknowledgment ifTrue: [ ^ self ].
	aGRPCHTTP2SettingsFrame settings entriesDo: [ :number :value | self applySetting: number value: value ].
	self writeFrame: (GRPCHTTP2AppliedSettings settings: aGRPCHTTP2SettingsFrame settings)
]

{ #category : 'receiving' }
GRPCHTTP2ServerConnection >> receiveWindowUpdate: aGRPCHTTP2WindowUpdateFrame [

	| increment stream streamId |
	streamId := aGRPCHTTP2WindowUpdateFrame streamId.
	increment := aGRPCHTTP2WindowUpdateFrame increment.
	streamId = 0 ifTrue: [ ^ self widenSendWindowBy: increment ].
	(self isIdle: streamId) ifTrue: [ self signalProtocolError: 'WINDOW_UPDATE on a stream that is not open' ].
	stream := streams at: streamId ifAbsent: [ ^ self ].
	increment = 0 ifTrue: [ stream signalErrorCode: GRPCHTTP2ErrorCode protocolError message: 'A WINDOW_UPDATE that adds nothing' ].
	[ stream sendWindow extendBy: increment ]
		on: GRPCProtocolError
		do: [ stream signalErrorCode: GRPCHTTP2ErrorCode flowControlError message: 'The window of the stream is too large' ].
	stream hasFramesToWrite ifTrue: [
			self
				schedule: stream;
				wakeWriter ]
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> refuseNewStreams [

	lastAcceptedStreamId := lastStreamId.
	self writeFrame: (GRPCHTTP2GoAwayFrame lastStreamId: lastAcceptedStreamId errorCode: GRPCHTTP2ErrorCode noError debugData: #[  ])
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> refuseStream: streamId [
	"The client may try again, since nothing of the call has run (RFC 9113, 8.7)."

	self spendAllowance.
	self resetStream: streamId code: GRPCHTTP2ErrorCode refusedStream
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> refusesStream: streamId [

	lastAcceptedStreamId ifNotNil: [ ^ true ].
	^ (streams size max: runningCallCount) >= limits maximumCallsPerConnection or: [ server hasRoomForCall not ]
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> registerStream: streamId [
	"The numbers only go up (RFC 9113, 5.1.1)."

	lastStreamId := streamId
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> rejectStream: aGRPCHTTP2StreamError [
	"The client has broken a rule on this stream. A stream that it had not opened counts as opened now."

	aGRPCHTTP2StreamError streamId even ifTrue: [ self signalProtocolError: 'A client opens streams with odd numbers' ].
	self registerStream: (lastStreamId max: aGRPCHTTP2StreamError streamId).
	self spendAllowance.
	self resetStream: aGRPCHTTP2StreamError streamId code: aGRPCHTTP2StreamError code
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> removeStream: streamId ignoring: aBoolean [
	"aBoolean says whether frames can still come for it that mean nothing."

	| removed |
	removed := streams removeKey: streamId ifAbsent: [ nil ].
	removed ifNotNil: [ self noteIfOver: removed ].
	closedStreams remember: streamId ignoring: aBoolean.
	self noteProgress
]

{ #category : 'writing' }
GRPCHTTP2ServerConnection >> requeue: aGRPCHTTP2ServerStream [
	"What is left waits for its next turn, or for the client to widen a window."

	aGRPCHTTP2ServerStream hasFramesToWrite ifFalse: [ ^ aGRPCHTTP2ServerStream isQueued: false ].
	(sendWindow available > 0
		 ifTrue: [ readyStreams ]
		 ifFalse: [ waitingStreams ]) addLast: aGRPCHTTP2ServerStream
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> resetStream: streamId code: anInteger [

	streams at: streamId ifPresent: [ :stream | stream abort ].
	self removeStream: streamId ignoring: true.
	self writeFrame: (GRPCHTTP2RstStreamFrame streamId: streamId errorCode: anInteger)
]

{ #category : 'limits' }
GRPCHTTP2ServerConnection >> resetUnreadStreamsAt: now [
	"The answer of a call can be complete, and the client not read it. Nobody waits then but the bytes."

	| unread |
	limits clientWaitSeconds ifNil: [ ^ self ].
	unread := streams values select: [ :each | each isUnreadFor: limits clientWaitSeconds * 1000 at: now ].
	unread do: [ :each | self resetStream: each streamId code: GRPCHTTP2ErrorCode cancel ]
]

{ #category : 'private' }
GRPCHTTP2ServerConnection >> run [

	[
		self prepare ifTrue: [
				writer resume.
				self endingOnErrorDuring: [
						self open.
						[ self isOver ] whileFalse: [ self readNextFrame ] ].
				self finishWriting ] ] ensure: [ self disconnect ]
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> runHandlerOf: aGRPCHTTP2ServerStream [
	"The server turns the errors of a handler into a status. One that still comes here is an error of the library.

	At the end the process takes my priority, for it needs locks that my other processes and the whole server wait for. With its own, it could be kept from giving them back."

	[
		[ server runStream: aGRPCHTTP2ServerStream ]
			on: Error
			do: [ :error |
					server handleError: error of: self.
					self critical: [ self resetStream: aGRPCHTTP2ServerStream streamId code: GRPCHTTP2ErrorCode internalError ] ] ] ensure: [
			Processor activeProcess priority: self priority.
			self noteHandlerDone: aGRPCHTTP2ServerStream ]
]

{ #category : 'writing' }
GRPCHTTP2ServerConnection >> runWriter [
	"Ends when I close, or when the client does not read."

	[
		[ self writeNextBatch ] whileTrue.
		writerDone signal ]
		on: Error
		do: [
				self noteBroken.
				writerDone signal ]
]

{ #category : 'writing' }
GRPCHTTP2ServerConnection >> schedule: aGRPCHTTP2ServerStream [
	"Send me with the lock held."

	aGRPCHTTP2ServerStream isQueued ifTrue: [ ^ self ].
	aGRPCHTTP2ServerStream isQueued: true.
	readyStreams addLast: aGRPCHTTP2ServerStream
]

{ #category : 'writing' }
GRPCHTTP2ServerConnection >> sendCredit: anInteger onStream: streamId [

	anInteger = 0 ifTrue: [ ^ self ].
	self writeFrame: (GRPCHTTP2WindowUpdateFrame streamId: streamId increment: anInteger)
]

{ #category : 'private' }
GRPCHTTP2ServerConnection >> sendGoAway: codeInteger text: aString [
	"The last frame. The text is for the people who look for the reason."

	self critical: [
			self abortStreams.
			self writeFrame: (GRPCHTTP2GoAwayFrame lastStreamId: lastStreamId errorCode: codeInteger debugData: aString utf8Encoded) ]
]

{ #category : 'initialization' }
GRPCHTTP2ServerConnection >> setServer: aGRPCServer stream: aStream [

	server := aGRPCServer.
	limits := aGRPCServer limits.
	resets := GRPCServerAllowance size: limits resetAllowance perSecond: limits resetsPerSecond.
	frames := (GRPCHTTP2ServerFrameStream on: aStream)
		          maximumHeaderListSize: limits maximumHeaderListSize;
		          timeout: limits transferSeconds;
		          yourself
]

{ #category : 'private' }
GRPCHTTP2ServerConnection >> settingsFrame [
	"3 is the number of streams at the same time, and 6 the size of the headers (RFC 9113, 6.5.2)."

	^ GRPCHTTP2SettingsFrame settings: (GRPCHTTP2Settings withAssociations: {
				   (3 -> limits maximumCallsPerConnection).
				   (6 -> limits maximumHeaderListSize) })
]

{ #category : 'private' }
GRPCHTTP2ServerConnection >> signalFlowControlError: aString [

	GRPCHTTP2ConnectionError signalCode: GRPCHTTP2ErrorCode flowControlError message: aString
]

{ #category : 'private' }
GRPCHTTP2ServerConnection >> signalProtocolError: aString [

	GRPCHTTP2ConnectionError signalCode: GRPCHTTP2ErrorCode protocolError message: aString
]

{ #category : 'limits' }
GRPCHTTP2ServerConnection >> spendAllowance [
	"For what costs me more than the client"

	resets spend ifTrue: [ ^ self ].
	GRPCHTTP2ConnectionError signalCode: GRPCHTTP2ErrorCode enhanceYourCalm message: 'Too many streams that come to nothing'
]

{ #category : 'starting' }
GRPCHTTP2ServerConnection >> start [
	"The process that reads starts the one that writes."

	reader := [ self run ] newProcess.
	reader
		priority: self priority;
		name: 'gRPC server connection, reading'.
	writer := [ self runWriter ] newProcess.
	writer
		priority: self priority;
		name: 'gRPC server connection, writing'.
	reader resume
]

{ #category : 'stopping' }
GRPCHTTP2ServerConnection >> startDraining [

	isDraining ifTrue: [ ^ self ].
	isDraining := true.
	pingedAt := GRPCServerTimer now.
	self
		writeFrame:
			(GRPCHTTP2GoAwayFrame lastStreamId: GRPCHTTP2FlowWindow maximumSize errorCode: GRPCHTTP2ErrorCode noError debugData: #[  ]);
		writeFrame: (GRPCHTTP2PingFrame ack: false payload1: 0 payload2: self class drainPingPayload)
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> startStream: aGRPCHTTP2ServerStream ended: aBoolean [

	| process |
	aBoolean ifTrue: [ aGRPCHTTP2ServerStream endRequest ].
	streams at: aGRPCHTTP2ServerStream streamId put: aGRPCHTTP2ServerStream.
	runningCallCount := runningCallCount + 1.
	server noteCallStarted.
	process := [ self runHandlerOf: aGRPCHTTP2ServerStream ] newProcess.
	process
		priority: server handlerPriority;
		name: 'gRPC server call'.
	aGRPCHTTP2ServerStream process: process.
	process resume
]

{ #category : 'stopping' }
GRPCHTTP2ServerConnection >> stop [
	"Ends all calls and closes. Returns once the processes of the connection are gone. A process that has not begun yet when it is terminated runs no ensure: block."

	reader terminate.
	frames isClosed ifFalse: [ self disconnect ]
]

{ #category : 'stopping' }
GRPCHTTP2ServerConnection >> stopSoon [
	"For a process that must not wait"

	[ self stop ] forkAt: self priority named: 'gRPC server end of connection'
]

{ #category : 'writing' }
GRPCHTTP2ServerConnection >> takeFrames [
	"What concerns the connection comes before the answers."

	| batch |
	batch := controlFrames.
	controlFrames := OrderedCollection new.
	isReaderWaiting ifTrue: [
			isReaderWaiting := false.
			room signal ].
	self addStreamFramesTo: batch.
	^ batch
]

{ #category : 'calls' }
GRPCHTTP2ServerConnection >> takesHeadersOn: streamId [
	"Whether they open a stream. Those of a stream that I reset mean nothing."

	streamId even ifTrue: [ self signalProtocolError: 'A client opens streams with odd numbers' ].
	streamId > lastStreamId ifTrue: [ ^ true ].
	(closedStreams isIgnored: streamId) ifTrue: [ ^ false ].
	(closedStreams includes: streamId) ifTrue: [
		GRPCHTTP2ConnectionError signalCode: GRPCHTTP2ErrorCode streamClosed message: 'HEADERS on a stream that has ended' ].
	self signalProtocolError: 'The number of a new stream must be larger than those before it'
]

{ #category : 'reading' }
GRPCHTTP2ServerConnection >> waitForFrame [

	[ self isOver or: [ frames isReadyToRead ] ] whileFalse: [ frames waitToReadAtMost: 1000 ]
]

{ #category : 'reading' }
GRPCHTTP2ServerConnection >> waitForRoom [
	"A client that sends PING and reads no answer waits for itself."

	[ isBroken ] whileFalse: [
			self critical: [
					controlFrames size < limits maximumWaitingFrames ifTrue: [ ^ self ].
					isReaderWaiting := true ].
			room waitTimeoutMilliseconds: 1000 ]
]

{ #category : 'writing' }
GRPCHTTP2ServerConnection >> wakeWriter [
	"Send me with the lock held."

	isWriterIdle ifFalse: [ ^ self ].
	isWriterIdle := false.
	work signal
]

{ #category : 'receiving' }
GRPCHTTP2ServerConnection >> widenSendWindowBy: anInteger [

	anInteger = 0 ifTrue: [ self signalProtocolError: 'A WINDOW_UPDATE that adds nothing' ].
	[ sendWindow extendBy: anInteger ]
		on: GRPCProtocolError
		do: [ self signalFlowControlError: 'The window of the connection is too large' ].
	readyStreams addAll: waitingStreams.
	waitingStreams removeAll.
	self wakeWriter
]

{ #category : 'writing' }
GRPCHTTP2ServerConnection >> writeFrame: aGRPCHTTP2Frame [
	"Leaves it to the process that writes. It goes out before the answers of the calls."

	self critical: [
			controlFrames add: aGRPCHTTP2Frame.
			self wakeWriter ]
]

{ #category : 'writing' }
GRPCHTTP2ServerConnection >> writeNextBatch [
	"Answers whether to go on."

	| batch |
	batch := self nextBatch ifNil: [ ^ false ].
	batch do: [ :each | frames writeFrame: each ].
	frames flush.
	^ true
]
