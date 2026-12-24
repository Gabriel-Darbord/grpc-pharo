"
I am the context of a server that runs in the same image as the test.

	context := GRPCTLSTestContext certificate: aGRPCTLSTestCertificate.
	stream := GRPCHTTP2SecureStream on: aSocket context: context host: ''.
	stream connect

A test can make me strict, or strange:

	context := GRPCTLSTestContext certificate: aGRPCTLSTestCertificate with: [ :new |
		           new
			           clientAuthority: anotherGRPCTLSTestCertificate;
			           answerProtocol: #none;
			           newestVersion: 16r0303 ]
"
Class {
	#name : 'GRPCTLSTestContext',
	#superclass : 'GRPCTLSServerContext',
	#instVars : [
		'newestVersion',
		'clientAuthority',
		'callback',
		'answerBlock'
	],
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCTLSTestContext class >> certificate: aGRPCTLSTestCertificate [

	^ self certificate: aGRPCTLSTestCertificate with: [ :new |  ]
]

{ #category : 'instance creation' }
GRPCTLSTestContext class >> certificate: aGRPCTLSTestCertificate with: aBlock [

	| settings new |
	settings := GRPCTLSServerSettings certificateFile: aGRPCTLSTestCertificate file keyFile: aGRPCTLSTestCertificate keyFile.
	new := self new.
	aBlock value: new.
	new clientAuthority ifNotNil: [ :authority | settings requireClientCertificatesOf: authority file ].
	^ new
		  setSettings: settings stamps: #(  );
		  yourself
]

{ #category : 'configuring' }
GRPCTLSTestContext >> answerProtocol: aSymbol [
	"#none says nothing about the protocol (SSL_TLSEXT_ERR_NOACK), and #refused ends the handshake (SSL_TLSEXT_ERR_ALERT_FATAL)."

	self answerProtocolWith: [
			aSymbol = #none
				ifTrue: [ 3 ]
				ifFalse: [ 2 ] ]
]

{ #category : 'configuring' }
GRPCTLSTestContext >> answerProtocolWith: aBlock [
	"OpenSSL runs the block in the middle of the handshake. It answers one of the numbers of answerProtocol:."

	answerBlock := aBlock
]

{ #category : 'private' }
GRPCTLSTestContext >> answerProtocols [

	answerBlock ifNil: [ ^ self ].
	callback := FFICallback
		            signature:
		            #( int #( void #* ssl #, void #* chosen #, void #* chosenSize #, void #* offered #, uint offeredSize #, void #* argument ) )
		            block: [ :connection :chosen :chosenSize :offered :offeredSize :argument | answerBlock value ].
	self ssl setProtocolCallback: callback argument: ExternalAddress null context: self address
]

{ #category : 'configuring' }
GRPCTLSTestContext >> clientAuthority [

	^ clientAuthority
]

{ #category : 'configuring' }
GRPCTLSTestContext >> clientAuthority: aGRPCTLSTestCertificate [
	"A client then needs a certificate of this authority."

	clientAuthority := aGRPCTLSTestCertificate
]

{ #category : 'sessions' }
GRPCTLSTestContext >> newSessionFor: serverName [

	^ GRPCTLSTestSession context: self serverName: serverName
]

{ #category : 'configuring' }
GRPCTLSTestContext >> newestVersion: anInteger [
	"16r0303 is TLS 1.2, 16r0302 is TLS 1.1."

	newestVersion := anInteger
]

{ #category : 'private' }
GRPCTLSTestContext >> restrictProtocols [
	"1.1 is also asked for as the oldest, to make a server that is too old. OpenSSL 3 only speaks it with the lowest level of security."

	| problem |
	problem := super restrictProtocols.
	self answerProtocols.
	newestVersion ifNil: [ ^ problem ].
	self ssl
		setCipherList: (self asCString: 'DEFAULT:@SECLEVEL=0') context: self address;
		controlContext: self address
		command: 123
		number: newestVersion
		pointer: ExternalAddress null;
		controlContext: self address
		command: 124
		number: newestVersion
		pointer: ExternalAddress null.
	^ nil
]

{ #category : 'private' }
GRPCTLSTestContext >> ssl [

	^ GRPCTestLibSSL uniqueInstance
]
