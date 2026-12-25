"
I say which certificate a server shows, and which certificates it wants from its clients.

	server tlsSettings: (GRPCTLSServerSettings certificateFile: 'server.pem' keyFile: 'server.key')

The certificate and the key are PEM, in files or in memory. The certificate of the server comes first, then those between it and its authority.

By default I ask no client who it is. These messages change that, each with a file of the authorities to trust, or with its text:

- askForClientCertificatesOf: accepts a client without a certificate too. The handler of a call decides then.
- requireClientCertificatesOf: ends the handshake with a client that shows none.

Both refuse a certificate of another authority, one that has expired, and one that is not made for clients. None looks whether an authority has revoked it.

A server that runs looks at me every second. It takes a new file, and also a change that you make in me, for its next connections. See GRPCServer>>#reloadCertificate.

I keep no key and no password in the image: see GRPCTLSPrivateKey and GRPCTLSSecret. I signal no error about them either. The server does when it starts, or takes a change of me.
"
Class {
	#name : 'GRPCTLSServerSettings',
	#superclass : 'Object',
	#instVars : [
		'certificate',
		'key',
		'clientAuthorities',
		'clientVerification'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCTLSServerSettings class >> certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString [

	^ self certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: nil
]

{ #category : 'instance creation' }
GRPCTLSServerSettings class >> certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: aStringOrNil [
	"For a key that is encrypted"

	^ self new
		  certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: aStringOrNil;
		  yourself
]

{ #category : 'instance creation' }
GRPCTLSServerSettings class >> certificatePem: aStringOrByteArray keyPem: anotherStringOrByteArray [
	"The text of the certificate and of the key, for example from a vault"

	^ self certificatePem: aStringOrByteArray keyPem: anotherStringOrByteArray password: nil
]

{ #category : 'instance creation' }
GRPCTLSServerSettings class >> certificatePem: aStringOrByteArray keyPem: anotherStringOrByteArray password: aStringOrNil [

	^ self new
		  certificatePem: aStringOrByteArray keyPem: anotherStringOrByteArray password: aStringOrNil;
		  yourself
]

{ #category : 'clients' }
GRPCTLSServerSettings >> askForClientCertificatesOf: aFileReferenceOrString [
	"A client can show a certificate of these authorities, or none at all."

	self verifyClients: #asked with: (GRPCTLSPem file: aFileReferenceOrString)
]

{ #category : 'clients' }
GRPCTLSServerSettings >> askForClientCertificatesOfPem: aStringOrByteArray [
	"As askForClientCertificatesOf:, with the text of the authorities"

	self verifyClients: #asked with: (GRPCTLSPem bytes: aStringOrByteArray)
]

{ #category : 'clients' }
GRPCTLSServerSettings >> askForNoClientCertificate [

	self verifyClients: #none with: nil
]

{ #category : 'server' }
GRPCTLSServerSettings >> certificate [

	^ certificate
]

{ #category : 'private' }
GRPCTLSServerSettings >> certificate: aGRPCTLSPem key: aKey [
	"One after the other without a pause, for a server can look at them at any time."

	certificate := aGRPCTLSPem.
	key := aKey
]

{ #category : 'server' }
GRPCTLSServerSettings >> certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: aStringOrNil [
	"The password is nil for a key that is not encrypted. Both can be in the same file."

	self
		certificate: (GRPCTLSPem file: aFileReferenceOrString)
		key: (GRPCTLSKeyFile file: anotherFileReferenceOrString password: (aStringOrNil ifNotNil: [ GRPCTLSSecret from: aStringOrNil ]))
]

{ #category : 'server' }
GRPCTLSServerSettings >> certificatePem: aStringOrByteArray keyPem: anotherStringOrByteArray password: aStringOrNil [
	"The password is nil for a key that is not encrypted. An image that is saved does not hold the key, so give it again when the image has started."

	self
		certificate: (GRPCTLSPem bytes: aStringOrByteArray)
		key: (GRPCTLSPrivateKey fromPem: anotherStringOrByteArray password: aStringOrNil)
]

{ #category : 'clients' }
GRPCTLSServerSettings >> clientAuthorities [

	^ clientAuthorities
]

{ #category : 'initialization' }
GRPCTLSServerSettings >> initialize [

	super initialize.
	clientVerification := #none
]

{ #category : 'clients' }
GRPCTLSServerSettings >> isVerifying [
	"Whether a client is asked for its certificate"

	^ clientVerification ~= #none
]

{ #category : 'server' }
GRPCTLSServerSettings >> key [

	^ key
]

{ #category : 'context' }
GRPCTLSServerSettings >> newContext [
	"Reads everything. Signals a GRPCTLSError when something cannot be used."

	certificate ifNil: [ GRPCTLSError signal: 'A server with TLS needs a certificate and its key' ].
	^ GRPCTLSServerContext settings: self stamps: self stamps
]

{ #category : 'clients' }
GRPCTLSServerSettings >> requireClientCertificatesOf: aFileReferenceOrString [
	"Only a client with a certificate of these authorities can connect."

	self verifyClients: #required with: (GRPCTLSPem file: aFileReferenceOrString)
]

{ #category : 'clients' }
GRPCTLSServerSettings >> requireClientCertificatesOfPem: aStringOrByteArray [
	"As requireClientCertificatesOf:, with the text of the authorities"

	self verifyClients: #required with: (GRPCTLSPem bytes: aStringOrByteArray)
]

{ #category : 'clients' }
GRPCTLSServerSettings >> requiresClientCertificate [

	^ clientVerification = #required
]

{ #category : 'context' }
GRPCTLSServerSettings >> stamps [
	"What changes when a file does, or when somebody changes me"

	^ {
		  certificate stamp.
		  key stamp.
		  (clientAuthorities ifNotNil: [ :authorities | authorities stamp ]).
		  clientVerification }
]

{ #category : 'private' }
GRPCTLSServerSettings >> verifyClients: aSymbol with: aGRPCTLSPemOrNil [

	clientAuthorities := aGRPCTLSPemOrNil.
	clientVerification := aSymbol
]
