"
I say which servers an https endpoint accepts, and which certificate the client shows them. A transport has one of me.

	transport := GRPCHTTP2Transport new.
	transport tlsSettings
		certificateAuthoritiesFile: 'ca.pem';
		clientCertificateFile: 'client.pem' keyFile: 'client.key'

All files are PEM. As I am created, I accept a server whose certificate comes from an authority that the system trusts, is valid today, and names the host of the endpoint. certificateAuthoritiesFile: replaces the authorities of the system by those of a file. serverName: gives the name to expect, when the endpoint is reached by another one.

acceptAnyServerCertificate turns the whole check off. Then anybody on the way to the server can read and change the calls. It is for a test, and never needed for a server with a certificate of its own: give that certificate to certificateAuthoritiesFile:.

I read the files when they are first needed, and again when one of them has changed. So a certificate can be renewed while the image runs.

I never show the password of a key, and keep it in a GRPCTLSSecret. An image that was saved and started again has lost it.
"
Class {
	#name : 'GRPCTLSSettings',
	#superclass : 'Object',
	#instVars : [
		'certificateAuthoritiesFile',
		'clientCertificateFile',
		'clientKeyFile',
		'clientKeyPassword',
		'serverName',
		'acceptsAnyServerCertificate',
		'context'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'server' }
GRPCTLSSettings >> acceptAnyServerCertificate [
	"Turns off every check of the server. See the comment of the class."

	acceptsAnyServerCertificate := true.
	self forgetContext
]

{ #category : 'server' }
GRPCTLSSettings >> acceptsAnyServerCertificate [

	^ acceptsAnyServerCertificate
]

{ #category : 'client' }
GRPCTLSSettings >> certificate [
	"The one of the client, or nil"

	^ clientCertificateFile ifNotNil: [ :file | GRPCTLSPem file: file ]
]

{ #category : 'server' }
GRPCTLSSettings >> certificateAuthoritiesFile [
	"Answers nil when the authorities of the system count."

	^ certificateAuthoritiesFile
]

{ #category : 'server' }
GRPCTLSSettings >> certificateAuthoritiesFile: aFileReferenceOrString [
	"Only the certificates in this file are trusted: authorities, or the one of the server itself. nil goes back to the authorities of the system."

	certificateAuthoritiesFile := aFileReferenceOrString.
	self forgetContext
]

{ #category : 'client' }
GRPCTLSSettings >> clientCertificateFile [

	^ clientCertificateFile
]

{ #category : 'client' }
GRPCTLSSettings >> clientCertificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString [
	"The first file holds the certificate of the client, then those between it and its authority. The key can be in the same file."

	self clientCertificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: nil
]

{ #category : 'client' }
GRPCTLSSettings >> clientCertificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: aStringOrNil [
	"For a key that is encrypted. An image that is saved does not hold the password, so give it again when the image has started."

	clientCertificateFile := aFileReferenceOrString.
	clientKeyFile := anotherFileReferenceOrString.
	clientKeyPassword := aStringOrNil ifNotNil: [ GRPCTLSSecret from: aStringOrNil ].
	self forgetContext
]

{ #category : 'client' }
GRPCTLSSettings >> clientKeyFile [
	"Without a file of its own, the key is looked for in the file of the certificate."

	^ clientKeyFile ifNil: [ clientCertificateFile ]
]

{ #category : 'context' }
GRPCTLSSettings >> context [
	"Reading the authorities of the system takes longer than a small call. So a context serves all connections, as long as its files stay the same and the image is not started again."

	| stamps current |
	stamps := self fileStamps.
	current := context.
	(current isNotNil and: [ current isUsableWith: stamps ]) ifTrue: [ ^ current ].
	^ context := GRPCTLSContext settings: self stamps: stamps
]

{ #category : 'private' }
GRPCTLSSettings >> fileStamps [
	"What changes when a file does, or when the environment names another one"

	^ { (certificateAuthoritiesFile ifNil: [ GRPCTLSSystemRoots directory ]) } , ({
		   (certificateAuthoritiesFile ifNil: [ GRPCTLSSystemRoots file ]).
		   clientCertificateFile.
		   clientKeyFile } collect: [ :each | self stampOf: each ])
]

{ #category : 'private' }
GRPCTLSSettings >> forgetContext [

	context := nil
]

{ #category : 'initialization' }
GRPCTLSSettings >> initialize [

	super initialize.
	acceptsAnyServerCertificate := false
]

{ #category : 'server' }
GRPCTLSSettings >> isVerifying [

	^ acceptsAnyServerCertificate not
]

{ #category : 'client' }
GRPCTLSSettings >> key [
	"The one of the client"

	^ GRPCTLSKeyFile file: self clientKeyFile password: clientKeyPassword
]

{ #category : 'server' }
GRPCTLSSettings >> serverName [

	^ serverName
]

{ #category : 'server' }
GRPCTLSSettings >> serverName: aStringOrNil [
	"The name that the certificate of the server must have, and that the server is told. nil means the host of the endpoint."

	serverName := aStringOrNil
]

{ #category : 'server' }
GRPCTLSSettings >> serverNameFor: hostString [
	"Without the brackets of an IPv6 address, and without the dot that can end a full name: no certificate has them."

	^ ((serverName ifNil: [ hostString ]) trimBoth: [ :each | '[]' includes: each ]) trimRight: [ :each | each = $. ]
]

{ #category : 'private' }
GRPCTLSSettings >> stampOf: aFileReferenceOrString [

	^ aFileReferenceOrString ifNotNil: [ :file | (GRPCTLSPem file: file) stamp ]
]
