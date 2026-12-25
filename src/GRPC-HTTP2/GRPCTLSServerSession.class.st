"
I am the server side of my superclass. A GRPCTLSServerContext creates me.

	session := aGRPCTLSServerContext newSession.
	session receive: bytes count: bytes size.
	session handshake.
	session clientCertificate ""a GRPCTLSCertificate, or nil""

OpenSSL calls the image back in the middle of the handshake, to choose the protocol. A process that is terminated in there would leave OpenSSL half way through a function, with memory that is then freed. A server terminates processes: when a handshake takes too long, and when it stops. So each step of the handshake runs in a process of its own, which nobody else knows, and the one that asked waits for it. It computes for some milliseconds and never waits for the network.
"
Class {
	#name : 'GRPCTLSServerSession',
	#superclass : 'GRPCTLSSession',
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'private - opening' }
GRPCTLSServerSession >> checkServerName [
	"The server is this side."

	
]

{ #category : 'handshake' }
GRPCTLSServerSession >> clientCertificate [
	"What the client has shown, a GRPCTLSCertificate, or nil. Ask once the handshake is finished: then the certificate has been checked."

	^ self whileOpen: [ :address |
			  | session certificate |
			  session := self ssl sessionOf: address.
			  certificate := session isNull
				                 ifTrue: [ session ]
				                 ifFalse: [ self ssl certificateOfSession: session ].
			  certificate isNull ifFalse: [ GRPCTLSCertificate at: certificate ] ]
]

{ #category : 'handshake' }
GRPCTLSServerSession >> handshake [
	"See the comment of the class for the process. An error there would end it, or an image without a window, so it comes back here as my failure."

	| done |
	isEstablished ifTrue: [ ^ true ].
	failure ifNotNil: [ self signalFailure ].
	done := Semaphore new.
	[
		[ super handshake ]
			on: Error
			do: [ :error | failure ifNil: [ failure := error description ] ].
		done signal ] forkAt: Processor activePriority named: 'gRPC server TLS handshake'.
	done wait.
	self isFree ifTrue: [ ConnectionClosed signal: 'The connection is closed' ].
	failure ifNotNil: [ self signalFailure ].
	^ isEstablished
]

{ #category : 'accessing' }
GRPCTLSServerSession >> peerName [

	^ 'client'
]

{ #category : 'private - opening' }
GRPCTLSServerSession >> prepare [

	^ nil
]

{ #category : 'accessing' }
GRPCTLSServerSession >> protocolRefusalText [

	^ 'The client did not offer HTTP/2 (h2) in the TLS handshake (ALPN), so it does not speak gRPC'
]

{ #category : 'private' }
GRPCTLSServerSession >> refusalStart [

	^ 'The certificate of the client is refused'
]

{ #category : 'private' }
GRPCTLSServerSession >> stepHandshakeOf: address [

	^ self ssl accept: address
]
