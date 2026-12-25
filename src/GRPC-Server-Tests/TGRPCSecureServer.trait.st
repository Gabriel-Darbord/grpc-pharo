"
I give the server of a GRPCServerTestCase a certificate, and let its clients speak TLS. So a class of tests can run a second time over TLS.

	Class { #name : 'GRPCSecureServerCallTest', #superclass : 'GRPCServerCallTest', #traits : 'TGRPCSecureServer' }

The certificates are made for each test, and deleted with their directory.
"
Trait {
	#name : 'TGRPCSecureServer',
	#instVars : [
		'directory',
		'authority',
		'certificate'
	],
	#category : 'GRPC-Server-Tests-TLS',
	#package : 'GRPC-Server-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
TGRPCSecureServer >> channel [

	^ self channelWith: self clientSettings
]

{ #category : 'helpers' }
TGRPCSecureServer >> channelWith: aGRPCTLSSettings [

	^ GRPCChannel
		  endpoint: (GRPCEndpoint scheme: 'https' host: '127.0.0.1' port: self server port)
		  transport: (GRPCHTTP2Transport new
				   tlsSettings: aGRPCTLSSettings;
				   yourself)
]

{ #category : 'helpers' }
TGRPCSecureServer >> clientSettings [
	"For a client that trusts the authority, and shows no certificate"

	^ GRPCTLSSettings new
		  certificateAuthoritiesFile: authority file;
		  yourself
]

{ #category : 'helpers' }
TGRPCSecureServer >> connectRawClient [

	^ GRPCHTTP2RawClient connectTo: self server port settings: self clientSettings
]

{ #category : 'running' }
TGRPCSecureServer >> newServer [

	directory := FileLocator temp asFileReference / ('grpc-pharo-' , UUID new asString).
	directory ensureCreateDirectory.
	authority := GRPCTLSTestCertificate authorityIn: directory.
	certificate := authority issueFor: 'DNS:localhost,IP:127.0.0.1'.
	^ super newServer
		  tlsSettings: (GRPCTLSServerSettings certificateFile: certificate file keyFile: certificate keyFile);
		  yourself
]

{ #category : 'helpers' }
TGRPCSecureServer >> openSessions [
	"Those of a server that still hold memory of OpenSSL"

	^ GRPCTLSServerSession allInstances reject: [ :each | each isFree ]
]

{ #category : 'accessing' }
TGRPCSecureServer >> server [

	^ self explicitRequirement
]

{ #category : 'running' }
TGRPCSecureServer >> tearDown [

	[
		super tearDown.
		self assertEmpty: self openSessions ] ensure: [ directory ifNotNil: [ directory deleteAll ] ]
]
