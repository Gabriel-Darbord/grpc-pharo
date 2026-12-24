"
I am a stream for HTTP/2 over TLS. For a client, I offer h2 to the server (ALPN), check its certificate as my GRPCTLSSettings ask, and accept no server that does not choose h2. A server gives me a GRPCTLSServerSession instead, which asks the same of the client.

	stream := GRPCHTTP2SecureStream on: GRPCHTTP2Socket newTCP settings: GRPCTLSSettings new host: 'example.com'.
	stream
		timeout: 10;
		connectTo: (NetNameResolver addressForName: 'example.com') port: 443;
		connect

connect runs the handshake. Nothing can be written before it has succeeded, and I close when it fails.

A GRPCTLSSession does the TLS and never waits. I move the bytes between it and the socket. This is how one process reads me while another one writes:

- Each of the two only holds the session while it computes. Both wait for the network without it.
- What the session has for the server leaves in the order in which it was made, so one process at a time sends it. The one that writes waits until all of it has left.
- The one that reads can also have something to send, for TLS answers some messages of the server. It sends what the socket takes at once, and never waits. When another process is sending, that one looks again before it stops, and takes this with it.

When the server says that it ends (close_notify), I close, and reading answers fewer bytes than asked, as other streams do. When the connection ends without that, it was cut, and I signal a GRPCTLSConnectionCut.

Only GRPCTLSSession and GRPCTLSContext know OpenSSL.
"
Class {
	#name : 'GRPCHTTP2SecureStream',
	#superclass : 'ZdcOptimizedSocketStream',
	#instVars : [
		'context',
		'host',
		'session',
		'sending',
		'incoming',
		'outgoing',
		'outgoingStart',
		'outgoingEnd'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'constants' }
GRPCHTTP2SecureStream class >> maximumWaitingAnswers [
	"In bytes. More than the record that another process may be sending"

	^ 65536
]

{ #category : 'instance creation' }
GRPCHTTP2SecureStream class >> on: aSocket [
	"The messages of my superclass that open a connection also end here. None of them says which server to accept."

	GRPCTLSError signal: self name , ' is opened with on:settings:host:, for it checks the certificate of the server'
]

{ #category : 'instance creation' }
GRPCHTTP2SecureStream class >> on: aGRPCHTTP2Socket context: aGRPCTLSContext host: aString [
	"The end of the handshake and the first request are small writes that follow each other, so the socket must not hold them back."

	aGRPCHTTP2Socket sendWithoutDelay.
	^ (super on: aGRPCHTTP2Socket)
		  setContext: aGRPCTLSContext host: aString;
		  yourself
]

{ #category : 'instance creation' }
GRPCHTTP2SecureStream class >> on: aGRPCHTTP2Socket settings: aGRPCTLSSettings host: aString [
	"The host is the one that the certificate of the server must name, unless the settings give another name. Signals a GRPCTLSError when the settings cannot be used."

	^ self on: aGRPCHTTP2Socket context: aGRPCTLSSettings context host: (aGRPCTLSSettings serverNameFor: aString)
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> checkProtocol [

	session applicationProtocol = 'h2' ifFalse: [ GRPCTLSError signal: session protocolRefusalText ]
]

{ #category : 'initialization' }
GRPCHTTP2SecureStream >> close [
	"Another process can be reading or writing. My superclass would take the socket and the buffers away from it, and then it fails anywhere. I leave them, so it finds a socket that is closed and signals ConnectionClosed."

	[ self isOpen ifTrue: [ self flush ] ] ensure: [ [ self socketClose ] ensure: [ session ifNotNil: [ session free ] ] ]
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> closeSocket [

	self isOpen ifTrue: [ socket close ]
]

{ #category : 'connecting' }
GRPCHTTP2SecureStream >> connect [
	"Runs the handshake, and closes when it fails."

	[ self handshake ] ifCurtailed: [ self close ]
]

{ #category : 'private - in' }
GRPCHTTP2SecureStream >> fillBytes: bytes startingAt: offset count: count [
	"Reads what is here, without waiting. Answers the number of bytes, at most those of one record. A failure can have a message for the other side too, which says why."

	| read |
	[
		[ (read := session decryptInto: bytes startingAt: offset count: count) = 0 and: [ self receive ] ] whileTrue: [
			self sendAnswers ].
		self sendAnswers ]
		on: GRPCTLSError
		do: [ :error |
				self sendWithoutWaiting.
				error pass ].
	(read = 0 and: [ session hasEnded ]) ifTrue: [ self closeSocket ].
	^ read
]

{ #category : 'private - in' }
GRPCHTTP2SecureStream >> fillReadBuffer [
	"Waits until there is at least one byte, or until the server has said that it ends."

	[ self fillReadBufferNoWait > 0 or: [ session hasEnded ] ] whileFalse: [ self waitForMore ]
]

{ #category : 'private - out' }
GRPCHTTP2SecureStream >> flushBytes: bytes startingAt: offset count: count [
	"Encrypts one record at a time, and waits until the socket has taken it."

	offset to: offset + count - 1 by: GRPCTLSSession maxRecordSize do: [ :start |
			self isConnected ifFalse: [ ConnectionClosed signal: 'Cannot write data' ].
			session encrypt: bytes from: start count: (offset + count - start min: GRPCTLSSession maxRecordSize).
			self sendAll ]
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> grown: aByteArray [
	"A buffer for a whole record. TLS adds some bytes to it."

	| size |
	size := GRPCTLSSession maxRecordSize + 1024.
	^ aByteArray size < size
		  ifTrue: [ ByteArray new: size ]
		  ifFalse: [ aByteArray ]
]

{ #category : 'connecting' }
GRPCHTTP2SecureStream >> handshake [
	"When it fails, the other side may still have to read why, so closing is left to the one who asks."

	session := context newSessionFor: host.
	socket whenClosing: [ self sayEnd ].
	self runHandshake.
	self checkProtocol.
	self initializeDataBuffers
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> handshakeStep [
	"Answers whether the handshake is finished. A server that refuses the client closes the connection, and what it said before is still to be read."

	| isFinished |
	isFinished := [ session handshake ]
		              on: GRPCTLSError
		              do: [ :error |
				              self sendWithoutWaiting.
				              error pass ].
	[ self sendAll ]
		on: ConnectionClosed
		do: [ :error | error return ].
	^ isFinished
]

{ #category : 'private - out' }
GRPCHTTP2SecureStream >> hasOutgoing [
	"Whether there are encrypted bytes to send. Takes them from the session, when those taken before have left."

	outgoingStart > outgoingEnd ifTrue: [
			outgoingEnd = outgoing size ifTrue: [ outgoing := self grown: outgoing ].
			outgoingStart := 1.
			outgoingEnd := session takeOutputInto: outgoing ].
	^ outgoingStart <= outgoingEnd
]

{ #category : 'initialization' }
GRPCHTTP2SecureStream >> initialize [

	super initialize.
	sending := Semaphore forMutualExclusion.
	outgoingStart := 1.
	outgoingEnd := 0
]

{ #category : 'initialization' }
GRPCHTTP2SecureStream >> initializeBuffers [
	"The two for data are empty until the handshake has succeeded. The two others hold what the network carries. A handshake is a few kilobytes, so they start small, and grow the first time they are full. Many clients that stop in the handshake then cost little, and the virtual machine does not collect all of its memory again and again because of them."

	readBuffer := ZdcIOBuffer on: ByteArray new.
	writeBuffer := ZdcIOBuffer on: ByteArray new.
	incoming := ByteArray new: 2048.
	outgoing := ByteArray new: 4096
]

{ #category : 'initialization' }
GRPCHTTP2SecureStream >> initializeDataBuffers [
	"Each takes as much as fits in one record."

	readBuffer := ZdcIOBuffer onByteArrayOfSize: GRPCTLSSession maxRecordSize.
	writeBuffer := ZdcIOBuffer onByteArrayOfSize: GRPCTLSSession maxRecordSize
]

{ #category : 'testing' }
GRPCHTTP2SecureStream >> isDataAvailable [
	"Answers true also when reading would signal an error of TLS, for that is what there is to read."

	readBuffer isEmpty ifFalse: [ ^ true ].
	(self isOpen not or: [ session isNil or: [ session hasEnded ] ]) ifTrue: [ ^ false ].
	^ [
		  [ self fillReadBufferNoWait > 0 ]
			  on: ConnectionClosed
			  do: [ :error | error return: false ] ]
		  on: GRPCTLSError
		  do: [ :error | error return: true ]
]

{ #category : 'testing' }
GRPCHTTP2SecureStream >> isEstablished [
	"Whether the handshake has succeeded"

	^ session isNotNil and: [ session isEstablished ]
]

{ #category : 'testing' }
GRPCHTTP2SecureStream >> isOpen [
	"Whether this side is open. Another process can close it at any time."

	^ socket isNotNil and: [ socket isValid ]
]

{ #category : 'stream in' }
GRPCHTTP2SecureStream >> readInto: collection startingAt: offset count: requestedCount [
	"Also reads what came before the connection ended. Answers less than requestedCount when there is no more."

	| total |
	total := 0.
	[ total < requestedCount ] whileTrue: [
			readBuffer isEmpty ifTrue: [ self fillReadBuffer ].
			readBuffer isEmpty ifTrue: [ ^ total ].
			total := total + (readBuffer readInto: collection startingAt: offset + total count: requestedCount - total) ].
	^ total
]

{ #category : 'private - in' }
GRPCHTTP2SecureStream >> receive [
	"Gives the session what the socket has. Answers whether there was something."

	| count |
	count := socket receiveNowInto: incoming.
	count > 0 ifTrue: [ session receive: incoming count: count ].
	count = incoming size ifTrue: [ incoming := self grown: incoming ].
	^ count > 0
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> runHandshake [

	[ self handshakeStep ] whileFalse: [
			session hasEnded ifTrue: [ self signalCut ].
			self receive ifFalse: [ self waitForMore ] ]
]

{ #category : 'private' }
GRPCHTTP2SecureStream >> sayEnd [
	"Tells the server that nothing more comes, if the socket takes it at once. A process that is sending stops in the middle of a record, and nothing can follow that."

	session end.
	self sendWithoutWaiting
]

{ #category : 'private - out' }
GRPCHTTP2SecureStream >> sendAll [
	"Waits until the socket has taken all that the session has for the server. A process that reads can add something at any time, and leaves it to me while I send. So I look again once I have stopped. When another process has closed me, what was still to be sent is lost."

	[
		sending critical: [
				[ self hasOutgoing ] whileTrue: [
						self sent: (socket
								 sendSomeData: outgoing
								 startIndex: outgoingStart
								 count: outgoingEnd - outgoingStart + 1
								 for: timeout) ] ].
		session hasOutput ] whileTrue.
	session isFree ifTrue: [ ConnectionClosed signal: 'The connection is closed' ]
]

{ #category : 'private - in' }
GRPCHTTP2SecureStream >> sendAnswers [
	"TLS answers a change of keys by itself. A side that asks for one after the other, and does not read the answers, would fill the memory."

	self sendWithoutWaiting.
	session outputCount > self class maximumWaitingAnswers ifTrue: [
		GRPCTLSError signal: ('The {1} does not read what TLS answers' format: { session peerName }) ]
]

{ #category : 'private - out' }
GRPCHTTP2SecureStream >> sendWithoutWaiting [
	"What the socket does not take stays for the next time."

	(outgoingStart <= outgoingEnd or: [ session hasOutput ]) ifFalse: [ ^ self ].
	sending
		critical: [
				| count |
				[
					self hasOutgoing and: [
							count := socket sendNow: outgoing startIndex: outgoingStart count: outgoingEnd - outgoingStart + 1.
							count > 0 ] ] whileTrue: [ self sent: count ] ]
		ifLocked: [ ]
]

{ #category : 'private - out' }
GRPCHTTP2SecureStream >> sent: count [

	outgoingStart := outgoingStart + count
]

{ #category : 'accessing' }
GRPCHTTP2SecureStream >> session [
	"The state of OpenSSL for this connection. nil before connect"

	^ session
]

{ #category : 'initialization' }
GRPCHTTP2SecureStream >> setContext: aGRPCTLSContext host: aString [

	context := aGRPCTLSContext.
	host := aString
]

{ #category : 'private - in' }
GRPCHTTP2SecureStream >> signalCut [

	GRPCTLSConnectionCut signal: ((session isEstablished
			  ifTrue: [ 'the connection was cut, for the {1} did not say that it ends' ]
			  ifFalse: [ 'the {1} closed the connection during the TLS handshake' ]) format: { session peerName })
]

{ #category : 'private - socket' }
GRPCHTTP2SecureStream >> socketClose [
	"Does not wait for the server to close its side too."

	self closeSocket.
	socket destroy
]

{ #category : 'private - in' }
GRPCHTTP2SecureStream >> waitForMore [
	"Answers when there may be something new. What came before the end of a connection can still be read after it."

	self isOpen ifFalse: [ ConnectionClosed signal: 'The connection is closed' ].
	self socketIsConnected ifFalse: [
			self receive ifFalse: [ self signalCut ].
			^ self ].
	[ self socketWaitForData ]
		on: ConnectionClosed
		do: [ :error | error return ]
]
