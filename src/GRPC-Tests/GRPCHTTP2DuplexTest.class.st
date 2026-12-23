"
I check that one process can read from a socket while another one writes, with TLS and without. The TLS here is a fake one that needs no certificate.
"
Class {
	#name : 'GRPCHTTP2DuplexTest',
	#superclass : 'TestCase',
	#instVars : [
		'listener',
		'stream',
		'server'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCHTTP2DuplexTest >> assertReadsWhileAWriteWaitsTurning: aBoolean [
	"The writer has more than the system takes at once, so it waits with a part of its bytes in a buffer. What is read meanwhile must neither change them nor hold them up."

	| written done start received |
	written := (1 to: 4 * 1024 * 1024) collect: [ :each | each \\ 251 ] as: ByteArray.
	done := Semaphore new.
	[
		[
			stream
				nextPutAll: written;
				flush.
			done signal ]
			on: NetworkError
			do: [ :error | error return ] ] forkAt: Processor activePriority + 1.
	self assert: (done waitTimeoutMilliseconds: 50) description: 'The writer does not wait'.
	1 to: 20 do: [ :each |
			| piece |
			piece := ByteArray new: 100 withAll: each.
			server
				nextPutAll: (aBoolean
						 ifTrue: [ self bytesTurned: piece ]
						 ifFalse: [ piece ]);
				flush.
			self assert: (stream next: 100) equals: piece ].
	self deny: stream isDataAvailable.
	start := Time millisecondClockValue.
	received := server next: written size.
	self deny: (done waitTimeoutSeconds: 4).
	self assert: (Time millisecondsSince: start) < 4000.
	aBoolean ifTrue: [ received := self bytesTurned: received ].
	self assert: received = written description: 'The bytes have changed on their way'
]

{ #category : 'helpers' }
GRPCHTTP2DuplexTest >> bytesTurned: aByteArray [

	^ aByteArray collect: [ :each | 255 - each ]
]

{ #category : 'helpers' }
GRPCHTTP2DuplexTest >> connect: aStreamClass [

	stream := aStreamClass on: GRPCHTTP2Socket newTCP.
	stream connectTo: NetNameResolver loopBackAddress port: listener localPort.
	server := ZdcSocketStream on: (listener waitForAcceptFor: 5)
]

{ #category : 'running' }
GRPCHTTP2DuplexTest >> setUp [

	super setUp.
	listener := Socket newTCP.
	listener listenOn: 0 backlogSize: 8 interface: NetNameResolver loopBackAddress
]

{ #category : 'running' }
GRPCHTTP2DuplexTest >> tearDown [

	stream ifNotNil: [
			stream socket destroy.
			server socket destroy ].
	listener destroy.
	super tearDown
]

{ #category : 'tests' }
GRPCHTTP2DuplexTest >> testDoesNotWaitForARecordThatIsHere [
	"The stream takes it from the socket in several pieces, and only the first is announced."

	| frames start |
	self connect: GRPCHTTP2SecureStream.
	stream instVarNamed: 'sslSession' put: (GRPCHTTP2FakeTLSSession new
			 recordSize: 16000;
			 yourself).
	server
		nextPutAll: (ByteArray new: 16000);
		flush.
	(Delay forMilliseconds: 50) wait.
	frames := GRPCHTTP2FrameStream on: stream.
	start := Time millisecondClockValue.
	[ frames isReadyToRead ] whileFalse: [ frames waitToReadAtMost: 1000 ].
	self assert: (Time millisecondsSince: start) < 900
]

{ #category : 'tests' }
GRPCHTTP2DuplexTest >> testReadsAfterAWriteFoundNoRoom [
	"The process that reads was there first."

	| result start |
	self connect: ZdcSocketStream.
	result := OrderedCollection new.
	[ result add: (stream next: 3) ] forkAt: Processor activePriority + 1.
	[
		[
			stream
				nextPutAll: (ByteArray new: 4 * 1024 * 1024);
				flush ]
			on: Error
			do: [ :error | error return ] ] forkAt: Processor activePriority + 1.
	(Delay forMilliseconds: 50) wait.
	server
		nextPutAll: #[ 1 2 3 ];
		flush.
	start := Time millisecondClockValue.
	[ result isEmpty and: [ (Time millisecondsSince: start) < 4000 ] ] whileTrue: [ (Delay forMilliseconds: 5) wait ].
	self assert: result asArray equals: #( #[ 1 2 3 ] )
]

{ #category : 'tests' }
GRPCHTTP2DuplexTest >> testReadsWhileAWriteWaits [

	self connect: ZdcSocketStream.
	self assertReadsWhileAWriteWaitsTurning: false
]

{ #category : 'tests' }
GRPCHTTP2DuplexTest >> testReadsWhileAWriteWaitsWithTLS [

	self connect: GRPCHTTP2SecureStream.
	stream instVarNamed: 'sslSession' put: GRPCHTTP2FakeTLSSession new.
	self assertReadsWhileAWriteWaitsTurning: true
]

{ #category : 'tests' }
GRPCHTTP2DuplexTest >> testWaitToWriteEnds [
	"After its timeout, or when the other side leaves"

	| socket start send |
	self connect: ZdcSocketStream.
	socket := stream socket.
	send := [ :seconds |
		        socket
			        sendSomeData: (ByteArray new: 65536)
			        startIndex: 1
			        count: 65536
			        for: seconds ].
	start := Time millisecondClockValue.
	self should: [ [ send value: 0.05 ] repeat ] raise: ConnectionTimedOut.
	self assert: (Time millisecondsSince: start) >= 40.
	server socket destroy.
	self should: [ [ send value: 5 ] repeat ] raise: ConnectionClosed
]
