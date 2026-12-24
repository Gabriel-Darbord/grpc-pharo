"
I end one stream, and the others go on (RFC 9113, 5.4.2). The server sends RST_STREAM with my code.

	GRPCHTTP2StreamError signalCode: GRPCHTTP2ErrorCode protocolError onStream: 1 message: 'The request has no :path'
"
Class {
	#name : 'GRPCHTTP2StreamError',
	#superclass : 'GRPCHTTP2Error',
	#instVars : [
		'streamId'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'signalling' }
GRPCHTTP2StreamError class >> signalCode: anInteger onStream: streamInteger message: aString [

	^ self new
		  code: anInteger;
		  streamId: streamInteger;
		  signal: aString
]

{ #category : 'accessing' }
GRPCHTTP2StreamError >> streamId [

	^ streamId
]

{ #category : 'accessing' }
GRPCHTTP2StreamError >> streamId: anInteger [

	streamId := anInteger
]
