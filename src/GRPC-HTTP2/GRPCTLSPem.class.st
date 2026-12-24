"
I say where OpenSSL finds certificates or a key in the PEM format, the text with lines such as -----BEGIN CERTIFICATE-----.

	pem := GRPCTLSPem file: 'server.pem'.
	pem := GRPCTLSPem bytes: aStringOrByteArray.
	pem obstacle. ""nil, or why it cannot be read""
	pem stamp ""changes when what I hold changes""

I am abstract. GRPCTLSPemFile is read each time, and GRPCTLSPemBytes is in the memory of the image.
"
Class {
	#name : 'GRPCTLSPem',
	#superclass : 'Object',
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCTLSPem class >> bytes: aStringOrByteArray [

	^ GRPCTLSPemBytes new setBytes: aStringOrByteArray asByteArray
]

{ #category : 'instance creation' }
GRPCTLSPem class >> file: aFileReferenceOrString [

	^ GRPCTLSPemFile new setFile: aFileReferenceOrString asFileReference
]

{ #category : 'private' }
GRPCTLSPem >> crypto [

	^ GRPCLibCrypto uniqueInstance
]

{ #category : 'reading' }
GRPCTLSPem >> newBIO [
	"A BIO from which OpenSSL reads me, or null. Who asks holds OpenSSL, and frees the BIO."

	^ self subclassResponsibility
]

{ #category : 'testing' }
GRPCTLSPem >> obstacle [
	"Why I cannot be read at all, or nil. OpenSSL finds everything else."

	^ nil
]

{ #category : 'accessing' }
GRPCTLSPem >> origin [
	"For the text of an error, after 'read from'"

	^ self subclassResponsibility
]

{ #category : 'accessing' }
GRPCTLSPem >> stamp [
	"Two stamps are equal when nothing has changed between them."

	^ self subclassResponsibility
]
