"
I hold a password in the memory of OpenSSL and not in the image. An inspector, an error or a saved image shows no more of it than an address, and OpenSSL overwrites it when I am freed.

	secret := GRPCTLSSecret from: 'the password of the key'.
	secret isLost. ""true when the image was saved and started again: then it has to be given again""
"
Class {
	#name : 'GRPCTLSSecret',
	#superclass : 'Object',
	#instVars : [
		'handle'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCTLSSecret class >> from: aString [

	^ self new setText: aString
]

{ #category : 'private' }
GRPCTLSSecret >> crypto [

	^ GRPCLibCrypto uniqueInstance
]

{ #category : 'accessing' }
GRPCTLSSecret >> data [
	"The address of the text, which ends with a zero as C wants it. Who asks holds OpenSSL."

	^ self crypto dataOf: handle address
]

{ #category : 'freeing' }
GRPCTLSSecret >> free [

	handle free
]

{ #category : 'testing' }
GRPCTLSSecret >> isLost [

	^ handle isFree
]

{ #category : 'initialization' }
GRPCTLSSecret >> setText: aString [

	GRPCOpenSSLLibrary version. "signals when there is none"
	GRPCOpenSSLLibrary critical: [
			handle := GRPCOpenSSLHandle
				          on: (self crypto newMemoryWith: aString utf8Encoded , #[ 0 ])
				          library: self crypto
				          freeSelector: #freeBIO:
				          owner: self ]
]
