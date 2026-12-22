"
I am the two flow control windows of one stream, or of a whole connection, as GRPCHTTP2FakeServer counts them: how much the client may still send, and how much the server may still answer.

I count on my own, without the classes of the library, for I check them.

	windows := GRPCHTTP2FakeWindows requestSize: 10.
	windows spendRequest: 11 ""fails the test""
"
Class {
	#name : 'GRPCHTTP2FakeWindows',
	#superclass : 'Object',
	#instVars : [
		'requestSize',
		'responseSize'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'instance creation' }
GRPCHTTP2FakeWindows class >> requestSize: anInteger [

	^ self new
		  requestSize: anInteger;
		  yourself
]

{ #category : 'accessing' }
GRPCHTTP2FakeWindows >> extendRequestBy: anInteger [

	requestSize := requestSize + anInteger
]

{ #category : 'accessing' }
GRPCHTTP2FakeWindows >> extendResponseBy: anInteger [

	responseSize := responseSize + anInteger
]

{ #category : 'initialization' }
GRPCHTTP2FakeWindows >> initialize [

	super initialize.
	requestSize := responseSize := 65535
]

{ #category : 'accessing' }
GRPCHTTP2FakeWindows >> requestSize [

	^ requestSize
]

{ #category : 'initialization' }
GRPCHTTP2FakeWindows >> requestSize: anInteger [

	requestSize := anInteger
]

{ #category : 'accessing' }
GRPCHTTP2FakeWindows >> responseSize [

	^ responseSize
]

{ #category : 'accessing' }
GRPCHTTP2FakeWindows >> spendRequest: anInteger [
	"An empty frame is allowed whatever the window is."

	requestSize := requestSize - anInteger.
	(anInteger > 0 and: [ requestSize < 0 ]) ifTrue: [ TestResult failure signal: 'The client sent DATA past its window' ]
]

{ #category : 'accessing' }
GRPCHTTP2FakeWindows >> spendResponse: anInteger [

	responseSize := responseSize - anInteger
]
