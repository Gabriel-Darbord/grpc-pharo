"
I am what the connections with the same GRPCTLSSettings share: an SSL_CTX of OpenSSL, with the certificate authorities, and the certificate and the key of the client. GRPCTLSServerContext is the same for a server.

	context := GRPCTLSSettings new context.
	session := context newSessionFor: 'example.com'

I signal a GRPCTLSError when OpenSSL is not found, or when a file of the settings cannot be used. So a wrong setting is known before the server is reached.

I allow TLS 1.2 and 1.3 only. With TLS 1.2 I offer only what HTTP/2 allows (RFC 9113, 9.2.2), and never negotiate again.
"
Class {
	#name : 'GRPCTLSContext',
	#superclass : 'Object',
	#instVars : [
		'settings',
		'handle',
		'stamps',
		'isVerifying'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCTLSContext class >> settings: aGRPCTLSSettings stamps: anArray [

	^ self new
		  setSettings: aGRPCTLSSettings stamps: anArray;
		  yourself
]

{ #category : 'constants' }
GRPCTLSContext >> addChainCertificate [
	"SSL_CTRL_CHAIN_CERT. With 1 for the number, the context keeps a reference of its own."

	^ 89
]

{ #category : 'accessing' }
GRPCTLSContext >> address [

	^ handle address
]

{ #category : 'private' }
GRPCTLSContext >> asCString: aString [

	^ aString utf8Encoded , #[ 0 ]
]

{ #category : 'private' }
GRPCTLSContext >> asPath: aFileReferenceOrString [

	^ aFileReferenceOrString
		  ifNil: [ ExternalAddress null ]
		  ifNotNil: [ self asCString: aFileReferenceOrString asFileReference fullName ]
]

{ #category : 'constants' }
GRPCTLSContext >> ciphers [
	"Of TLS 1.2. Those of TLS 1.3 are a list of their own."

	^ 'ECDHE+AESGCM:ECDHE+CHACHA20'
]

{ #category : 'private' }
GRPCTLSContext >> crypto [

	^ GRPCLibCrypto uniqueInstance
]

{ #category : 'testing' }
GRPCTLSContext >> isUsableWith: anArray [
	"Whether the files are still those that I read, and the image has not been started again since"

	^ handle isFree not and: [ stamps = anArray ]
]

{ #category : 'testing' }
GRPCTLSContext >> isVerifying [

	^ isVerifying
]

{ #category : 'private' }
GRPCTLSContext >> loadAuthorities [

	self ssl
		setVerifyMode: (self isVerifying
				 ifTrue: [ self verifyPeer ]
				 ifFalse: [ self verifyNone ])
		callback: ExternalAddress null
		context: self address.
	self isVerifying ifFalse: [ ^ nil ].
	^ settings certificateAuthoritiesFile
		  ifNil: [ self loadSystemRoots ]
		  ifNotNil: [ :file | self loadAuthoritiesFile: file directory: nil ]
]

{ #category : 'private' }
GRPCTLSContext >> loadAuthoritiesFile: file directory: directory [

	| path |
	path := file ifNil: [ directory ].
	^ self
		  problem: ('The certificate authorities cannot be read from {1}' format: { path asString })
		  with: (GRPCTLSPem file: path)
		  unlessSucceeds: [ self ssl loadAuthoritiesFile: (self asPath: file) directory: (self asPath: directory) context: self address ]
]

{ #category : 'private' }
GRPCTLSContext >> loadCertificate [
	"The first certificate is that of this side. The others are between it and its authority."

	| certificate |
	certificate := settings certificate ifNil: [ ^ nil ].
	^ (self
		   problem: ('The certificate of the {1} cannot be read from {2}' format: {
					    self sideName.
					    certificate origin })
		   with: certificate
		   unlessSucceeds: [ self useCertificatesOf: certificate ]) ifNil: [ self loadKey: settings key ]
]

{ #category : 'private' }
GRPCTLSContext >> loadKey: aKey [

	^ self
		  problem: ('The key of the {1} cannot be read from {2}, or does not belong to the certificate' format: {
					   self sideName.
					   aKey origin })
		  with: aKey
		  unlessSucceeds: [
				  aKey valueWithAddress: [ :key |
						  (self ssl useKey: key context: self address) = 1
							  ifTrue: [ self ssl checkPrivateKeyOfContext: self address ]
							  ifFalse: [ 0 ] ] ]
]

{ #category : 'private' }
GRPCTLSContext >> loadSystemRoots [

	| file directory |
	file := GRPCTLSSystemRoots file.
	directory := GRPCTLSSystemRoots directory.
	(file isNotNil or: [ directory isNotNil ]) ifTrue: [ ^ self loadAuthoritiesFile: file directory: directory ].
	OSPlatform current isWindows ifTrue: [ ^ self loadWindowsRoots ].
	^ self noRootsText
]

{ #category : 'private' }
GRPCTLSContext >> loadWindowsRoots [
	"One that OpenSSL cannot read is skipped."

	| store count |
	store := self ssl certificateStoreOfContext: self address.
	count := 0.
	GRPCWindowsCertificateStore uniqueInstance rootsDo: [ :pointerHolder :size |
			| certificate |
			certificate := self crypto certificateFrom: pointerHolder size: size.
			certificate isNull ifFalse: [
					count := count + (self crypto addCertificate: certificate toStore: store).
					self crypto freeCertificate: certificate ] ].
	^ count = 0 ifTrue: [ self noRootsText ]
]

{ #category : 'constants' }
GRPCTLSContext >> method [

	^ self ssl clientMethod
]

{ #category : 'sessions' }
GRPCTLSContext >> newSessionFor: serverName [
	"serverName is the one that the certificate must have."

	^ GRPCTLSSession context: self serverName: serverName
]

{ #category : 'constants' }
GRPCTLSContext >> noRenegotiation [
	"SSL_OP_NO_RENEGOTIATION"

	^ 16r40000000
]

{ #category : 'private' }
GRPCTLSContext >> noRootsText [

	^ 'No certificate authorities of the system were found, so no server can be checked. Give a file with certificateAuthoritiesFile:'
]

{ #category : 'private' }
GRPCTLSContext >> open [
	"Answers what is wrong, or nil. None of these signals an error, for OpenSSL is held meanwhile."

	self crypto clearErrors.
	handle := GRPCOpenSSLHandle
		          on: (self ssl newContext: self method)
		          library: self ssl
		          freeSelector: #freeContext:
		          owner: self.
	handle isFree ifTrue: [ ^ 'OpenSSL does not start: ' , self crypto firstErrorText ].
	^ self restrictProtocols ifNil: [ self loadAuthorities ifNil: [ self loadCertificate ] ]
]

{ #category : 'private' }
GRPCTLSContext >> problem: aString unlessSucceeds: aBlock [
	"Most functions of OpenSSL answer 1 when they succeed. Answers nil then, and the text with the reason otherwise."

	self crypto clearErrors.
	aBlock value = 1 ifTrue: [ ^ nil ].
	^ '{1}: {2}' format: {
			  aString.
			  self crypto firstErrorText }
]

{ #category : 'private' }
GRPCTLSContext >> problem: aString with: aPemOrKey unlessSucceeds: aBlock [

	^ aPemOrKey obstacle ifNil: [ self problem: aString unlessSucceeds: aBlock ] ifNotNil: [ :obstacle |
			  '{1}: {2}' format: {
					  aString.
					  obstacle } ]
]

{ #category : 'private' }
GRPCTLSContext >> restrictProtocols [

	self ssl setOptions: self noRenegotiation context: self address.
	^ (self problem: 'OpenSSL does not support TLS 1.2' unlessSucceeds: [
			   self ssl
				   controlContext: self address
				   command: self setMinimumProtocol
				   number: self tls12
				   pointer: ExternalAddress null ]) ifNil: [
			  self
				  problem: 'OpenSSL supports none of the ciphers that HTTP/2 needs'
				  unlessSucceeds: [ self ssl setCipherList: (self asCString: self ciphers) context: self address ] ]
]

{ #category : 'constants' }
GRPCTLSContext >> setMinimumProtocol [
	"SSL_CTRL_SET_MIN_PROTO_VERSION"

	^ 123
]

{ #category : 'initialization' }
GRPCTLSContext >> setSettings: someSettings stamps: anArray [

	| problem |
	settings := someSettings.
	isVerifying := settings isVerifying.
	stamps := anArray.
	GRPCOpenSSLLibrary version. "signals when there is none"
	problem := GRPCOpenSSLLibrary critical: [ self open ].
	problem ifNotNil: [
			handle free.
			GRPCTLSError signal: problem ]
]

{ #category : 'constants' }
GRPCTLSContext >> sideName [
	"Whose certificate and key I hold, for the text of an error"

	^ 'client'
]

{ #category : 'private' }
GRPCTLSContext >> ssl [

	^ GRPCLibSSL uniqueInstance
]

{ #category : 'constants' }
GRPCTLSContext >> tls12 [

	^ 16r0303
]

{ #category : 'private' }
GRPCTLSContext >> useCertificatesOf: aGRPCTLSPem [

	| isFirst |
	isFirst := true.
	^ self crypto certificatesFrom: aGRPCTLSPem do: [ :certificate |
			  isFirst
				  ifTrue: [
						  isFirst := false.
						  self ssl useCertificate: certificate context: self address ]
				  ifFalse: [
						  self ssl
							  controlContext: self address
							  command: self addChainCertificate
							  number: 1
							  pointer: certificate ] ]
]

{ #category : 'constants' }
GRPCTLSContext >> verifyNone [

	^ 0
]

{ #category : 'constants' }
GRPCTLSContext >> verifyPeer [

	^ 1
]
