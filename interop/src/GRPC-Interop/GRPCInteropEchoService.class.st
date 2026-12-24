"
I send back what I get, so that the load program in interop/health/load can tell a wrong answer from a right one.

	server addService: GRPCInteropEchoService new

- Say answers its message.
- Talk answers each message of a stream, until the caller has no more.
- Repeat sends its message again and again, and stops only because the call ends.
"
Class {
	#name : 'GRPCInteropEchoService',
	#superclass : 'GRPCServerService',
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'registering' }
GRPCInteropEchoService >> registerOn: aGRPCServer [

	aGRPCServer
		service: self serviceName method: 'Say' unary: [ :message | message ];
		service: self serviceName method: 'Talk' bidirectional: [ :call | call messagesDo: [ :message | call send: message ] ];
		service: self serviceName method: 'Repeat' serverStreaming: [ :message :call | [ call send: message ] repeat ]
]

{ #category : 'accessing' }
GRPCInteropEchoService >> serviceName [

	^ 'grpcpharo.interop.Echo'
]
