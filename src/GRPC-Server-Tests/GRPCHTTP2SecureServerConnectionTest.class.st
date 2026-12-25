"
I run the tests of my superclass over TLS.

	GRPCHTTP2SecureServerConnectionTest suite run
"
Class {
	#name : 'GRPCHTTP2SecureServerConnectionTest',
	#superclass : 'GRPCHTTP2ServerConnectionTest',
	#traits : 'TGRPCSecureServer',
	#classTraits : 'TGRPCSecureServer classTrait',
	#category : 'GRPC-Server-Tests-TLS',
	#package : 'GRPC-Server-Tests',
	#tag : 'TLS'
}
