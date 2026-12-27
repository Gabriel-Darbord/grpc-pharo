"
I check whole calls through a channel, against the frames of a server written beforehand.
"
Class {
	#name : 'GRPCHTTP2TransportTest',
	#superclass : 'TestCase',
	#instVars : [
		'channel',
		'stream'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> clientFrame: aClass [
	"The only one of this type"

	^ (self clientFrames select: [ :each | each class = aClass ]) in: [ :found |
			  self assert: found size equals: 1.
			  found first ]
]

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> clientFrames [

	| input codec |
	codec := GRPCHTTP2TestFrames new.
	input := stream writtenBytes readStream.
	codec skipPrefaceFrom: input.
	^ Array streamContents: [ :frames | [ input atEnd ] whileFalse: [ frames nextPut: (codec nextFrom: input) ] ]
]

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> execute: aGRPCRequest against: frames [

	self serve: frames.
	^ channel executeUnaryRequest: aGRPCRequest
]

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> headers: associations endStream: aBoolean [

	^ GRPCHTTP2TestFrames headers: associations streamId: 1 endStream: aBoolean
]

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> message: aByteArray [

	^ H2DataFrame streamId: 1 bytes: (GRPCMessageFramer frameMessage: aByteArray compressed: false) endStream: false
]

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> request: aByteArray [

	^ GRPCRequest service: 'opentelemetry.proto.collector.trace.v1.TraceService' method: 'Export' payload: aByteArray
]

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> responseHeaders [

	^ self
		  headers: {
			  (':status' -> '200').
			  ('content-type' -> 'application/grpc+proto') }
		  endStream: false
]

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> serve: frames [

	self serve: frames settings: { (5 -> 32768) }
]

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> serve: frames settings: associations [

	| codec |
	codec := GRPCHTTP2TestFrames new.
	stream := GRPCHTTP2MockStream readingBytes: (ByteArray streamContents: [ :output |
				           output nextPutAll: (codec bytesOf: (GRPCHTTP2TestFrames settings: associations)).
				           frames do: [ :each | output nextPutAll: (codec bytesOf: each) ] ])
]

{ #category : 'running' }
GRPCHTTP2TransportTest >> setUp [

	super setUp.
	channel := GRPCChannel
		           endpoint: (GRPCEndpoint scheme: 'http' host: 'collector.local' port: 4317)
		           transport: (GRPCHTTP2Transport new
			            streamFactory: [ :endpointToReach | stream ];
			            yourself)
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testAllowsGracefulGoAwayWhileActiveStreamStillCompletes [

	| response |
	response := self execute: (self request: 'trace-payload' asByteArray) against: {
		            self responseHeaders.
		            (self message: 'trace-response' asByteArray).
		            (H2GoAwayFrame lastStreamId: 1 code: 0 text: '').
		            self trailers }.
	self assert: response status isOk.
	self assert: response payload equals: 'trace-response' asByteArray.
	self assert: stream isClosed
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testEnforcesConfiguredResponseLimitAndClosesStream [

	| request |
	request := self request: #[  ].
	request maxResponseSize: 2.
	self
		should: [
			self execute: request against: {
				self responseHeaders.
				(self message: #[ 1 2 3 ]).
				self trailers } ]
		raise: GRPCMessageTooLarge.
	self assert: stream isClosed
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testExecutesUnaryRequestAndParsesResponse [

	| response |
	response := self execute: (self request: 'trace-payload' asByteArray) against: {
		            (self
			             headers: {
				             (':status' -> '200').
				             ('content-type' -> 'application/grpc+proto').
				             ('x-test-header' -> 'seen') }
			             endStream: false).
		            (self message: 'trace-response' asByteArray).
		            (self
			             headers: {
				             ('grpc-status' -> '0').
				             ('x-trailer' -> 'done') }
			             endStream: true) }.
	self assert: response status isOk.
	self assert: response httpStatus equals: 200.
	self assert: response payload equals: 'trace-response' asByteArray.
	self assert: (response initialMetadata allValuesAt: 'x-test-header') equals: #( 'seen' ).
	self assert: (response trailingMetadata allValuesAt: 'x-trailer') equals: #( 'done' ).
	self assert: stream isClosed
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testFollowsEachValueOfASettingThatComesTwice [
	"A table of headers of 0 bytes, then of 4096 again. The server has dropped its entries, and the client says both sizes at the start of its headers."

	self
		serve: {
				self responseHeaders.
				(self message: #[ 1 ]).
				self trailers }
		settings: {
				(1 -> 0).
				(1 -> 4096) }.
	self assert: (channel executeUnaryRequest: (self request: #[  ])) payload equals: #[ 1 ].
	self
		assert: (stream writtenBytes indexOfSubCollection: #[ 0 0 0 1 16r20 16r3F 16rE1 16r1F ] startingAt: 1) > 0
		description: 'The header block starts with the sizes 0 and 4096'
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testGivesTheStatusOfACallThatFailedWhateverItsMessage [
	"A message that was cut, one in an encoding that nobody can read, and two of them"

	| whole |
	whole := GRPCMessageFramer frameMessage: #[ 1 ] compressed: false.
	{
		#[ 0 0 0 0 9 1 ].
		(GRPCMessageFramer frameMessage: #[ 1 ] compressed: true).
		(whole , whole) } do: [ :bytes |
		| response |
		response := self execute: (self request: #[  ]) against: {
			            self responseHeaders.
			            (H2DataFrame streamId: 1 bytes: bytes endStream: false).
			            (self
				             headers: {
					             ('grpc-status' -> '14').
					             ('grpc-message' -> 'going away') }
				             endStream: true) }.
		self assert: response status codeName equals: 'UNAVAILABLE'.
		self assert: response status message equals: 'going away'.
		self assert: response payload equals: nil ]
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testMakesTheStatusOfAProxyWhateverItsBody [
	"The body is a page and no gRPC message. It ends the response, or trailers without a gRPC status do."

	#( #( '503' 'text/html' 'UNAVAILABLE' ) #( '401' 'application/json' 'UNAUTHENTICATED' ) ) do: [ :each |
		#( true false ) do: [ :bodyIsLast |
			| response |
			response := self execute: (self request: #[  ]) against: {
				            (self
					             headers: {
						             (':status' -> each first).
						             ('content-type' -> each second) }
					             endStream: false).
				            (H2DataFrame streamId: 1 bytes: '<html>Sorry</html>' asByteArray endStream: bodyIsLast).
				            (self headers: { ('x-proxy' -> 'edge') } endStream: true) }.
			self assert: response status codeName equals: each third.
			self
				assert: response status message
				equals: ('HTTP status code {1} with content-type {2}' format: {
						 each first.
						 each second }) ] ]
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testOpensAStreamOnAStreamWithoutASocket [
	"As a program that gives its own kind of stream does"

	| call messages |
	self serve: {
			self responseHeaders.
			(self message: #[ 1 ]).
			(self message: #[ 2 3 ]).
			(self headers: { ('grpc-status' -> '0') } endStream: true) }.
	call := channel openStream: (GRPCRequest service: 'test.Service' method: 'Stream').
	messages := OrderedCollection new.
	call messagesDo: [ :each | messages add: each ].
	self assert: messages asArray equals: #( #[ 1 ] #[ 2 3 ] ).
	self assert: call status isOk.
	self assert: stream isClosed
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testReadsTheResponseThatFollowsAnInterimOne [

	| response |
	response := self execute: (self request: #[  ]) against: {
		            (self headers: { (':status' -> '103') } endStream: false).
		            self responseHeaders.
		            (self message: #[ 1 ]).
		            self trailers }.
	self assert: response httpStatus equals: 200.
	self assert: response contentType equals: 'application/grpc+proto'.
	self assert: response payload equals: #[ 1 ]
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testRefusesAResponseThatIsOutOfOrder [
	"Trailers that do not end the stream, headers without a status, a response that ends with an interim status, and DATA first"

	{
		{
			self responseHeaders.
			(self headers: { ('grpc-status' -> '0') } endStream: false).
			(H2DataFrame streamId: 1 bytes: (GRPCMessageFramer frameMessage: #[ 77 ] compressed: false) endStream: true) }.
		{ self trailers }.
		{ (self headers: { (':status' -> '103') } endStream: true) }.
		{
			(self message: #[ 1 ]).
			self trailers } } do: [ :frames |
		self should: [ self execute: (self request: #[  ]) against: frames ] raise: GRPCProtocolError.
		self assert: stream isClosed ]
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testRejectsGracefulGoAwayWhenItDoesNotCoverActiveStream [

	self
		should: [
			self
				execute: (self request: 'trace-payload' asByteArray)
				against: { (H2GoAwayFrame lastStreamId: 0 code: 0 text: '') } ]
		raise: GRPCTransportError
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testRunsACallThatWasMadeBefore [

	| call |
	call := GRPCUnaryCall channel: channel request: (self request: #[ 1 ]).
	self serve: {
		self responseHeaders.
		(self message: #[ 2 ]).
		self trailers }.
	self assert: call execute payload equals: #[ 2 ]
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testSendsRequestThatIsAlreadyCompressed [

	| request |
	request := self request: (ByteArray streamContents: [ :output |
				            (GZipWriteStream on: output)
					            nextPutAll: 'compressed-request' asByteArray;
					            close ]).
	request messageEncoding: 'gzip'.
	self execute: request against: {
			self responseHeaders.
			(self message: #[  ]).
			self trailers }.
	self
		assertCollection: (GRPCHTTP2HeaderFields associationsFrom: (self clientFrame: H2HeadersFrame) headers)
		includesAll: { ('grpc-encoding' -> 'gzip') }.
	self assert: (self clientFrame: H2DataFrame) bytes equals: (GRPCMessageFramer frameMessage: request payload compressed: true)
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testSendsSettingsHeadersAndPayload [
	"Two and a half seconds of deadline make three for the socket, which counts whole seconds."

	| settings request data |
	request := self request: 'trace-payload' asByteArray.
	request timeoutNanos: 2500000000.
	request metadata addKey: 'x-request-id' value: 'abc123'.
	self execute: request against: {
			self responseHeaders.
			(self message: #[  ]).
			self trailers }.
	settings := self clientFrames select: [ :each | each class = H2SettingsFrame ].
	self assert: (settings collect: [ :each | each isAcknowledgment ]) equals: #( false true ).
	self assertCollection: settings first entries includesAll: { (2 -> 0) }.
	self assertCollection: (GRPCHTTP2HeaderFields associationsFrom: (self clientFrame: H2HeadersFrame) headers) includesAll: {
			('grpc-timeout' -> '2500000u').
			('x-request-id' -> 'abc123') }.
	data := self clientFrame: H2DataFrame.
	self assert: data bytes equals: request framedPayload.
	self assert: data isEndOfStream.
	self assert: stream timeoutSeconds equals: 3
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testSynthesizesStatusWhenGrpcTrailersAreMissing [

	| response |
	response := self execute: (self request: #[  ]) against: { (self
		             headers: {
			             (':status' -> '503').
			             ('content-type' -> 'application/grpc+proto') }
		             endStream: true) }.
	self assert: response status codeName equals: 'UNAVAILABLE'.
	self assert: response status message equals: 'HTTP status code 503 with content-type application/grpc+proto'.
	self assert: stream isClosed
]

{ #category : 'tests' }
GRPCHTTP2TransportTest >> testUsesGrpcStatusFromTrailersOnlyResponse [

	| response |
	response := self execute: (self request: #[  ]) against: { (self
		             headers: {
			             (':status' -> '200').
			             ('content-type' -> 'application/grpc+proto').
			             ('grpc-status' -> '14').
			             ('grpc-message' -> 'temporarily%20down') }
		             endStream: true) }.
	self assert: response status codeName equals: 'UNAVAILABLE'.
	self assert: response status message equals: 'temporarily down'.
	self assert: response payload equals: nil.
	self assert: stream isClosed
]

{ #category : 'helpers' }
GRPCHTTP2TransportTest >> trailers [

	^ self headers: { ('grpc-status' -> '0') } endStream: true
]
