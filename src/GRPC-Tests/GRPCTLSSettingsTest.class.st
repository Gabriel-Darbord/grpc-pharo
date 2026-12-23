"
I test which files the settings accept, when they are read again, and that the password of a key is never shown.

	GRPCTLSSettingsTest run: #testReadsAChangedFileAgain
"
Class {
	#name : 'GRPCTLSSettingsTest',
	#superclass : 'TestCase',
	#instVars : [
		'directory',
		'authority',
		'settings'
	],
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'private' }
GRPCTLSSettingsTest >> assertRefusedBecause: aString [

	self
		should: [ settings context ]
		raise: GRPCTLSError
		whoseDescriptionIncludes: aString
		description: 'The settings are refused with a reason'
]

{ #category : 'running' }
GRPCTLSSettingsTest >> setUp [

	super setUp.
	directory := FileLocator temp asFileReference / ('grpc-pharo-' , UUID new asString).
	directory ensureCreateDirectory.
	authority := GRPCTLSTestCertificate authorityIn: directory.
	settings := GRPCTLSSettings new
]

{ #category : 'running' }
GRPCTLSSettingsTest >> tearDown [

	directory ifNotNil: [ directory deleteAll ].
	super tearDown
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testAcceptsAnyServerCertificateOnlyWhenAsked [

	settings acceptAnyServerCertificate.
	self deny: settings context isVerifying
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testChecksTheServerByDefault [

	self deny: settings acceptsAnyServerCertificate.
	self assert: settings context isVerifying
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testDoesNotAskForAMissingPassword [
	"OpenSSL would ask on the terminal, and the image would wait for it."

	| certificate |
	certificate := authority issueFor: 'DNS:client'.
	settings clientCertificateFile: certificate file keyFile: (certificate keyFileWithPassword: 'secret').
	self assertRefusedBecause: 'The key of the client cannot be read from'
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testKeepsWhatItHasRead [

	settings certificateAuthoritiesFile: authority file.
	self assert: settings context identicalTo: settings context
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testNeverShowsThePassword [

	| certificate keyFile text |
	certificate := authority issueFor: 'DNS:client'.
	keyFile := certificate keyFileWithPassword: 'the right one'.
	settings clientCertificateFile: certificate file keyFile: keyFile password: 'open sesame'.
	self should: [ settings context ] raise: GRPCTLSError withExceptionDo: [ :error | text := error description ].
	self deny: (text includesSubstring: 'sesame').
	self deny: (settings printString includesSubstring: 'sesame').
	self deny: ((GRPCHTTP2Transport new
			  tlsSettings: settings;
			  yourself) printString includesSubstring: 'sesame')
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testReadsAChangedFileAgain [

	| file before |
	file := self writeText: authority file contents.
	settings certificateAuthoritiesFile: file.
	before := settings context.
	self writeText: authority file contents , (GRPCTLSTestCertificate authorityIn: directory) file contents.
	self deny: settings context identicalTo: before
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testReadsAgainAfterTheImageHasStarted [
	"Then the memory of before is gone, and its addresses are null."

	| before |
	settings certificateAuthoritiesFile: authority file.
	before := settings context.
	before address beNull.
	self assert: settings context isVerifying.
	self deny: settings context identicalTo: before
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testReadsTheKeyFromTheFileOfTheCertificate [

	| certificate |
	certificate := authority issueFor: 'DNS:client'.
	settings clientCertificateFile: (self writeText: certificate file contents , certificate keyFile contents) keyFile: nil.
	self assert: settings context isVerifying
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testTellsThatAFileHasNoCertificate [

	settings certificateAuthoritiesFile: (self writeText: 'This is no certificate').
	self assertRefusedBecause: 'The certificate authorities cannot be read from'
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testTellsThatAFileIsMissing [

	settings certificateAuthoritiesFile: directory / 'none.pem'.
	self assertRefusedBecause: 'none.pem: the file does not exist'
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testTellsThatTheKeyIsOfAnotherCertificate [

	settings clientCertificateFile: (authority issueFor: 'DNS:one') file keyFile: (authority issueFor: 'DNS:two') keyFile.
	self assertRefusedBecause: 'does not belong to the certificate'
]

{ #category : 'private' }
GRPCTLSSettingsTest >> writeText: aString [
	"Answers a file with it."

	| file |
	file := directory / 'text.pem'.
	file ensureDelete.
	file writeStreamDo: [ :stream | stream nextPutAll: aString ].
	^ file
]
