"
I am one frame of HTTP/2, the unit in which a connection sends everything. Each subclass is one type of frame.

A frame knows how it is written, and tells the object that receives it what it is:

	frame writeOn: aStream using: aGRPCHTTP2FrameWriter.
	frame receivedBy: aGRPCHTTP2Connection

My stream id says which call I am about. It is 0 when I am about the connection.
"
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

{ #category : 'dispatching' }
GRPCHTTP2Frame >> receivedBy: aGRPCHTTP2Connection [
	"Tells the connection what I am."

	self subclassResponsibility
]

{ #category : 'testing' }
GRPCHTTP2Frame >> isGoAway [

	^ false
]

{ #category : 'testing' }
GRPCHTTP2Frame >> isServerPreface [
	"Whether a server may send me first"

	^ false
]
