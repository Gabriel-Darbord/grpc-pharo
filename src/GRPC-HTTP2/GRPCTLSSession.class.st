"
I am the client side of TLS on one connection, and GRPCTLSServerSession is the other side. I only compute: I never touch the network. What comes from the peer is given to me, and what goes to it is taken from me.

	session := GRPCTLSSettings new context newSessionFor: 'example.com'.
	session handshake. ""false: I need an answer of the server first""
	count := session takeOutputInto: buffer. ""to be sent""
	session receive: bytes count: bytes size.

Once handshake answers true, the server is checked, and applicationProtocol tells what it speaks. Then encrypt:from:count: and decryptInto:startingAt:count: do the work, with takeOutputInto: and receive:count: on the side of the network.

OpenSSL works for me, with two buffers in memory (BIO) in the place of a socket. Reading can also make output: TLS answers some messages of the server by itself, for example when it changes its keys. I fail when the peer sends many messages without data: see GRPCTLSRecordCount.

A process can encrypt while another one decrypts. An SSL of OpenSSL is not made for two processes at once, so each of my messages has OpenSSL for itself while it computes, and never waits meanwhile. After a failure I signal the same GRPCTLSError each time. Once I am freed, I signal ConnectionClosed.
"
Class {
	#name : 'GRPCTLSSession',
	#superclass : 'Object',
	#instVars : [
		'handle',
		'input',
		'output',
		'buffer',
		'serverName',
		'isVerifying',
		'isEstablished',
		'hasEnded',
		'failure',
		'received'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCTLSSession class >> context: aGRPCTLSContext serverName: aString [

	^ self new
		  setContext: aGRPCTLSContext serverName: aString;
		  yourself
]

{ #category : 'constants' }
GRPCTLSSession class >> maxRecordSize [
	"How many bytes of data fit in one record of TLS"

	^ 16384
]

{ #category : 'handshake' }
GRPCTLSSession >> applicationProtocol [
	"The one that the server chose (ALPN), or nil"

	| pointerHolder sizeHolder |
	pointerHolder := ByteArray new: 8.
	sizeHolder := ByteArray new: 4.
	^ self whileOpen: [ :address |
			  | size |
			  self ssl selectedProtocolInto: pointerHolder size: sizeHolder connection: address.
			  size := sizeHolder unsignedLongAt: 1.
			  size = 0 ifFalse: [ ((pointerHolder pointerAt: 1) copyFrom: 1 to: size) utf8Decoded ] ]
]

{ #category : 'private' }
GRPCTLSSession >> attempt: aBlock [
	"Answers what the block does, when it is more than 0. Otherwise finds out why at once, before another connection uses OpenSSL."

	| result |
	failure ifNotNil: [ self signalFailure ].
	result := self whileOpen: [ :address |
			          self crypto clearErrors.
			          self countOf: (aBlock value: address) ].
	failure ifNotNil: [ self signalFailure ].
	^ result
]

{ #category : 'private' }
GRPCTLSSession >> buffer [
	"For one record of data. The handshake does not need it. Whoever asks has OpenSSL for itself."

	^ buffer ifNil: [ buffer := ByteArray new: self class maxRecordSize ]
]

{ #category : 'private - opening' }
GRPCTLSSession >> checkServerName [

	(isVerifying and: [ serverName isEmpty ]) ifTrue: [
		GRPCTLSError signal: 'The server has no name that its certificate could have' ]
]

{ #category : 'private' }
GRPCTLSSession >> countOf: result [
	"When OpenSSL wants to read, it has worked through all that came."

	| error |
	result > 0 ifTrue: [ ^ result ].
	error := self ssl errorOfConnection: handle address result: result.
	error = self wantsRead ifTrue: [
			received isExcessive ifTrue: [ failure := self excessText ].
			^ 0 ].
	error = self hasNoMore
		ifTrue: [ hasEnded := true ]
		ifFalse: [ failure := self failureText ].
	^ 0
]

{ #category : 'private' }
GRPCTLSSession >> crypto [

	^ GRPCLibCrypto uniqueInstance
]

{ #category : 'data' }
GRPCTLSSession >> decryptInto: aByteArray startingAt: start count: count [
	"Answers the number of bytes, at most that of one record. 0 means that more has to come from the server first, or that it has ended."

	^ self attempt: [ :address |
			  | read |
			  read := self ssl read: address into: self buffer count: (count min: buffer size).
			  read > 0 ifTrue: [
					  (read < count or: [ read = buffer size ]) ifTrue: [ received noteData ].
					  aByteArray
						  replaceFrom: start
						  to: start + read - 1
						  with: buffer
						  startingAt: 1 ].
			  read ]
]

{ #category : 'data' }
GRPCTLSSession >> encrypt: aByteArray from: start count: count [
	"At most maxRecordSize bytes"

	| written |
	written := self attempt: [ :address |
			           self buffer
				           replaceFrom: 1
				           to: count
				           with: aByteArray
				           startingAt: start.
			           self ssl write: address from: buffer count: count ].
	written = 0 ifTrue: [ ConnectionClosed signal: 'TLS takes no more data' ]
]

{ #category : 'data' }
GRPCTLSSession >> end [
	"Makes the message that tells the server that nothing more comes (close_notify). Before the handshake is finished, and after a failure, there is no such message."

	(isEstablished and: [ failure isNil ]) ifFalse: [ ^ self ].
	GRPCOpenSSLLibrary critical: [ handle isFree ifFalse: [ self ssl shutdown: handle address ] ]
]

{ #category : 'private' }
GRPCTLSSession >> excessText [

	^ 'The {1} sends too many messages of TLS without data' format: { self peerName }
]

{ #category : 'private' }
GRPCTLSSession >> failureText [

	| reason verifyResult |
	reason := self crypto firstErrorText.
	isEstablished ifTrue: [ ^ 'TLS failed: ' , reason ].
	verifyResult := isVerifying
		                ifTrue: [ self ssl verifyResultOfConnection: handle address ]
		                ifFalse: [ 0 ].
	^ verifyResult = 0
		  ifTrue: [ 'The TLS handshake failed: ' , reason ]
		  ifFalse: [ self refusalText: verifyResult ]
]

{ #category : 'freeing' }
GRPCTLSSession >> free [

	handle ifNotNil: [ handle free ]
]

{ #category : 'handshake' }
GRPCTLSSession >> handshake [
	"Answers whether it is finished. If not, the other side has to answer first."

	isEstablished ifFalse: [ isEstablished := (self attempt: [ :address | self stepHandshakeOf: address ]) > 0 ].
	^ isEstablished
]

{ #category : 'testing' }
GRPCTLSSession >> hasEnded [
	"Whether the server has said that it sends nothing more (close_notify)"

	^ hasEnded
]

{ #category : 'constants' }
GRPCTLSSession >> hasNoMore [
	"SSL_ERROR_ZERO_RETURN"

	^ 6
]

{ #category : 'network' }
GRPCTLSSession >> hasOutput [

	^ self outputCount > 0
]

{ #category : 'initialization' }
GRPCTLSSession >> initialize [

	super initialize.
	isEstablished := false.
	hasEnded := false.
	received := GRPCTLSRecordCount new
]

{ #category : 'private - opening' }
GRPCTLSSession >> isAddress [
	"An IPv6 address has colons, and no name has. OpenSSL 1.1 would also take a name that starts with four numbers for an address."

	| parts |
	(serverName includes: $:) ifTrue: [ ^ true ].
	parts := serverName splitOn: $..
	^ parts size = 4 and: [ parts allSatisfy: [ :each | each isAllDigits ] ]
]

{ #category : 'testing' }
GRPCTLSSession >> isEstablished [

	^ isEstablished
]

{ #category : 'testing' }
GRPCTLSSession >> isFree [
	"Whether the memory of OpenSSL has been given back"

	^ handle isNil or: [ handle isFree ]
]

{ #category : 'constants' }
GRPCTLSSession >> neverCheckSubject [
	"X509_CHECK_FLAG_NEVER_CHECK_SUBJECT. The names are in the subject alternative names, and Go and the browsers look only there."

	^ 16r20
]

{ #category : 'constants' }
GRPCTLSSession >> noPartialWildcards [
	"X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS. A star stands for a whole part of a name."

	^ 4
]

{ #category : 'private - opening' }
GRPCTLSSession >> offeredProtocols [
	"The size of each name, then the name: h2"

	^ #[ 2 104 50 ]
]

{ #category : 'private - opening' }
GRPCTLSSession >> open: aGRPCTLSContext [
	"Answers what is wrong, or nil. Signals no error, for OpenSSL is held meanwhile."

	self crypto clearErrors.
	handle := GRPCOpenSSLHandle
		          on: (self ssl newConnection: aGRPCTLSContext address)
		          library: self ssl
		          freeSelector: #freeConnection:
		          owner: self.
	handle isFree ifTrue: [ ^ 'OpenSSL opens no connection: ' , self crypto firstErrorText ].
	input := self crypto newMemory.
	output := self crypto newMemory.
	self ssl setInput: input output: output connection: handle address.
	(input isNull or: [ output isNull ]) ifTrue: [ ^ 'OpenSSL has no memory left' ].
	^ self prepare
]

{ #category : 'network' }
GRPCTLSSession >> outputCount [
	"How many bytes wait to be taken with takeOutputInto:"

	^ GRPCOpenSSLLibrary critical: [
			  handle isFree
				  ifTrue: [ 0 ]
				  ifFalse: [ self crypto pendingCountOf: output ] ]
]

{ #category : 'accessing' }
GRPCTLSSession >> peerName [
	"What to call the other side in the text of an error"

	^ 'server'
]

{ #category : 'private - opening' }
GRPCTLSSession >> prepare [
	"What this side does before the handshake. Answers what is wrong, or nil."

	(self ssl setProtocols: self offeredProtocols size: self offeredProtocols size connection: handle address) = 0 ifFalse: [
		^ 'OpenSSL cannot offer HTTP/2 to the server' ].
	^ self setServerName
]

{ #category : 'accessing' }
GRPCTLSSession >> protocolRefusalText [

	^ 'The server did not choose HTTP/2 (h2) in the TLS handshake (ALPN), so it does not speak gRPC on this port'
]

{ #category : 'network' }
GRPCTLSSession >> receive: aByteArray count: count [

	received add: aByteArray size: count.
	self whileOpen: [ :address | self crypto write: input from: aByteArray count: count ]
]

{ #category : 'private' }
GRPCTLSSession >> refusalStart [

	^ 'The certificate of the server is refused for ' , serverName
]

{ #category : 'private' }
GRPCTLSSession >> refusalText: verifyResult [
	"What OpenSSL says of an authority that is not trusted is hard to understand."

	^ '{1}: {2}{3}' format: {
			  self refusalStart.
			  ((self unknownAuthorityResults includes: verifyResult)
				   ifTrue: [ 'no trusted authority has signed it, ' ]
				   ifFalse: [ '' ]).
			  (self crypto verifyErrorText: verifyResult) }
]

{ #category : 'initialization' }
GRPCTLSSession >> setContext: aGRPCTLSContext serverName: aString [

	serverName := aString.
	isVerifying := aGRPCTLSContext isVerifying.
	self checkServerName.
	GRPCOpenSSLLibrary critical: [ failure := self open: aGRPCTLSContext ].
	failure ifNotNil: [
			self free.
			self signalFailure ]
]

{ #category : 'constants' }
GRPCTLSSession >> setHostName [
	"SSL_CTRL_SET_TLSEXT_HOSTNAME"

	^ 55
]

{ #category : 'private - opening' }
GRPCTLSSession >> setServerName [
	"The server is told a name, for it can have several certificates. An address is not told (RFC 6066, 3)."

	| parameters bytes isSet |
	serverName ifEmpty: [ ^ nil ].
	parameters := self ssl verifyParametersOfConnection: handle address.
	self crypto
		trustEachGivenCertificate: parameters;
		setHostFlags: self neverCheckSubject + self noPartialWildcards verifyParameters: parameters.
	bytes := serverName utf8Encoded.
	isSet := self isAddress
		         ifTrue: [ (self crypto setAddress: bytes , #[ 0 ] verifyParameters: parameters) = 1 ]
		         ifFalse: [
		         (self crypto setHost: bytes size: bytes size verifyParameters: parameters) = 1 and: [
			         self tellServerName: bytes , #[ 0 ] ] ].
	^ isSet
		  ifTrue: [ nil ]
		  ifFalse: [ 'This is not the name of a server: ' , serverName ]
]

{ #category : 'private' }
GRPCTLSSession >> signalFailure [

	GRPCTLSError signal: failure
]

{ #category : 'private' }
GRPCTLSSession >> ssl [

	^ GRPCLibSSL uniqueInstance
]

{ #category : 'private' }
GRPCTLSSession >> stepHandshakeOf: address [

	^ self ssl connect: address
]

{ #category : 'network' }
GRPCTLSSession >> takeOutputInto: aByteArray [
	"Answers how many bytes there are now to be sent."

	^ GRPCOpenSSLLibrary critical: [
			  handle isFree
				  ifTrue: [ 0 ]
				  ifFalse: [ (self crypto read: output into: aByteArray count: aByteArray size) max: 0 ] ]
]

{ #category : 'private - opening' }
GRPCTLSSession >> tellServerName: bytes [

	^ (self ssl
		   controlConnection: handle address
		   command: self setHostName
		   number: 0
		   pointer: bytes) = 1
]

{ #category : 'constants' }
GRPCTLSSession >> unknownAuthorityResults [
	"X509_V_ERR_DEPTH_ZERO_SELF_SIGNED_CERT, X509_V_ERR_SELF_SIGNED_CERT_IN_CHAIN, X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT_LOCALLY, X509_V_ERR_UNABLE_TO_VERIFY_LEAF_SIGNATURE, and X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT"

	^ #( 18 19 20 21 2 )
]

{ #category : 'constants' }
GRPCTLSSession >> wantsRead [
	"SSL_ERROR_WANT_READ"

	^ 2
]

{ #category : 'private' }
GRPCTLSSession >> whileOpen: aBlock [
	"Gives the block the address of the SSL. The error is signalled when OpenSSL is free again: what handles it can take long."

	| isOpen result |
	result := GRPCOpenSSLLibrary critical: [
			          isOpen := handle isFree not.
			          isOpen ifTrue: [ aBlock value: handle address ] ].
	isOpen ifFalse: [ ConnectionClosed signal: 'The connection is closed' ].
	^ result
]
