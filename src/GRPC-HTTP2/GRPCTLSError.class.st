"
I signal that TLS failed: the certificate of the server is refused, one of the two sides ends the handshake, or a setting cannot be used. My message says what is wrong.

	[ stream connect ] on: GRPCTLSError do: [ :error | error messageText ]

The transport turns me into a GRPCTransportError, as it does with the errors of the network.
"
Class {
	#name : 'GRPCTLSError',
	#superclass : 'NetworkError',
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCTLSError class >> from: anH2TLSError [
	"The same problem, for who knows only the errors of this library"

	^ self new
		  messageText: anH2TLSError messageText;
		  yourself
]
