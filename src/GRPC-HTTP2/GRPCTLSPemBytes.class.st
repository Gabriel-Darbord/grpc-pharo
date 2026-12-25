"
I am PEM in memory, for example from a vault. I hold certificates, which are no secret.

	GRPCTLSPem bytes: aStringOrByteArray

The text can also have a key, as many files do. I keep only the certificates of it, so that no key stays in the image. See GRPCTLSPrivateKey for the key.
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

{ #category : 'private' }
GRPCTLSPemBytes >> certificatesIn: aString [
	"From each line that begins a certificate to the line that ends it, or that begins something else. One without an end stays without it, and OpenSSL refuses it."

	| isCertificate |
	isCertificate := false.
	^ String streamContents: [ :out |
			  aString linesDo: [ :line |
					  (line includesSubstring: '-----BEGIN ') ifTrue: [ isCertificate := line includesSubstring: 'CERTIFICATE-----' ].
					  isCertificate ifTrue: [
							  out
								  nextPutAll: line;
								  lf ].
					  (line includesSubstring: '-----END ') ifTrue: [ isCertificate := false ] ] ]
]

{ #category : 'reading' }
GRPCTLSPemBytes >> newBIO [

	^ self crypto newMemoryWith: bytes
]

{ #category : 'accessing' }
GRPCTLSPemBytes >> origin [

	^ 'memory'
]

{ #category : 'initialization' }
GRPCTLSPemBytes >> setText: aString [

	bytes := (self certificatesIn: aString) asByteArray
]

{ #category : 'accessing' }
GRPCTLSPemBytes >> stamp [

	^ bytes
]
