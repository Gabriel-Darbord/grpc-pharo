"
I am the key of a certificate, given from memory. OpenSSL reads it at once and keeps it. I only know its address, so no inspector and no saved image shows the key.

	GRPCTLSPrivateKey fromPem: aStringOrByteArray password: nil

I signal no error when this is no key, or when the password is wrong. obstacle says so, and the context that needs me signals it. The key and the password are then no longer on the stack, which Pharo writes to PharoDebug.log. An image that was saved and started again has lost me, and obstacle says that too.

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

	^ self new setPem: aStringOrByteArray password: (GRPCTLSSecret from: (aStringOrNil ifNil: [ '' ]))
]

{ #category : 'private' }
GRPCTLSPrivateKey >> crypto [

	^ GRPCLibCrypto uniqueInstance
]

{ #category : 'testing' }
GRPCTLSPrivateKey >> obstacle [
	"Why I cannot be used, or nil"

	handle ifNil: [ ^ 'this is no key in PEM, or its password is wrong' ].
	^ handle isFree ifTrue: [ 'the image was started again, and the key has to be given again' ]
]

{ #category : 'private' }
GRPCTLSPrivateKey >> open: aByteArray password: aGRPCTLSSecret [

	| address bio |
	self crypto clearErrors.
	bio := self crypto newMemoryWith: aByteArray.
	bio isNull ifTrue: [ ^ self ].
	address := [ self crypto readKeyOf: bio password: aGRPCTLSSecret data ] ensure: [ self crypto freeBIO: bio ].
	self crypto clearErrors.
	address isNull ifTrue: [ ^ self ].
	handle := GRPCOpenSSLHandle
		          on: address
		          library: self crypto
		          freeSelector: #freeKey:
		          owner: self
]

{ #category : 'accessing' }
GRPCTLSPrivateKey >> origin [

	^ 'memory'
]

{ #category : 'initialization' }
GRPCTLSPrivateKey >> setPem: aStringOrByteArray password: aGRPCTLSSecret [
	"Signals nothing, see the comment of the class. The memory of an object that is gone is not empty, and a saved image can still have it. So I overwrite a copy that I made."

	| bytes |
	[
		bytes := aStringOrByteArray asByteArray.
		aGRPCTLSSecret obstacle ifNil: [ GRPCOpenSSLLibrary critical: [ self open: bytes password: aGRPCTLSSecret ] ].
		bytes == aStringOrByteArray ifFalse: [ bytes atAllPut: 0 ] ]
		on: Error
		do: [ :error | error return ].
	aGRPCTLSSecret free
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
