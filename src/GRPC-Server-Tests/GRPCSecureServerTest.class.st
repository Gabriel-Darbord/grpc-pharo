"
I test the TLS of the server: its certificate, what it refuses, and handshakes that go wrong or never end.

	GRPCSecureServerTest run: #testCall

Each test also checks that no session of OpenSSL is left.
"
Class {
	#name : 'GRPCSecureServerTest',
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

{ #category : 'helpers' }
GRPCSecureServerTest >> assertCallsWork [

	self assert: (self call: 'Say' with: #[ 1 2 ]) payload equals: #[ 1 2 ]
]

{ #category : 'helpers' }
GRPCSecureServerTest >> assertHandshakeErrorIncludes: aString [

	self waitUntil: [ handshakeErrors isNotEmpty ].
	self assert: (handshakeErrors first includesSubstring: aString) description: handshakeErrors first
]

{ #category : 'helpers' }
GRPCSecureServerTest >> assertStartFailsWith: aGRPCTLSServerSettings because: aString [

	server tlsSettings: aGRPCTLSServerSettings.
	self
		should: [ server start ]
		raise: GRPCTLSError
		withExceptionDo: [ :error | self assert: (error messageText includesSubstring: aString) description: error messageText ].
	self deny: server isRunning
]

{ #category : 'helpers' }
GRPCSecureServerTest >> clientHello [
	"What a client says first"

	| bytes count session |
	session := (GRPCTLSTestClientContext settings: self clientSettings with: [ :new |  ]) newSessionFor: 'localhost'.
	session handshake.
	bytes := ByteArray new: 4096.
	count := session takeOutputInto: bytes.
	session free.
	^ bytes first: count
]

{ #category : 'helpers' }
GRPCSecureServerTest >> connectWith: aBlock [
	"Answers the stream of a client whose GRPCTLSTestClientContext the block has changed."

	| stream |
	stream := GRPCHTTP2SecureStream
		          on: self connectedSocket
		          context: (GRPCTLSTestClientContext settings: self clientSettings with: aBlock)
		          host: 'localhost'.
	stream
		timeout: 5;
		connect.
	^ stream
]

{ #category : 'helpers' }
GRPCSecureServerTest >> connectedSocket [

	| socket |
	self ensureStarted.
	socket := GRPCHTTP2Socket newTCP.
	clients add: (GRPCHTTP2RawClient onSocket: socket).
	socket connectTo: #[ 127 0 0 1 ] port: server port waitForConnectionFor: 5.
	^ socket
]

{ #category : 'helpers' }
GRPCSecureServerTest >> denyReachable: aString from: anObject [
	"Follows the instance variables and elements of what belongs to this library."

	| seen toVisit |
	seen := IdentitySet new.
	toVisit := OrderedCollection with: anObject.
	[ toVisit isEmpty ] whileFalse: [
			| each |
			each := toVisit removeLast.
			(each isString or: [ each isKindOf: ByteArray ]) ifTrue: [ self deny: (each asByteArray asString includesSubstring: aString) ].
			((each class name beginsWith: 'GRPC') or: [ each isArray ]) ifTrue: [
					1 to: each class instSize + each basicSize do: [ :index |
							| value |
							value := index <= each class instSize
								         ifTrue: [ each instVarAt: index ]
								         ifFalse: [ each basicAt: index - each class instSize ].
							(seen includes: value) ifFalse: [
									seen add: value.
									toVisit add: value ] ] ] ]
]

{ #category : 'running' }
GRPCSecureServerTest >> setUp [

	super setUp.
	handshakeErrors := OrderedCollection new.
	server onHandshakeError: [ :error :connection | handshakeErrors add: error messageText ].
	server service: 'demo.Test' method: 'Say' unary: [ :message :call | message ]
]

{ #category : 'tests' }
GRPCSecureServerTest >> testCall [

	server start.
	self assertCallsWork.
	self assertEmpty: handshakeErrors
]

{ #category : 'tests' }
GRPCSecureServerTest >> testCallInEachVersion [

	#( 16r0303 16r0304 ) do: [ :version |
			| stream |
			stream := self connectWith: [ :context | context onlyVersion: version ].
			self assert: stream session version equals: version.
			self assert: stream session applicationProtocol equals: 'h2' ]
]

{ #category : 'tests - certificate' }
GRPCSecureServerTest >> testCertificateBetweenServerAndAuthority [
	"The client knows the first authority only."

	| intermediate |
	intermediate := authority issueAuthority.
	certificate := intermediate issueFor: 'IP:127.0.0.1'.
	server tlsSettings:
		(GRPCTLSServerSettings certificateFile: (certificate fileWith: { intermediate }) keyFile: certificate keyFile).
	server start.
	self assertCallsWork
]

{ #category : 'tests - certificate' }
GRPCSecureServerTest >> testCertificateFromMemory [

	server tlsSettings:
		(GRPCTLSServerSettings certificatePem: certificate file contents keyPem: certificate keyFile contents asByteArray).
	server start.
	self assertCallsWork
]

{ #category : 'tests - certificate' }
GRPCSecureServerTest >> testCertificateThatIsMissing [

	self
		assertStartFailsWith: (GRPCTLSServerSettings certificateFile: directory / 'none.pem' keyFile: certificate keyFile)
		because: 'none.pem: the file does not exist'.
	self
		assertStartFailsWith: (GRPCTLSServerSettings certificateFile: certificate file keyFile: directory / 'none.key')
		because: 'none.key, or does not belong to the certificate: the file does not exist'.
	self assertStartFailsWith: GRPCTLSServerSettings new because: 'needs a certificate'
]

{ #category : 'tests - attacks' }
GRPCSecureServerTest >> testChangesOfKeysThatNobodyReads [
	"The server answers each change with one of its own, which must not fill its memory."

	| stream |
	server limits transferSeconds: 60.
	stream := self connectWith: [ :context | context onlyVersion: 16r0304 ].
	self waitUntil: [ server connectionCount = 1 ].
	self
		should: [
				200000 timesRepeat: [ stream session updateKeys ].
				stream sendAll ]
		raise: NetworkError.
	self waitUntil: [ server connectionCount = 0 ].
	self assertCallsWork
]

{ #category : 'tests' }
GRPCSecureServerTest >> testChoosesAmongProtocols [

	| stream |
	stream := self connectWith: [ :context | context offeredProtocols: #( 'http/1.1' 'h3' 'h2' ) ].
	self assert: stream session applicationProtocol equals: 'h2'
]

{ #category : 'tests - refused' }
GRPCSecureServerTest >> testClientInTheClear [

	| client |
	server start.
	client := GRPCHTTP2RawClient connectTo: server port.
	clients add: client.
	client greet.
	self assertHandshakeErrorIncludes: 'The TLS handshake failed'.
	self waitUntil: [ server connectionCount = 0 ].
	self assertCallsWork
]

{ #category : 'tests - attacks' }
GRPCSecureServerTest >> testClientThatLeavesDuringTheHandshake [

	self connectedSocket close.
	self connectedSocket
		sendData: self clientHello;
		close.
	self waitUntil: [ handshakeErrors size = 2 ].
	self waitUntil: [ server connectionCount = 0 ].
	self assertCallsWork
]

{ #category : 'tests - refused' }
GRPCSecureServerTest >> testClientWithoutProtocol [
	"The handshake succeeds, and then the server says that it ends."

	self should: [ self connectWith: [ :context | context offeredProtocols: #(  ) ] ] raise: GRPCTLSError.
	self assertHandshakeErrorIncludes: 'did not offer HTTP/2'.
	self assertCallsWork
]

{ #category : 'tests - attacks' }
GRPCSecureServerTest >> testHandshakeOfRubbish [
	"Random bytes, some of them in a record that looks right"

	| random |
	random := Random seed: 50.
	50 timesRepeat: [
			| bytes socket |
			bytes := ByteArray new: 1 + (random nextInteger: 600).
			1 to: bytes size do: [ :index | bytes at: index put: (random nextInteger: 256) - 1 ].
			bytes size odd ifTrue: [ bytes := #[ 22 3 1 ] , (bytes size asByteArrayOfSize: 2) , bytes ].
			socket := self connectedSocket.
			socket
				sendData: bytes;
				close ].
	self assertCallsWork.
	self waitUntil: [ server connectionCount = 0 ].
	self assert: handshakeErrors size equals: 50
]

{ #category : 'tests - attacks' }
GRPCSecureServerTest >> testHandshakeThatNeverEnds [

	server limits handshakeSeconds: 1.
	10 timesRepeat: [ self connectedSocket sendData: #[ 22 ] ].
	self waitUntil: [ server connectionCount = 10 ].
	self assertCallsWork.
	self waitUntil: [ server connectionCount = 0 ]
]

{ #category : 'tests - certificate' }
GRPCSecureServerTest >> testKeyOfAnotherCertificate [

	self
		assertStartFailsWith: (GRPCTLSServerSettings certificateFile: certificate file keyFile: authority keyFile)
		because: 'does not belong to the certificate'
]

{ #category : 'tests - certificate' }
GRPCSecureServerTest >> testKeyWithPassword [

	| keyFile |
	keyFile := certificate keyFileWithPassword: 'open sesame'.
	server tlsSettings: (GRPCTLSServerSettings certificateFile: certificate file keyFile: keyFile password: 'open sesame').
	server start.
	self assertCallsWork.
	server stop.
	server tlsSettings:
		(GRPCTLSServerSettings certificatePem: certificate file contents keyPem: keyFile contents password: 'open sesame').
	server start.
	self assertCallsWork
]

{ #category : 'tests' }
GRPCSecureServerTest >> testLargeMessages [

	| message |
	message := ByteArray new: 3 * 1024 * 1024 withAll: 7.
	server start.
	self assert: (self call: 'Say' with: message) payload equals: message
]

{ #category : 'tests - refused' }
GRPCSecureServerTest >> testOldVersion [

	self should: [ self connectWith: [ :context | context onlyVersion: 16r0302 ] ] raise: GRPCTLSError.
	self assertHandshakeErrorIncludes: 'unsupported protocol'.
	self assertCallsWork
]

{ #category : 'tests - refused' }
GRPCSecureServerTest >> testOtherProtocol [

	self
		should: [ self connectWith: [ :context | context offeredProtocols: #( 'http/1.1' 'h2c' 'h' ) ] ]
		raise: GRPCTLSError
		whoseDescriptionIncludes: 'no application protocol'
		description: 'The alert of RFC 7301'.
	self assertHandshakeErrorIncludes: 'no application protocol'.
	self assertCallsWork
]

{ #category : 'tests - refused' }
GRPCSecureServerTest >> testServerNameThatDoesNotMatch [
	"The client refuses. The server learns it from the alert."

	certificate := authority issueFor: 'DNS:other.example'.
	server tlsSettings: (GRPCTLSServerSettings certificateFile: certificate file keyFile: certificate keyFile).
	server start.
	self should: [ self call: 'Say' with: #[  ] ] raise: GRPCTransportError.
	self assertHandshakeErrorIncludes: 'bad certificate'
]

{ #category : 'tests - certificate' }
GRPCSecureServerTest >> testShowsNoSecret [
	"Neither the password nor the key is in an object of the image that I can reach."

	| keyLine keyFile settings |
	keyFile := certificate keyFileWithPassword: 'open sesame'.
	keyLine := certificate keyFile contents lines second.
	settings := GRPCTLSServerSettings certificatePem: certificate file contents keyPem: certificate keyFile contents.
	self denyReachable: keyLine from: settings.
	settings := GRPCTLSServerSettings certificateFile: certificate file keyFile: keyFile password: 'open sesame'.
	self denyReachable: 'open sesame' from: settings.
	server tlsSettings: settings.
	server start.
	self denyReachable: 'open sesame' from: server
]

{ #category : 'tests' }
GRPCSecureServerTest >> testStopAfterCalls [
	"A handshake that has not ended holds nobody up."

	self connectedSocket sendData: #[ 22 ].
	self waitUntil: [ server connectionCount = 1 ].
	self assertCallsWork.
	self assert: [ server stopAfterCallsWithin: 20 seconds ] timeToRun < 5 seconds
]

{ #category : 'tests - attacks' }
GRPCSecureServerTest >> testStopDuringHandshakes [
	"A handshake that is stopped in the middle, while OpenSSL asks the image to choose a protocol, must leave nothing behind."

	| hello random |
	hello := self clientHello.
	random := Random seed: 7.
	20 timesRepeat: [
			| sockets |
			server start.
			sockets := (1 to: 10) collect: [ :each | self connectedSocket ].
			sockets do: [ :each | each sendData: hello ].
			(Delay forMilliseconds: (random nextInteger: 15)) wait.
			server stop.
			self assertEmpty: self openSessions ].
	server start.
	self assertCallsWork
]

{ #category : 'tests' }
GRPCSecureServerTest >> testStreamsInBothDirections [

	self serve: 'Chat' bidirectional: [ :call | call messagesDo: [ :message | call send: message reversed ] ].
	self stream: 'Chat' during: [ :call |
			1 to: 100 do: [ :index |
					call send: {
							index.
							0 } asByteArray.
					self assert: call receive equals: {
							0.
							index } asByteArray ].
			call endSending.
			self assert: call receive equals: nil ]
]

{ #category : 'tests' }
GRPCSecureServerTest >> testTlsSettingsWhileRunning [

	server start.
	self
		should: [ server tlsSettings: nil ]
		raise: Error
		whoseDescriptionIncludes: 'The server is running'
		description: 'A server does not stop to encrypt while it runs'
]

{ #category : 'tests - certificate' }
GRPCSecureServerTest >> testWrongPassword [

	| keyFile |
	keyFile := certificate keyFileWithPassword: 'open sesame'.
	self
		assertStartFailsWith: (GRPCTLSServerSettings certificateFile: certificate file keyFile: keyFile password: 'open')
		because: 'The key of the server cannot be read from'.
	self
		assertStartFailsWith: (GRPCTLSServerSettings certificateFile: certificate file keyFile: keyFile)
		because: 'The key of the server cannot be read from'.
	self
		should: [ GRPCTLSServerSettings certificatePem: certificate file contents keyPem: keyFile contents password: 'open' ]
		raise: GRPCTLSError
		whoseDescriptionIncludes: 'The key cannot be read from memory'
		description: 'A key is read when it is given'
]
