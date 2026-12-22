"
I give back the messages of a response as the server wrote them, before it compressed them.

I know which encodings this library can read, and a request offers no other to the server. I stop as soon as a message grows past the size I am given, so that a small response cannot fill the memory.

	decoder := GRPCMessageDecoder encoding: 'gzip' maximumSize: 4 * 1024 * 1024.
	frame := decoder decode: compressedFrame.
	frame isCompressed. ""false""
"
Class {
	#name : 'GRPCMessageDecoder',
	#superclass : 'Object',
	#instVars : [
		'encoding',
		'maximumSize'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'instance creation' }
GRPCMessageDecoder class >> encoding: aString maximumSize: anInteger [

	^ self new
		  setEncoding: aString maximumSize: anInteger;
		  yourself
]

{ #category : 'constants' }
GRPCMessageDecoder class >> supportedEncodings [

	^ #( 'identity' 'gzip' )
]

{ #category : 'decoding' }
GRPCMessageDecoder >> decode: aGRPCMessageFrame [
	"The server can leave a message as it is, whatever encoding it names."

	aGRPCMessageFrame isCompressed ifFalse: [ ^ aGRPCMessageFrame ].
	encoding = 'gzip' ifFalse: [
		GRPCProtocolError signal:
			('The server compressed a message, and names the encoding {1}, which cannot be read' format: { encoding }) ].
	^ GRPCMessageFrame payload: (GRPCGzipReader on: aGRPCMessageFrame payload maximumSize: maximumSize) decompress compressed: false
]

{ #category : 'initialization' }
GRPCMessageDecoder >> setEncoding: aString maximumSize: anInteger [

	encoding := aString.
	maximumSize := anInteger
]
