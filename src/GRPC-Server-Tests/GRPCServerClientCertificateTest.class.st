"
I test which certificates of clients a server takes, and what a handler reads in them.

	GRPCServerClientCertificateTest run: #testRequired

What each handler has read is in callers.
"
Class {
	#name : 'GRPCServerClientCertificateTest',
	#superclass : 'GRPCSecureServerTestCase',
	#instVars : [
		'callers'
	],
	#category : 'GRPC-Server-Tests-TLS',
	#package : 'GRPC-Server-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
GRPCServerClientCertificateTest >> ask [

	server tlsSettings askForClientCertificatesOf: authority file.
	server start
]

{ #category : 'helpers' }
GRPCServerClientCertificateTest >> assertRefuses: aGRPCTLSTestCertificate because: aString [

	self should: [ self callAs: aGRPCTLSTestCertificate ] raise: GRPCTransportError.
	self assertHandshakeErrorIncludes: aString.
	self assertEmpty: callers
]

{ #category : 'helpers' }
GRPCServerClientCertificateTest >> callAs: aGRPCTLSTestCertificate [
	"Answers what the handler has read."

	(self channelWith: (self clientSettings
			  clientCertificateFile: aGRPCTLSTestCertificate file keyFile: aGRPCTLSTestCertificate keyFile;
			  yourself)) executeUnaryRequest: (self request: 'Who' with: #[  ]).
	^ callers last
]

{ #category : 'helpers' }
GRPCServerClientCertificateTest >> clientNamed: aString extensions: associations [

	^ authority issueNamed: aString extensions: associations
]

{ #category : 'helpers' }
GRPCServerClientCertificateTest >> require [

	server tlsSettings requireClientCertificatesOf: authority file.
	server start
]

{ #category : 'running' }
GRPCServerClientCertificateTest >> setUp [

	super setUp.
	callers := OrderedCollection new.
	server service: 'demo.Test' method: 'Who' unary: [ :message :call |
			callers add: call clientCertificate.
			#[  ] ]
]

{ #category : 'tests - identity' }
GRPCServerClientCertificateTest >> testAlternativeNames [

	| caller |
	self require.
	caller := self callAs: (self clientNamed: 'billing' extensions: { (GRPCTLSTestCertificate namesExtension:
				            'DNS:billing.example.com,URI:spiffe://example.com/billing,email:billing@example.com,IP:10.1.2.3,IP:::1,DNS:other.example.com,RID:1.2.3') }).
	self assert: caller dnsNames equals: #( 'billing.example.com' 'other.example.com' ).
	self assert: caller uris equals: #( 'spiffe://example.com/billing' ).
	self assert: caller emailAddresses equals: #( 'billing@example.com' ).
	self assert: caller ipAddresses equals: {
			#[ 10 1 2 3 ].
			#[ 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 1 ] }.
	self assert: caller alternativeNames size equals: 6.
	self assert: caller alternativeNames second equals: #uri -> 'spiffe://example.com/billing'
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testAsked [

	self ask.
	self assert: (self callAs: (self clientNamed: 'billing' extensions: #(  ))) subject equals: 'CN=billing'.
	self call: 'Who' with: #[  ].
	self assert: callers last isNil
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testAskedRefusesABadOne [
	"Showing none is allowed, showing a wrong one is not."

	self ask.
	self
		assertRefuses: ((GRPCTLSTestCertificate authorityIn: directory) issueNamed: 'billing' extensions: #(  ))
		because: 'certificate'
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testExpired [

	self require.
	self assertRefuses: (authority issueFor: 'DNS:billing.example.com' from: -2 days to: -1 day) because: 'certificate has expired'
]

{ #category : 'tests - identity' }
GRPCServerClientCertificateTest >> testFingerprint [

	| caller client pem |
	self require.
	client := self clientNamed: 'billing' extensions: #(  ).
	caller := self callAs: client.
	pem := client file contents lines reject: [ :each | each beginsWith: '-----' ].
	self assert: caller bytes equals: (String empty join: pem) base64Decoded.
	self assert: caller fingerprint equals: (SHA256 hashMessage: caller bytes) hex
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testInTheClear [

	server tlsSettings: nil.
	server start.
	(GRPCChannel endpoint: (GRPCEndpoint scheme: 'http' host: '127.0.0.1' port: server port) transport: GRPCHTTP2Transport new)
		executeUnaryRequest: (self request: 'Who' with: #[  ]).
	self assert: callers size equals: 1.
	self assert: callers first isNil
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testMadeForServersOnly [

	self require.
	self
		assertRefuses: (self clientNamed: 'billing' extensions: { GRPCTLSTestCertificate serverOnlyExtension })
		because: 'certificate purpose'
]

{ #category : 'tests - identity' }
GRPCServerClientCertificateTest >> testNoAlternativeNames [

	| caller |
	self require.
	caller := self callAs: (self clientNamed: 'billing' extensions: #(  )).
	self assertEmpty: caller alternativeNames.
	self assertEmpty: caller dnsNames
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testNoneWhenRequired [

	self require.
	self should: [ self call: 'Who' with: #[  ] ] raise: GRPCTransportError.
	self assertHandshakeErrorIncludes: 'peer did not return a certificate'.
	self assertEmpty: callers
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testNotAsked [
	"The client has one, and nobody asks for it."

	server start.
	self assert: (self callAs: (self clientNamed: 'billing' extensions: #(  ))) isNil
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testNotYetValid [

	self require.
	self
		assertRefuses: (authority issueFor: 'DNS:billing.example.com' from: 1 day to: 2 days)
		because: 'certificate is not yet valid'
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testOneConnectionShowsOneCertificate [
	"Clients beside each other are not mixed up."

	| billing |
	self require.
	billing := self clientNamed: 'billing' extensions: #(  ).
	self callAs: billing.
	self callAs: (self clientNamed: 'shipping' extensions: #(  )).
	self callAs: billing.
	self assert: (callers collect: [ :each | each subject ] as: Array) equals: #( 'CN=billing' 'CN=shipping' 'CN=billing' )
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testOtherAuthority [

	self require.
	self
		assertRefuses: ((GRPCTLSTestCertificate authorityIn: directory) issueNamed: 'billing' extensions: #(  ))
		because: 'unable to get local issuer certificate'
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testRequired [

	self require.
	self
		assert: (self callAs: (self clientNamed: 'billing' extensions: { GRPCTLSTestCertificate clientOnlyExtension })) subject
		equals: 'CN=billing'
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testRequiredFromMemory [

	server tlsSettings requireClientCertificatesOfPem: authority file contents.
	server start.
	self assert: (self callAs: (self clientNamed: 'billing' extensions: #(  ))) subject equals: 'CN=billing'.
	self should: [ self call: 'Who' with: #[  ] ] raise: GRPCTransportError
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testRequiredInEachVersion [
	"With TLS 1.2 the client learns it in the handshake, with TLS 1.3 after it."

	self require.
	#( 16r0303 16r0304 ) do: [ :version |
			handshakeErrors removeAll.
			self
				should: [
						| stream |
						stream := self connectWith: [ :context | context onlyVersion: version ].
						stream next: 9 ]
				raise: NetworkError , GRPCTLSError.
			self assertHandshakeErrorIncludes: 'peer did not return a certificate' ]
]

{ #category : 'tests' }
GRPCServerClientCertificateTest >> testSelfSigned [

	self require.
	self assertRefuses: (GRPCTLSTestCertificate authorityIn: directory) because: 'self'
]

{ #category : 'tests - identity' }
GRPCServerClientCertificateTest >> testSubject [
	"What could be taken for another part of the name is escaped, and so is every character outside ASCII."

	self require.
	self assert: (self callAs: (self clientNamed: 'a,O=Bank' extensions: #(  ))) subject equals: 'CN=a\,O=Bank'.
	self
		assert: (self callAs: (self clientNamed: 'Caf' , (Character value: 233) asString extensions: #(  ))) subject
		equals: 'CN=Caf\C3\A9'
]

{ #category : 'tests - identity' }
GRPCServerClientCertificateTest >> testZeroInName [
	"A name that is cut at its zero would pass for another one."

	| der name |
	self require.
	name := 'good.example' , Character null asString , '.evil.example'.
	der := #[ 16r82 ] , { name size } asByteArray , name asByteArray.
	der := #[ 16r30 ] , { der size } asByteArray , der.
	self
		assert:
		(self callAs: (self clientNamed: 'billing' extensions: { (GRPCTLSTestCertificate namesExtension: 'DER:' , der hex) })) dnsNames
		equals: { name }
]
