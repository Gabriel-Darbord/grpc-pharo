"
I check the reader and the writer of protobuf messages, against bytes that I know and against damaged ones.
"
Class {
	#name : 'GRPCWireTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'tests' }
GRPCWireTest >> testAbsentFields [

	| reader |
	reader := GRPCWireReader on: #[  ].
	self assert: (reader integerAt: 1) equals: 0.
	self assert: (reader stringAt: 1) equals: ''.
	self assertEmpty: (reader allBytesAt: 1).
	self deny: (reader includesBytesAt: 1)
]

{ #category : 'tests' }
GRPCWireTest >> testDamagedMessages [
	"A text that is cut, a number without end, one that is cut, eight bytes that are cut, and a type that does not exist"

	{
		#[ 10 5 1 ].
		(ByteArray new: 20 withAll: 255).
		#[ 8 128 ].
		#[ 9 1 2 ].
		#[ 11 ] } do: [ :each | self should: [ GRPCWireReader on: each ] raise: GRPCProtocolError ]
]

{ #category : 'tests' }
GRPCWireTest >> testFieldsOfNoUse [
	"Eight bytes, and four bytes"

	self assert: ((GRPCWireReader on: #[ 9 1 2 3 4 5 6 7 8 21 1 2 3 4 24 5 ]) integerAt: 3) equals: 5
]

{ #category : 'tests' }
GRPCWireTest >> testRepeatedFields [

	| reader |
	reader := GRPCWireReader on: #[ 10 1 97 10 1 98 ].
	self assert: (reader allStringsAt: 1) equals: #( 'a' 'b' ).
	self assert: (reader stringAt: 1) equals: 'b'
]

{ #category : 'tests' }
GRPCWireTest >> testTextThatIsNotUTF8 [

	self should: [ (GRPCWireReader on: #[ 10 1 255 ]) stringAt: 1 ] raise: GRPCProtocolError
]

{ #category : 'tests' }
GRPCWireTest >> testWriteAndRead [

	| bytes reader |
	bytes := GRPCWireWriter streamContents: [ :writer |
			         writer
				         string: 'hi' at: 1;
				         integer: 300 at: 3;
				         message: [ :inner | inner integer: 7 at: 1 ] at: 20 ].
	self assert: bytes equals: #[ 10 2 104 105 24 172 2 162 1 2 8 7 ].
	reader := GRPCWireReader on: bytes.
	self assert: (reader stringAt: 1) equals: 'hi'.
	self assert: (reader integerAt: 3) equals: 300.
	self assert: ((reader messageAt: 20) integerAt: 1) equals: 7
]
