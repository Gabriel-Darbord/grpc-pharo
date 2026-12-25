"
I test the TLS of one connection without a network: I carry the bytes between the two sides myself, in pieces of a size that I choose.

	GRPCTLSSessionTest run: #testBytesCanComeInPiecesOfEverySize
"
Class {
	#name : 'GRPCTLSSessionTest',
	#superclass : 'TestCase',
	#instVars : [
		'testServer',
		'client',
		'server',
		'pieceSize'
	],
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
GRPCTLSSessionTest >> carryFrom: aSession to: anotherSession then: aBlock [
	"The block runs after each piece."

	| piece count |
	piece := ByteArray new: pieceSize.
	[ (count := aSession takeOutputInto: piece) > 0 ] whileTrue: [
			anotherSession receive: piece count: count.
			aBlock value ]
]

{ #category : 'helpers' }
GRPCTLSSessionTest >> finishHandshake [

	[ client handshake & server handshake ] whileFalse: [
			self carryFrom: client to: server then: [ server handshake ].
			self carryFrom: server to: client then: [ client handshake ] ]
]

{ #category : 'helpers' }
GRPCTLSSessionTest >> freeSessions [

	client ifNotNil: [ client free ].
	server ifNotNil: [ server free ]
]

{ #category : 'helpers' }
GRPCTLSSessionTest >> newSessions [

	client := testServer clientSettings context newSessionFor: 'localhost'.
	server := testServer context newSessionFor: ''
]

{ #category : 'helpers' }
GRPCTLSSessionTest >> send: aByteArray from: aSession to: anotherSession [
	"Answers what arrives."

	| buffer |
	buffer := ByteArray new: 100.
	aSession encrypt: aByteArray from: 1 count: aByteArray size.
	^ ByteArray streamContents: [ :output |
			  self carryFrom: aSession to: anotherSession then: [
					  | count |
					  [ (count := anotherSession decryptInto: buffer startingAt: 1 count: buffer size) > 0 ] whileTrue: [
						  output next: count putAll: buffer startingAt: 1 ] ] ]
]

{ #category : 'running' }
GRPCTLSSessionTest >> setUp [

	super setUp.
	testServer := GRPCTLSTestServer new.
	pieceSize := 1000.
	self newSessions
]

{ #category : 'running' }
GRPCTLSSessionTest >> tearDown [

	self freeSessions.
	testServer ifNotNil: [ testServer close ].
	super tearDown
]

{ #category : 'tests' }
GRPCTLSSessionTest >> testBytesCanComeInPiecesOfEverySize [
	"From the handshake on, with a change of keys in the middle"

	| message |
	message := (1 to: 700) collect: [ :each | each \\ 256 ] as: ByteArray.
	1 to: 300 do: [ :size |
			self freeSessions.
			pieceSize := size.
			self newSessions.
			self finishHandshake.
			self assert: (self send: message from: server to: client) equals: message.
			server updateKeys.
			self assert: (self send: message from: server to: client) equals: message.
			self assert: (self send: message from: client to: server) equals: message ]
]

{ #category : 'tests' }
GRPCTLSSessionTest >> testCannotBeUsedOnceFree [

	self finishHandshake.
	client
		free;
		free.
	self should: [ client encrypt: #[ 1 ] from: 1 count: 1 ] raise: ConnectionClosed.
	self should: [ client decryptInto: (ByteArray new: 1) startingAt: 1 count: 1 ] raise: ConnectionClosed
]

{ #category : 'tests' }
GRPCTLSSessionTest >> testRefusesBytesThatWereChanged [
	"The error stays the same from then on."

	| piece count |
	self finishHandshake.
	self send: #[ 1 ] from: server to: client.
	server encrypt: #[ 1 2 3 ] from: 1 count: 3.
	piece := ByteArray new: 1000.
	count := server takeOutputInto: piece.
	piece at: count put: ((piece at: count) bitXor: 1).
	client receive: piece count: count.
	2 timesRepeat: [
			self
				should: [ client decryptInto: (ByteArray new: 10) startingAt: 1 count: 10 ]
				raise: GRPCTLSError
				whoseDescriptionIncludes: 'bad record mac'
				description: 'The error says what is wrong' ]
]

{ #category : 'tests' }
GRPCTLSSessionTest >> testRefusesChangesOfKeysWithoutEnd [
	"Data between them does not help. The error stays the same from then on."

	self finishHandshake.
	self
		should: [
				200 timesRepeat: [
						server updateKeys.
						self send: #[ 1 ] from: server to: client ] ]
		raise: GRPCTLSError
		whoseDescriptionIncludes: 'too many messages'
		description: 'Each change of keys costs time'.
	self should: [ client decryptInto: (ByteArray new: 10) startingAt: 1 count: 10 ] raise: GRPCTLSError
]

{ #category : 'tests' }
GRPCTLSSessionTest >> testTakesChangesOfKeysNowAndThen [

	self finishHandshake.
	50 timesRepeat: [
			server updateKeys.
			self assert: (self send: #[ 1 2 3 ] from: server to: client) equals: #[ 1 2 3 ] ]
]

{ #category : 'tests' }
GRPCTLSSessionTest >> testTellsAnEndFromACut [

	self finishHandshake.
	self deny: client hasEnded.
	server end.
	self carryFrom: server to: client then: [ client decryptInto: (ByteArray new: 10) startingAt: 1 count: 10 ].
	self assert: client hasEnded
]

{ #category : 'tests' }
GRPCTLSSessionTest >> testTerminatedWhileOpenSSLAsks [
	"OpenSSL is half way through a function when it asks for the protocol. The process that waits for the handshake goes, and frees the session. OpenSSL must finish first."

	| accepting ended wasFreeInside |
	ended := Semaphore new.
	testServer certificate: testServer certificate with: [ :context |
			context answerProtocolWith: [
					[ accepting terminate ] forkAt: Processor activePriority + 1.
					(Delay forMilliseconds: 50) wait.
					wasFreeInside := server isFree.
					2 ] ].
	self freeSessions.
	self newSessions.
	client handshake.
	accepting := [
		             [ self carryFrom: client to: server then: [ server handshake ] ] ensure: [
				             server free.
				             ended signal ] ] newProcess.
	accepting resume.
	self deny: (ended waitTimeoutSeconds: 5).
	self assert: server isFree.
	self deny: wasFreeInside
]
