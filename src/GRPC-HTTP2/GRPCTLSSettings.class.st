"
I say which servers an https endpoint accepts, and which certificate the client shows them. A transport has one of me.

	transport := GRPCHTTP2Transport new.
	transport tlsSettings
		certificateAuthoritiesFile: 'ca.pem';
		clientCertificateFile: 'client.pem' keyFile: 'client.key'

All files are PEM. As I am created, I accept a server whose certificate comes from an authority that the system trusts, is valid today, and names the host of the endpoint. certificateAuthoritiesFile: replaces the authorities of the system by those of a file. serverName: gives the name to expect, when the endpoint is reached by another one.

acceptAnyServerCertificate turns the whole check off. Then anybody on the way to the server can read and change the calls. It is for a test, and never needed for a server with a certificate of its own: give that certificate to certificateAuthoritiesFile:.

My superclass reads the files when they are first needed, and again when one of them has changed. So a certificate can be renewed while the image runs.

I never show the password of a key, and keep it in an H2TLSSecret. An image that was saved and started again has lost it.
"
Class {
	#name : 'GRPCTLSSettings',
	#superclass : 'H2ClientTLSSettings',
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'client' }
GRPCTLSSettings >> certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: aStringOrNil [
	"My superclass would keep the password in the image."

	self
		certificateFile: aFileReferenceOrString
		keyFile: anotherFileReferenceOrString
		secret: (aStringOrNil ifNotNil: [ H2TLSSecret from: aStringOrNil ])
]

{ #category : 'client' }
GRPCTLSSettings >> clientCertificateFile [

	^ self certificateFile
]

{ #category : 'client' }
GRPCTLSSettings >> clientCertificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString [
	"The first file holds the certificate of the client, then those between it and its authority. The key can be in the same file."

	self certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString
]

{ #category : 'client' }
GRPCTLSSettings >> clientCertificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: aStringOrNil [
	"For a key that is encrypted. An image that is saved does not hold the password, so give it again when the image has started."

	self certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: aStringOrNil
]

{ #category : 'client' }
GRPCTLSSettings >> clientKeyFile [
	"Without a file of its own, the key is looked for in the file of the certificate."

	^ self keyFile
]

{ #category : 'client' }
GRPCTLSSettings >> isVerifying [

	^ acceptsAnyServerCertificate not
]
