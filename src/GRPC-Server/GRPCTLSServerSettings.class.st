"
I say which certificate a server shows, and which certificates it wants from its clients.

	server tlsSettings: (GRPCTLSServerSettings certificateFile: 'server.pem' keyFile: 'server.key')

The certificate and the key are PEM, in files or in memory. The certificate of the server comes first, then those between it and its authority.
By default I ask no client who it is. These messages change that, each with a file of the authorities to trust, or with its text:
- askForClientCertificatesOf: accepts a client without a certificate too. The handler of a call decides then.
- requireClientCertificatesOf: ends the handshake with a client that shows none.
Both refuse a certificate of another authority, one that has expired, and one that is not made for clients. None looks whether an authority has revoked it.
A server that runs looks at me every second. It takes a new file, and also a change that you make in me, for its next connections. See GRPCServer>>#reloadCertificate.
My superclass does the work. Unlike it, I never leave the password of a key in the image, and I refuse weak keys and signatures from the start, see H2ServerTLSSettings>>#securityLevel:.
"
Class {
	#name : 'GRPCTLSServerSettings',
	#superclass : 'H2ServerTLSSettings',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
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

{ #category : 'accessing' }
GRPCTLSServerSettings >> certificateFile: aFileReferenceOrString keyFile: anotherFileReferenceOrString password: aStringOrNil [
	"For a key that is encrypted. The password is not in the file of an image that is saved, so give it again when the image has started."

	self
		certificateFile: aFileReferenceOrString
		keyFile: anotherFileReferenceOrString
		secret: (aStringOrNil ifNotNil: [ H2TLSSecret from: aStringOrNil ])
]

{ #category : 'initialization' }
GRPCTLSServerSettings >> initialize [

	super initialize.
	self securityLevel: 2
]
