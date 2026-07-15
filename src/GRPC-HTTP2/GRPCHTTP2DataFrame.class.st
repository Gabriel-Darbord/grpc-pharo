Class {
	#name : 'GRPCHTTP2DataFrame',
	#superclass : 'GRPCHTTP2Frame',
	#instVars : [
		'payload',
		'endStream'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2DataFrame class >> streamId: anInteger payload: aByteArray endStream: aBoolean [

	^ self new
		streamId: anInteger;
		payload: aByteArray;
		endStream: aBoolean;
		yourself
]

{ #category : 'accessing' }
GRPCHTTP2DataFrame >> endStream [

	^ endStream
]

{ #category : 'accessing' }
GRPCHTTP2DataFrame >> endStream: aBoolean [

	endStream := aBoolean
]

{ #category : 'accessing' }
GRPCHTTP2DataFrame >> payload [

	^ payload
]

{ #category : 'accessing' }
GRPCHTTP2DataFrame >> payload: aByteArray [

	payload := aByteArray
]

{ #category : 'writing' }
GRPCHTTP2DataFrame >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [

	aGRPCHTTP2FrameWriter writeDataFrame: self on: aWriteStream
]
