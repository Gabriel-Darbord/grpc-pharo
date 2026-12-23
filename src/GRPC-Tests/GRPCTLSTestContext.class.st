"
I am the server side of my superclass, for a server that runs in the same image as the test.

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
	#superclass : 'GRPCTLSContext',
	#instVars : [
		'protocolAnswer',
		'newestVersion',
		'clientAuthority',
		'callback'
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
	settings := GRPCTLSSettings new.
	settings
		acceptAnyServerCertificate;
		clientCertificateFile: aGRPCTLSTestCertificate file keyFile: aGRPCTLSTestCertificate keyFile.
	new := self new.
	aBlock value: new.
	^ new
		  setSettings: settings stamps: #(  );
		  yourself
]

{ #category : 'configuring' }
GRPCTLSTestContext >> answerProtocol: aSymbol [
	"#h2 chooses it, #none says nothing about it, and #refused ends the handshake."

	protocolAnswer := aSymbol
]

{ #category : 'private' }
GRPCTLSTestContext >> answerProtocols [

	protocolAnswer = #none ifTrue: [ ^ self ].
	callback := FFICallback
		            signature:
		            #( int #( void #* ssl #, void #* chosen #, void #* chosenSize #, void #* offered #, uint offeredSize #, void #* argument ) )
		            block: [ :connection :chosen :chosenSize :offered :offeredSize :argument |
				            self
					            choose: chosen
					            size: chosenSize
					            from: offered
					            size: offeredSize ].
	self ssl setProtocolCallback: callback argument: ExternalAddress null context: self address
]

{ #category : 'private' }
GRPCTLSTestContext >> choose: chosen size: chosenSize from: offered size: offeredSize [
	"The client offers h2 only: its size, then its name. Answers SSL_TLSEXT_ERR_OK or SSL_TLSEXT_ERR_ALERT_FATAL."

	(protocolAnswer = #h2 and: [ (offered copyFrom: 1 to: offeredSize) = #[ 2 104 50 ] ]) ifFalse: [ ^ 2 ].
	chosen pointerAt: 1 put: offered + 1.
	chosenSize unsignedByteAt: 1 put: 2.
	^ 0
]

{ #category : 'configuring' }
GRPCTLSTestContext >> clientAuthority: aGRPCTLSTestCertificate [
	"A client then needs a certificate of this authority."

	clientAuthority := aGRPCTLSTestCertificate
]

{ #category : 'initialization' }
GRPCTLSTestContext >> initialize [

	super initialize.
	protocolAnswer := #h2
]

{ #category : 'private' }
GRPCTLSTestContext >> loadAuthorities [

	self answerProtocols.
	clientAuthority ifNil: [ ^ super loadAuthorities ].
	self ssl setVerifyMode: self verifyClient callback: ExternalAddress null context: self address.
	^ self loadAuthoritiesFile: clientAuthority file directory: nil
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

	newestVersion ifNil: [ ^ super restrictProtocols ].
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

{ #category : 'constants' }
GRPCTLSTestContext >> verifyClient [
	"SSL_VERIFY_PEER and SSL_VERIFY_FAIL_IF_NO_PEER_CERT"

	^ 3
]
