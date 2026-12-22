"
I check how metadata goes to HTTP headers and comes back, and what may not be sent.
"
Class {
	#name : 'GRPCMetadataTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCMetadataTest >> testDecodesCommaJoinedBinaryHeadersIntoSeparateEntries [

	| metadata |
	metadata := GRPCMetadata fromHttpHeaderAssociations: { ('trace-bin' -> 'AQI,AwQ=') }.
	self assert: (metadata allValuesAt: 'trace-bin') equals: {
		#[ 1 2 ].
		#[ 3 4 ] }
]

{ #category : 'tests' }
GRPCMetadataTest >> testEncodesAsciiAndBinaryHeadersForHttp [

	| metadata |
	metadata := GRPCMetadata new.
	metadata
		addKey: 'authorization' value: 'Bearer 42';
		addKey: 'trace-bin' value: #[ 1 2 3 ].
	self assert: metadata httpHeaderAssociations asArray equals: {
		('authorization' -> 'Bearer 42').
		('trace-bin' -> 'AQID') }
]

{ #category : 'tests' }
GRPCMetadataTest >> testKeepsEmptyBinaryValues [

	| metadata |
	metadata := GRPCMetadata new.
	metadata addKey: 'trace-bin' value: #[  ].
	self assert: metadata httpHeaderAssociations asArray equals: { ('trace-bin' -> '') }.
	{
		('' -> { #[  ] }).
		('AQI,,AwQ=' -> {
			 #[ 1 2 ].
			 #[  ].
			 #[ 3 4 ] }).
		('AQI, ' -> {
			 #[ 1 2 ].
			 #[  ] }) } do: [ :each |
		metadata := GRPCMetadata fromHttpHeaderAssociations: { ('trace-bin' -> each key) }.
		self assert: (metadata allValuesAt: 'trace-bin') equals: each value ]
]

{ #category : 'tests' }
GRPCMetadataTest >> testRejectsInvalidOutgoingMetadata [

	| metadata |
	metadata := GRPCMetadata new.
	{
		('Bad-Key' -> 'value').
		('' -> 'value').
		('key' -> '').
		('key' -> #[ 1 ]).
		('key' -> String lf).
		('key-bin' -> 'text') } do: [ :each | self should: [ metadata addKey: each key value: each value ] raise: GRPCProtocolError ].
	self assertEmpty: metadata
]
