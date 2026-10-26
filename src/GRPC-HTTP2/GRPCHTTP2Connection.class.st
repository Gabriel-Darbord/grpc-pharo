Class {
	#name : 'GRPCHTTP2Connection',
	#superclass : 'Object',
	#instVars : [
		'endpoint',
		'stream',
		'frameReader',
		'frameWriter',
		'nextStreamId',
		'started'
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
GRPCHTTP2Connection >> acknowledgePing: aGRPCHTTP2PingFrame [

	frameWriter
		writeFrame:
			(GRPCHTTP2PingFrame
				ack: true
				payload1: aGRPCHTTP2PingFrame payload1
				payload2: aGRPCHTTP2PingFrame payload2)
		on: stream.
	stream flush
]

{ #category : 'private' }
GRPCHTTP2Connection >> acknowledgeServerSettings [

	frameWriter
		writeFrame: GRPCHTTP2SettingsFrame acknowledgment
		on: stream.
	stream flush
]

{ #category : 'private' }
GRPCHTTP2Connection >> applyPeerSettings: aGRPCHTTP2Settings [

	aGRPCHTTP2Settings at: 1 ifPresent: [ :size | frameWriter headerTableSizeSetting: size ].
	aGRPCHTTP2Settings at: 5 ifPresent: [ :size | frameWriter maxFrameSize: size ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> awaitServerSettings [

	| frame |
	[
		frame := self readNextFrame.
		frame ifNil: [
			GRPCTransportError
				signal: 'HTTP/2 connection closed before server settings were received' ].
		frame streamId = 0 ifFalse: [
			GRPCTransportError
				signal: 'Expected server SETTINGS before any stream-level frames' ].
		frame class = GRPCHTTP2SettingsFrame ifTrue: [
			frame acknowledgment
				ifFalse: [
					self applyPeerSettings: frame settings.
					self acknowledgeServerSettings.
					^ self ] ].
		self handleConnectionFrame: frame ] repeat
]

{ #category : 'initialization' }
GRPCHTTP2Connection >> close [

	stream ifNotNil: [ stream close ]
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

{ #category : 'executing' }
GRPCHTTP2Connection >> executeUnaryRequest: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [

	| response streamId |
	self ensureStarted.
	streamId := self nextClientStreamId.
	self
		writeRequest: aGRPCRequest
		streamId: streamId
		defaultMetadata: aGRPCMetadata
		userAgent: aStringOrNil.
	"Unary responses contain one five-byte message envelope."
	frameReader maximumDataSize: (aGRPCRequest maxResponseSize ifNotNil: [ :limit | limit + 5 ]).
	response := self readUnaryResponseForStreamId: streamId.
	self validateResponseFrames: response.
	^ response
]

{ #category : 'private' }
GRPCHTTP2Connection >> handleConnectionFrame: aGRPCHTTP2Frame [

	aGRPCHTTP2Frame ifNil: [ ^ self ].
	aGRPCHTTP2Frame class = GRPCHTTP2SettingsFrame ifTrue: [
		aGRPCHTTP2Frame acknowledgment ifFalse: [
			self applyPeerSettings: aGRPCHTTP2Frame settings.
			self acknowledgeServerSettings ].
		^ self ].
	aGRPCHTTP2Frame class = GRPCHTTP2PingFrame ifTrue: [
		aGRPCHTTP2Frame acknowledgment ifFalse: [
			self acknowledgePing: aGRPCHTTP2Frame ].
		^ self ].
	aGRPCHTTP2Frame class = GRPCHTTP2WindowUpdateFrame ifTrue: [ ^ self ].
	aGRPCHTTP2Frame class = GRPCHTTP2GoAwayFrame ifTrue: [
		GRPCTransportError
			signal:
			'Received GOAWAY from ', endpoint authority, ' with error code ',
			aGRPCHTTP2Frame errorCode printString ].
	GRPCTransportError
		signal:
		'Unexpected HTTP/2 connection frame ',
		aGRPCHTTP2Frame class name
]

{ #category : 'initialization' }
GRPCHTTP2Connection >> initialize [

	super initialize.
	frameReader := GRPCHTTP2FrameReader new.
	frameWriter := GRPCHTTP2FrameWriter new.
	nextStreamId := 1.
	started := false
]

{ #category : 'private' }
GRPCHTTP2Connection >> isGracefulGoAway: aGRPCHTTP2GoAwayFrame forActiveStreamId: streamId [

	^ aGRPCHTTP2GoAwayFrame errorCode = 0 and: [ aGRPCHTTP2GoAwayFrame lastStreamId >= streamId ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> nextClientStreamId [

	| streamId |
	streamId := nextStreamId.
	nextStreamId := nextStreamId + 2.
	^ streamId
]

{ #category : 'private' }
GRPCHTTP2Connection >> readNextFrame [

	^ frameReader readNextFrameFrom: stream
]

{ #category : 'private' }
GRPCHTTP2Connection >> readUnaryResponseForStreamId: streamId [

	| accumulator frame |
	accumulator := GRPCHTTP2ResponseAccumulator new.
	[ accumulator isComplete ] whileFalse: [
			frame := self readNextFrame.
			frame ifNil: [ GRPCTransportError signal: 'HTTP/2 connection closed before the gRPC response completed' ].
			frame streamId = 0
				ifTrue: [
						(frame class = GRPCHTTP2GoAwayFrame and: [ self isGracefulGoAway: frame forActiveStreamId: streamId ]) ifFalse: [
							self handleConnectionFrame: frame ] ]
				ifFalse: [
						frame streamId = streamId ifFalse: [
								GRPCTransportError signal:
									'Unexpected HTTP/2 frame for stream ' , frame streamId printString , ' while waiting for stream ' , streamId printString ].
						frame class = GRPCHTTP2RstStreamFrame ifTrue: [
								GRPCTransportError signal:
									'Received RST_STREAM for stream ' , streamId printString , ' with error code ' , frame errorCode printString ].
						accumulator consume: frame ] ].
	^ accumulator response
]

{ #category : 'accessing' }
GRPCHTTP2Connection >> stream: aStream [

	stream := aStream
]

{ #category : 'private' }
GRPCHTTP2Connection >> validateResponseFrames: aGRPCResponse [

	(aGRPCResponse messageFrames anySatisfy: [ :each | each isCompressed ])
		ifTrue: [
			GRPCTransportError
				signal: 'Compressed gRPC responses are not supported yet' ]
]

{ #category : 'private' }
GRPCHTTP2Connection >> writeInitialSettings [

	| settings |
	settings := GRPCHTTP2Settings new.
	settings at: 2 put: 0.
	frameWriter
		writeFrame: (GRPCHTTP2SettingsFrame settings: settings)
		on: stream.
	stream flush
]

{ #category : 'private' }
GRPCHTTP2Connection >> writeRequest: aGRPCRequest streamId: streamId defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [

	| dataFrame headersFrame |
	headersFrame := GRPCHTTP2HeadersFrame
		streamId: streamId
		headers:
			(aGRPCRequest
				headerFieldsForEndpoint: endpoint
				defaultMetadata: aGRPCMetadata
				userAgent: aStringOrNil)
		endStream: false.
	dataFrame := GRPCHTTP2DataFrame
		streamId: streamId
		payload: aGRPCRequest framedPayload
		endStream: true.
	frameWriter writeFrame: headersFrame on: stream.
	frameWriter writeFrame: dataFrame on: stream.
	stream flush
]
