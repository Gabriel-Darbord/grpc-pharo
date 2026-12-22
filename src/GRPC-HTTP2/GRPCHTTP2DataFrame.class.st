"
I carry a part of a message. I am the only frame that flow control counts, my padding included.

	GRPCHTTP2DataFrame streamId: 1 payload: #[ 1 2 3 ] endStream: true
"
Class {
	#name : 'GRPCHTTP2DataFrame',
	#superclass : 'GRPCHTTP2Frame',
	#instVars : [
		'payload',
		'endStream',
		'paddingSize'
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

{ #category : 'dispatching' }
GRPCHTTP2DataFrame >> receivedBy: aGRPCHTTP2Connection [

	aGRPCHTTP2Connection receiveData: self
]

{ #category : 'accessing' }
GRPCHTTP2DataFrame >> flowControlledSize [
	"What I take from a flow control window: my payload and my padding"

	^ payload size + paddingSize
]

{ #category : 'initialization' }
GRPCHTTP2DataFrame >> initialize [

	super initialize.
	paddingSize := 0
]

{ #category : 'accessing' }
GRPCHTTP2DataFrame >> paddingSize: anInteger [
	"The padding that was read with me, with the byte that gives its length"

	paddingSize := anInteger
]
