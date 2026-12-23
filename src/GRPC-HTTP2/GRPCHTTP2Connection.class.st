"
I am the client side of one HTTP/2 connection. I run calls one after the other, never two at the same time. A call is unary, or a stream that stays open.

While a request is sent I keep to the credit of the server, for the stream and for the connection. When it is used up I read frames until the server gives more. While a response is read I give the credit back, so that the server can go on.

After a call I am either usable or closed:

- An answer, a gRPC status that is not OK, and a reset of the stream leave me usable. So does an answer that came whole and whose message is wrong, such as one that grows too large once it is decompressed.
- A stream that is cancelled leaves me usable too, unless the server does not read what I still have to say to it.
- Any other error, a deadline, and the end of the process close me, for a frame may be cut in the middle.
- After a GOAWAY I finish the call the server still accepts, and take no new one.

GRPCHTTP2Transport makes one of me for each call. To run several calls on one connection:

	endpoint := GRPCEndpoint fromString: 'http://127.0.0.1:4317'.
	connection := GRPCHTTP2Transport new connectTo: endpoint.
	[ responses := requests collect: [ :each |
		  connection executeUnaryRequest: each defaultMetadata: GRPCMetadata new userAgent: nil ]
	] ensure: [ connection close ]

A unary call runs in the process that makes it. A stream has processes of its own, and GRPCHTTP2StreamingCall holds a lock when it sends me something that changes me.
"
Class {
	#name : 'GRPCHTTP2Connection',
	#superclass : 'Object',
	#instVars : [
		'endpoint',
		'nextStreamId',
		'exchange',
		'goAwayFrame',
		'sendWindow',
		'receiveWindow',
		'peerInitialWindowSize',
		'defaultTimeoutSeconds',
		'frames',
		'controlFrames',
		'isStreaming',
		'abandonedStreamIds'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2Connection class >> endpoint: aGRPCEndpoint stream: aStream [

	^ self new
		  endpoint: aGRPCEndpoint;
		  stream: aStream;
		  yourself
]

{ #category : 'private' }
GRPCHTTP2Connection >> abandonStream [
	"The server learns that the client is no longer interested. What it has already sent can still arrive."

	self stopStream.
	exchange isFinished ifFalse: [ abandonedStreamIds add: exchange streamId ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> applyPeerSettings: aGRPCHTTP2Settings [
	"One after the other. A table of headers that becomes small and then large again has lost its entries on the way."

	aGRPCHTTP2Settings entriesDo: [ :number :value |
		number = 1 ifTrue: [ frames headerTableSizeSetting: value ].
		number = 4 ifTrue: [ self peerInitialWindowSize: value ].
		number = 5 ifTrue: [ self peerMaxFrameSize: value ] ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> awaitServerSettings [
	"A server that takes no connection can send GOAWAY instead."

	| frame |
	frame := self readNextFrame.
	frame isServerPreface ifFalse: [
		GRPCProtocolError signal: ('The server at {1} did not start with its SETTINGS' format: { endpoint authority }) ].
	frame receivedBy: self
]

{ #category : 'streaming' }
GRPCHTTP2Connection >> beginStreamingWithLock: aGRPCHTTP2StateLock [
	"From now on a process writes, and another one reads. Answers the queue in which I leave my control frames for the first."

	isStreaming := true.
	^ controlFrames := GRPCHTTP2FrameQueue lock: aGRPCHTTP2StateLock
]

{ #category : 'initialization' }
GRPCHTTP2Connection >> close [

	frames close
]

{ #category : 'private' }
GRPCHTTP2Connection >> closedText [

	^ 'The connection to {1} is closed' format: { endpoint authority }
]

{ #category : 'private' }
GRPCHTTP2Connection >> closingOnFailureDuring: aBlock [
	"The handler of the caller runs before the stack unwinds, and can already ask whether I am usable. So an error closes me on its way there. A deadline and the end of the process signal no error, and close me when they unwind."

	^ [
		  aBlock
			  on: Error
			  do: [ :error |
				  self close.
				  error pass ] ] ifCurtailed: [ self close ]
]

{ #category : 'accessing' }
GRPCHTTP2Connection >> defaultTimeoutSeconds: anInteger [
	"How long to wait for the server each time, in a call without a deadline"

	defaultTimeoutSeconds := anInteger
]

{ #category : 'streaming' }
GRPCHTTP2Connection >> endStreaming [

	controlFrames := frames.
	isStreaming := false
]

{ #category : 'accessing' }
GRPCHTTP2Connection >> endpoint: aGRPCEndpoint [

	endpoint := aGRPCEndpoint
]

{ #category : 'private' }
GRPCHTTP2Connection >> ensureStarted [

	self hasStarted ifTrue: [ ^ self ].
	frames writeConnectionPreface.
	self writeInitialSettings.
	self awaitServerSettings
]

{ #category : 'private' }
GRPCHTTP2Connection >> ensureUsable [

	frames isClosed ifTrue: [ GRPCTransportError signal: self closedText ].
	isStreaming ifTrue: [
		GRPCTransportError signal: ('The connection to {1} runs a stream, and takes one call at a time' format: { endpoint authority }) ].
	goAwayFrame ifNotNil: [
			GRPCTransportError signal: ('The connection to {1} takes no new call, the server sent {2}' format: {
						 endpoint authority.
						 goAwayFrame description }) ]
]

{ #category : 'executing' }
GRPCHTTP2Connection >> executeUnaryRequest: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [

	^ aGRPCRequest valueWithinDeadline: [
			  | finished |
			  finished := self
				              startCall: aGRPCRequest
				              during: [ self runRequest: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil ].
			  finished response ]
]

{ #category : 'testing' }
GRPCHTTP2Connection >> hasDataToSend [
	"Whether the call has something to write that both windows allow"

	^ exchange hasDataFor: sendWindow available
]

{ #category : 'testing' }
GRPCHTTP2Connection >> hasStarted [
	"Whether the server has sent its settings. A connection that fails before that is closed."

	^ exchange isNotNil
]

{ #category : 'private' }
GRPCHTTP2Connection >> headersFrameOf: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [

	^ GRPCHTTP2HeadersFrame
		  streamId: exchange streamId
		  headers: (aGRPCRequest headerFieldsForEndpoint: endpoint defaultMetadata: aGRPCMetadata userAgent: aStringOrNil)
		  endStream: false
]

{ #category : 'initialization' }
GRPCHTTP2Connection >> initialize [

	super initialize.
	sendWindow := GRPCHTTP2FlowWindow new.
	receiveWindow := GRPCHTTP2ReceiveWindow new.
	peerInitialWindowSize := GRPCHTTP2FlowWindow defaultSize.
	nextStreamId := 1.
	defaultTimeoutSeconds := 30.
	isStreaming := false.
	abandonedStreamIds := Set new
]

{ #category : 'testing' }
GRPCHTTP2Connection >> isClosed [

	^ frames isClosed
]

{ #category : 'testing' }
GRPCHTTP2Connection >> isForCurrentStream: aGRPCHTTP2Frame [
	"Not when the call has ended. What still comes for it then is late."

	^ exchange isNotNil and: [
		  exchange streamId = aGRPCHTTP2Frame streamId and: [ (exchange isFinished or: [ self isLate: aGRPCHTTP2Frame ]) not ] ]
]

{ #category : 'testing' }
GRPCHTTP2Connection >> isLate: aGRPCHTTP2Frame [
	"Whether the server sent it before it knew that the client had cancelled the call"

	^ abandonedStreamIds includes: aGRPCHTTP2Frame streamId
]

{ #category : 'streaming' }
GRPCHTTP2Connection >> isReadyToRead [

	^ frames isReadyToRead
]

{ #category : 'testing' }
GRPCHTTP2Connection >> isUsable [
	"Whether I take a new call"

	^ (frames isClosed or: [ isStreaming or: [ goAwayFrame isNotNil ] ]) not
]

{ #category : 'private' }
GRPCHTTP2Connection >> nextClientStreamId [

	| streamId |
	streamId := nextStreamId.
	nextStreamId := nextStreamId + 2.
	^ streamId
]

{ #category : 'private' }
GRPCHTTP2Connection >> nextDataFrameOfAtMost: anInteger [
	"Within both windows, and no larger than the server reads. Counts the bytes as sent."

	| frame |
	frame := exchange nextDataFrameOfAtMost: ((anInteger min: frames maxFrameSize) min: sendWindow available).
	sendWindow spend: frame flowControlledSize.
	^ frame
]

{ #category : 'streaming' }
GRPCHTTP2Connection >> nextStreamDataFrame [
	"A small one, whatever the server reads, so that an answer to PING does not wait long."

	^ self nextDataFrameOfAtMost: GRPCHTTP2FrameWriter defaultMaxFrameSize
]

{ #category : 'executing' }
GRPCHTTP2Connection >> openStream: aGRPCRequest deadline: aGRPCDeadline defaultMetadata: aGRPCMetadata userAgent: aStringOrNil closeAtEnd: aBoolean [
	"The deadline has started already, with the search of the address when the transport opened me for this call."

	aGRPCRequest checkOpensStream.
	^ aGRPCRequest valueWithinDeadline: [
			  self startCall: aGRPCRequest during: [
					  self
						  startStream: aGRPCRequest
						  deadline: aGRPCDeadline
						  defaultMetadata: aGRPCMetadata
						  userAgent: aStringOrNil
						  closeAtEnd: aBoolean ] ]
]

{ #category : 'executing' }
GRPCHTTP2Connection >> openStream: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [
	"Answers a GRPCStreamingCall. I take no other call until it has ended."

	^ self
		  openStream: aGRPCRequest
		  deadline: (GRPCDeadline startNowFor: aGRPCRequest)
		  defaultMetadata: aGRPCMetadata
		  userAgent: aStringOrNil
		  closeAtEnd: false
]

{ #category : 'private' }
GRPCHTTP2Connection >> peerInitialWindowSize: anInteger [
	"The server gives each stream this window. The change also applies to the stream that is open, and can put its window below zero (RFC 9113, 6.9.2). The window of the connection does not follow it."

	anInteger > GRPCHTTP2FlowWindow maximumSize ifTrue: [
		GRPCProtocolError signal: 'The server set an initial window past its largest size (FLOW_CONTROL_ERROR)' ].
	exchange ifNotNil: [ exchange sendWindow extendBy: anInteger - peerInitialWindowSize ].
	peerInitialWindowSize := anInteger
]

{ #category : 'private' }
GRPCHTTP2Connection >> peerMaxFrameSize: anInteger [

	(anInteger between: GRPCHTTP2FrameWriter defaultMaxFrameSize and: 16rFFFFFF) ifFalse: [
		GRPCProtocolError signal: ('The server set a largest frame size out of bounds: {1}' format: { anInteger }) ].
	frames maxFrameSize: anInteger
]

{ #category : 'streaming' }
GRPCHTTP2Connection >> readFrame [
	"Waits for the server to send one. The errors of the network become those of gRPC."

	^ self signalNetworkErrorsAsTransportErrorsDuring: [ self readNextFrame ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> readLastGoAway [
	"A write fails as soon as the server has closed the connection. What it said before can still be there to read."

	[ goAwayFrame isNil ] whileTrue: [
		| frame |
		frame := frames nextFrameAlreadyHere ifNil: [ ^ self ].
		frame isGoAway ifTrue: [ goAwayFrame := frame ] ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> readNextFrame [

	^ frames nextFrame ifNil: [ self signalClosedByServer ]
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receiveData: aGRPCHTTP2DataFrame [
	"Late bytes also count for the connection, and are given back."

	receiveWindow spend: aGRPCHTTP2DataFrame flowControlledSize.
	(self isForCurrentStream: aGRPCHTTP2DataFrame)
		ifTrue: [ self sendCredit: (exchange receiveData: aGRPCHTTP2DataFrame) onStream: exchange streamId ]
		ifFalse: [ self verifyIsLate: aGRPCHTTP2DataFrame ].
	self sendCredit: receiveWindow takeCredit onStream: 0.
	controlFrames flush
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receiveGoAway: aGRPCHTTP2GoAwayFrame [
	"The server takes no new stream. It still answers those up to the last one it names, unless it gives an error."

	goAwayFrame := aGRPCHTTP2GoAwayFrame.
	(exchange isNotNil and: [ aGRPCHTTP2GoAwayFrame lastStreamId < exchange streamId ]) ifTrue: [
		self signalGoAway: 'The server at {1} did not take the call, it sent {2}' ].
	aGRPCHTTP2GoAwayFrame isGraceful ifFalse: [ self signalGoAway: 'The server at {1} ended the connection with {2}' ]
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receiveHeaders: aGRPCHTTP2HeadersFrame [

	(self isForCurrentStream: aGRPCHTTP2HeadersFrame)
		ifTrue: [ exchange receiveHeaders: aGRPCHTTP2HeadersFrame ]
		ifFalse: [ self verifyIsLate: aGRPCHTTP2HeadersFrame ]
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receivePing: aGRPCHTTP2PingFrame [

	aGRPCHTTP2PingFrame acknowledgment ifTrue: [ ^ self ].
	controlFrames
		writeFrame: (GRPCHTTP2PingFrame ack: true payload1: aGRPCHTTP2PingFrame payload1 payload2: aGRPCHTTP2PingFrame payload2);
		flush
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receiveReset: aGRPCHTTP2RstStreamFrame [
	"A server may reset a stream it has already answered."

	(self isForCurrentStream: aGRPCHTTP2RstStreamFrame)
		ifTrue: [ exchange resetWithCode: aGRPCHTTP2RstStreamFrame errorCode ]
		ifFalse: [ self verifyIsForFinishedStream: aGRPCHTTP2RstStreamFrame ]
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receiveSettings: aGRPCHTTP2SettingsFrame [

	aGRPCHTTP2SettingsFrame acknowledgment ifTrue: [ ^ self ].
	self applyPeerSettings: aGRPCHTTP2SettingsFrame settings.
	controlFrames
		writeFrame: GRPCHTTP2SettingsFrame acknowledgment;
		flush
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receiveWindowUpdate: aGRPCHTTP2WindowUpdateFrame [
	"The server may still give credit to a stream it has already answered."

	aGRPCHTTP2WindowUpdateFrame increment = 0 ifTrue: [
		GRPCProtocolError signal: 'The server sent a WINDOW_UPDATE that adds nothing' ].
	aGRPCHTTP2WindowUpdateFrame streamId = 0 ifTrue: [ ^ sendWindow extendBy: aGRPCHTTP2WindowUpdateFrame increment ].
	(self isForCurrentStream: aGRPCHTTP2WindowUpdateFrame)
		ifTrue: [ exchange sendWindow extendBy: aGRPCHTTP2WindowUpdateFrame increment ]
		ifFalse: [ self verifyIsForFinishedStream: aGRPCHTTP2WindowUpdateFrame ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> runRequest: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [
	"Sends while the server gives credit and has nothing to say, reads otherwise, until the response is complete."

	exchange := GRPCHTTP2UnaryExchange streamId: self nextClientStreamId request: aGRPCRequest sendWindowSize: peerInitialWindowSize.
	"A unary response is one message in an envelope of five bytes. What still comes for a call before this one is no part of it."
	frames
		maximumDataSize: (aGRPCRequest maxResponseSize ifNotNil: [ :limit | limit + 5 ]) onStream: exchange streamId;
		writeFrame: (self headersFrameOf: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil).
	[ exchange isFinished ] whileFalse: [
			(self hasDataToSend and: [ frames isDataAvailable not ])
				ifTrue: [ frames writeFrame: (self nextDataFrameOfAtMost: frames maxFrameSize) ]
				ifFalse: [
						frames flush.
						self readNextFrame receivedBy: self ] ].
	self stopStream.
	^ exchange
]

{ #category : 'private' }
GRPCHTTP2Connection >> sendCredit: anInteger onStream: streamId [

	anInteger = 0 ifTrue: [ ^ self ].
	controlFrames writeFrame: (GRPCHTTP2WindowUpdateFrame streamId: streamId increment: anInteger)
]

{ #category : 'streaming' }
GRPCHTTP2Connection >> sendStreamCredit [
	"The client may have taken bytes of the stream, so that the server may send others. Wakes nobody without a reason: each process that waits for a message sends me when it wakes, and two of them would never sleep."

	| credit |
	(abandonedStreamIds includes: exchange streamId) ifTrue: [ ^ self ].
	credit := exchange credit.
	credit = 0 ifTrue: [ ^ self ].
	self sendCredit: credit onStream: exchange streamId.
	controlFrames flush
]

{ #category : 'private' }
GRPCHTTP2Connection >> signalClosedByServer [

	self readLastGoAway.
	goAwayFrame ifNotNil: [
		self signalGoAway: 'The server at {1} closed the connection before the response was complete, after it sent {2}' ].
	GRPCTransportError signal:
		('The server at {1} closed the connection before the response was complete' format: { endpoint authority })
]

{ #category : 'private' }
GRPCHTTP2Connection >> signalGoAway: aString [
	"In the text, {1} is the server and {2} is what its GOAWAY says."

	GRPCTransportError signal: (aString format: {
		 endpoint authority.
		 goAwayFrame description })
]

{ #category : 'private' }
GRPCHTTP2Connection >> signalNetworkError: anError [

	GRPCTransportError signal: ('The connection to {1} failed: {2}' format: {
				 endpoint authority.
				 anError messageText })
]

{ #category : 'private' }
GRPCHTTP2Connection >> signalNetworkErrorsAsTransportErrorsDuring: aBlock [
	"The socket signals its own errors. A caller needs to know one kind, and which server it is about. When a connection is cut after a GOAWAY, the GOAWAY says more."

	^ [
		  [
			  aBlock
				  on: ConnectionClosed
				  do: [ :error | self signalClosedByServer ] ]
			  on: GRPCTLSConnectionCut
			  do: [ :error |
					  goAwayFrame ifNotNil: [ self signalClosedByServer ].
					  self signalNetworkError: error ] ]
		  on: NetworkError , SocketError
		  do: [ :error | self signalNetworkError: error ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> signalUnexpected: aGRPCHTTP2Frame [

	GRPCProtocolError signal: ('The server sent {1} on stream {2}, which has no call' format: {
		 aGRPCHTTP2Frame class name.
		 aGRPCHTTP2Frame streamId })
]

{ #category : 'private' }
GRPCHTTP2Connection >> startCall: aGRPCRequest during: aBlock [
	"The first call also exchanges the settings. Answers the value of the block."

	self ensureUsable.
	frames timeout: (aGRPCRequest timeoutSecondsIfNone: [ defaultTimeoutSeconds ]).
	^ self closingOnFailureDuring: [
			  self signalNetworkErrorsAsTransportErrorsDuring: [
					  self ensureStarted.
					  self ensureUsable.
					  aBlock value ] ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> startStream: aGRPCRequest deadline: aGRPCDeadline defaultMetadata: aGRPCMetadata userAgent: aStringOrNil closeAtEnd: aBoolean [
	"Answers the call, once its headers are written."

	exchange := GRPCHTTP2StreamExchange streamId: self nextClientStreamId request: aGRPCRequest sendWindowSize: peerInitialWindowSize.
	frames
		writeFrame: (self headersFrameOf: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil);
		flush;
		timeout: defaultTimeoutSeconds.
	^ GRPCHTTP2StreamingCall
		  startOn: self
		  exchange: exchange
		  request: aGRPCRequest
		  deadline: aGRPCDeadline
		  closeAtEnd: aBoolean
]

{ #category : 'private' }
GRPCHTTP2Connection >> stopStream [
	"The server may answer, often with an error, before it has the whole request. The rest is of no use to it. A reset is not answered with another (RFC 9113, 5.4.2)."

	(exchange isReset or: [ exchange isFinished and: [ exchange isRequestSent ] ]) ifTrue: [ ^ self ].
	controlFrames
		writeFrame: (GRPCHTTP2RstStreamFrame streamId: exchange streamId errorCode: GRPCHTTP2ErrorCode cancel);
		flush
]

{ #category : 'streaming' }
GRPCHTTP2Connection >> stopWaiting [

	frames stopWaiting
]

{ #category : 'accessing' }
GRPCHTTP2Connection >> stream: aStream [

	frames := GRPCHTTP2FrameStream on: aStream.
	controlFrames := frames
]

{ #category : 'private' }
GRPCHTTP2Connection >> verifyIsForFinishedStream: aGRPCHTTP2Frame [

	(aGRPCHTTP2Frame streamId odd and: [ aGRPCHTTP2Frame streamId < nextStreamId ]) ifFalse: [
		self signalUnexpected: aGRPCHTTP2Frame ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> verifyIsLate: aGRPCHTTP2Frame [
	"DATA and HEADERS belong to a call."

	(self isLate: aGRPCHTTP2Frame) ifFalse: [ self signalUnexpected: aGRPCHTTP2Frame ].
	aGRPCHTTP2Frame endStream ifTrue: [ abandonedStreamIds remove: aGRPCHTTP2Frame streamId ]
]

{ #category : 'streaming' }
GRPCHTTP2Connection >> waitToReadAtMost: milliseconds [

	frames waitToReadAtMost: milliseconds
]

{ #category : 'streaming' }
GRPCHTTP2Connection >> writeFrames: aCollection [
	"Waits while the server does not read. Reads nothing when that fails, for another process does."

	[
		aCollection do: [ :each | frames writeFrame: each ].
		frames flush ]
		on: NetworkError , SocketError
		do: [ :error | self signalNetworkError: error ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> writeInitialSettings [
	"No server push"

	frames
		writeFrame: (GRPCHTTP2SettingsFrame settings: (GRPCHTTP2Settings withAssociation: 2 -> 0));
		flush
]
