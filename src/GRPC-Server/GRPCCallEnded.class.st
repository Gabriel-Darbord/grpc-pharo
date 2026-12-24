"
I am signalled when a process uses a call that is over: the client cancelled it, its deadline passed, the connection broke, or the handler has already answered.

	[ call send: bytes ] on: GRPCCallEnded do: [ :error | error return ]

The process of the handler is ended with its call and seldom sees me. A process that the handler started itself does.
"
Class {
	#name : 'GRPCCallEnded',
	#superclass : 'GRPCStatusError',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}
