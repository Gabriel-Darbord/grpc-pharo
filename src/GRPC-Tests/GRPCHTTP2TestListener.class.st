"
I listen for clients, and give a server the same kind of socket as the client has, so that it can use the same streams.

	listener := GRPCHTTP2TestListener newOnLoopback.
	socket := listener waitForAcceptFor: 5
"
Class {
	#name : 'GRPCHTTP2TestListener',
	#superclass : 'GRPCHTTP2Socket',
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCHTTP2TestListener class >> newOnLoopback [
	"On a free port of this machine, see localPort"

	| listener |
	listener := self newTCP.
	listener listenOn: 0 backlogSize: 8 interface: NetNameResolver loopBackAddress.
	^ listener
]

{ #category : 'connection open/close' }
GRPCHTTP2TestListener >> accept [

	^ GRPCHTTP2Socket acceptFrom: self
]
