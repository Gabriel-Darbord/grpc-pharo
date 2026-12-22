"
I carry the headers that start a request or a response, or the trailers that end a response. My headers are already decoded. The writer cuts a large block in several frames, and the reader puts it together again.

	GRPCHTTP2HeadersFrame streamId: 1 headers: { ':status' -> '200' } endStream: false
"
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

{ #category : 'constants' }
GRPCHTTP2HeadersFrame class >> continuationType [
	"The type of the frames that carry on a block of headers too large for one frame"

	^ 9
]

{ #category : 'reading' }
GRPCHTTP2HeadersFrame class >> read: aGRPCHTTP2FrameHeader from: aReadStream using: aGRPCHTTP2FrameReader [

	^ aGRPCHTTP2FrameReader readHeadersFrame: aGRPCHTTP2FrameHeader from: aReadStream
]

{ #category : 'instance creation' }
GRPCHTTP2HeadersFrame class >> streamId: anInteger headers: associations endStream: aBoolean [

	^ self new
		  streamId: anInteger;
		  headers: associations;
		  endStream: aBoolean;
		  yourself
]

{ #category : 'constants' }
GRPCHTTP2HeadersFrame class >> type [

	^ 1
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

{ #category : 'dispatching' }
GRPCHTTP2HeadersFrame >> receivedBy: aGRPCHTTP2Connection [

	aGRPCHTTP2Connection receiveHeaders: self
]

{ #category : 'writing' }
GRPCHTTP2HeadersFrame >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [

	aGRPCHTTP2FrameWriter writeHeadersFrame: self on: aWriteStream
]
