"
I check whole calls through a channel, against the bytes of a server written beforehand.
"
Class {
	#name : 'GRPCHTTP2TransportTest',
	#superclass : 'TestCase',
	#instVars : [
		'endpoint'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> clientFramesWrittenTo: aGRPCHTTP2MockStream [

	| frames reader stream |
	frames := OrderedCollection new.
	reader := GRPCHTTP2FrameReader new.
	stream := aGRPCHTTP2MockStream writtenBytes readStream.
	reader readClientConnectionPrefaceFrom: stream.
	[ stream atEnd ] whileFalse: [
		frames add: (reader readNextFrameFrom: stream) ].
	^ frames asArray
]

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> executeRequest: aGRPCRequest againstServerBytes: serverBytes streamDo: aBlock [

	| channel mockStream response transport |
	mockStream := GRPCHTTP2MockStream readingBytes: serverBytes.
	transport := GRPCHTTP2Transport new.
	transport streamFactory: [ :ignoredEndpoint | mockStream ].
	channel := GRPCChannel endpoint: endpoint transport: transport.
	response := channel executeUnaryRequest: aGRPCRequest.
	aBlock
		value: response
		value: mockStream
]

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> serverBytesWithFrames: aBlock [

	| writer |
	writer := GRPCHTTP2FrameWriter new.
	^ ByteArray streamContents: [ :stream |
		writer
			writeFrame:
				(GRPCHTTP2SettingsFrame
					settings: (GRPCHTTP2Settings withAssociation: 5 -> 32768))
			on: stream.
		aBlock value: writer value: stream ]
]

{ #category : 'initialization' }
GRPCHTTP2TransportTest >> setUp [

	super setUp.
	endpoint := GRPCEndpoint scheme: 'http' host: 'collector.local' port: 4317
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testAllowsGracefulGoAwayWhileActiveStreamStillCompletes [

	| request serverBytes |
	request := GRPCRequest
		           service: 'opentelemetry.proto.collector.trace.v1.TraceService'
		           method: 'Export'
		           payload: 'trace-payload' asByteArray.
	serverBytes := self serverBytesWithFrames: [ :writer :stream |
			               writer
				               writeFrame: (GRPCHTTP2HeadersFrame
						                streamId: 1
						                headers: {
								                (':status' -> '200').
								                ('content-type' -> 'application/grpc+proto') }
						                endStream: false)
				               on: stream.
			               writer
				               writeFrame: (GRPCHTTP2DataFrame
						                streamId: 1
						                payload: (GRPCMessageFramer frameMessage: 'trace-response' asByteArray compressed: false)
						                endStream: false)
				               on: stream.
			               writer writeFrame: (GRPCHTTP2GoAwayFrame lastStreamId: 1 errorCode: 0 debugData: #[  ]) on: stream.
			               writer
				               writeFrame: (GRPCHTTP2HeadersFrame streamId: 1 headers: { ('grpc-status' -> '0') } endStream: true)
				               on: stream ].
	self executeRequest: request againstServerBytes: serverBytes streamDo: [ :response :mockStream |
			self assert: response status isOk.
			self assert: response payload equals: 'trace-response' asByteArray.
			self assert: mockStream closed ]
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testEnforcesConfiguredResponseLimitAndClosesStream [

	| channel mockStream request serverBytes transport |
	request := GRPCRequest service: 'test.Service' method: 'Call' payload: #[].
	self assert: request maxResponseSize isNil.
	request maxResponseSize: 2.
	serverBytes := self serverBytesWithFrames: [ :writer :stream |
		writer
			writeFrame: (GRPCHTTP2HeadersFrame streamId: 1 headers: { ':status' -> '200'. 'content-type' -> 'application/grpc+proto' } endStream: false) on: stream;
			writeFrame: (GRPCHTTP2DataFrame streamId: 1 payload: (GRPCMessageFramer frameMessage: #[1 2 3] compressed: false) endStream: true) on: stream ].
	mockStream := GRPCHTTP2MockStream readingBytes: serverBytes.
	transport := GRPCHTTP2Transport new streamFactory: [ :ignored | mockStream ].
	channel := GRPCChannel endpoint: endpoint transport: transport.
	self should: [ channel executeUnaryRequest: request ] raise: GRPCMessageTooLarge.
	self assert: mockStream closed
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testExecutesUnaryRequestAndParsesResponse [

	| request serverBytes |
	request := GRPCRequest
		service: 'opentelemetry.proto.collector.trace.v1.TraceService'
		method: 'Export'
		payload: 'trace-payload' asByteArray.
	request
		timeoutNanos: 2500000000;
		metadata: (GRPCMetadata new
			addKey: 'x-request-id' value: 'abc123';
			yourself).
	serverBytes := self serverBytesWithFrames: [ :writer :stream |
		writer
			writeFrame:
				(GRPCHTTP2HeadersFrame
					streamId: 1
					headers: {
						':status' -> '200'.
						'content-type' -> 'application/grpc+proto'.
						'x-test-header' -> 'seen' }
					endStream: false)
			on: stream.
		writer
			writeFrame:
				(GRPCHTTP2DataFrame
					streamId: 1
					payload: (GRPCMessageFramer frameMessage: 'trace-response' asByteArray compressed: false)
					endStream: false)
			on: stream.
		writer
			writeFrame:
				(GRPCHTTP2HeadersFrame
					streamId: 1
					headers: {
						'grpc-status' -> '0'.
						'x-trailer' -> 'done' }
					endStream: true)
			on: stream ].
	self
		executeRequest: request
		againstServerBytes: serverBytes
		streamDo: [ :response :mockStream |
			| frames requestDataFrame requestHeadersFrame settingsAck settingsFrame |
			self assert: response status isOk.
			self assert: response httpStatus equals: 200.
			self assert: response payload equals: 'trace-response' asByteArray.
			self
				assert: (response initialMetadata valueAt: 'x-test-header' ifAbsent: [ nil ])
				equals: 'seen'.
			self
				assert: (response trailingMetadata valueAt: 'x-trailer' ifAbsent: [ nil ])
				equals: 'done'.
			frames := self clientFramesWrittenTo: mockStream.
			self assert: frames size equals: 4.
			settingsFrame := frames first.
			settingsAck := frames second.
			requestHeadersFrame := frames third.
			requestDataFrame := frames fourth.
			self assert: settingsFrame class equals: GRPCHTTP2SettingsFrame.
			self deny: settingsFrame acknowledgment.
			self assert: (settingsFrame settings at: 2 ifAbsent: [ nil ]) equals: 0.
			self assert: settingsAck class equals: GRPCHTTP2SettingsFrame.
			self assert: settingsAck acknowledgment.
			self assert: requestHeadersFrame class equals: GRPCHTTP2HeadersFrame.
			self
				assert:
					(requestHeadersFrame headers anySatisfy: [ :each |
						each = ('grpc-timeout' -> '2500000u') ]).
			self
				assert:
					(requestHeadersFrame headers anySatisfy: [ :each |
						each = ('x-request-id' -> 'abc123') ]).
			self assert: requestDataFrame class equals: GRPCHTTP2DataFrame.
			self assert: requestDataFrame endStream.
			self assert: requestDataFrame payload equals: request framedPayload.
			self assert: mockStream timeoutSeconds equals: 3.
			self assert: mockStream closed ]
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testSendsRequestThatIsAlreadyCompressed [

	| compressedPayload request serverBytes |
	compressedPayload := ByteArray streamContents: [ :stream |
		| zipper |
		zipper := GZipWriteStream on: stream.
		zipper nextPutAll: 'compressed-request' asByteArray.
		zipper close ].
	request := GRPCRequest
		service: 'jaeger.api_v2.SamplingManager'
		method: 'GetSamplingStrategy'
		payload: compressedPayload.
	request messageEncoding: 'gzip'.
	serverBytes := self serverBytesWithFrames: [ :writer :stream |
		writer
			writeFrame:
				(GRPCHTTP2HeadersFrame
					streamId: 1
					headers: {
						':status' -> '200'.
						'content-type' -> 'application/grpc+proto' }
					endStream: false)
			on: stream.
		writer
			writeFrame:
				(GRPCHTTP2DataFrame
					streamId: 1
					payload: (GRPCMessageFramer frameMessage: #[ ] compressed: false)
					endStream: false)
			on: stream.
		writer
			writeFrame:
				(GRPCHTTP2HeadersFrame
					streamId: 1
					headers: { 'grpc-status' -> '0' }
					endStream: true)
			on: stream ].
	self
		executeRequest: request
		againstServerBytes: serverBytes
		streamDo: [ :response :mockStream |
			| frames requestHeadersFrame requestDataFrame |
			self assert: response status isOk.
			frames := self clientFramesWrittenTo: mockStream.
			requestHeadersFrame := frames third.
			requestDataFrame := frames fourth.
			self
				assert:
					(requestHeadersFrame headers anySatisfy: [ :each |
						each = ('grpc-encoding' -> 'gzip') ]).
			self assert: requestDataFrame payload equals: request framedPayload ]
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testRejectsGracefulGoAwayWhenItDoesNotCoverActiveStream [

	| request serverBytes |
	request := GRPCRequest
		           service: 'opentelemetry.proto.collector.trace.v1.TraceService'
		           method: 'Export'
		           payload: 'trace-payload' asByteArray.
	serverBytes := self serverBytesWithFrames: [ :writer :stream |
		               writer writeFrame: (GRPCHTTP2GoAwayFrame lastStreamId: 0 errorCode: 0 debugData: #[  ]) on: stream ].
	self
		should: [ self executeRequest: request againstServerBytes: serverBytes streamDo: [ :response :mockStream | self fail ] ]
		raise: GRPCTransportError
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testSynthesizesStatusWhenGrpcTrailersAreMissing [

	| request serverBytes |
	request := GRPCRequest
		service: 'opentelemetry.proto.collector.trace.v1.TraceService'
		method: 'Export'
		payload: #[ ].
	serverBytes := self serverBytesWithFrames: [ :writer :stream |
		writer
			writeFrame:
				(GRPCHTTP2HeadersFrame
					streamId: 1
					headers: {
						':status' -> '503'.
						'content-type' -> 'application/grpc+proto' }
					endStream: true)
			on: stream ].
	self
		executeRequest: request
		againstServerBytes: serverBytes
		streamDo: [ :response :mockStream |
			self assert: response status code equals: 14.
			self
				assert: response status message
				equals: 'HTTP status code 503 with content-type application/grpc+proto'.
			self assert: mockStream closed ]
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testUsesGrpcStatusFromTrailersOnlyResponse [

	| request serverBytes |
	request := GRPCRequest
		service: 'jaeger.api_v2.SamplingManager'
		method: 'GetSamplingStrategy'
		payload: #[ ].
	serverBytes := self serverBytesWithFrames: [ :writer :stream |
		writer
			writeFrame:
				(GRPCHTTP2HeadersFrame
					streamId: 1
					headers: {
						':status' -> '200'.
						'content-type' -> 'application/grpc+proto'.
						'grpc-status' -> '14'.
						'grpc-message' -> 'temporarily%20down' }
					endStream: true)
			on: stream ].
	self
		executeRequest: request
		againstServerBytes: serverBytes
		streamDo: [ :response :mockStream |
			self assert: response status code equals: 14.
			self assert: response status message equals: 'temporarily down'.
			self assert: response payload isNil.
			self assert: mockStream closed ]
]
