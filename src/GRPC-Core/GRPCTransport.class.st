"
I bring a request to a server and answer its response. GRPCHTTP2Transport does so over the network. A test can use a subclass that needs no server:

	GRPCTransport << #MyTransport
		slots: {};
		package: 'MyTests'

	MyTransport >> executeUnaryRequest: aRequest endpoint: anEndpoint defaultMetadata: aMetadata userAgent: aString
		^ GRPCResponse new
			  status: GRPCStatus ok;
			  yourself
"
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

{ #category : 'executing' }
GRPCTransport >> openStream: aGRPCRequest endpoint: aGRPCEndpoint defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [
	"Answers a GRPCStreamingCall."

	self subclassResponsibility
]
