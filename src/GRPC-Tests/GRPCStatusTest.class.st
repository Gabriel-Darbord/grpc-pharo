"
I check the status that is made from the trailers of a server, or from its HTTP status when it sends none.
"
Class {
	#name : 'GRPCStatusTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCStatusTest >> messageFrom: aString [

	^ (GRPCStatus fromTrailers: (GRPCMetadata fromHttpHeaderAssociations: {
		    ('grpc-status' -> '2').
		    ('grpc-message' -> aString) })) message
]

{ #category : 'tests' }
GRPCStatusTest >> testDecodesTheBytesOfAMessage [

	self assert: (self messageFrom: '10%25 %e2%82%AC') equals: '10% ' , (Character value: 8364) asString
]

{ #category : 'tests' }
GRPCStatusTest >> testLeavesWhatIsNotEncoded [
	"A server should encode everything but ASCII, and a client should still show what one that does not has sent."

	| euro |
	euro := Character value: 8364.
	self assert: (self messageFrom: ('5{1}%20or 10%' format: { euro asString })) equals: ('5{1} or 10%' format: { euro asString }).
	self assert: (self messageFrom: '%zz%2') equals: '%zz%2'.
	self assert: (self messageFrom: 'not UTF-8 %FF') equals: 'not UTF-8 %FF'
]

{ #category : 'tests' }
GRPCStatusTest >> testParsesStatusFromTrailers [

	| metadata status |
	metadata := GRPCMetadata fromHttpHeaderAssociations: {
		            ('grpc-status' -> '14').
		            ('grpc-message' -> 'collector%20temporarily%20busy').
		            ('grpc-status-details-bin' -> 'AQI=') }.
	status := GRPCStatus fromTrailers: metadata.
	self assert: status code equals: 14.
	self assert: status codeName equals: 'UNAVAILABLE'.
	self assert: status message equals: 'collector temporarily busy'.
	self assert: status details equals: #[ 1 2 ]
]

{ #category : 'tests' }
GRPCStatusTest >> testSynthesizesStatusFromHttpStatus [

	| status |
	status := GRPCStatus synthesizedFromHttpStatus: 404 contentType: 'text/plain'.
	self assert: status codeName equals: 'UNIMPLEMENTED'.
	self assert: status message equals: 'HTTP status code 404 with content-type text/plain'
]
