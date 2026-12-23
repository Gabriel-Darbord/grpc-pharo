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
GRPCHTTP2SecureStreamTest >> askForClientCertificate [

	server certificate: server certificate with: [ :context | context clientAuthority: server authority ]
]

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

{ #category : 'private' }
GRPCHTTP2SecureStreamTest >> serveNames: aString [

	server certificate: (server authority issueFor: aString)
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

{ #category : 'tests - accepted' }
GRPCHTTP2SecureStreamTest >> testAcceptsANameThatEndsWithADot [

	self connectWith: server clientSettings host: 'localhost.'.
	self assertExchange
]

{ #category : 'tests - accepted' }
GRPCHTTP2SecureStreamTest >> testAcceptsAWildcard [

	self serveNames: 'DNS:*.example.com'.
	self connectWith: server clientSettings host: 'a.example.com'.
	self assertExchange
]

{ #category : 'tests - accepted' }
GRPCHTTP2SecureStreamTest >> testAcceptsAnAddress [

	self connectWith: server clientSettings host: '127.0.0.1'.
	self assertExchange
]

{ #category : 'tests - accepted' }
GRPCHTTP2SecureStreamTest >> testAcceptsAnAddressOfVersion6 [

	self serveNames: 'IP:::1'.
	self connectWith: server clientSettings host: '[::1]'.
	self assertExchange
]

{ #category : 'tests - accepted' }
GRPCHTTP2SecureStreamTest >> testAcceptsAnyServerCertificateWhenAsked [

	server certificate: (server authority issueFor: 'DNS:example.com' from: -2 days to: -1 day).
	self connectWith: GRPCTLSSettings new acceptAnyServerCertificate host: 'localhost'.
	self assertExchange
]

{ #category : 'tests - accepted' }
GRPCHTTP2SecureStreamTest >> testAcceptsTheCertificateOfTheServerAsTheTrustedOne [

	self
		connectWith: (GRPCTLSSettings new
				 certificateAuthoritiesFile: server certificate file;
				 yourself)
		host: 'localhost'.
	self assertExchange
]

{ #category : 'tests - accepted' }
GRPCHTTP2SecureStreamTest >> testAcceptsTheNameInTheSettings [

	self serveNames: 'DNS:other.example.com'.
	self
		connectWith: (server clientSettings
				 serverName: 'other.example.com';
				 yourself)
		host: 'localhost'.
	self assertExchange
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
			server session updateKeys.
			self assertExchange ]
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
	before := GRPCTLSSession allInstances.
	self connect.
	client close.
	self assert: client session isFree.
	self connect.
	server stream close.
	self assert: server session isFree.
	self assert: client atEnd.
	client close.
	self should: [ self connectWith: GRPCTLSSettings new host: 'localhost' ] raise: GRPCTLSError.
	self assertEmpty: (GRPCTLSSession allInstances reject: [ :each | each isFree or: [ before includes: each ] ])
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
GRPCHTTP2SecureStreamTest >> testRefusesACertificateNotYetValid [

	server certificate: (server authority issueFor: 'DNS:localhost' from: 1 hour to: 2 days).
	self assertRefusesWith: server clientSettings host: 'localhost' because: 'certificate is not yet valid'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAServerThatRefusesHTTP2 [

	server certificate: server certificate with: [ :context | context answerProtocol: #refused ].
	self assertRefusesWith: server clientSettings host: 'localhost' because: 'no application protocol'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAServerWithoutHTTP2 [

	server certificate: server certificate with: [ :context | context answerProtocol: #none ].
	self assertRefusesWith: server clientSettings host: 'localhost' because: 'did not choose HTTP/2'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAServerWithoutHTTP2AlsoWithoutChecks [

	server certificate: server certificate with: [ :context | context answerProtocol: #none ].
	self assertRefusesWith: GRPCTLSSettings new acceptAnyServerCertificate host: 'localhost' because: 'did not choose HTTP/2'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAWildcardForAPartOfAName [

	self serveNames: 'DNS:a*.example.com'.
	self assertRefusesWith: server clientSettings host: 'ab.example.com' because: 'hostname mismatch'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAWildcardOneLevelTooHigh [

	self serveNames: 'DNS:*.example.com'.
	self assertRefusesWith: server clientSettings host: 'a.b.example.com' because: 'hostname mismatch'.
	self assertRefusesWith: server clientSettings host: 'example.com' because: 'hostname mismatch'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAnAddressThatTheCertificateDoesNotHave [

	self assertRefusesWith: server clientSettings host: '127.0.0.2' because: 'IP address mismatch'.
	self assertRefusesWith: server clientSettings host: '[::1]' because: 'IP address mismatch'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAnAddressWrittenAsAName [

	self serveNames: 'DNS:127.0.0.1'.
	self assertRefusesWith: server clientSettings host: '127.0.0.1' because: 'IP address mismatch'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAnEmptyName [
	"There would be nothing to compare the certificate with."

	#( '' '.' '[]' ) do: [ :each | self assertRefusesWith: server clientSettings host: each because: 'has no name' ]
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAnExpiredCertificate [

	server certificate: (server authority issueFor: 'DNS:localhost' from: -2 days to: -1 hour).
	self assertRefusesWith: server clientSettings host: 'localhost' because: 'certificate has expired'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAnOldProtocol [

	server certificate: server certificate with: [ :context | context newestVersion: 16r0302 ].
	self assertRefusesWith: server clientSettings host: 'localhost' because: 'protocol version'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAnUnknownAuthority [

	self
		assertRefusesWith: (GRPCTLSSettings new
				 certificateAuthoritiesFile: (GRPCTLSTestCertificate authorityIn: server directory) file;
				 yourself)
		host: 'localhost'
		because: 'no trusted authority has signed it'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAnUnknownAuthorityByDefault [

	self assertRefusesWith: GRPCTLSSettings new host: 'localhost' because: 'no trusted authority has signed it'
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testRefusesAnotherName [

	self assertRefusesWith: server clientSettings host: 'example.com' because: 'hostname mismatch'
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
	self askForClientCertificate.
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
	self askForClientCertificate.
	certificate := server authority issueFor: 'DNS:client'.
	self
		connectWith: (server clientSettings
				 clientCertificateFile: certificate file keyFile: (certificate keyFileWithPassword: 'pässword') password: 'pässword';
				 yourself)
		host: 'localhost'.
	self assertExchange
]

{ #category : 'tests - versions' }
GRPCHTTP2SecureStreamTest >> testSpeaksTls12 [

	server certificate: server certificate with: [ :context | context newestVersion: 16r0303 ].
	self connect.
	self assert: server session version equals: 16r0303.
	self assertExchange
]

{ #category : 'tests - versions' }
GRPCHTTP2SecureStreamTest >> testSpeaksTls13 [

	self connect.
	self assert: server session version equals: 16r0304.
	self assertExchange
]

{ #category : 'tests - end' }
GRPCHTTP2SecureStreamTest >> testTellsACutDuringTheHandshake [

	| listener process |
	listener := GRPCHTTP2TestListener newOnLoopback.
	process := [ (listener waitForAcceptFor: 5) closeAndDestroy ] forkAt: Processor activePriority + 1.
	client := GRPCHTTP2SecureStream on: GRPCHTTP2Socket newTCP settings: server clientSettings host: 'localhost'.
	[
		client socket connectTo: NetNameResolver loopBackAddress port: listener localPort waitForConnectionFor: 5.
		self should: [ client connect ] raise: GRPCTLSConnectionCut ] ensure: [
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

{ #category : 'tests - name' }
GRPCHTTP2SecureStreamTest >> testTellsNoNameForAnAddress [

	self connectWith: server clientSettings host: '127.0.0.1'.
	self assert: server session clientSaysServerName isNil
]

{ #category : 'tests - client certificate' }
GRPCHTTP2SecureStreamTest >> testTellsThatTheServerRefusesTheCertificate [

	| certificate |
	self askForClientCertificate.
	certificate := (GRPCTLSTestCertificate authorityIn: server directory) issueFor: 'DNS:client'.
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

{ #category : 'tests - client certificate' }
GRPCHTTP2SecureStreamTest >> testTellsThatTheServerWantsACertificate [
	"With TLS 1.3 the server only says so after the handshake of the client."

	self askForClientCertificate.
	self
		should: [
				self connect.
				client next ]
		raise: GRPCTLSError
		withExceptionDo: [ :error |
		self assert: (error messageText includesSubstring: 'certificate required') description: error messageText ].
	self assertNothingArrived
]

{ #category : 'tests - client certificate' }
GRPCHTTP2SecureStreamTest >> testTellsThatTheServerWantsACertificateWithTls12 [

	server certificate: server certificate with: [ :context |
			context
				newestVersion: 16r0303;
				clientAuthority: server authority ].
	self assertRefusesWith: server clientSettings host: 'localhost' because: 'handshake failure'
]

{ #category : 'tests - name' }
GRPCHTTP2SecureStreamTest >> testTellsTheServerItsName [

	self connect.
	self assert: server session clientSaysServerName equals: 'localhost'
]

{ #category : 'tests - end' }
GRPCHTTP2SecureStreamTest >> testTellsTheServerThatItEnds [

	self connect.
	client close.
	self assert: server stream atEnd
]

{ #category : 'tests - refused' }
GRPCHTTP2SecureStreamTest >> testTellsTheServerWhyItIsRefused [

	self should: [ self connectWith: GRPCTLSSettings new host: 'localhost' ] raise: GRPCTLSError.
	self assert: (server failure messageText includesSubstring: 'unknown ca')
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
			(GRPCHTTP2FrameStream on: client) close.
			endings do: [ :each | self deny: (each waitTimeoutSeconds: 4) ].
			self assert: errors asArray equals: {
					ConnectionClosed.
					ConnectionClosed } ]
]
