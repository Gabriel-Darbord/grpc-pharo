"
I check the headers, the deadline and the limits of a request. GRPCHTTP2TransportTest checks what is sent.
"
Class {
	#name : 'GRPCRequestTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCRequestTest >> testAcceptsOnlyEncodingsItCanRead [

	| request |
	request := GRPCRequest service: 'test.Service' method: 'Call' payload: #[  ].
	request acceptedMessageEncodings: #( 'identity' ).
	self assert: request grpcAcceptEncodingHeaderValue equals: 'identity'.
	self should: [ request acceptedMessageEncodings: #( 'gzip' 'deflate' ) ] raise: GRPCProtocolError
]

{ #category : 'tests' }
GRPCRequestTest >> testBuildsHeadersWithPseudoHeadersTimeoutAndMetadata [

	| request |
	request := GRPCRequest service: 'opentelemetry.proto.collector.trace.v1.TraceService' method: 'Export' payload: #[ 16 32 ].
	request
		timeoutNanos: 100000000;
		userAgent: 'grpc-pharo/test'.
	request metadata
		addKey: 'authorization' value: 'Bearer 42';
		addKey: 'trace-bin' value: #[ 1 2 3 ].
	self assert: (request headerFieldsForEndpoint: (GRPCEndpoint scheme: 'http' host: 'collector' port: 4317)) equals: {
		(':method' -> 'POST').
		(':scheme' -> 'http').
		(':path' -> '/opentelemetry.proto.collector.trace.v1.TraceService/Export').
		(':authority' -> 'collector:4317').
		('grpc-timeout' -> '100000u').
		('te' -> 'trailers').
		('content-type' -> 'application/grpc+proto').
		('grpc-accept-encoding' -> 'identity,gzip').
		('user-agent' -> 'grpc-pharo/test').
		('authorization' -> 'Bearer 42').
		('trace-bin' -> 'AQID') }
]

{ #category : 'tests' }
GRPCRequestTest >> testDeadlineLetsAFastBlockAnswer [

	| request |
	request := GRPCRequest service: 'test.Service' method: 'Call' payload: #[  ].
	self assert: (request valueWithinDeadline: [ 1 ]) equals: 1.
	request timeoutNanos: 10 * 1000 * 1000 * 1000.
	self assert: (request valueWithinDeadline: [ 2 ]) equals: 2
]

{ #category : 'tests' }
GRPCRequestTest >> testResponseLimitsAreOptInAndValidated [

	| request |
	request := GRPCRequest service: 'test.Service' method: 'Call' payload: #[  ].
	self assert: request maxResponseSize equals: nil.
	#( 0 2 nil ) do: [ :each |
		request maxResponseSize: each.
		self assert: request maxResponseSize equals: each ].
	#( -1 1.5 '2' ) do: [ :each |
		self
			should: [ request maxResponseSize: each ]
			raise: Error
			whoseDescriptionIncludes: 'non-negative integer or nil'
			description: 'The error says what is allowed' ]
]

{ #category : 'tests' }
GRPCRequestTest >> testTimeoutFormattingMatchesGrpcRules [

	| cases |
	cases := {
		         (1 -> '1n').
		         (99999999 -> '99999999n').
		         (100000000 -> '100000u').
		         (99999999999 -> '99999999u').
		         (100000000000 -> '100000m').
		         (99999999999999 -> '99999999m').
		         (100000000000000 -> '100000S').
		         (99999999999999999 -> '99999999S').
		         (100000000000000000 -> '1666666M').
		         (6000000000000000000 -> '1666666H') }.
	cases do: [ :each | self assert: (GRPCRequest timeoutHeaderValueForNanos: each key) equals: each value ]
]
