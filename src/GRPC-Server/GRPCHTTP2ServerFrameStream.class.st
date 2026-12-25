"
I read and write the frames of one connection on the side of the server.

	frames := GRPCHTTP2ServerFrameStream on: (ZdcSocketStream on: acceptedSocket).
	frames maximumHeaderListSize: 64 * 1024.
	frames readConnectionPreface.
	frames nextFrame ""the SETTINGS of the client""
"
Class {
	#name : 'GRPCHTTP2ServerFrameStream',
	#superclass : 'GRPCHTTP2FrameStream',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'reading' }
GRPCHTTP2ServerFrameStream >> discardInputFor: milliseconds [
	"Reads what still comes, of any kind, until the client closes or the time is over. A client that never stops sending must not keep me busy, so I pause each time."

	| buffer socket start |
	socket := stream socket ifNil: [ ^ self ].
	buffer := ByteArray new: 4096.
	start := GRPCClock now.
	[ socket isConnected and: [ GRPCClock now - start < milliseconds ] ] whileTrue: [
			socket dataAvailable
				ifTrue: [
						socket receiveAvailableDataInto: buffer.
						(Delay forMilliseconds: 1) wait ]
				ifFalse: [ socket readSemaphore waitTimeoutMilliseconds: 50 ] ]
]

{ #category : 'initialization' }
GRPCHTTP2ServerFrameStream >> initialize [

	super initialize.
	reader := GRPCHTTP2ServerFrameReader new
]

{ #category : 'settings' }
GRPCHTTP2ServerFrameStream >> maximumHeaderListSize: anInteger [
	"How large the headers of one request may be"

	reader maximumHeaderListSize: anInteger
]

{ #category : 'reading' }
GRPCHTTP2ServerFrameStream >> readConnectionPreface [

	reader readClientConnectionPrefaceFrom: stream
]
