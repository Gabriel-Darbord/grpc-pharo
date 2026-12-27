"
I carry the bytes of one client of a GRPCServer.

	GRPCServerSocketTransport on: listener accept

When the server closes a connection, it still reads for a short time what comes, so that its last bytes are not lost. It does that above the priority of the handlers. A client that never stops sending would then hold up the calls of all the others, so I pause between two reads.
"
Class {
	#name : 'GRPCServerSocketTransport',
	#superclass : 'H2SocketTransport',
	#instVars : [
		'isClosing'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'closing' }
GRPCServerSocketTransport >> closeWithin: milliseconds [

	isClosing := true.
	super closeWithin: milliseconds
]

{ #category : 'initialization' }
GRPCServerSocketTransport >> initialize [

	super initialize.
	isClosing := false
]

{ #category : 'receiving' }
GRPCServerSocketTransport >> receiveInto: aByteArray startingAt: anInteger [

	isClosing ifTrue: [ (Delay forMilliseconds: 1) wait ].
	^ super receiveInto: aByteArray startingAt: anInteger
]
