"
I am a stream whose input is known from the start, and I keep what is written on me.

	stream := GRPCHTTP2MockStream readingBytes: serverBytes.
	transport streamFactory: [ :endpoint | stream ]

GRPCHTTP2FakeServer answers what the client does, which I cannot.
"
Class {
	#name : 'GRPCHTTP2MockStream',
	#superclass : 'Object',
	#instVars : [
		'readStream',
		'writeStream',
		'timeoutSeconds',
		'closed'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'instance creation' }
GRPCHTTP2MockStream class >> readingBytes: aByteArray [

	^ self new
		readingBytes: aByteArray;
		yourself
]

{ #category : 'testing' }
GRPCHTTP2MockStream >> atEnd [

	^ readStream atEnd
]

{ #category : 'initialization' }
GRPCHTTP2MockStream >> close [

	closed := true
]

{ #category : 'accessing' }
GRPCHTTP2MockStream >> closed [

	^ closed
]

{ #category : 'stream out' }
GRPCHTTP2MockStream >> flush [

	^ self
]

{ #category : 'initialization' }
GRPCHTTP2MockStream >> initialize [

	super initialize.
	readStream := #[ ] readStream.
	writeStream := ByteArray new writeStream.
	timeoutSeconds := nil.
	closed := false
]

{ #category : 'testing' }
GRPCHTTP2MockStream >> isDataAvailable [
	"All I will ever read is here from the start. A client that knew would read the response before it sends the request."

	^ false
]

{ #category : 'stream in' }
GRPCHTTP2MockStream >> next [

	^ readStream next
]

{ #category : 'stream in' }
GRPCHTTP2MockStream >> next: anInteger [

	^ readStream next: anInteger
]

{ #category : 'stream out' }
GRPCHTTP2MockStream >> nextPut: anInteger [

	writeStream nextPut: anInteger
]

{ #category : 'stream out' }
GRPCHTTP2MockStream >> nextPutAll: aCollection [

	writeStream nextPutAll: aCollection
]

{ #category : 'initialization' }
GRPCHTTP2MockStream >> readingBytes: aByteArray [

	readStream := aByteArray readStream
]

{ #category : 'accessing' }
GRPCHTTP2MockStream >> socket [

	^ nil
]

{ #category : 'accessing' }
GRPCHTTP2MockStream >> timeout: anInteger [

	timeoutSeconds := anInteger
]

{ #category : 'accessing' }
GRPCHTTP2MockStream >> timeoutSeconds [

	^ timeoutSeconds
]

{ #category : 'accessing' }
GRPCHTTP2MockStream >> writtenBytes [

	^ writeStream contents
]
