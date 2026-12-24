"
I take one message and answer a stream of them. My handler gets the message and the call, with which it sends. Its value has no meaning.

	server service: 'demo.Bytes' method: 'Split' serverStreaming: [ :message :call |
		message do: [ :byte | call send: (ByteArray with: byte) ] ]
"
Class {
	#name : 'GRPCServerStreamingMethod',
	#superclass : 'GRPCServerMethod',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'running' }
GRPCServerStreamingMethod >> runWith: aGRPCServerCall [

	handler cull: aGRPCServerCall receiveOnly cull: aGRPCServerCall
]
