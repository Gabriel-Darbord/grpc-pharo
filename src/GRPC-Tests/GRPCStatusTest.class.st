Class {
	#name : 'GRPCStatusTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCStatusTest >> testParsesStatusFromTrailers [

	| metadata status |
	metadata := GRPCMetadata fromHttpHeaderAssociations: {
			'grpc-status' -> '14'.
			'grpc-message' -> 'collector%20temporarily%20busy'.
			'grpc-status-details-bin' -> 'AQI=' }.
	status := GRPCStatus fromTrailers: metadata.
	self assert: status code equals: 14.
	self assert: status codeName equals: 'UNAVAILABLE'.
	self assert: status message equals: 'collector temporarily busy'.
	self assert: status details equals: #[ 1 2 ]
]

{ #category : 'tests' }
GRPCStatusTest >> testSynthesizesStatusFromHttpStatus [

	| status |
	status := GRPCStatus
		synthesizedFromHttpStatus: 404
		contentType: 'text/plain'.
	self assert: status code equals: 12.
	self
		assert: (status message includesSubstring: 'HTTP status code 404')
]
