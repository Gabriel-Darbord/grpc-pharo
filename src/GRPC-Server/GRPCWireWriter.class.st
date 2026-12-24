"
I write a protobuf message, field by field.

	GRPCWireWriter
		streamContents: [ :writer |
			writer
				string: 'hi' at: 1;
				integer: 5 at: 3 ]
	""#[ 10 2 104 105 24 5 ]""

I write what I am told, a zero or an empty text included.
"
Class {
	#name : 'GRPCWireWriter',
	#superclass : 'Object',
	#instVars : [
		'stream'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'instance creation' }
GRPCWireWriter class >> on: aStream [

	^ self new
		  setStream: aStream;
		  yourself
]

{ #category : 'instance creation' }
GRPCWireWriter class >> streamContents: aBlock [
	"The block takes a writer. Answers the bytes of the message."

	^ ByteArray streamContents: [ :stream | aBlock value: (self on: stream) ]
]

{ #category : 'writing' }
GRPCWireWriter >> bytes: aByteArray at: anInteger [

	self
		writeInteger: anInteger << 3 + 2;
		writeInteger: aByteArray size.
	stream nextPutAll: aByteArray
]

{ #category : 'writing' }
GRPCWireWriter >> integer: valueInteger at: anInteger [

	self
		writeInteger: anInteger << 3;
		writeInteger: valueInteger
]

{ #category : 'writing' }
GRPCWireWriter >> message: aBlock at: anInteger [
	"The block takes another writer, for the message inside."

	self bytes: (self class streamContents: aBlock) at: anInteger
]

{ #category : 'initialization' }
GRPCWireWriter >> setStream: aStream [

	stream := aStream
]

{ #category : 'writing' }
GRPCWireWriter >> string: aString at: anInteger [

	self bytes: aString utf8Encoded at: anInteger
]

{ #category : 'private' }
GRPCWireWriter >> writeInteger: anInteger [

	| rest |
	rest := anInteger.
	[ rest >= 128 ] whileTrue: [
			stream nextPut: (rest bitAnd: 127) + 128.
			rest := rest >> 7 ].
	stream nextPut: rest
]
