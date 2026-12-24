"
I am the key of a certificate, in a PEM file. OpenSSL reads the file each time a context needs the key, and nothing of it comes into the image.

	GRPCTLSKeyFile file: 'server.key'.
	GRPCTLSKeyFile file: 'server.key' password: (GRPCTLSSecret from: 'its password')

GRPCTLSPrivateKey has the same messages, for a key that is given from memory.
"
Class {
	#name : 'GRPCTLSKeyFile',
	#superclass : 'Object',
	#instVars : [
		'pem',
		'password'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCTLSKeyFile class >> file: aFileReferenceOrString [

	^ self file: aFileReferenceOrString password: nil
]

{ #category : 'instance creation' }
GRPCTLSKeyFile class >> file: aFileReferenceOrString password: aGRPCTLSSecretOrNil [

	^ self new setPem: (GRPCTLSPem file: aFileReferenceOrString) password: aGRPCTLSSecretOrNil
]

{ #category : 'private' }
GRPCTLSKeyFile >> crypto [

	^ GRPCLibCrypto uniqueInstance
]

{ #category : 'testing' }
GRPCTLSKeyFile >> obstacle [
	"Why I cannot be read at all, or nil"

	^ (password isNotNil and: [ password isLost ])
		  ifTrue: [ 'the image was started again, and its password has to be given again' ]
		  ifFalse: [ pem obstacle ]
]

{ #category : 'accessing' }
GRPCTLSKeyFile >> origin [

	^ pem origin
]

{ #category : 'private' }
GRPCTLSKeyFile >> passwordData [
	"Without a password there is an empty one, or OpenSSL would ask for it on the terminal."

	^ password ifNil: [ #[ 0 ] ] ifNotNil: [ password data ]
]

{ #category : 'initialization' }
GRPCTLSKeyFile >> setPem: aGRPCTLSPem password: aGRPCTLSSecretOrNil [

	pem := aGRPCTLSPem.
	password := aGRPCTLSSecretOrNil
]

{ #category : 'accessing' }
GRPCTLSKeyFile >> stamp [

	^ {
		  pem stamp.
		  password }
]

{ #category : 'reading' }
GRPCTLSKeyFile >> valueWithAddress: aBlock [
	"Gives the block the address of the key, and answers what it answers. Answers 0 when there is no key, and OpenSSL knows why. Who asks holds OpenSSL."

	| address |
	address := self crypto readKeyFrom: pem password: self passwordData.
	address isNull ifTrue: [ ^ 0 ].
	^ [ aBlock value: address ] ensure: [ self crypto freeKey: address ]
]
