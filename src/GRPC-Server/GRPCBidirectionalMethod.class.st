"
I take a stream of messages and answer another one. My handler gets the call, with which it receives and sends in any order. Its value has no meaning.

	server service: 'demo.Echo' method: 'Chat' bidirectional: [ :call |
		call messagesDo: [ :message | call send: message ] ]
"
Class {
	#name : 'GRPCBidirectionalMethod',
	#superclass : 'GRPCServerMethod',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'running' }
GRPCBidirectionalMethod >> runWith: aGRPCServerCall [

	handler cull: aGRPCServerCall
]
