"
I stand for a frame that was read and has no use: PRIORITY, or a type that this library does not know, which HTTP/2 asks to ignore (RFC 9113, 5.3 and 5.5).

I am a frame like the others, so that a connection that has read me goes on with what it was doing. It might have DATA to send, and the server might send nothing until it has this DATA.

	reader := GRPCHTTP2FrameReader new.
	reader readNextFrameFrom: #[ 0 0 0 250 0 0 0 0 0 ] readStream. ""a GRPCHTTP2SkippedFrame""
"
Class {
	#name : 'GRPCHTTP2SkippedFrame',
	#superclass : 'GRPCHTTP2Frame',
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'reading' }
GRPCHTTP2SkippedFrame class >> read: aGRPCHTTP2FrameHeader from: aReadStream using: aGRPCHTTP2FrameReader [

	^ aGRPCHTTP2FrameReader readSkippedFrame: aGRPCHTTP2FrameHeader from: aReadStream
]

{ #category : 'instance creation' }
GRPCHTTP2SkippedFrame class >> streamId: anInteger [

	^ self new
		  streamId: anInteger;
		  yourself
]

{ #category : 'constants' }
GRPCHTTP2SkippedFrame class >> type [
	"I stand for every type that no other class has."

	^ nil
]

{ #category : 'dispatching' }
GRPCHTTP2SkippedFrame >> receivedBy: aGRPCHTTP2Connection [
	"Nothing follows from me."
]

{ #category : 'writing' }
GRPCHTTP2SkippedFrame >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [
	"This library only reads me."

	self shouldNotImplement
]
