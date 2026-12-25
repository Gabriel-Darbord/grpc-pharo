"
I run the tests of my superclass over TLS.

	GRPCSecureServerCallTest suite run
"
Class {
	#name : 'GRPCSecureServerCallTest',
	#superclass : 'GRPCServerCallTest',
	#traits : 'TGRPCSecureServer',
	#classTraits : 'TGRPCSecureServer classTrait',
	#category : 'GRPC-Server-Tests-TLS',
	#package : 'GRPC-Server-Tests',
	#tag : 'TLS'
}
