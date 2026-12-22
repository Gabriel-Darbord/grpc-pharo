"
I am the nine bytes that start each HTTP/2 frame (RFC 9113, 4.1): how long the frame is, its type, its flags, and its stream.

	header := GRPCHTTP2FrameHeader type: GRPCHTTP2DataFrame type streamId: 1 length: 3.
	header beEndStream.
	(GRPCHTTP2FrameHeader fromBytes: header asByteArray) isEndStream. ""true""

The same flag can mean something else in another type of frame, so I have a message for each meaning.
"
Class {
	#name : 'GRPCHTTP2FrameHeader',
	#superclass : 'Object',
	#instVars : [
		'type',
		'flags',
		'streamId',
		'length'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'constants' }
GRPCHTTP2FrameHeader class >> byteCount [
	"In bytes"

	^ 9
]

{ #category : 'instance creation' }
GRPCHTTP2FrameHeader class >> fromBytes: aByteArray [

	^ self new setBytes: aByteArray
]

{ #category : 'instance creation' }
GRPCHTTP2FrameHeader class >> type: typeInteger streamId: streamInteger length: lengthInteger [
	"Without any flag"

	^ self new setType: typeInteger streamId: streamInteger length: lengthInteger
]

{ #category : 'converting' }
GRPCHTTP2FrameHeader >> asByteArray [

	^ (ByteArray new: self class byteCount)
		  unsignedShortAt: 1 put: length >> 8 bigEndian: true;
		  at: 3 put: (length bitAnd: 255);
		  at: 4 put: type;
		  at: 5 put: flags;
		  unsignedLongAt: 6 put: streamId bigEndian: true;
		  yourself
]

{ #category : 'flags' }
GRPCHTTP2FrameHeader >> beAcknowledgment [

	flags := flags bitOr: 1
]

{ #category : 'flags' }
GRPCHTTP2FrameHeader >> beEndHeaders [

	flags := flags bitOr: 4
]

{ #category : 'flags' }
GRPCHTTP2FrameHeader >> beEndStream [

	flags := flags bitOr: 1
]

{ #category : 'testing' }
GRPCHTTP2FrameHeader >> hasPriority [

	^ flags anyMask: 32
]

{ #category : 'initialization' }
GRPCHTTP2FrameHeader >> initialize [

	super initialize.
	flags := 0
]

{ #category : 'testing' }
GRPCHTTP2FrameHeader >> isAcknowledgment [

	^ flags anyMask: 1
]

{ #category : 'testing' }
GRPCHTTP2FrameHeader >> isEndHeaders [

	^ flags anyMask: 4
]

{ #category : 'testing' }
GRPCHTTP2FrameHeader >> isEndStream [

	^ flags anyMask: 1
]

{ #category : 'testing' }
GRPCHTTP2FrameHeader >> isPadded [

	^ flags anyMask: 8
]

{ #category : 'accessing' }
GRPCHTTP2FrameHeader >> length [
	"The size of what follows me"

	^ length
]

{ #category : 'initialization' }
GRPCHTTP2FrameHeader >> setBytes: aByteArray [
	"The first bit of the stream id is reserved, and has no meaning."

	length := (aByteArray unsignedShortAt: 1 bigEndian: true) << 8 + (aByteArray at: 3).
	type := aByteArray at: 4.
	flags := aByteArray at: 5.
	streamId := (aByteArray unsignedLongAt: 6 bigEndian: true) bitAnd: 16r7FFFFFFF
]

{ #category : 'initialization' }
GRPCHTTP2FrameHeader >> setType: typeInteger streamId: streamInteger length: lengthInteger [

	type := typeInteger.
	streamId := streamInteger.
	length := lengthInteger
]

{ #category : 'accessing' }
GRPCHTTP2FrameHeader >> streamId [

	^ streamId
]

{ #category : 'accessing' }
GRPCHTTP2FrameHeader >> type [

	^ type
]
