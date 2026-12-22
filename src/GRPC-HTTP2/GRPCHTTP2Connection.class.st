"
I am the client side of one HTTP/2 connection. I run unary calls one after the other, never two at the same time.

While a request is sent I keep to the credit of the server, for the stream and for the connection. When it is used up I read frames until the server gives more. While a response is read I give the credit back, so that the server can go on.

After a call I am either usable or closed:

- An answer, a gRPC status that is not OK, and a reset of the stream leave me usable. So does an answer that came whole and whose message is wrong, such as one that grows too large once it is decompressed.
- Any other error, a deadline, and the end of the process close me, for a frame may be cut in the middle.
- After a GOAWAY I finish the call the server still accepts, and take no new one.

GRPCHTTP2Transport makes one of me for each call. To run several calls on one connection:

	endpoint := GRPCEndpoint fromString: 'http://127.0.0.1:4317'.
	connection := GRPCHTTP2Transport new connectTo: endpoint.
	[ responses := requests collect: [ :each |
		  connection executeUnaryRequest: each defaultMetadata: GRPCMetadata new userAgent: nil ]
	] ensure: [ connection close ]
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
		'frames'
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

{ #category : 'initialization' }
GRPCHTTP2Connection >> close [

	frames close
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

	frames isClosed ifTrue: [ GRPCTransportError signal: ('The connection to {1} is closed' format: { endpoint authority }) ].
	goAwayFrame ifNotNil: [
		GRPCTransportError signal: ('The connection to {1} takes no new call, the server sent {2}' format: {
			 endpoint authority.
			 goAwayFrame description }) ]
]

{ #category : 'executing' }
GRPCHTTP2Connection >> executeUnaryRequest: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [

	^ aGRPCRequest valueWithinDeadline: [
		  | finished |
		  self ensureUsable.
		  frames timeout: (aGRPCRequest timeoutSecondsIfNone: [ defaultTimeoutSeconds ]).
		  finished := self closingOnFailureDuring: [
			              self signalNetworkErrorsAsTransportErrorsDuring: [
				              self ensureStarted.
				              self ensureUsable.
				              self runRequest: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil ] ].
		  finished response ]
]

{ #category : 'testing' }
GRPCHTTP2Connection >> hasCreditToSend [

	^ exchange isRequestSent not and: [ (sendWindow available min: exchange sendWindow available) > 0 ]
]

{ #category : 'testing' }
GRPCHTTP2Connection >> hasStarted [
	"Whether the server has sent its settings. A connection that fails before that is closed."

	^ exchange isNotNil
]

{ #category : 'initialization' }
GRPCHTTP2Connection >> initialize [

	super initialize.
	sendWindow := GRPCHTTP2FlowWindow new.
	receiveWindow := GRPCHTTP2ReceiveWindow new.
	peerInitialWindowSize := GRPCHTTP2FlowWindow defaultSize.
	nextStreamId := 1.
	defaultTimeoutSeconds := 30
]

{ #category : 'testing' }
GRPCHTTP2Connection >> isForCurrentStream: aGRPCHTTP2Frame [

	^ exchange isNotNil and: [ exchange streamId = aGRPCHTTP2Frame streamId ]
]

{ #category : 'testing' }
GRPCHTTP2Connection >> isUsable [
	"Whether I take a new call"

	^ frames isClosed not and: [ goAwayFrame isNil ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> nextClientStreamId [

	| streamId |
	streamId := nextStreamId.
	nextStreamId := nextStreamId + 2.
	^ streamId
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

	receiveWindow spend: aGRPCHTTP2DataFrame flowControlledSize.
	(self isForCurrentStream: aGRPCHTTP2DataFrame) ifFalse: [ self signalUnexpected: aGRPCHTTP2DataFrame ].
	self
		sendCredit: (exchange receiveData: aGRPCHTTP2DataFrame) onStream: exchange streamId;
		sendCredit: receiveWindow takeCredit onStream: 0.
	frames flush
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

	(self isForCurrentStream: aGRPCHTTP2HeadersFrame) ifFalse: [ self signalUnexpected: aGRPCHTTP2HeadersFrame ].
	exchange receiveHeaders: aGRPCHTTP2HeadersFrame
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receivePing: aGRPCHTTP2PingFrame [

	aGRPCHTTP2PingFrame acknowledgment ifTrue: [ ^ self ].
	frames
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
	frames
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
	"A unary response is one message in an envelope of five bytes."
	frames
		maximumDataSize: (aGRPCRequest maxResponseSize ifNotNil: [ :limit | limit + 5 ]);
		writeFrame: (GRPCHTTP2HeadersFrame
			 streamId: exchange streamId
			 headers: (aGRPCRequest headerFieldsForEndpoint: endpoint defaultMetadata: aGRPCMetadata userAgent: aStringOrNil)
			 endStream: false).
	[ exchange isFinished ] whileFalse: [
		(self hasCreditToSend and: [ frames isDataAvailable not ])
			ifTrue: [ self sendNextData ]
			ifFalse: [
				frames flush.
				self readNextFrame receivedBy: self ] ].
	self stopSending.
	^ exchange
]

{ #category : 'private' }
GRPCHTTP2Connection >> sendCredit: anInteger onStream: streamId [

	anInteger = 0 ifTrue: [ ^ self ].
	frames writeFrame: (GRPCHTTP2WindowUpdateFrame streamId: streamId increment: anInteger)
]

{ #category : 'private' }
GRPCHTTP2Connection >> sendNextData [

	| frame |
	frame := exchange nextDataFrameOfAtMost: (frames maxFrameSize min: sendWindow available).
	sendWindow spend: frame flowControlledSize.
	frames writeFrame: frame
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
GRPCHTTP2Connection >> signalNetworkErrorsAsTransportErrorsDuring: aBlock [
	"The socket signals its own errors. A caller needs to know one kind, and which server it is about."

	^ [
		  aBlock
			  on: ConnectionClosed
			  do: [ :error | self signalClosedByServer ] ]
		  on: NetworkError , SocketError
		  do: [ :error |
			  GRPCTransportError signal: ('The connection to {1} failed: {2}' format: {
				   endpoint authority.
				   error messageText }) ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> signalUnexpected: aGRPCHTTP2Frame [

	GRPCProtocolError signal: ('The server sent {1} on stream {2}, which has no call' format: {
		 aGRPCHTTP2Frame class name.
		 aGRPCHTTP2Frame streamId })
]

{ #category : 'private' }
GRPCHTTP2Connection >> stopSending [
	"The server may answer, often with an error, before it has the whole request. The rest is of no use to it. A reset is not answered with another (RFC 9113, 5.4.2)."

	(exchange isRequestSent or: [ exchange isReset ]) ifTrue: [ ^ self ].
	frames
		writeFrame: (GRPCHTTP2RstStreamFrame streamId: exchange streamId errorCode: GRPCHTTP2ErrorCode cancel);
		flush
]

{ #category : 'accessing' }
GRPCHTTP2Connection >> stream: aStream [

	frames := GRPCHTTP2FrameStream on: aStream
]

{ #category : 'private' }
GRPCHTTP2Connection >> verifyIsForFinishedStream: aGRPCHTTP2Frame [

	(aGRPCHTTP2Frame streamId odd and: [ aGRPCHTTP2Frame streamId < nextStreamId ]) ifFalse: [
		self signalUnexpected: aGRPCHTTP2Frame ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> writeInitialSettings [
	"No server push"

	frames
		writeFrame: (GRPCHTTP2SettingsFrame settings: (GRPCHTTP2Settings withAssociation: 2 -> 0));
		flush
]
