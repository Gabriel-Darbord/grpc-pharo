"
I hold a password in the memory of OpenSSL and not in the image. An inspector, an error or a saved image shows no more of it than an address, and OpenSSL overwrites it when I am freed.

	secret := GRPCTLSSecret from: 'the password of the key'.
	secret obstacle. ""nil, or why it cannot be used: after the image was saved and started again, it has to be given again""
	secret data

I signal no error when I am made. The password would be on the stack, which Pharo writes to PharoDebug.log.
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

	handle ifNotNil: [ handle free ]
]

{ #category : 'testing' }
GRPCTLSSecret >> obstacle [
	"Why I cannot be used, or nil"

	handle ifNil: [ ^ 'its password is not a text' ].
	^ handle isFree ifTrue: [ 'the image was started again, and its password has to be given again' ]
]

{ #category : 'initialization' }
GRPCTLSSecret >> setBytes: aByteArray [
	"Overwrites them, for the memory of an object that is gone is not empty. C wants a zero at the end."

	GRPCOpenSSLLibrary critical: [
			handle := GRPCOpenSSLHandle
				          on: (self crypto newMemoryWith: aByteArray)
				          library: self crypto
				          freeSelector: #freeBIO:
				          owner: self.
			self crypto write: handle address from: #[ 0 ] count: 1 ].
	aByteArray atAllPut: 0
]

{ #category : 'initialization' }
GRPCTLSSecret >> setText: aString [
	"Signals nothing, see the comment of the class. Without OpenSSL, the context that needs me says so."

	[
		GRPCOpenSSLLibrary version.
		self setBytes: aString utf8Encoded ]
		on: Error
		do: [ :error | error return ]
]
