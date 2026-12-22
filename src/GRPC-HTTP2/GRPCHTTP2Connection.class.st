"
I am the client side of one HTTP/2 connection. I run unary calls one after the other, never two at the same time.

While a request is sent I keep to the credit of the server, for the stream and for the connection. When it is used up I read frames until the server gives more. While a response is read I give the credit back, so that the server can go on.

After a call I am either usable or closed:

- An answer, a gRPC status that is not OK, and a reset of the stream leave me usable.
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
		'stream',
		'frameReader',
		'frameWriter',
		'nextStreamId',
		'started',
		'closed',
		'exchange',
		'goAwayFrame',
		'sendWindow',
		'receiveWindow',
		'peerInitialWindowSize',
		'defaultTimeoutSeconds'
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

	aGRPCHTTP2Settings at: 1 ifPresent: [ :size | frameWriter headerTableSizeSetting: size ].
	aGRPCHTTP2Settings at: 4 ifPresent: [ :size | self peerInitialWindowSize: size ].
	aGRPCHTTP2Settings at: 5 ifPresent: [ :size | self peerMaxFrameSize: size ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> awaitServerSettings [
	"A server that takes no connection can send GOAWAY instead."

	| frame |
	frame := self readNextFrame.
	frame isServerPreface ifFalse: [
		GRPCProtocolError signal: 'The server at ' , endpoint authority , ' did not start with its SETTINGS' ].
	frame receivedBy: self
]

{ #category : 'initialization' }
GRPCHTTP2Connection >> close [
	"Closes the socket at once. All that was to be sent is flushed by then; what is left in the buffer is a frame a deadline cut, and flushing it would wait again for a server that does not read."

	closed ifTrue: [ ^ self ].
	closed := true.
	stream ifNil: [ ^ self ].
	stream socket ifNotNil: [ :socket |
		socket isValid ifTrue: [ socket close ].
		socket destroy ].
	[ stream close ] on: NetworkError do: [ :error | "of the flush, on the closed socket" ]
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

	started ifTrue: [ ^ self ].
	frameWriter writeClientConnectionPrefaceOn: stream.
	self writeInitialSettings.
	self awaitServerSettings.
	started := true
]

{ #category : 'private' }
GRPCHTTP2Connection >> ensureUsable [

	closed ifTrue: [ GRPCTransportError signal: 'The connection to ' , endpoint authority , ' is closed' ].
	goAwayFrame ifNotNil: [
		GRPCTransportError signal:
			'The connection to ' , endpoint authority , ' takes no new call, the server sent ' , goAwayFrame description ]
]

{ #category : 'executing' }
GRPCHTTP2Connection >> executeUnaryRequest: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [

	^ aGRPCRequest valueWithinDeadline: [
		  | finished |
		  self ensureUsable.
		  stream timeout: (aGRPCRequest timeoutSecondsIfNone: [ defaultTimeoutSeconds ]).
		  finished := [
		              self signalNetworkErrorsAsTransportErrorsDuring: [
			              self ensureStarted.
			              self ensureUsable.
			              self runRequest: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil ] ] ifCurtailed: [
			              self close ].
		  finished response ]
]

{ #category : 'initialization' }
GRPCHTTP2Connection >> initialize [

	super initialize.
	frameReader := GRPCHTTP2FrameReader new.
	frameWriter := GRPCHTTP2FrameWriter new.
	sendWindow := GRPCHTTP2FlowWindow new.
	receiveWindow := GRPCHTTP2ReceiveWindow new.
	peerInitialWindowSize := GRPCHTTP2FlowWindow defaultSize.
	nextStreamId := 1.
	started := false.
	closed := false.
	defaultTimeoutSeconds := 30
]

{ #category : 'testing' }
GRPCHTTP2Connection >> isUsable [
	"Whether I take a new call"

	^ closed not and: [ goAwayFrame isNil ]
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
		GRPCProtocolError signal: 'The server set a largest frame size out of bounds: ' , anInteger printString ].
	frameWriter maxFrameSize: anInteger
]

{ #category : 'private' }
GRPCHTTP2Connection >> readLastGoAway [
	"A write fails as soon as the server has closed the connection. What it said before can still be there to read."

	[
	[ goAwayFrame isNil and: [ stream isDataAvailable ] ] whileTrue: [
		| frame |
		frame := (frameReader readNextFrameFrom: stream) ifNil: [ ^ self ].
		frame isGoAway ifTrue: [ goAwayFrame := frame ] ] ]
		on: Error
		do: [ :error | "The connection is gone, and nothing more can be known." ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> readNextFrame [

	^ (frameReader readNextFrameFrom: stream) ifNil: [ self signalClosedByServer ]
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receiveData: aGRPCHTTP2DataFrame [

	receiveWindow spend: aGRPCHTTP2DataFrame flowControlledSize.
	(self isForCurrentStream: aGRPCHTTP2DataFrame) ifFalse: [ self signalUnexpected: aGRPCHTTP2DataFrame ].
	self
		sendCredit: (exchange receiveData: aGRPCHTTP2DataFrame) onStream: exchange streamId;
		sendCredit: receiveWindow takeCredit onStream: 0.
	stream flush
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receiveGoAway: aGRPCHTTP2GoAwayFrame [
	"The server takes no new stream. It still answers those up to the last one it names, unless it gives an error."

	goAwayFrame := aGRPCHTTP2GoAwayFrame.
	(exchange isNotNil and: [ aGRPCHTTP2GoAwayFrame lastStreamId < exchange streamId ]) ifTrue: [
		GRPCTransportError signal: 'The server at ' , endpoint authority , ' did not take the call, it sent ' , aGRPCHTTP2GoAwayFrame description ].
	aGRPCHTTP2GoAwayFrame isGraceful ifFalse: [
		GRPCTransportError signal: 'The server at ' , endpoint authority , ' ended the connection with ' , aGRPCHTTP2GoAwayFrame description ]
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receiveHeaders: aGRPCHTTP2HeadersFrame [

	(self isForCurrentStream: aGRPCHTTP2HeadersFrame) ifFalse: [ self signalUnexpected: aGRPCHTTP2HeadersFrame ].
	exchange receiveHeaders: aGRPCHTTP2HeadersFrame
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receivePing: aGRPCHTTP2PingFrame [

	aGRPCHTTP2PingFrame acknowledgment ifTrue: [ ^ self ].
	self writeFrame: (GRPCHTTP2PingFrame ack: true payload1: aGRPCHTTP2PingFrame payload1 payload2: aGRPCHTTP2PingFrame payload2).
	stream flush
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
	self writeFrame: GRPCHTTP2SettingsFrame acknowledgment.
	stream flush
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

{ #category : 'testing' }
GRPCHTTP2Connection >> isForCurrentStream: aGRPCHTTP2Frame [

	^ exchange isNotNil and: [ exchange streamId = aGRPCHTTP2Frame streamId ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> runRequest: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [
	"Sends while the server gives credit and has nothing to say, reads otherwise, until the response is complete."

	exchange := GRPCHTTP2UnaryExchange
		            streamId: self nextClientStreamId
		            request: aGRPCRequest
		            sendWindowSize: peerInitialWindowSize.
	"A unary response is one message in an envelope of five bytes."
	frameReader maximumDataSize: (aGRPCRequest maxResponseSize ifNotNil: [ :limit | limit + 5 ]).
	self writeFrame: (GRPCHTTP2HeadersFrame
			 streamId: exchange streamId
			 headers: (aGRPCRequest headerFieldsForEndpoint: endpoint defaultMetadata: aGRPCMetadata userAgent: aStringOrNil)
			 endStream: false).
	[ exchange isFinished ] whileFalse: [
		(self hasCreditToSend and: [ stream isDataAvailable not ])
			ifTrue: [ self sendNextData ]
			ifFalse: [
				stream flush.
				self readNextFrame receivedBy: self ] ].
	self stopSending.
	^ exchange
]

{ #category : 'testing' }
GRPCHTTP2Connection >> hasCreditToSend [

	^ exchange isRequestSent not and: [ (sendWindow available min: exchange sendWindow available) > 0 ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> sendCredit: anInteger onStream: streamId [

	anInteger = 0 ifTrue: [ ^ self ].
	self writeFrame: (GRPCHTTP2WindowUpdateFrame streamId: streamId increment: anInteger)
]

{ #category : 'private' }
GRPCHTTP2Connection >> sendNextData [

	| frame |
	frame := exchange nextDataFrameOfAtMost: (frameWriter maxFrameSize min: sendWindow available).
	sendWindow spend: frame flowControlledSize.
	self writeFrame: frame
]

{ #category : 'private' }
GRPCHTTP2Connection >> signalClosedByServer [

	self readLastGoAway.
	GRPCTransportError signal: (String streamContents: [ :text |
			 text
				 nextPutAll: 'The server at ';
				 nextPutAll: endpoint authority;
				 nextPutAll: ' closed the connection before the response was complete'.
			 goAwayFrame ifNotNil: [ :frame |
				 text
					 nextPutAll: ', after it sent ';
					 nextPutAll: frame description ] ])
]

{ #category : 'private' }
GRPCHTTP2Connection >> signalNetworkErrorsAsTransportErrorsDuring: aBlock [
	"The socket signals its own errors. A caller needs to know one kind, and which server it is about."

	^ [ aBlock on: ConnectionClosed do: [ :error | self signalClosedByServer ] ] on: NetworkError , SocketError do: [ :error |
		  GRPCTransportError signal: 'The connection to ' , endpoint authority , ' failed: ' , error messageText asString ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> signalUnexpected: aGRPCHTTP2Frame [

	GRPCProtocolError signal: 'The server sent ' , aGRPCHTTP2Frame class name , ' on stream ' , aGRPCHTTP2Frame streamId printString
		, ', which has no call'
]

{ #category : 'private' }
GRPCHTTP2Connection >> stopSending [
	"The server may answer, often with an error, before it has the whole request. The rest is of no use to it. A reset is not answered with another (RFC 9113, 5.4.2)."

	(exchange isRequestSent or: [ exchange isReset ]) ifTrue: [ ^ self ].
	self writeFrame: (GRPCHTTP2RstStreamFrame streamId: exchange streamId errorCode: GRPCHTTP2ErrorCode cancel).
	stream flush
]

{ #category : 'accessing' }
GRPCHTTP2Connection >> stream: aStream [

	stream := aStream
]

{ #category : 'private' }
GRPCHTTP2Connection >> verifyIsForFinishedStream: aGRPCHTTP2Frame [

	(aGRPCHTTP2Frame streamId odd and: [ aGRPCHTTP2Frame streamId < nextStreamId ]) ifFalse: [
		self signalUnexpected: aGRPCHTTP2Frame ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> writeFrame: aGRPCHTTP2Frame [

	frameWriter writeFrame: aGRPCHTTP2Frame on: stream
]

{ #category : 'private' }
GRPCHTTP2Connection >> writeInitialSettings [
	"No server push"

	self writeFrame: (GRPCHTTP2SettingsFrame settings: (GRPCHTTP2Settings withAssociation: 2 -> 0)).
	stream flush
]
