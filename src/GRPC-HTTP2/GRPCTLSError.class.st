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
