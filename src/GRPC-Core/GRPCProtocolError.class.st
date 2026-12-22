"
I am signalled when bytes do not follow gRPC or HTTP/2, or when a request asks for what they do not allow.

	GRPCMetadata new addKey: 'Not Lowercase' value: 'x' ""signals me""
"
Class {
	#name : 'GRPCProtocolError',
	#superclass : 'Error',
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}
