"
I am the key of a certificate, given from memory. OpenSSL reads it at once and keeps it. I only know its address, so no inspector and no saved image shows the key.

	GRPCTLSPrivateKey fromPem: aStringOrByteArray password: nil

I signal a GRPCTLSError when this is no key, or when the password is wrong. An image that was saved and started again has lost me, and obstacle says so.

GRPCTLSKeyFile has the same messages, for a key in a file.
"
Class {
	#name : 'GRPCTLSPrivateKey',
	#superclass : 'Object',
	#instVars : [
		'handle'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCTLSPrivateKey class >> fromPem: aStringOrByteArray password: aStringOrNil [

	^ self new setPem: (GRPCTLSPem bytes: aStringOrByteArray) password: (aStringOrNil ifNil: [ '' ])
]

{ #category : 'private' }
GRPCTLSPrivateKey >> crypto [

	^ GRPCLibCrypto uniqueInstance
]

{ #category : 'testing' }
GRPCTLSPrivateKey >> obstacle [
	"Why I cannot be used, or nil"

	^ handle isFree ifTrue: [ 'the image was started again, and the key has to be given again' ]
]

{ #category : 'accessing' }
GRPCTLSPrivateKey >> origin [

	^ 'memory'
]

{ #category : 'initialization' }
GRPCTLSPrivateKey >> setPem: aGRPCTLSPem password: aString [

	| secret |
	secret := GRPCTLSSecret from: aString.
	GRPCOpenSSLLibrary critical: [
			self crypto clearErrors.
			handle := GRPCOpenSSLHandle
				          on: (self crypto readKeyFrom: aGRPCTLSPem password: secret data)
				          library: self crypto
				          freeSelector: #freeKey:
				          owner: self.
			secret free.
			self crypto clearErrors ].
	handle isFree ifTrue: [
		GRPCTLSError signal: 'The key cannot be read from memory: this is no key in PEM, or its password is wrong' ]
]

{ #category : 'accessing' }
GRPCTLSPrivateKey >> stamp [

	^ self
]

{ #category : 'reading' }
GRPCTLSPrivateKey >> valueWithAddress: aBlock [
	"Gives the block the address of the key, and answers what it answers. Who asks holds OpenSSL, and has asked for an obstacle first."

	^ aBlock value: handle address
]
