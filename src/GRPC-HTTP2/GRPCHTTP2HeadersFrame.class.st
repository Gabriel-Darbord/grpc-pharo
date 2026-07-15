Class {
	#name : 'GRPCHTTP2HeadersFrame',
	#superclass : 'GRPCHTTP2Frame',
	#instVars : [
		'headers',
		'endStream'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2HeadersFrame class >> streamId: anInteger headers: associations endStream: aBoolean [

	^ self new
		streamId: anInteger;
		headers: associations;
		endStream: aBoolean;
		yourself
]

{ #category : 'accessing' }
GRPCHTTP2HeadersFrame >> endStream [

	^ endStream
]

{ #category : 'accessing' }
GRPCHTTP2HeadersFrame >> endStream: aBoolean [

	endStream := aBoolean
]

{ #category : 'accessing' }
GRPCHTTP2HeadersFrame >> headers [

	^ headers
]

{ #category : 'accessing' }
GRPCHTTP2HeadersFrame >> headers: associations [

	headers := associations asArray
]

{ #category : 'writing' }
GRPCHTTP2HeadersFrame >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [

	aGRPCHTTP2FrameWriter writeHeadersFrame: self on: aWriteStream
]
