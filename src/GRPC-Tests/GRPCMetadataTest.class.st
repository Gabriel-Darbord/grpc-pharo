Class {
	#name : 'GRPCMetadataTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCMetadataTest >> testDecodesCommaJoinedBinaryHeadersIntoSeparateEntries [

	| metadata values |
	metadata := GRPCMetadata fromHttpHeaderAssociations: {
			'trace-bin' -> 'AQI,AwQ=' }.
	values := metadata allValuesAt: 'trace-bin'.
	self assert: values size equals: 2.
	self assert: values first equals: #[ 1 2 ].
	self assert: values second equals: #[ 3 4 ]
]

{ #category : 'tests' }
GRPCMetadataTest >> testEncodesAsciiAndBinaryHeadersForHttp [

	| metadata headers |
	metadata := GRPCMetadata new.
	metadata
		addKey: 'authorization' value: 'Bearer 42';
		addKey: 'trace-bin' value: #[ 1 2 3 ].
	headers := metadata httpHeaderAssociations.
	self assert: headers size equals: 2.
	self assert: headers first equals: 'authorization' -> 'Bearer 42'.
	self assert: headers second equals: 'trace-bin' -> 'AQID'
]

{ #category : 'tests' }
GRPCMetadataTest >> testRejectsInvalidOutgoingMetadataKeys [

	| metadata |
	metadata := GRPCMetadata new.
	self
		should: [ metadata addKey: 'Bad-Key' value: 'value' ]
		raise: GRPCProtocolError
]
