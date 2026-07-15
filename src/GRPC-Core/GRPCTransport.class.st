Class {
	#name : 'GRPCTransport',
	#superclass : 'Object',
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'executing' }
GRPCTransport >> executeUnaryRequest: aGRPCRequest endpoint: aGRPCEndpoint defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [

	self subclassResponsibility
]
