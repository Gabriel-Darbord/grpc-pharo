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

{ #category : 'reading' }
GRPCHTTP2GoAwayFrame class >> read: aGRPCHTTP2FrameHeader from: aReadStream using: aGRPCHTTP2FrameReader [

	^ aGRPCHTTP2FrameReader readGoAwayFrame: aGRPCHTTP2FrameHeader from: aReadStream
]

{ #category : 'constants' }
GRPCHTTP2GoAwayFrame class >> type [

	^ 7
]

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> debugData [

	^ debugData
]

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> debugData: aByteArray [

	debugData := aByteArray
]

{ #category : 'private' }
GRPCHTTP2GoAwayFrame >> debugText [
	"The data is there for people to read, and nothing says how it is encoded."

	^ [ debugData utf8Decoded ]
		  on: ZnCharacterEncodingError
		  do: [ debugData asString ]
]

{ #category : 'printing' }
GRPCHTTP2GoAwayFrame >> description [
	"What I say, for the message of an error"

	| reason |
	reason := GRPCHTTP2ErrorCode describe: errorCode.
	debugData isEmptyOrNil ifTrue: [ ^ 'GOAWAY with {1}' format: { reason } ].
	^ 'GOAWAY with {1} and the text "{2}"' format: {
		  reason.
		  self debugText }
]

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> errorCode [

	^ errorCode
]

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> errorCode: anInteger [

	errorCode := anInteger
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

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> lastStreamId [

	^ lastStreamId
]

{ #category : 'accessing' }
GRPCHTTP2GoAwayFrame >> lastStreamId: anInteger [

	lastStreamId := anInteger
]

{ #category : 'dispatching' }
GRPCHTTP2GoAwayFrame >> receivedBy: aGRPCHTTP2Connection [

	aGRPCHTTP2Connection receiveGoAway: self
]

{ #category : 'writing' }
GRPCHTTP2GoAwayFrame >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [

	aGRPCHTTP2FrameWriter writeGoAwayFrame: self on: aWriteStream
]
