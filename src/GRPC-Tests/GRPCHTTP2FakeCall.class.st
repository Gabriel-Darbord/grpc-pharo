"
I am one call that GRPCHTTP2FakeServer has received: what came of the request, and what is left to send of the response.

	call := GRPCHTTP2FakeCall streamId: 1 windowSize: 65535.
	call receiveData: aGRPCHTTP2DataFrame.
	call answerWith: [ :message | GRPCMessageFramer frameMessage: message compressed: false ].
	call nextResponsePart: 16384
"
Class {
	#name : 'GRPCHTTP2FakeCall',
	#superclass : 'Object',
	#instVars : [
		'streamId',
		'windows',
		'requestBytes',
		'requestEnded',
		'responseBytes',
		'finished'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'instance creation' }
GRPCHTTP2FakeCall class >> streamId: anInteger windowSize: sizeInteger [

	^ self new setStreamId: anInteger windowSize: sizeInteger
]

{ #category : 'response' }
GRPCHTTP2FakeCall >> answerWith: aBlock [
	"The block takes the message of my request, and answers the gRPC frames of the response."

	| message |
	message := (GRPCMessageFramer readFramesFromBytes: requestBytes contents) first payload.
	responseBytes := (aBlock value: message) readStream
]

{ #category : 'response' }
GRPCHTTP2FakeCall >> finish [

	finished := true
]

{ #category : 'testing' }
GRPCHTTP2FakeCall >> hasAnswer [

	^ responseBytes isNotNil
]

{ #category : 'testing' }
GRPCHTTP2FakeCall >> hasNothingLeftToSend [

	^ self hasAnswer and: [ responseBytes atEnd ]
]

{ #category : 'initialization' }
GRPCHTTP2FakeCall >> initialize [

	super initialize.
	requestBytes := WriteStream on: #[  ].
	requestEnded := finished := false
]

{ #category : 'testing' }
GRPCHTTP2FakeCall >> isWaitingForRequest [

	^ (requestEnded or: [ finished ]) not
]

{ #category : 'testing' }
GRPCHTTP2FakeCall >> isWaitingForResponse [

	^ requestEnded and: [ finished not ]
]

{ #category : 'response' }
GRPCHTTP2FakeCall >> nextResponsePart: anInteger [
	"As many bytes as the number given and my window allow"

	| part |
	part := responseBytes next: (anInteger min: windows responseSize).
	windows spendResponse: part size.
	^ part
]

{ #category : 'request' }
GRPCHTTP2FakeCall >> receiveData: aGRPCHTTP2DataFrame [

	windows spendRequest: aGRPCHTTP2DataFrame payload size.
	requestBytes nextPutAll: aGRPCHTTP2DataFrame payload.
	requestEnded := aGRPCHTTP2DataFrame endStream
]

{ #category : 'initialization' }
GRPCHTTP2FakeCall >> setStreamId: anInteger windowSize: sizeInteger [

	streamId := anInteger.
	windows := GRPCHTTP2FakeWindows requestSize: sizeInteger
]

{ #category : 'accessing' }
GRPCHTTP2FakeCall >> streamId [

	^ streamId
]

{ #category : 'accessing' }
GRPCHTTP2FakeCall >> windows [

	^ windows
]
