"
I am a socket whose other side never stops sending. A real one cannot show this in a test: the client would be in the same image, and wait while the server reads.

	socket := GRPCEndlessSocket new.
	socket receiveAvailableDataInto: buffer.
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

{ #category : 'initialization' }
GRPCEndlessSocket >> initialize [

	super initialize.
	readCount := 0
]

{ #category : 'testing' }
GRPCEndlessSocket >> isConnected [

	^ true
]

{ #category : 'accessing' }
GRPCEndlessSocket >> readCount [

	^ readCount
]

{ #category : 'receiving' }
GRPCEndlessSocket >> receiveAvailableDataInto: aByteArray [

	readCount := readCount + 1.
	^ aByteArray size
]

{ #category : 'accessing' }
GRPCEndlessSocket >> socket [
	"I stand for the stream too."

	^ self
]
