"
I end one call at once, and leave the connection as it is. My error code says why, see GRPCHTTP2ErrorCode.

	GRPCHTTP2RstStreamFrame streamId: 1 errorCode: GRPCHTTP2ErrorCode cancel
"
Class {
	#name : 'GRPCHTTP2RstStreamFrame',
	#superclass : 'GRPCHTTP2Frame',
	#instVars : [
		'errorCode'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2RstStreamFrame class >> streamId: anInteger errorCode: errorCodeInteger [

	^ self new
		streamId: anInteger;
		errorCode: errorCodeInteger;
		yourself
]

{ #category : 'accessing' }
GRPCHTTP2RstStreamFrame >> errorCode [

	^ errorCode
]

{ #category : 'accessing' }
GRPCHTTP2RstStreamFrame >> errorCode: anInteger [

	errorCode := anInteger
]

{ #category : 'writing' }
GRPCHTTP2RstStreamFrame >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [

	aGRPCHTTP2FrameWriter writeRstStreamFrame: self on: aWriteStream
]

{ #category : 'dispatching' }
GRPCHTTP2RstStreamFrame >> receivedBy: aGRPCHTTP2Connection [

	aGRPCHTTP2Connection receiveReset: self
]
