"
I am a stream for HTTP/2 over TLS, for a block of streamFactory: that opens the connection in a way of its own, for example through a proxy. Without such a block the transport does not need me.

	stream := GRPCHTTP2SecureStream on: GRPCHTTP2Socket newTCP settings: GRPCTLSSettings new host: 'example.com'.
	stream
		timeout: 10;
		connectTo: (NetNameResolver addressForName: 'example.com') port: 443;
		connect

connect runs the handshake. It offers h2 to the server (ALPN), checks its certificate as the GRPCTLSSettings ask, and accepts no server that does not choose h2. I close when it fails.

An H2TLSTransport does the work. It never waits when it reads, and I wait for as many bytes as I am asked for. One process can read me while another one writes, and a third one can close me.

When the server says that it ends (close_notify), reading answers fewer bytes than asked, as other streams do. When the connection ends without that, it was cut, and I signal a GRPCTLSConnectionCut.

- session: the state of TLS;
- transport: nil before the handshake;
- timeout: how many seconds each wait for the server takes at most;
- input: what has come and nobody has read;
- output: what is to be sent with the next flush;
- access: for output, which close also sends.
"
Class {
	#name : 'GRPCHTTP2SecureStream',
	#superclass : 'Object',
	#instVars : [
		'session',
		'socket',
		'transport',
		'timeout',
		'input',
		'output',
		'buffer',
		'isClosed',
		'access'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCHTTP2SecureStream class >> on: aSocket [
	"The message that opens other streams. It does not say which server to accept."

	GRPCTLSError signal: self name , ' is opened with on:settings:host:, for it checks the certificate of the server'
]

{ #category : 'instance creation' }
GRPCHTTP2SecureStream class >> on: aSocket session: anH2TLSSession [
	"For a session that is made in another way, also that of a server"

	^ self basicNew initializeSocket: aSocket session: anH2TLSSession
]

{ #category : 'instance creation' }
GRPCHTTP2SecureStream class >> on: aGRPCHTTP2Socket settings: aGRPCTLSSettings host: aString [
	"The host is the one that the certificate of the server must name, unless the settings give another name. Signals a GRPCTLSError when the settings cannot be used."

	^ self
		  on: aGRPCHTTP2Socket
		  session: ([ aGRPCTLSSettings context newSessionFor: (aGRPCTLSSettings serverNameFor: aString) speaking: 'h2' ]
				   on: H2TLSError
				   do: [ :error | (GRPCTLSError from: error) signal ])
]

{ #category : 'testing' }
GRPCHTTP2SecureStream >> atEnd [
	"Waits until there is something to read, or until the other side has said that it ends."

	self fill: 1.
	^ input isEmpty
]

{ #category : 'connecting' }
GRPCHTTP2SecureStream >> close [
	"Another process can be reading or writing. It then signals ConnectionClosed. A server that is refused in the handshake still hears why."

	| reading |
	isClosed ifTrue: [ ^ self ].
	reading := socket readSemaphore.
	[ self isConnected ifTrue: [ self flush ] ] ensure: [
			isClosed := true.
			transport ifNil: [ socket destroy ] ifNotNil: [
					session isEstablished
						ifTrue: [ transport closeSoon ]
						ifFalse: [ transport close ] ].
			reading ifNotNil: [ reading signal ] ]
]

{ #category : 'connecting' }
GRPCHTTP2SecureStream >> connect [
	"Runs the handshake, and closes when it fails."

	transport := H2TLSTransport on: (GRPCHTTP2SocketTransport on: socket) session: session.
	[ self tellingErrors: [ transport handshakeWithin: timeout ] ] ifCurtailed: [ self close ]
]

{ #category : 'connecting' }
GRPCHTTP2SecureStream >> connectTo: anAddress port: anInteger [
	"Only the socket, see connect"

	socket connectTo: anAddress port: anInteger waitForConnectionFor: timeout
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> fill: anInteger [
	"Waits until so many bytes have come, or the other side has said that it ends."

	| start |
	transport ifNil: [ self signalClosed ].
	start := GRPCClock now.
	[ input size >= anInteger or: [ session hasEnded and: [ isClosed not ] ] ] whileFalse: [
			self receive
				ifTrue: [ start := GRPCClock now ]
				ifFalse: [ self waitForMoreSince: start ] ]
]

{ #category : 'writing' }
GRPCHTTP2SecureStream >> flush [
	"Waits until the network has taken all."

	self send: (access critical: [ self take: output size from: output ])
]

{ #category : 'initialization' }
GRPCHTTP2SecureStream >> initializeSocket: aSocket session: anH2TLSSession [

	self initialize.
	socket := aSocket.
	session := anH2TLSSession.
	timeout := 30.
	isClosed := false.
	access := Semaphore forMutualExclusion.
	input := H2ByteQueue new.
	output := H2ByteQueue new.
	buffer := ByteArray new: H2TLSSession maxRecordSize
]

{ #category : 'testing' }
GRPCHTTP2SecureStream >> isConnected [
	"Whether something can still be sent"

	^ isClosed not and: [ transport isNotNil and: [ session isEstablished and: [ socket isConnected ] ] ]
]

{ #category : 'testing' }
GRPCHTTP2SecureStream >> isDataAvailable [
	"Answers true also when reading would signal an error of TLS, for that is what there is to read."

	input isNotEmpty ifTrue: [ ^ true ].
	(transport isNil or: [ isClosed or: [ session hasEnded ] ]) ifTrue: [ ^ false ].
	^ [
		  [ self receive ]
			  on: ConnectionClosed
			  do: [ :error | error return: false ] ]
		  on: GRPCTLSError
		  do: [ :error | error return: true ]
]

{ #category : 'reading' }
GRPCHTTP2SecureStream >> next [
	"Answers nil when the other side has ended the connection."

	^ (self next: 1) at: 1 ifAbsent: [ nil ]
]

{ #category : 'reading' }
GRPCHTTP2SecureStream >> next: anInteger [
	"Waits for so many bytes. Answers fewer when the other side has ended the connection."

	self fill: anInteger.
	^ self take: (anInteger min: input size) from: input
]

{ #category : 'writing' }
GRPCHTTP2SecureStream >> nextPut: aByte [

	self nextPutAll: { aByte } asByteArray
]

{ #category : 'writing' }
GRPCHTTP2SecureStream >> nextPutAll: aByteArray [
	"Small pieces leave with the next flush. A large one leaves at once, for a copy of it would only cost memory."

	aByteArray size > H2TLSSession maxRecordSize ifTrue: [
			self flush.
			^ self send: aByteArray ].
	access critical: [ output nextPutAll: aByteArray startingAt: 1 count: aByteArray size ]
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> receive [
	"Takes what is here, without waiting. Answers whether there was something."

	| count |
	count := self tellingErrors: [ transport receiveInto: buffer startingAt: 1 ].
	input nextPutAll: buffer startingAt: 1 count: count.
	^ count > 0
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> send: aByteArray [

	aByteArray ifEmpty: [ ^ self ].
	self isConnected ifFalse: [ self signalClosed ].
	self tellingErrors: [ transport send: aByteArray count: aByteArray size within: timeout ]
]

{ #category : 'accessing' }
GRPCHTTP2SecureStream >> session [
	"An H2TLSSession"

	^ session
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> signalClosed [

	ConnectionClosed signal: 'The connection is closed'
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> signalCut [

	GRPCTLSConnectionCut signal: 'the connection was cut, for the other side did not say that it ends'
]

{ #category : 'accessing' }
GRPCHTTP2SecureStream >> socket [

	^ socket
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> take: anInteger from: anH2ByteQueue [

	| bytes |
	bytes := ByteArray new: anInteger.
	anInteger > 0 ifTrue: [ anH2ByteQueue next: anInteger into: bytes startingAt: 1 ].
	^ bytes
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> tellingErrors: aBlock [
	"The errors of a stream are those of the network, as Pharo has them. While I close, TLS has ended a moment before the socket has, and what it says about that is no news."

	^ [
		  aBlock
			  on: H2TLSError , H2NotSupported
			  do: [ :error |
					  isClosed ifTrue: [ self signalClosed ].
					  (GRPCTLSError from: error) signal ] ]
		  on: H2TransportError
		  do: [ :error |
				  (self isConnected
					   ifTrue: [ ConnectionTimedOut ]
					   ifFalse: [ ConnectionClosed ]) signal: error messageText ]
]

{ #category : 'accessing' }
GRPCHTTP2SecureStream >> timeout [

	^ timeout
]

{ #category : 'accessing' }
GRPCHTTP2SecureStream >> timeout: seconds [

	timeout := seconds
]

{ #category : 'accessing' }
GRPCHTTP2SecureStream >> transport [
	"The H2TLSTransport that carries my bytes, nil before the handshake"

	^ transport
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> waitForMoreSince: aTime [
	"What came before the end of a connection can still be read after it, so I look once more."

	| rest |
	isClosed ifTrue: [ self signalClosed ].
	transport isOpen ifFalse: [ ^ (self receive or: [ session hasEnded ]) ifFalse: [ self signalCut ] ].
	rest := timeout * 1000 - (GRPCClock now - aTime).
	rest > 0 ifFalse: [ ConnectionTimedOut signal: ('The other side has sent nothing for {1} s' format: { timeout }) ].
	transport waitForInput: rest
]
