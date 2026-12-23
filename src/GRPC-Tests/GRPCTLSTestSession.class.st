"
I am the server side of my superclass. A GRPCTLSTestContext creates me.

	session := aGRPCTLSTestContext newSessionFor: ''.
	session handshake.
	session clientSaysServerName. ""'localhost'""
	session updateKeys
"
Class {
	#name : 'GRPCTLSTestSession',
	#superclass : 'GRPCTLSSession',
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'handshake' }
GRPCTLSTestSession >> applicationProtocol [
	"The stream is only strict about its server."

	^ 'h2'
]

{ #category : 'handshake' }
GRPCTLSTestSession >> clientSaysServerName [
	"Answers nil when it told none."

	| name |
	name := self whileOpen: [ :address | self ssl serverNameOf: address type: 0 ].
	^ name isNull ifFalse: [ name bytesFromCString utf8Decoded ]
]

{ #category : 'private' }
GRPCTLSTestSession >> ssl [

	^ GRPCTestLibSSL uniqueInstance
]

{ #category : 'data' }
GRPCTLSTestSession >> updateKeys [
	"The next data has new keys, and asks the client to change its own. Only TLS 1.3 has this."

	self attempt: [ :address | self ssl updateKeys: address type: 1 ]
]

{ #category : 'handshake' }
GRPCTLSTestSession >> version [

	^ self whileOpen: [ :address | self ssl versionOf: address ]
]
