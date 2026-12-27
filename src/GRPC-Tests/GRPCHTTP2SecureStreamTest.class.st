"
I test the TLS stream of the client against a server of OpenSSL in this image: what it refuses, what it accepts, and how a connection ends.

	GRPCHTTP2SecureStreamTest run: #testRefusesAnExpiredCertificate
"
Class {
	#name : 'GRPCHTTP2SecureStreamTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'client'
	],
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'private' }
GRPCHTTP2SecureStreamTest >> assertExchange [
	"One byte array each way"

	server stream
		nextPutAll: #[ 1 2 3 ];
		flush.
	self assert: (client next: 3) equals: #[ 1 2 3 ].
	client
		nextPutAll: #[ 4 5 ];
		flush.
	self assert: (server stream next: 2) equals: #[ 4 5 ]
]

{ #category : 'private' }
GRPCHTTP2SecureStreamTest >> assertNothingArrived [
	"With TLS 1.3 the server can believe that the handshake is finished. Then it finds that the connection has ended, without any data."

	server stream ifNil: [ ^ self ].
	self assert: ([ server stream next ]
			 on: NetworkError
			 do: [ :error | error return: nil ]) isNil
]

{ #category : 'private' }
GRPCHTTP2SecureStreamTest >> assertRefusesWith: aGRPCTLSSettings host: aString because: aText [
	"The server never finishes the handshake, so nothing of a call can reach it."

	self
		should: [ self connectWith: aGRPCTLSSettings host: aString ]
		raise: GRPCTLSError
		withExceptionDo: [ :error |
		self assert: (error messageText includesSubstring: aText caseSensitive: false) description: error messageText ].
	self assertNothingArrived
]

{ #category : 'private' }
GRPCHTTP2SecureStreamTest >> closeClient [

	[ client close ]
		on: NetworkError
		do: [ :error | error return ]
]

{ #category : 'private' }
GRPCHTTP2SecureStreamTest >> connect [

	self connectWith: server clientSettings host: 'localhost'
]

{ #category : 'private' }
GRPCHTTP2SecureStreamTest >> connectWith: aGRPCTLSSettings host: aString [

	client := server connectWith: aGRPCTLSSettings host: aString
]

{ #category : 'private' }
GRPCHTTP2SecureStreamTest >> echo: anInteger [
	"The server sends back that many bytes."

	| left chunk |
	left := anInteger.
	[ left > 0 ] whileTrue: [
			chunk := server stream next: (left min: 50000).
			left := left - chunk size.
			server stream
				nextPutAll: chunk;
				flush ]
]

{ #category : 'private' }
GRPCHTTP2SecureStreamTest >> errorClassOf: aBlock at: anInteger in: anOrderedCollection [
	"Runs the block in a process of that priority, which adds the class of its error, or nil. Answers a semaphore that is signalled then."

	| ending |
	ending := Semaphore new.
	[
		anOrderedCollection add: ([
				 aBlock value.
				 nil ]
				 on: Error
				 do: [ :error | error class ]).
		ending signal ] forkAt: anInteger.
	^ ending
]

{ #category : 'running' }
GRPCHTTP2SecureStreamTest >> setUp [

	super setUp.
	server := GRPCTLSTestServer new
]

{ #category : 'running' }
GRPCHTTP2SecureStreamTest >> tearDown [

	client ifNotNil: [ self closeClient ].
	server ifNotNil: [ server close ].
	super tearDown
]

{ #category : 'tests' }
GRPCHTTP2SecureStreamTest >> testAsksForSettings [
	"The messages that open any stream do not say which certificate to accept."

	| socket |
	socket := GRPCHTTP2Socket newTCP.
	[
		self
			should: [ GRPCHTTP2SecureStream on: socket ]
			raise: GRPCTLSError
			whoseDescriptionIncludes: 'on:settings:host:'
			description: 'The error names the message to use' ] ensure: [ socket destroy ]
]

{ #category : 'tests - end' }
GRPCHTTP2SecureStreamTest >> testCanBeClosedTwice [

	self connect.
	client
		close;
		close.
	self deny: client isConnected
]

{ #category : 'tests - versions' }
GRPCHTTP2SecureStreamTest >> testChangesKeysInTheMiddle [
	"Each side changes its own, for the server asks the client to follow."

	self connect.
	3 timesRepeat: [
			server session whileOpen: [ :address | H2TestLibSSL uniqueInstance updateKeys: address type: 1 ].
			self assertExchange ]
]

{ #category : 'tests - end' }
GRPCHTTP2SecureStreamTest >> testDoesNotBlameTLSWhenItCloses [
	"Another process can still use TLS when it has ended and the socket has not. OpenSSL then calls that an error."

	self connect.
	self should: [ client tellingErrors: [ H2TLSError signal: 'protocol is shutdown' ] ] raise: GRPCTLSError.
	client close.
	self should: [ client tellingErrors: [ H2TLSError signal: 'protocol is shutdown' ] ] raise: ConnectionClosed
]

{ #category : 'tests' }
GRPCHTTP2SecureStreamTest >> testDoesNotHoldSmallWritesBack [
	"On Windows the virtual machine sets this option, but signals an error when it is asked for it."

	OSPlatform current isWindows ifTrue: [ ^ self skip ].
	self connect.
	self deny: (client socket getOption: 'TCP_NODELAY') second equals: 0
]

{ #category : 'tests - end' }
GRPCHTTP2SecureStreamTest >> testFreesTheMemoryOfOpenSSL [
	"Closed by the user, by the server, and by a failure"

	| before |
	before := H2TLSSession allSubInstances.
	self connect.
	client close.
	self assert: client session isFree.
	self connect.
	server stream close.
	self assert: server session isFree.
	self assert: client atEnd.
	client close.
	self should: [ self connectWith: GRPCTLSSettings new host: 'localhost' ] raise: GRPCTLSError.
	self assertEmpty: (H2TLSSession allSubInstances reject: [ :each | each isFree or: [ before includes: each ] ])
]

{ #category : 'tests - data' }
GRPCHTTP2SecureStreamTest >> testReadsAndWritesAtOnce [
	"More than the sockets hold, so that both sides must read while they write."

	| data echo |
	data := ByteArray new: 5000000.
	data withIndexDo: [ :each :index | data at: index put: index \\ 251 ].
	self connect.
	echo := [ self echo: data size ] fork.
	[
		| writer |
		writer := [
			          client
				          nextPutAll: data;
				          flush ] fork.
		self assert: (client next: data size) equals: data.
		writer terminate ] ensure: [ echo terminate ]
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAServerWithoutHTTP2AlsoWithoutChecks [

	server answerProtocol: #none.
	self assertRefusesWith: GRPCTLSSettings new acceptAnyServerCertificate host: 'localhost' because: 'does not speak HTTP/2'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAnUnknownAuthorityByDefault [

	self assertRefusesWith: GRPCTLSSettings new host: 'localhost' because: 'no trusted authority has signed it'
]

{ #category : 'tests - end' }
GRPCHTTP2SecureStreamTest >> testSaysThatItIsClosed [
	"To a program that goes on with it"

	self connect.
	client close.
	self should: [ client next ] raise: ConnectionClosed.
	self
		should: [
				client
					nextPutAll: #[ 1 2 3 ];
					flush ]
		raise: ConnectionClosed.
	self deny: client isDataAvailable
]

{ #category : 'tests - client certificate' }
GRPCHTTP2SecureStreamTest >> testSendsTheCertificateOfTheClient [

	| certificate |
	server requireClientCertificate.
	certificate := server authority issueFor: 'DNS:client'.
	self
		connectWith: (server clientSettings
				 clientCertificateFile: certificate file keyFile: certificate keyFile;
				 yourself)
		host: 'localhost'.
	self assertExchange
]

{ #category : 'tests - client certificate' }
GRPCHTTP2SecureStreamTest >> testSendsTheCertificateOfTheClientWithAnEncryptedKey [

	| certificate |
	server requireClientCertificate.
	certificate := server authority issueFor: 'DNS:client'.
	self
		connectWith: (server clientSettings
				 clientCertificateFile: certificate file keyFile: (certificate keyFileWithPassword: 'pässword') password: 'pässword';
				 yourself)
		host: 'localhost'.
	self assertExchange
]

{ #category : 'tests - end' }
GRPCHTTP2SecureStreamTest >> testTellsACutDuringTheHandshake [

	| listener process |
	listener := GRPCHTTP2TestListener newOnLoopback.
	process := [ (listener waitForAcceptFor: 5) closeAndDestroy ] forkAt: Processor activePriority + 1.
	client := GRPCHTTP2SecureStream on: GRPCHTTP2Socket newTCP settings: server clientSettings host: 'localhost'.
	[
		client connectTo: NetNameResolver loopBackAddress port: listener localPort.
		self
			should: [ client connect ]
			raise: GRPCTLSError
			whoseDescriptionIncludes: 'closed the connection during the TLS handshake'
			description: 'The error says when it was cut' ] ensure: [
			process terminate.
			listener destroy ]
]

{ #category : 'tests - end' }
GRPCHTTP2SecureStreamTest >> testTellsAnEndFromACut [
	"First an end that the server announces, then one that it does not. What came before is read in both cases."

	self connect.
	server stream
		nextPutAll: #[ 1 2 3 ];
		flush;
		close.
	self assert: (client next: 3) equals: #[ 1 2 3 ].
	self assert: client atEnd.
	self closeClient.
	self connect.
	server stream
		nextPutAll: #[ 1 2 3 ];
		flush.
	server cut.
	self assert: (client next: 3) equals: #[ 1 2 3 ].
	self should: [ client next ] raise: GRPCTLSConnectionCut
]

{ #category : 'tests - client certificate' }
GRPCHTTP2SecureStreamTest >> testTellsThatTheServerRefusesTheCertificate [

	| certificate |
	server requireClientCertificate.
	certificate := (H2TestCertificate authorityIn: server directory) issueFor: 'DNS:client'.
	self
		should: [
				self
					connectWith: (server clientSettings
							 clientCertificateFile: certificate file keyFile: certificate keyFile;
							 yourself)
					host: 'localhost'.
				client next ]
		raise: GRPCTLSError
		withExceptionDo: [ :error | self assert: (error messageText includesSubstring: 'unknown ca') description: error messageText ].
	self assertNothingArrived
]

{ #category : 'tests - end' }
GRPCHTTP2SecureStreamTest >> testTellsTheServerThatItEnds [

	self connect.
	client close.
	self assert: server stream atEnd
]

{ #category : 'tests - end' }
GRPCHTTP2SecureStreamTest >> testTellsThoseWhoWaitThatItIsClosed [
	"One process reads and another one writes, while I close the stream as a connection does. They run before me, in turns with me, and after me."

	#( 1 0 -1 ) do: [ :difference |
			| errors endings |
			errors := OrderedCollection new.
			self connect.
			endings := {
				           [ client next: 3 ].
				           [
					           client
						           nextPutAll: (ByteArray new: 32 * 1024 * 1024);
						           flush ] } collect: [ :each | self errorClassOf: each at: Processor activePriority + difference in: errors ].
			50 milliSeconds wait.
			self assertEmpty: errors.
			client close.
			endings do: [ :each | self deny: (each waitTimeoutSeconds: 4) ].
			self assert: errors asArray equals: {
					ConnectionClosed.
					ConnectionClosed } ]
]
