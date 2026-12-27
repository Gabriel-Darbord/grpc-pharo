"
I am the old name of H2LibSSL of pharo-http2, which has the bindings to OpenSSL. I am deprecated, and stay for programs that ask which library TLS uses:

	GRPCLibSSL uniqueInstance libraryName

New programs send this to H2LibSSL.
"
Class {
	#name : 'GRPCLibSSL',
	#superclass : 'H2LibSSL',
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'testing' }
GRPCLibSSL class >> isDeprecated [

	^ true
]
