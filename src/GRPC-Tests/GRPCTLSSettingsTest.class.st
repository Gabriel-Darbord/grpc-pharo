"
I test what the settings of the client add to those of pharo-http2, whose tests do the rest: the messages with client in their name, and that the password of a key stays out of the image.

	GRPCTLSSettingsTest run: #testNeverShowsThePassword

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

{ #category : 'running' }
GRPCTLSSettingsTest >> setUp [

	super setUp.
	directory := FileLocator temp asFileReference / ('grpc-pharo-' , UUID new asString).
	directory ensureCreateDirectory.
	authority := H2TestCertificate authorityIn: directory.
	settings := GRPCTLSSettings new
]

{ #category : 'running' }
GRPCTLSSettingsTest >> tearDown [

	directory ifNotNil: [ directory deleteAll ].
	super tearDown
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testChecksTheServerByDefault [

	self deny: settings acceptsAnyServerCertificate.
	self assert: settings isVerifying.
	self assert: settings context isVerifying.
	settings acceptAnyServerCertificate.
	self deny: settings isVerifying
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testKeepsNoPasswordInTheImage [
	"Whichever message gives it"

	| certificate keyFile |
	certificate := authority issueFor: 'DNS:client'.
	keyFile := certificate keyFileWithPassword: 'open sesame'.
	settings clientCertificateFile: certificate file keyFile: keyFile password: 'open sesame'.
	self assert: settings keyPassword isNil.
	self assert: settings context isVerifying.
	settings certificateFile: certificate file keyFile: keyFile password: 'open sesame'.
	self assert: settings keyPassword isNil.
	self assert: settings context isVerifying
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testKnowsItsFiles [
	"Without a file of its own, the key is in the file of the certificate."

	self assert: settings clientCertificateFile isNil.
	self assert: settings clientKeyFile isNil.
	settings clientCertificateFile: 'client.pem' keyFile: 'client.key'.
	self assert: settings clientCertificateFile equals: 'client.pem'.
	self assert: settings clientKeyFile equals: 'client.key'.
	settings clientCertificateFile: 'client.pem' keyFile: nil.
	self assert: settings clientKeyFile equals: 'client.pem'
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testLogHasNoPassword [
	"Pharo writes the stack of an error that nobody handles to PharoDebug.log, with the variables of each receiver and method."

	| certificate log |
	certificate := authority issueFor: 'DNS:client'.
	settings
		clientCertificateFile: certificate file
		keyFile: (certificate keyFileWithPassword: 'the right one')
		password: 'open sesame'.
	self
		should: [ settings context ]
		raise: H2TLSError
		withExceptionDo: [ :error | log := String streamContents: [ :out | error signalerContext errorReportOn: out ] ].
	self assert: (log includesSubstring: 'GRPCTLSSettings(H2TLSSettings)>>context').
	self deny: (log includesSubstring: 'sesame')
]

{ #category : 'tests' }
GRPCTLSSettingsTest >> testNeverShowsThePassword [

	| certificate keyFile text |
	certificate := authority issueFor: 'DNS:client'.
	keyFile := certificate keyFileWithPassword: 'the right one'.
	settings clientCertificateFile: certificate file keyFile: keyFile password: 'open sesame'.
	self should: [ settings context ] raise: H2TLSError withExceptionDo: [ :error | text := error description ].
	self deny: (text includesSubstring: 'sesame').
	self deny: (settings printString includesSubstring: 'sesame').
	self deny: ((GRPCHTTP2Transport new
			  tlsSettings: settings;
			  yourself) printString includesSubstring: 'sesame')
]
