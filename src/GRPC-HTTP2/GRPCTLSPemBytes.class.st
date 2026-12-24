"
I am PEM in memory, for example from a vault. I hold certificates, which are no secret. A key does not stay in me: see GRPCTLSPrivateKey.

	GRPCTLSPem bytes: aStringOrByteArray
"
Class {
	#name : 'GRPCTLSPemBytes',
	#superclass : 'GRPCTLSPem',
	#instVars : [
		'bytes'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'reading' }
GRPCTLSPemBytes >> newBIO [

	^ self crypto newMemoryWith: bytes
]

{ #category : 'accessing' }
GRPCTLSPemBytes >> origin [

	^ 'memory'
]

{ #category : 'initialization' }
GRPCTLSPemBytes >> setBytes: aByteArray [

	bytes := aByteArray
]

{ #category : 'accessing' }
GRPCTLSPemBytes >> stamp [

	^ bytes
]
