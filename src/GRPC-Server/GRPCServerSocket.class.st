"
I listen for connections, and accept each one as a socket of my own class, which one process can read while another one writes.

	listener := GRPCServerSocket newTCP.
	listener listenOn: 0 backlogSize: 128 interface: NetNameResolver loopBackAddress.
	listener waitForAcceptFor: 1 ""a GRPCServerSocket, or nil""
"
Class {
	#name : 'GRPCServerSocket',
	#superclass : 'GRPCHTTP2Socket',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'connecting' }
GRPCServerSocket >> accept [
	"Answers nil when the client has gone before it was accepted. Pharo then collects all garbage and tries again, which a client could ask for again and again."

	| accepted |
	accepted := self class basicNew
		            initialize;
		            acceptFrom: self;
		            yourself.
	accepted isValid ifTrue: [ ^ accepted ].
	accepted destroy.
	^ nil
]
