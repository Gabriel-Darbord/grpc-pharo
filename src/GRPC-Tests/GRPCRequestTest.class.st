Class {
	#name : 'GRPCRequestTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCRequestTest >> testBuildsHeadersWithPseudoHeadersTimeoutAndMetadata [

	| endpoint metadata request headers |
	endpoint := GRPCEndpoint scheme: 'http' host: 'collector' port: 4317.
	metadata := GRPCMetadata new.
	metadata
		addKey: 'authorization' value: 'Bearer 42';
		addKey: 'trace-bin' value: #[ 1 2 3 ].
	request := GRPCRequest
		service: 'opentelemetry.proto.collector.trace.v1.TraceService'
		method: 'Export'
		payload: #[ 16 32 ].
	request
		timeoutNanos: 100000000;
		metadata: metadata;
		userAgent: 'grpc-pharo/test'.
	headers := request headerFieldsForEndpoint: endpoint.
	self assert: (headers at: 1) equals: ':method' -> 'POST'.
	self assert: (headers at: 2) equals: ':scheme' -> 'http'.
	self
		assert: (headers at: 3)
		equals:
		':path' -> '/opentelemetry.proto.collector.trace.v1.TraceService/Export'.
	self assert: (headers at: 4) equals: ':authority' -> 'collector:4317'.
	self assert: (headers at: 5) equals: 'grpc-timeout' -> '100000u'.
	self assert: (headers at: 6) equals: 'te' -> 'trailers'.
	self assert: (headers at: 7) equals: 'content-type' -> 'application/grpc+proto'.
	self assert: (headers at: 8) equals: 'grpc-accept-encoding' -> 'identity,gzip'.
	self assert: (headers at: 9) equals: 'user-agent' -> 'grpc-pharo/test'.
	self assert: (headers at: 10) equals: 'authorization' -> 'Bearer 42'.
	self assert: (headers at: 11) equals: 'trace-bin' -> 'AQID'
]

{ #category : 'tests' }
GRPCRequestTest >> testResponseLimitsAreOptInAndValidated [

	| request |
	request := GRPCRequest service: 'test.Service' method: 'Call' payload: #[].
	self assert: request maxResponseSize isNil.
	request maxResponseSize: 0.
	self assert: request maxResponseSize equals: 0.
	request maxResponseSize: 2.
	self assert: request maxResponseSize equals: 2.
	request maxResponseSize: nil.
	self assert: request maxResponseSize isNil.
	#(-1 1.5 '2') do: [ :invalid |
		self should: [ request maxResponseSize: invalid ] raise: Error ]
]

{ #category : 'tests' }
GRPCRequestTest >> testTimeoutFormattingMatchesGrpcRules [

	| cases |
	cases := {
			1 -> '1n'.
			99999999 -> '99999999n'.
			100000000 -> '100000u'.
			99999999999 -> '99999999u'.
			100000000000 -> '100000m'.
			99999999999999 -> '99999999m'.
			100000000000000 -> '100000S'.
			99999999999999999 -> '99999999S'.
			100000000000000000 -> '1666666M'.
			6000000000000000000 -> '1666666H' }.
	cases do: [ :each |
		self
			assert: (GRPCRequest timeoutHeaderValueForNanos: each key)
			equals: each value ]
]

{ #category : 'tests' }
GRPCRequestTest >> testAcceptsOnlyEncodingsItCanRead [

	| request |
	request := GRPCRequest service: 'test.Service' method: 'Call' payload: #[  ].
	request acceptedMessageEncodings: #( 'identity' ).
	self assert: request grpcAcceptEncodingHeaderValue equals: 'identity'.
	self should: [ request acceptedMessageEncodings: #( 'gzip' 'deflate' ) ] raise: GRPCProtocolError
]

{ #category : 'tests' }
GRPCRequestTest >> testDeadlineLetsAFastBlockAnswer [

	| request |
	request := GRPCRequest service: 'test.Service' method: 'Call' payload: #[  ].
	self assert: (request valueWithinDeadline: [ 1 ]) equals: 1.
	request timeoutNanos: 10 * 1000 * 1000 * 1000.
	self assert: (request valueWithinDeadline: [ 2 ]) equals: 2
]
