"
I give a test a server with TLS that answers what it gets, and clients whose TLS the test can bend.

	testOldVersion
		self should: [ self connectWith: [ :context | context onlyVersion: 16r0302 ] ] raise: GRPCTLSError.
		self assertHandshakeErrorIncludes: 'unsupported protocol'

The texts of the handshakes that failed are in handshakeErrors.
"
Class {
	#name : 'GRPCSecureServerTestCase',
	#superclass : 'GRPCServerTestCase',
	#traits : 'TGRPCSecureServer',
	#classTraits : 'TGRPCSecureServer classTrait',
	#instVars : [
		'handshakeErrors'
	],
	#category : 'GRPC-Server-Tests-TLS',
	#package : 'GRPC-Server-Tests',
	#tag : 'TLS'
}

{ #category : 'testing' }
GRPCSecureServerTestCase class >> isAbstract [

	^ self == GRPCSecureServerTestCase
]

{ #category : 'helpers' }
GRPCSecureServerTestCase >> assertCallsWork [

	self assert: (self call: 'Say' with: #[ 1 2 ]) payload equals: #[ 1 2 ]
]

{ #category : 'helpers' }
GRPCSecureServerTestCase >> assertHandshakeErrorIncludes: aString [

	self waitUntil: [ handshakeErrors isNotEmpty ].
	self assert: (handshakeErrors first includesSubstring: aString) description: handshakeErrors first
]

{ #category : 'helpers' }
GRPCSecureServerTestCase >> connectWith: aBlock [
	"Answers the stream of a client whose H2TestClientTLSContext the block has changed."

	| stream |
	stream := GRPCHTTP2SecureStream
		          on: self connectedSocket
		          session: ((H2TestClientTLSContext settings: self clientSettings with: aBlock) newSessionFor: 'localhost' speaking: 'h2').
	stream
		timeout: 5;
		connect.
	^ stream
]

{ #category : 'helpers' }
GRPCSecureServerTestCase >> connectedSocket [

	| socket |
	self ensureStarted.
	socket := GRPCHTTP2Socket newTCP.
	clients add: (GRPCHTTP2RawClient onSocket: socket).
	socket connectTo: #[ 127 0 0 1 ] port: server port waitForConnectionFor: 5.
	^ socket
]

{ #category : 'running' }
GRPCSecureServerTestCase >> setUp [

	super setUp.
	handshakeErrors := OrderedCollection new.
	server onHandshakeError: [ :error :connection | handshakeErrors add: error messageText ].
	server service: 'demo.Test' method: 'Say' unary: [ :message :call | message ]
]
