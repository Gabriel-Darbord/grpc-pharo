"
I test that a server which runs takes a new certificate, and keeps the old one as long as the new one cannot be used.

	GRPCServerCertificatesTest run: #testNewFiles

The files of the server are server.pem and server.key in my directory. install: writes a certificate there, as a program that renews it does.
"
Class {
	#name : 'GRPCServerCertificatesTest',
	#superclass : 'GRPCSecureServerTestCase',
	#category : 'GRPC-Server-Tests-TLS',
	#package : 'GRPC-Server-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
GRPCServerCertificatesTest >> assertShows: aGRPCTLSTestCertificate [

	self assert: self shownFingerprint equals: (self fingerprintOf: aGRPCTLSTestCertificate)
]

{ #category : 'helpers' }
GRPCServerCertificatesTest >> assertWillShow: aGRPCTLSTestCertificate [

	| expected |
	expected := self fingerprintOf: aGRPCTLSTestCertificate.
	self waitUntil: [ self shownFingerprint = expected ]
]

{ #category : 'accessing' }
GRPCServerCertificatesTest >> chainFile [

	^ directory / 'server.pem'
]

{ #category : 'accessing' }
GRPCServerCertificatesTest >> defaultTimeLimit [
	"New keys, handshakes and the clock of files take several seconds on a slow computer."

	^ 30 seconds
]

{ #category : 'helpers' }
GRPCServerCertificatesTest >> fingerprintOf: aGRPCTLSTestCertificate [

	^ (GRPCOpenSSLLibrary critical: [ GRPCTLSCertificate at: aGRPCTLSTestCertificate certificateAddress ]) fingerprint
]

{ #category : 'helpers' }
GRPCServerCertificatesTest >> install: aGRPCTLSTestCertificate [

	self write: aGRPCTLSTestCertificate file contents to: self chainFile.
	self write: aGRPCTLSTestCertificate keyFile contents to: self keyFile
]

{ #category : 'accessing' }
GRPCServerCertificatesTest >> keyFile [

	^ directory / 'server.key'
]

{ #category : 'helpers' }
GRPCServerCertificatesTest >> newCertificate [

	^ authority issueFor: 'DNS:localhost,IP:127.0.0.1'
]

{ #category : 'helpers' }
GRPCServerCertificatesTest >> openContexts [
	"How many contexts hold memory of OpenSSL, those of clients too"

	Smalltalk garbageCollect.
	^ GRPCOpenSSLHandle allInstances count: [ :each | each isFree not and: [ (each instVarNamed: #freeSelector) = #freeContext: ] ]
]

{ #category : 'running' }
GRPCServerCertificatesTest >> setUp [

	super setUp.
	self install: certificate.
	server tlsSettings: (GRPCTLSServerSettings certificateFile: self chainFile keyFile: self keyFile).
	server start
]

{ #category : 'helpers' }
GRPCServerCertificatesTest >> shownFingerprint [
	"Of the certificate that a new connection gets"

	| stream |
	stream := self connectWith: [ :context |  ].
	^ [ stream session serverCertificate fingerprint ] ensure: [ stream close ]
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testCertificateBeforeItsKey [
	"The two files are written one after the other. What stands between is never used, and reported once."

	| renewed |
	renewed := self newCertificate.
	self write: renewed file contents to: self chainFile.
	self waitUntil: [ errors isNotEmpty ].
	self assertShows: certificate.
	(Delay forMilliseconds: 2500) wait.
	self assert: errors size equals: 1.
	self assert: errors first class equals: GRPCTLSError.
	self write: renewed keyFile contents to: self keyFile.
	self assertWillShow: renewed.
	self assert: errors size equals: 1
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testHalfWrittenFile [

	| renewed text |
	renewed := self newCertificate.
	text := renewed file contents.
	self write: (text first: text size // 2) to: self chainFile.
	self should: [ server reloadCertificate ] raise: GRPCTLSError.
	self assertShows: certificate.
	self install: renewed.
	self assertWillShow: renewed
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testMissingFile [

	self keyFile delete.
	self waitUntil: [ errors isNotEmpty ].
	self assertCallsWork.
	self assertShows: certificate.
	self install: certificate.
	server reloadCertificate.
	self assertCallsWork
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testNewAuthorities [

	| client other |
	other := GRPCTLSTestCertificate authorityIn: directory.
	client := other issueNamed: 'billing' extensions: #(  ).
	self write: authority file contents to: directory / 'clients.pem'.
	server tlsSettings requireClientCertificatesOf: directory / 'clients.pem'.
	server reloadCertificate.
	self write: other file contents to: directory / 'clients.pem'.
	server reloadCertificate.
	self
		assert: ((self channelWith: (self clientSettings
					   clientCertificateFile: client file keyFile: client keyFile;
					   yourself)) executeUnaryRequest: (self request: 'Say' with: #[ 5 ])) payload
		equals: #[ 5 ]
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testNewContextAfterADay [
	"It has a new key for the tickets of the clients."

	| certificates context |
	certificates := GRPCServerCertificates settings: server tlsSettings.
	context := certificates context.
	3 timesRepeat: [ certificates look ].
	self assert: certificates context identicalTo: context.
	certificates instVarNamed: #openedAt put: GRPCClock now - GRPCServerCertificates maximumAge.
	certificates look.
	self deny: certificates context equals: context
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testNewFiles [
	"Nobody tells the server."

	| renewed |
	self assertShows: certificate.
	renewed := self newCertificate.
	self install: renewed.
	self assertWillShow: renewed.
	self assertEmpty: errors
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testNewKeyFromMemoryThatIsWrong [
	"The server says so, once, and keeps the certificate that it has."

	| renewed |
	renewed := self newCertificate.
	server tlsSettings
		certificatePem: renewed file contents
		keyPem: (renewed keyFileWithPassword: 'open sesame') contents
		password: 'open'.
	self should: [ server reloadCertificate ] raise: GRPCTLSError.
	self waitUntil: [ errors isNotEmpty ].
	self assert: (errors first messageText includesSubstring: 'its password is wrong').
	self assertShows: certificate
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testNewSettings [
	"The settings of a server that runs can change too."

	server tlsSettings requireClientCertificatesOf: authority file.
	server reloadCertificate.
	self should: [ self call: 'Say' with: #[  ] ] raise: GRPCTransportError.
	self assertHandshakeErrorIncludes: 'peer did not return a certificate'
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testNewSettingsThatNobodyTells [

	| renewed |
	renewed := self newCertificate.
	server tlsSettings certificate: (GRPCTLSPem file: renewed file) key: (GRPCTLSKeyFile file: renewed keyFile).
	self assertWillShow: renewed
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testOldContextIsFreed [
	"A server that gets a new certificate every few weeks must not keep the old ones."

	| before |
	self assertCallsWork.
	before := self openContexts.
	3 timesRepeat: [
			self install: self newCertificate.
			server reloadCertificate.
			self assertCallsWork ].
	self waitUntil: [ self openContexts <= before ]
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testOpenConnectionGoesOn [
	"A call that is open for a long time sees nothing of the change, nor does a connection without calls."

	| quiet renewed |
	server service: 'demo.Test' method: 'Echo' bidirectional: [ :call | call messagesDo: [ :each | call send: each ] ].
	quiet := self rawClient.
	renewed := self newCertificate.
	self stream: 'Echo' during: [ :call |
			call send: #[ 1 ].
			self assert: call receive equals: #[ 1 ].
			self install: renewed.
			server reloadCertificate.
			self assertShows: renewed.
			call send: #[ 2 ].
			self assert: call receive equals: #[ 2 ].
			call endSending ].
	quiet ping
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testReload [

	| renewed |
	renewed := self newCertificate.
	self install: renewed.
	server reloadCertificate.
	self assertShows: renewed
]

{ #category : 'tests' }
GRPCServerCertificatesTest >> testReloadWithoutTLS [

	server stop.
	self
		should: [ server reloadCertificate ]
		raise: Error
		whoseDescriptionIncludes: 'does not run with TLS'
		description: 'It is stopped'.
	server tlsSettings: nil.
	server start.
	self
		should: [ server reloadCertificate ]
		raise: Error
		whoseDescriptionIncludes: 'does not run with TLS'
		description: 'It runs in the clear'
]

{ #category : 'helpers' }
GRPCServerCertificatesTest >> write: aString to: aFileReference [
	"Windows does not number its files, and tells their time in seconds. A file that is replaced within a second by one of the same size cannot be told from it there, so I write it again. A renewal comes weeks later."

	| pem before |
	pem := GRPCTLSPem file: aFileReference.
	before := pem stamp.
	[
		aFileReference ensureDelete.
		aFileReference writeStreamDo: [ :out | out nextPutAll: aString ].
		pem stamp = before ] whileTrue: [ (Delay forMilliseconds: 100) wait ]
]
