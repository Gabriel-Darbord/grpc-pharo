"
I am the server side of my superclass: what the connections that a server accepts share. I hold its certificate and its key, and the authorities of its clients.

	context := aGRPCTLSServerSettings newContext.
	session := context newSession

A client has to offer h2 (ALPN). I end the handshake with one that offers only other protocols, as RFC 7301 asks. One that offers none gets an established connection, and the stream closes it.

A client can resume a session with a ticket, which saves the server a signature. Only I can read my tickets, so they end with me. When I ask for certificates I give no ticket: each connection shows its certificate, and each is checked.

I use keys and signatures of 112 bits of security or more (level 2 of OpenSSL). So RSA has at least 2048 bits, and SHA-1 signs nothing.
"
Class {
	#name : 'GRPCTLSServerContext',
	#superclass : 'GRPCTLSContext',
	#classVars : [
		'CallbackSession',
		'ProtocolCallback'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'choosing the protocol' }
GRPCTLSServerContext class >> choose: chosen size: chosenSize from: offered size: offeredSize [
	"The client offers a list: the size of each name, then the name. Answers SSL_TLSEXT_ERR_OK, or SSL_TLSEXT_ERR_ALERT_FATAL when h2 is not in it. The answer points into the list."

	| index |
	index := 1.
	[ index < offeredSize ] whileTrue: [
			| size |
			size := offered unsignedByteAt: index.
			(size = 2 and: [ index + 2 <= offeredSize and: [ (offered + index copyFrom: 1 to: 2) = #[ 104 50 ] ] ]) ifTrue: [
					chosen pointerAt: 1 put: offered + index.
					chosenSize unsignedByteAt: 1 put: 2.
					^ 0 ].
			index := index + 1 + size ].
	^ 2
]

{ #category : 'choosing the protocol' }
GRPCTLSServerContext class >> protocolCallback [
	"One for all contexts. OpenSSL knows it by its address, which an image that is started again has lost. I keep it, for Pharo forgets a callback that nobody holds. Who asks holds OpenSSL."

	CallbackSession == Smalltalk session ifFalse: [
			ProtocolCallback := FFICallback
				                    signature:
				                    #( int #( void #* ssl #, void #* chosen #, void #* chosenSize #, void #* offered #, uint offeredSize
				                          #, void #* argument ) )
				                    block: [ :ssl :chosen :chosenSize :offered :offeredSize :argument |
						                    self
							                    choose: chosen
							                    size: chosenSize
							                    from: offered
							                    size: offeredSize ].
			CallbackSession := Smalltalk session ].
	^ ProtocolCallback
]

{ #category : 'constants' }
GRPCTLSServerContext >> failWithoutCertificate [
	"SSL_VERIFY_FAIL_IF_NO_PEER_CERT"

	^ 2
]

{ #category : 'private' }
GRPCTLSServerContext >> loadAuthorities [
	"The client is told the names of the authorities, for it can have several certificates."

	| authorities |
	self isVerifying ifFalse: [ ^ nil ].
	self ssl
		setVerifyMode: (settings requiresClientCertificate
				 ifTrue: [ self verifyPeer + self failWithoutCertificate ]
				 ifFalse: [ self verifyPeer ])
		callback: ExternalAddress null
		context: self address.
	self crypto trustEachGivenCertificate: (self ssl verifyParametersOfContext: self address).
	authorities := settings clientAuthorities.
	^ self
		  problem: ('The authorities of the clients cannot be read from {1}' format: { authorities origin })
		  with: authorities
		  unlessSucceeds: [ self trustCertificatesOf: authorities ]
]

{ #category : 'constants' }
GRPCTLSServerContext >> method [

	^ self ssl serverMethod
]

{ #category : 'sessions' }
GRPCTLSServerContext >> newSession [

	^ self newSessionFor: ''
]

{ #category : 'sessions' }
GRPCTLSServerContext >> newSessionFor: aString [
	"A client is known by its certificate, so the name is not looked at."

	^ GRPCTLSServerSession context: self serverName: ''
]

{ #category : 'constants' }
GRPCTLSServerContext >> noTicket [
	"SSL_OP_NO_TICKET"

	^ 16r4000
]

{ #category : 'private' }
GRPCTLSServerContext >> restrictProtocols [

	^ super restrictProtocols ifNil: [
			  self ssl setSecurityLevel: 2 context: self address.
			  self ssl setProtocolCallback: GRPCTLSServerContext protocolCallback argument: ExternalAddress null context: self address.
			  self restrictSessions.
			  nil ]
]

{ #category : 'private' }
GRPCTLSServerContext >> restrictSessions [
	"A ticket holds the state of its session, so there is none to keep here. See the comment of the class for the tickets."

	self ssl
		controlContext: self address
		command: self setSessionCacheMode
		number: 0
		pointer: ExternalAddress null.
	self isVerifying ifFalse: [ ^ self ].
	self ssl
		setOptions: self noTicket context: self address;
		setTicketCount: 0 context: self address
]

{ #category : 'constants' }
GRPCTLSServerContext >> setSessionCacheMode [
	"SSL_CTRL_SET_SESS_CACHE_MODE"

	^ 44
]

{ #category : 'constants' }
GRPCTLSServerContext >> sideName [

	^ 'server'
]

{ #category : 'private' }
GRPCTLSServerContext >> trustCertificatesOf: aGRPCTLSPem [

	| store |
	store := self ssl certificateStoreOfContext: self address.
	^ self crypto certificatesFrom: aGRPCTLSPem do: [ :certificate |
			  (self crypto addCertificate: certificate toStore: store) = 1
				  ifTrue: [ self ssl addClientAuthority: certificate context: self address ]
				  ifFalse: [ 0 ] ]
]
