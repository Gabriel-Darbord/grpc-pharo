"
I ask the other side for a sign of life, or give it with the same eight bytes.

	GRPCHTTP2PingFrame ack: true payload1: 0 payload2: 42
"
Class {
	#name : 'GRPCHTTP2PingFrame',
	#superclass : 'GRPCHTTP2Frame',
	#instVars : [
		'acknowledgment',
		'payload1',
		'payload2'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2PingFrame class >> ack: aBoolean payload1: firstInteger payload2: secondInteger [

	^ self new
		  streamId: 0;
		  acknowledgment: aBoolean;
		  payload1: firstInteger;
		  payload2: secondInteger;
		  yourself
]

{ #category : 'reading' }
GRPCHTTP2PingFrame class >> read: aGRPCHTTP2FrameHeader from: aReadStream using: aGRPCHTTP2FrameReader [

	^ aGRPCHTTP2FrameReader readPingFrame: aGRPCHTTP2FrameHeader from: aReadStream
]

{ #category : 'constants' }
GRPCHTTP2PingFrame class >> type [

	^ 6
]

{ #category : 'accessing' }
GRPCHTTP2PingFrame >> acknowledgment [

	^ acknowledgment
]

{ #category : 'accessing' }
GRPCHTTP2PingFrame >> acknowledgment: aBoolean [

	acknowledgment := aBoolean
]

{ #category : 'accessing' }
GRPCHTTP2PingFrame >> payload1 [

	^ payload1
]

{ #category : 'accessing' }
GRPCHTTP2PingFrame >> payload1: anInteger [

	payload1 := anInteger
]

{ #category : 'accessing' }
GRPCHTTP2PingFrame >> payload2 [

	^ payload2
]

{ #category : 'accessing' }
GRPCHTTP2PingFrame >> payload2: anInteger [

	payload2 := anInteger
]

{ #category : 'dispatching' }
GRPCHTTP2PingFrame >> receivedBy: aGRPCHTTP2Connection [

	aGRPCHTTP2Connection receivePing: self
]

{ #category : 'writing' }
GRPCHTTP2PingFrame >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [

	aGRPCHTTP2FrameWriter writePingFrame: self on: aWriteStream
]
