Class {
	#name : 'GRPCHTTP2Frame',
	#superclass : 'Object',
	#instVars : [
		'streamId'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'accessing' }
GRPCHTTP2Frame >> streamId [

	^ streamId
]

{ #category : 'accessing' }
GRPCHTTP2Frame >> streamId: anInteger [

	streamId := anInteger
]

{ #category : 'writing' }
GRPCHTTP2Frame >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [

	self subclassResponsibility
]
