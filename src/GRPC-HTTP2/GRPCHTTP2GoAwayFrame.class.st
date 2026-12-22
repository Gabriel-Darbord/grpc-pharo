"
I say that the server takes no new call on this connection. It still answers the calls up to my last stream id, unless I give an error.

	frame := GRPCHTTP2GoAwayFrame lastStreamId: 1 errorCode: 0 debugData: #[ ].
	frame isGraceful
"
Class {
	#name : 'GRPCHTTP2GoAwayFrame',
	#superclass : 'GRPCHTTP2Frame',
	#instVars : [
		'lastStreamId',
		'errorCode',
		'debugData'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2GoAwayFrame class >> lastStreamId: anInteger errorCode: errorCodeInteger debugData: aByteArray [

	^ self new
		streamId: 0;
		lastStreamId: anInteger;
		errorCode: errorCodeInteger;
		debugData: aByteArray;
		yourself
]

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> debugData [

	^ debugData
]

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> debugData: aByteArray [

	debugData := aByteArray
]

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> errorCode [

	^ errorCode
]

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> errorCode: anInteger [

	errorCode := anInteger
]

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> lastStreamId [

	^ lastStreamId
]

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> lastStreamId: anInteger [

	lastStreamId := anInteger
]

{ #category : 'writing' }
GRPCHTTP2GoAwayFrame >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [

	aGRPCHTTP2FrameWriter writeGoAwayFrame: self on: aWriteStream
]

{ #category : 'dispatching' }
GRPCHTTP2GoAwayFrame >> receivedBy: aGRPCHTTP2Connection [

	aGRPCHTTP2Connection receiveGoAway: self
]

{ #category : 'printing' }
GRPCHTTP2GoAwayFrame >> description [
	"What I say, for the message of an error"

	^ String streamContents: [ :stream |
		  stream
			  nextPutAll: 'GOAWAY with ';
			  nextPutAll: (GRPCHTTP2ErrorCode describe: errorCode).
		  debugData isEmptyOrNil ifFalse: [
			  stream
				  nextPutAll: ' and the text "';
				  nextPutAll: ([ debugData utf8Decoded ] on: Error do: [ debugData asString ]);
				  nextPut: $" ] ]
]

{ #category : 'testing' }
GRPCHTTP2GoAwayFrame >> isGoAway [

	^ true
]

{ #category : 'testing' }
GRPCHTTP2GoAwayFrame >> isGraceful [
	"Whether the server only stops, without an error"

	^ errorCode = 0
]

{ #category : 'testing' }
GRPCHTTP2GoAwayFrame >> isServerPreface [

	^ true
]
