"
I take one message and answer one. My handler gets the message and the call, and its value is the answer, a ByteArray.

	server service: 'demo.Echo' method: 'Say' unary: [ :message :call | message ]
"
Class {
	#name : 'GRPCUnaryMethod',
	#superclass : 'GRPCServerMethod',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'running' }
GRPCUnaryMethod >> runWith: aGRPCServerCall [

	aGRPCServerCall sendOnly: (handler cull: aGRPCServerCall receiveOnly cull: aGRPCServerCall)
]
