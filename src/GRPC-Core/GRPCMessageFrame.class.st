"
I am one message as gRPC sends it: the bytes, and whether they are compressed.

	GRPCMessageFrame payload: #[ 1 2 3 ] compressed: false
"
Class {
	#name : 'GRPCMessageFrame',
	#superclass : 'Object',
	#instVars : [
		'payload',
		'compressed'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'instance creation' }
GRPCMessageFrame class >> payload: aByteArray compressed: aBoolean [

	^ self new
		  payload: aByteArray;
		  compressed: aBoolean;
		  yourself
]

{ #category : 'accessing' }
GRPCMessageFrame >> compressed: aBoolean [

	compressed := aBoolean
]

{ #category : 'testing' }
GRPCMessageFrame >> isCompressed [

	^ compressed
]

{ #category : 'accessing' }
GRPCMessageFrame >> payload [

	^ payload
]

{ #category : 'accessing' }
GRPCMessageFrame >> payload: aByteArray [

	payload := aByteArray
]
