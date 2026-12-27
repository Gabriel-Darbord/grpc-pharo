"
I am a socket whose other side never stops sending. A real one cannot show this in a test: the client would be in the same image, and wait while the server reads.

	socket := GRPCEndlessSocket new.
	(H2SocketTransport on: socket) receiveInto: buffer startingAt: 1.
	socket readCount ""1""
"
Class {
	#name : 'GRPCEndlessSocket',
	#superclass : 'Object',
	#instVars : [
		'readCount'
	],
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'testing' }
GRPCEndlessSocket >> dataAvailable [

	^ true
]

{ #category : 'closing' }
GRPCEndlessSocket >> destroy [

	
]

{ #category : 'initialization' }
GRPCEndlessSocket >> initialize [

	super initialize.
	readCount := 0
]

{ #category : 'testing' }
GRPCEndlessSocket >> isConnected [

	^ true
]

{ #category : 'receiving' }
GRPCEndlessSocket >> primSocket: aHandle receiveDataInto: aByteArray startingAt: anInteger count: count [

	readCount := readCount + 1.
	^ count
]

{ #category : 'accessing' }
GRPCEndlessSocket >> readCount [

	^ readCount
]

{ #category : 'accessing' }
GRPCEndlessSocket >> remoteAddress [

	^ #[ 127 0 0 1 ]
]

{ #category : 'accessing' }
GRPCEndlessSocket >> setOption: aString value: anObject [

	
]

{ #category : 'accessing' }
GRPCEndlessSocket >> socketHandle [

	^ nil
]
