"
I am what a client has sent of its messages and nobody has taken yet. A GRPCMessageAssembler takes from me as from an H2ByteQueue, and the client may then send as much again.

	bytes := GRPCServerRequestBytes on: anH2ServerStream.
	assembler takeFrom: bytes

Use me while the lock of the connection is held, as in a block of H2Stream>>#whenReceived:do:.
"
Class {
	#name : 'GRPCServerRequestBytes',
	#superclass : 'Object',
	#instVars : [
		'stream'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'instance creation' }
GRPCServerRequestBytes class >> on: anH2ServerStream [

	^ self new setStream: anH2ServerStream
]

{ #category : 'reading' }
GRPCServerRequestBytes >> next: count into: aByteArray startingAt: anInteger [

	stream takeInto: aByteArray startingAt: anInteger count: count
]

{ #category : 'initialization' }
GRPCServerRequestBytes >> setStream: anH2ServerStream [

	stream := anH2ServerStream
]

{ #category : 'accessing' }
GRPCServerRequestBytes >> size [

	^ stream unreadSize
]
