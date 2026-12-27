"
I test how the client closes its side of a connection, with a server on a real socket of this machine.

	GRPCHTTP2SocketTransportTest run: #testLastBytesArriveWhenSomethingIsUnread
"
Class {
	#name : 'GRPCHTTP2SocketTransportTest',
	#superclass : 'TestCase',
	#instVars : [
		'listener',
		'server',
		'socket',
		'transport'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'running' }
GRPCHTTP2SocketTransportTest >> setUp [

	super setUp.
	listener := GRPCHTTP2TestListener newOnLoopback.
	socket := Socket newTCP.
	socket connectTo: NetNameResolver loopBackAddress port: listener localPort waitForConnectionFor: 5.
	server := listener waitForAcceptFor: 5.
	transport := GRPCHTTP2SocketTransport on: socket
]

{ #category : 'running' }
GRPCHTTP2SocketTransportTest >> tearDown [

	{
		socket.
		server.
		listener } do: [ :each | each ifNotNil: [ each destroy ] ].
	super tearDown
]

{ #category : 'tests' }
GRPCHTTP2SocketTransportTest >> testClosesAtOnce [
	"The server has not closed its side."

	transport closeSoon.
	self deny: transport isOpen.
	server waitForDisconnectionFor: 5.
	self deny: server isConnected
]

{ #category : 'tests' }
GRPCHTTP2SocketTransportTest >> testLastBytesArriveWhenSomethingIsUnread [
	"Windows and Linux break a connection that closes with unread bytes, and the server can then lose what was sent. The server reads a moment after the end, for what it has read cannot be lost."

	| bytes |
	server sendData: #[ 9 9 9 ].
	socket waitForDataFor: 5.
	transport send: #[ 1 2 3 ] count: 3 within: 5.
	transport closeSoon.
	50 milliSeconds wait.
	bytes := ByteArray new: 3.
	self assert: ((GRPCHTTP2SocketTransport on: server) receiveInto: bytes startingAt: 1) equals: 3.
	self assert: bytes equals: #[ 1 2 3 ]
]
