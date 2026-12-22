"
I allow the other side to send more bytes of DATA, on one stream, or on the whole connection when my stream id is 0.

	GRPCHTTP2WindowUpdateFrame streamId: 0 increment: 32768
"
Class {
	#name : 'GRPCHTTP2WindowUpdateFrame',
	#superclass : 'GRPCHTTP2Frame',
	#instVars : [
		'increment'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2WindowUpdateFrame class >> streamId: anInteger increment: incrementInteger [

	^ self new
		streamId: anInteger;
		increment: incrementInteger;
		yourself
]

{ #category : 'accessing' }
GRPCHTTP2WindowUpdateFrame >> increment [

	^ increment
]

{ #category : 'accessing' }
GRPCHTTP2WindowUpdateFrame >> increment: anInteger [

	increment := anInteger
]

{ #category : 'writing' }
GRPCHTTP2WindowUpdateFrame >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [

	aGRPCHTTP2FrameWriter writeWindowUpdateFrame: self on: aWriteStream
]

{ #category : 'dispatching' }
GRPCHTTP2WindowUpdateFrame >> receivedBy: aGRPCHTTP2Connection [

	aGRPCHTTP2Connection receiveWindowUpdate: self
]
