"
I am the connection of one client of a GRPCServer. H2ServerConnection does the HTTP/2, and gives each request to the server. I add what gRPC wants:

- A call that has waited too long for its client ends with a status, and not only with a reset.
- A client that has not finished its handshake has no call. So it does not hold up a server that lets its calls finish.

	server onHandshakeError: [ :error :connection | Transcript show: connection remoteAddress asString; cr ]
"
Class {
	#name : 'GRPCHTTP2ServerConnection',
	#superclass : 'H2ServerConnection',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'times' }
GRPCHTTP2ServerConnection >> checkPeer [
	"My superclass asks only a client that waits for something. A client that has gone without a word also holds one of the connections that the server allows, so I ask each quiet one."

	super checkPeer.
	(pingedAt isNil and: [ self is: readAt olderThan: limits keepAliveSeconds ]) ifFalse: [ ^ self ].
	pingedAt := Time millisecondClockValue.
	self send: (H2PingFrame payload: (ByteArray new: 8))
]

{ #category : 'ending' }
GRPCHTTP2ServerConnection >> checkTimes [

	lock critical: [ streams values do: [ :each | self checkWaitOf: each ] ].
	super checkTimes
]

{ #category : 'ending' }
GRPCHTTP2ServerConnection >> checkWaitOf: aStream [
	"The lock is held."

	(self is: aStream waitingSince olderThan: server limits clientWaitSeconds) ifTrue: [ server endCallThatWaits: aStream ]
]

{ #category : 'ending' }
GRPCHTTP2ServerConnection >> drain [
	"Before the handshake is over there is no call that could finish."

	isEstablished
		ifTrue: [ super drain ]
		ifFalse: [ self stop ]
]

{ #category : 'accessing' }
GRPCHTTP2ServerConnection >> remoteAddress [
	"Of the client, as it was when I was accepted. nil when the client had gone by then"

	^ transport remoteAddress
]
