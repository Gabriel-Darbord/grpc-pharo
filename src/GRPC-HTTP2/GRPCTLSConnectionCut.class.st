"
I signal that a connection with TLS ended although the server did not say so (close_notify). Something may be missing at the end of what was read. Anybody on the way to the server can end a connection like this.

	[ stream next: 9 ] on: GRPCTLSConnectionCut do: [ :error | error messageText ]
"
Class {
	#name : 'GRPCTLSConnectionCut',
	#superclass : 'GRPCTLSError',
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}
