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

	^ [ ByteArray streamContents: [ :output | self gunzip: aByteArray onto: output ] ]
		  on: Error - GRPCMessageTooLarge
		  do: [ :error | GRPCProtocolError signal: 'The server sent a message that is not valid gzip' ]
]

{ #category : 'private' }
GRPCMessageDecoder >> gunzip: aByteArray onto: aWriteStream [
	"Gzip has one part or several, one after the other (RFC 1952, 2.2). The reader of Pharo stops after the checksum of a part. The four bytes that follow are the size of what the part became."

	| end |
	end := 0.
	[
		| part start |
		part := GZipReadStream on: aByteArray from: end + 1 to: aByteArray size.
		start := aWriteStream position.
		self readAll: part onto: aWriteStream.
		end := part sourcePosition + 4.
		(aByteArray unsignedLongAt: end - 3 bigEndian: false) = (aWriteStream position - start bitAnd: 16rFFFFFFFF) ifFalse: [
			GRPCProtocolError signal: 'The size at the end of a part of gzip is wrong' ].
		end < aByteArray size ] whileTrue
]

{ #category : 'private' }
GRPCMessageDecoder >> readAll: aReadStream onto: aWriteStream [

	[ aReadStream atEnd ] whileFalse: [
		| chunk |
		chunk := aReadStream next: 16384.
		aWriteStream position + chunk size > maximumSize ifTrue: [ self signalTooLarge ].
		aWriteStream nextPutAll: chunk ]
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
