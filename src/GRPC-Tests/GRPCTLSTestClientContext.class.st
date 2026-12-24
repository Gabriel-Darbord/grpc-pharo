"
I am the context of a client that does what no good client of gRPC does, to see how a server takes it.

	context := GRPCTLSTestClientContext settings: aGRPCTLSSettings with: [ :new |
		           new
			           offeredProtocols: #( 'http/1.1' );
			           onlyVersion: 16r0302 ].
	stream := GRPCHTTP2SecureStream on: aSocket context: context host: 'localhost'
"
Class {
	#name : 'GRPCTLSTestClientContext',
	#superclass : 'GRPCTLSContext',
	#instVars : [
		'offeredProtocols',
		'onlyVersion'
	],
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCTLSTestClientContext class >> settings: aGRPCTLSSettings with: aBlock [

	| new |
	new := self new.
	aBlock value: new.
	^ new
		  setSettings: aGRPCTLSSettings stamps: #(  );
		  yourself
]

{ #category : 'initialization' }
GRPCTLSTestClientContext >> initialize [

	super initialize.
	offeredProtocols := #( 'h2' )
]

{ #category : 'sessions' }
GRPCTLSTestClientContext >> newSessionFor: serverName [

	^ GRPCTLSTestClientSession new
		  protocols: offeredProtocols;
		  setContext: self serverName: serverName;
		  yourself
]

{ #category : 'configuring' }
GRPCTLSTestClientContext >> offeredProtocols: aCollection [
	"Names. Without any, the client does not use ALPN."

	offeredProtocols := aCollection
]

{ #category : 'configuring' }
GRPCTLSTestClientContext >> onlyVersion: anInteger [
	"16r0304 is TLS 1.3, 16r0303 is TLS 1.2, 16r0302 is TLS 1.1."

	onlyVersion := anInteger
]

{ #category : 'private' }
GRPCTLSTestClientContext >> restrictProtocols [
	"OpenSSL 3 only speaks TLS 1.1 with the lowest level of security."

	| problem |
	problem := super restrictProtocols.
	onlyVersion ifNil: [ ^ problem ].
	self ssl setCipherList: (self asCString: 'DEFAULT:@SECLEVEL=0') context: self address.
	#( 123 124 ) do: [ :command |
			self ssl
				controlContext: self address
				command: command
				number: onlyVersion
				pointer: ExternalAddress null ].
	^ nil
]
