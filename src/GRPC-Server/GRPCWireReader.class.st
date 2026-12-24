"
I read a protobuf message without a description of it. The services that come with this package need a few fields of a few messages, so they need no protobuf library.

	(GRPCWireReader on: #[ 10 2 104 105 24 5 ]) stringAt: 1. ""'hi'""
	(GRPCWireReader on: #[ 10 2 104 105 24 5 ]) integerAt: 3. ""5""

A field is known by its number. As in proto3, one that is absent is 0 or empty, and the last one counts when it comes twice. One of another type than asked for is as if absent. Bytes that are not a whole message are a GRPCProtocolError.
"
Class {
	#name : 'GRPCWireReader',
	#superclass : 'Object',
	#instVars : [
		'integers',
		'byteStrings'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'instance creation' }
GRPCWireReader class >> on: aByteArray [

	^ self new
		  setBytes: aByteArray;
		  yourself
]

{ #category : 'accessing' }
GRPCWireReader >> allBytesAt: anInteger [
	"Of a field that can come several times"

	^ (byteStrings at: anInteger ifAbsent: [ #(  ) ]) asArray
]

{ #category : 'accessing' }
GRPCWireReader >> allMessagesAt: anInteger [

	^ (self allBytesAt: anInteger) collect: [ :each | self class on: each ]
]

{ #category : 'accessing' }
GRPCWireReader >> allStringsAt: anInteger [

	^ (self allBytesAt: anInteger) collect: [ :each | self decodeString: each ]
]

{ #category : 'accessing' }
GRPCWireReader >> bytesAt: anInteger [

	^ (byteStrings at: anInteger ifAbsent: [ ^ #[  ] ]) last
]

{ #category : 'private' }
GRPCWireReader >> decodeString: aByteArray [

	^ [ aByteArray utf8Decoded ]
		  on: Error
		  do: [ self signalMalformed ]
]

{ #category : 'testing' }
GRPCWireReader >> includesBytesAt: anInteger [
	"Whether the field is there, empty or not"

	^ byteStrings includesKey: anInteger
]

{ #category : 'initialization' }
GRPCWireReader >> initialize [

	super initialize.
	integers := Dictionary new.
	byteStrings := Dictionary new
]

{ #category : 'accessing' }
GRPCWireReader >> integerAt: anInteger [

	^ integers at: anInteger ifAbsent: [ 0 ]
]

{ #category : 'accessing' }
GRPCWireReader >> messageAt: anInteger [

	^ self class on: (self bytesAt: anInteger)
]

{ #category : 'private' }
GRPCWireReader >> next: anInteger from: aStream [

	anInteger > (aStream size - aStream position) ifTrue: [ self signalMalformed ].
	^ aStream next: anInteger
]

{ #category : 'private' }
GRPCWireReader >> readFieldFrom: aStream [
	"The lowest three bits say how the value is written, and the others are the number of the field. Values of four and eight bytes are of no use here."

	| tag number |
	tag := self readIntegerFrom: aStream.
	number := tag >> 3.
	(tag bitAnd: 7)
		caseOf: {
				([ 0 ] -> [ integers at: number put: (self readIntegerFrom: aStream) ]).
				([ 1 ] -> [ self next: 8 from: aStream ]).
				([ 2 ]
				 -> [
				 (byteStrings at: number ifAbsentPut: [ OrderedCollection new ]) add:
					 (self next: (self readIntegerFrom: aStream) from: aStream) ]).
				([ 5 ] -> [ self next: 4 from: aStream ]) }
		otherwise: [ self signalMalformed ]
]

{ #category : 'private' }
GRPCWireReader >> readIntegerFrom: aStream [
	"Seven bits in each byte, the lowest first, in ten bytes at most"

	| result |
	result := 0.
	0 to: 63 by: 7 do: [ :shift |
			| byte |
			byte := aStream next ifNil: [ self signalMalformed ].
			result := result + ((byte bitAnd: 127) << shift).
			byte < 128 ifTrue: [ ^ result ] ].
	^ self signalMalformed
]

{ #category : 'initialization' }
GRPCWireReader >> setBytes: aByteArray [

	| stream |
	stream := aByteArray readStream.
	[ stream atEnd ] whileFalse: [ self readFieldFrom: stream ]
]

{ #category : 'private' }
GRPCWireReader >> signalMalformed [

	^ GRPCProtocolError signal: 'The bytes are not a protobuf message'
]

{ #category : 'accessing' }
GRPCWireReader >> stringAt: anInteger [

	^ self decodeString: (self bytesAt: anInteger)
]
