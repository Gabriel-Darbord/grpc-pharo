"
I am the session of a client in a test. A GRPCTLSTestClientContext creates me.

	session := aGRPCTLSTestClientContext newSessionFor: 'localhost'.
	session updateKeys
"
Class {
	#name : 'GRPCTLSTestClientSession',
	#superclass : 'GRPCTLSSession',
	#instVars : [
		'protocols'
	],
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'private - opening' }
GRPCTLSTestClientSession >> offeredProtocols [

	^ ByteArray streamContents: [ :out |
			  protocols do: [ :each |
					  out
						  nextPut: each size;
						  nextPutAll: each utf8Encoded ] ]
]

{ #category : 'private - opening' }
GRPCTLSTestClientSession >> prepare [

	^ protocols ifEmpty: [ self setServerName ] ifNotEmpty: [ super prepare ]
]

{ #category : 'initialization' }
GRPCTLSTestClientSession >> protocols: aCollection [

	protocols := aCollection
]

{ #category : 'handshake' }
GRPCTLSTestClientSession >> serverCertificate [
	"A GRPCTLSCertificate"

	^ self whileOpen: [ :address | GRPCTLSCertificate at: (self ssl certificateOfSession: (self ssl sessionOf: address)) ]
]

{ #category : 'data' }
GRPCTLSTestClientSession >> updateKeys [
	"Asks the server for an answer each time."

	self attempt: [ :address | GRPCTestLibSSL uniqueInstance updateKeys: address type: 1 ].
	self attempt: [ :address | GRPCTestLibSSL uniqueInstance shakeHands: address ]
]

{ #category : 'handshake' }
GRPCTLSTestClientSession >> version [

	^ self whileOpen: [ :address | GRPCTestLibSSL uniqueInstance versionOf: address ]
]
