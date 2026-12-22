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
	^ GRPCMessageFrame payload: (self gunzip: aGRPCMessageFrame payload) compressed: false
]

{ #category : 'private' }
GRPCMessageDecoder >> gunzip: aByteArray [
	"The reader of Pharo signals errors of several kinds for bytes that are not gzip."

	^ [ self readAll: (GZipReadStream on: aByteArray) ]
		  on: Error - GRPCMessageTooLarge
		  do: [ :error | GRPCProtocolError signal: 'The server sent a message that is not valid gzip' ]
]

{ #category : 'private' }
GRPCMessageDecoder >> readAll: aReadStream [

	| size |
	size := 0.
	^ ByteArray streamContents: [ :output |
		  [ aReadStream atEnd ] whileFalse: [
			  | chunk |
			  chunk := aReadStream next: 16384.
			  size := size + chunk size.
			  size > maximumSize ifTrue: [ self signalTooLarge ].
			  output nextPutAll: chunk ] ]
]

{ #category : 'initialization' }
GRPCMessageDecoder >> setEncoding: aString maximumSize: anInteger [

	encoding := aString.
	maximumSize := anInteger
]

{ #category : 'private' }
GRPCMessageDecoder >> signalTooLarge [

	GRPCMessageTooLarge signal:
		('A compressed gRPC response grows past {1} bytes. The request sets the limit with maxResponseSize:' format: { maximumSize })
]
