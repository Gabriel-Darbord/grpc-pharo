"
I check the header blocks that are written and read. The test cases of other encoders are in the package GRPC-Interop, they are too large for here.
"
Class {
	#name : 'GRPCHPACKCodecTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCHPACKCodecTest >> testCountsBytesForTheSizeOfTheTable [
	"'x' and seven letters of two bytes are 32 + 1 + 14. A table of 46 has no place for them, one of 47 has."

	| value |
	value := String new: 7 withAll: (Character codePoint: 233).
	#( 46 47 ) with: { false. true } do: [ :size :isKept |
		| encoder first second |
		encoder := GRPCHPACKEncoder new.
		encoder headerTableSizeSetting: size.
		first := encoder encodeHeaderBlock: { ('x' -> value) }.
		second := encoder encodeHeaderBlock: { ('x' -> value) }.
		self assert: second = #[ 16rBE ] equals: isKept.
		self assert: (GRPCHPACKDecoder new decodeHeaderBlock: first) equals: { ('x' -> value) } ]
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testDecoderDropsTheFieldsThatTheEncoderHasNoRoomFor [

	| decoder |
	decoder := GRPCHPACKDecoder new.
	decoder decodeHeaderBlock: #[ 16r40 1 97 1 98 ].
	self assert: (decoder decodeHeaderBlock: #[ 16rBE ]) equals: { ('a' -> 'b') }.
	self assertEmpty: (decoder decodeHeaderBlock: #[ 16r20 ]).
	self should: [ decoder decodeHeaderBlock: #[ 16rBE ] ] raise: GRPCProtocolError
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testDecoderKeepsTheSizeOfItsTableUntilTheEncoderChangesIt [

	| decoder |
	decoder := GRPCHPACKDecoder new.
	decoder decodeHeaderBlock: #[ 16r40 1 97 1 98 ].
	decoder headerTableSizeSetting: 64.
	self assert: (decoder decodeHeaderBlock: #[ 16rBE ]) equals: { ('a' -> 'b') }.
	self should: [ decoder decodeHeaderBlock: #[ 16r3F 16r22 ] ] raise: GRPCProtocolError
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testDecoderReadsHuffmanEncodedLiteralValue [

	| decoder headers |
	decoder := GRPCHPACKDecoder new.
	headers := decoder decodeHeaderBlock: #[ 16r44 16r8C 16rF1 16rE3 16rC2 16rE5 16rF2 16r3A 16r6B 16rA0 16rAB 16r90 16rF4 16rFF ].
	self assert: headers size equals: 1.
	self assert: headers first equals: ':path' -> 'www.example.com'
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testDecoderReadsLiteralHeaderFieldWithIndexing [

	| decoder headers |
	decoder := GRPCHPACKDecoder new.
	headers := decoder decodeHeaderBlock:
		           #[ 16r40 16r0A 99 117 115 116 111 109 45 107 101 121 16r0D 99 117 115 116 111 109 45 104 101 97 100 101 114 ].
	self assert: headers equals: { ('custom-key' -> 'custom-header') }
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testEncoderSaysWhenItsTableChanges [
	"The smallest size comes first, then the last one, and only once."

	| encoder |
	encoder := GRPCHPACKEncoder new.
	encoder encodeHeaderBlock: { ('a' -> 'b') }.
	encoder
		headerTableSizeSetting: 0;
		headerTableSizeSetting: 100.
	self assert: (encoder encodeHeaderBlock: { ('a' -> 'b') }) equals: #[ 16r20 16r3F 16r45 16r40 1 97 1 98 ].
	self assert: (encoder encodeHeaderBlock: { ('a' -> 'b') }) equals: #[ 16rBE ]
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testEncoderUsesNoLargerTableThanTheDefault [

	| encoder |
	encoder := GRPCHPACKEncoder new.
	encoder headerTableSizeSetting: 65536.
	self assert: (encoder encodeHeaderBlock: { (':method' -> 'POST') }) equals: #[ 16r83 ]
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testEncoderWriterRoundTripsDynamicIndexedHeader [

	| decoder encoder first second |
	encoder := GRPCHPACKEncoder new.
	decoder := GRPCHPACKDecoder new.
	first := encoder encodeHeaderBlock: { ('custom-key' -> 'custom-header') }.
	second := encoder encodeHeaderBlock: { ('custom-key' -> 'custom-header') }.
	self assert: (decoder decodeHeaderBlock: first) equals: { ('custom-key' -> 'custom-header') }.
	self assert: second equals: #[ 16rBE ]
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testEncoderWritesHuffmanPayloadForKnownExample [

	| codec bytes |
	codec := GRPCHPACKHuffmanCodec new.
	bytes := codec encode: 'www.example.com' asByteArray.
	self assert: bytes equals: #[ 16rF1 16rE3 16rC2 16rE5 16rF2 16r3A 16r6B 16rA0 16rAB 16r90 16rF4 16rFF ]
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testEncoderWritesLiteralWithoutIndexingForPathPseudoHeader [

	| encoder bytes |
	encoder := GRPCHPACKEncoder new.
	bytes := encoder encodeHeaderBlock: { (':path' -> '/sample/path') }.
	self assert: bytes equals: #[ 16r04 16r0C 47 115 97 109 112 108 101 47 112 97 116 104 ]
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testHuffmanDecodesEveryByte [

	| all codec |
	codec := GRPCHPACKHuffmanCodec default.
	all := (0 to: 255) asByteArray.
	self assert: (codec decode: (codec encode: all)) equals: all.
	all do: [ :each | self assert: (codec decode: (codec encode: (ByteArray with: each))) equals: (ByteArray with: each) ]
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testHuffmanRefusesWrongPadding [
	"'0' has the code 00000. After it come zeros, or a whole byte of ones, or the end-of-string code."

	#( #[ 0 ] #[ 7 255 ] #[ 255 255 255 255 ] #[ 254 ] ) do: [ :each |
		self should: [ GRPCHPACKHuffmanCodec default decode: each ] raise: GRPCProtocolError ].
	self assert: (GRPCHPACKHuffmanCodec default decode: #[ 7 ]) equals: '0' asByteArray
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testLoadingTheClassForgetsTheCodecOfAnOlderVersion [
	"Pharo sends initialize to the class when it loads this version over v0.1.0, whose codec has no tree."

	| codec |
	codec := GRPCHPACKHuffmanCodec default.
	self assert: GRPCHPACKHuffmanCodec default identicalTo: codec.
	GRPCHPACKHuffmanCodec initialize.
	self deny: GRPCHPACKHuffmanCodec default identicalTo: codec
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testTableSizeMayChangeOnlyAtTheStartOfABlock [

	self assert: (GRPCHPACKDecoder new decodeHeaderBlock: #[ 16r20 16r88 ]) equals: { (':status' -> '200') }.
	self should: [ GRPCHPACKDecoder new decodeHeaderBlock: #[ 16r88 16r20 ] ] raise: GRPCProtocolError
]
