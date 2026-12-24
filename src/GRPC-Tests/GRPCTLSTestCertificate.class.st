"
I am a certificate and its key, made for one test in a directory of its own. Nothing here is a secret, and nobody else trusts my authorities.

	authority := GRPCTLSTestCertificate authorityIn: aDirectory.
	server := authority issueFor: 'DNS:localhost,IP:127.0.0.1'.
	server file. ""PEM""
	server keyFile.
	expired := authority issueFor: 'DNS:localhost' from: -2 days to: -1 day.
	client := authority issueNamed: 'billing' extensions: { GRPCTLSTestCertificate clientOnlyExtension }.
	intermediate := authority issueAuthority.
	(intermediate issueFor: 'DNS:localhost') fileWith: { intermediate }
"
Class {
	#name : 'GRPCTLSTestCertificate',
	#superclass : 'Object',
	#instVars : [
		'certificate',
		'key',
		'directory',
		'name',
		'commonName'
	],
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCTLSTestCertificate class >> authorityExtension [
	"The number of basicConstraints in OpenSSL, and its value"

	^ 87 -> 'critical,CA:TRUE'
]

{ #category : 'instance creation' }
GRPCTLSTestCertificate class >> authorityIn: aFileReference [

	^ self new
		  makeIn: aFileReference
		  issuer: nil
		  extensions: { self authorityExtension }
		  from: -1 day
		  to: 1 day;
		  yourself
]

{ #category : 'instance creation' }
GRPCTLSTestCertificate class >> clientOnlyExtension [

	^ 126 -> 'clientAuth'
]

{ #category : 'instance creation' }
GRPCTLSTestCertificate class >> namesExtension: aString [
	"The number of subjectAltName, and its value"

	^ 85 -> aString
]

{ #category : 'instance creation' }
GRPCTLSTestCertificate class >> serverOnlyExtension [
	"The number of extendedKeyUsage, and its value"

	^ 126 -> 'serverAuth'
]

{ #category : 'private' }
GRPCTLSTestCertificate >> addExtension: anAssociation [

	| extension |
	extension := self crypto newExtension: anAssociation key value: anAssociation value.
	self crypto
		addExtension: extension to: certificate address;
		freeExtension: extension
]

{ #category : 'accessing' }
GRPCTLSTestCertificate >> certificateAddress [

	^ certificate address
]

{ #category : 'initialization' }
GRPCTLSTestCertificate >> commonName: aString [

	commonName := aString
]

{ #category : 'private' }
GRPCTLSTestCertificate >> crypto [

	^ GRPCTestLibCrypto uniqueInstance
]

{ #category : 'accessing' }
GRPCTLSTestCertificate >> file [
	"The certificate"

	^ directory / (name , '.pem')
]

{ #category : 'accessing' }
GRPCTLSTestCertificate >> fileWith: aCollection [
	"My certificate, then those of the collection, as a server shows them"

	| chain |
	chain := directory / (name , '-chain.pem').
	chain writeStreamDo: [ :out |
			out nextPutAll: self file contents.
			aCollection do: [ :each | out nextPutAll: each file contents ] ].
	^ chain
]

{ #category : 'issuing' }
GRPCTLSTestCertificate >> issueAuthority [
	"One between me and others"

	^ self issueNamed: 'intermediate' extensions: { self class authorityExtension }
]

{ #category : 'issuing' }
GRPCTLSTestCertificate >> issueFor: aString [
	"The names are written as OpenSSL wants them: DNS:localhost,IP:127.0.0.1"

	^ self issueFor: aString from: -1 day to: 1 day
]

{ #category : 'issuing' }
GRPCTLSTestCertificate >> issueFor: aString from: aDuration to: anotherDuration [
	"Both are counted from now."

	^ self class new
		  makeIn: directory
		  issuer: self
		  extensions: { (self class namesExtension: aString) }
		  from: aDuration
		  to: anotherDuration;
		  yourself
]

{ #category : 'issuing' }
GRPCTLSTestCertificate >> issueNamed: aString extensions: associations [
	"The name is the CN of the subject."

	^ self class new
		  commonName: aString;
		  makeIn: directory
		  issuer: self
		  extensions: associations
		  from: -1 day
		  to: 1 day;
		  yourself
]

{ #category : 'accessing' }
GRPCTLSTestCertificate >> keyAddress [

	^ key address
]

{ #category : 'accessing' }
GRPCTLSTestCertificate >> keyFile [

	^ directory / (name , '.key')
]

{ #category : 'accessing' }
GRPCTLSTestCertificate >> keyFileWithPassword: aString [
	"The key, encrypted"

	| file |
	file := directory / (name , '-encrypted.key').
	self writeOn: file by: [ :bio |
			self crypto
				writeKey: key address
				to: bio
				cipher: self crypto keyCipher
				password: aString utf8Encoded
				size: aString utf8Encoded size ].
	^ file
]

{ #category : 'private' }
GRPCTLSTestCertificate >> makeIn: aFileReference issuer: aCertificateOrNil extensions: associations from: aDuration to: anotherDuration [
	"Without an issuer, I sign myself."

	| address signer subject |
	directory := aFileReference.
	name := UUID new asString.
	subject := (commonName ifNil: [ name ]) utf8Encoded.
	key := self own: self crypto newKey freeSelector: #freeKey:.
	address := self crypto newCertificate.
	certificate := self own: address freeSelector: #freeCertificate:.
	signer := aCertificateOrNil ifNil: [ self ].
	self crypto
		setVersion: 2 certificate: address;
		setNumber: (self crypto serialNumberOf: address) to: (SharedRandom globalGenerator nextInteger: 16r3FFFFFFF);
		setTime: (self crypto startOf: address) secondsFromNow: aDuration asSeconds;
		setTime: (self crypto endOf: address) secondsFromNow: anotherDuration asSeconds;
		setKey: key address certificate: address;
		addCommonName: subject size: subject size to: (self crypto subjectOf: address);
		setIssuer: (self crypto subjectOf: signer certificateAddress) certificate: address.
	associations do: [ :each | self addExtension: each ].
	self crypto sign: address with: signer keyAddress.
	self
		writeOn: self file by: [ :bio | self crypto writeCertificate: address to: bio ];
		writeOn: self keyFile by: [ :bio |
				self crypto
					writeKey: key address
					to: bio
					cipher: ExternalAddress null
					password: ExternalAddress null
					size: 0 ]
]

{ #category : 'private' }
GRPCTLSTestCertificate >> own: anExternalAddress freeSelector: aSelector [

	^ GRPCOpenSSLHandle
		  on: anExternalAddress
		  library: self crypto
		  freeSelector: aSelector
		  owner: self
]

{ #category : 'private' }
GRPCTLSTestCertificate >> writeOn: aFileReference by: aBlock [
	"The block writes on the BIO that it is given."

	| bio bytes |
	bio := self crypto newMemory.
	aBlock value: bio.
	bytes := ByteArray new: (self crypto pendingCountOf: bio).
	self crypto
		read: bio into: bytes count: bytes size;
		freeBIO: bio.
	aFileReference binaryWriteStreamDo: [ :stream | stream nextPutAll: bytes ]
]
