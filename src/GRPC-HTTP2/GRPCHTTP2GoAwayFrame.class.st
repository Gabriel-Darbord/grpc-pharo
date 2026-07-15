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
