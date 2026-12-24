"
I take a stream of messages and answer one. My handler gets the call, from which it receives, and its value is the answer, a ByteArray.

	server service: 'demo.Sizes' method: 'Sum' clientStreaming: [ :call |
		| sum |
		sum := 0.
		call messagesDo: [ :message | sum := sum + message size ].
		sum printString asByteArray ]
"
Class {
	#name : 'GRPCClientStreamingMethod',
	#superclass : 'GRPCServerMethod',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'running' }
GRPCClientStreamingMethod >> runWith: aGRPCServerCall [

	aGRPCServerCall sendOnly: (handler cull: aGRPCServerCall)
]
