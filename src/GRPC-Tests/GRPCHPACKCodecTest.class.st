Class {
	#name : 'GRPCHPACKCodecTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCHPACKCodecTest >> testDecoderReadsHuffmanEncodedLiteralValue [

	| decoder headers |
	decoder := GRPCHPACKDecoder new.
	headers := decoder decodeHeaderBlock:
		#[ 16r44 16r8C 16rF1 16rE3 16rC2 16rE5 16rF2 16r3A 16r6B 16rA0 16rAB 16r90 16rF4 16rFF ].
	self assert: headers size equals: 1.
	self assert: headers first equals: ':path' -> 'www.example.com'
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testDecoderReadsLiteralHeaderFieldWithIndexing [

	| decoder headers |
	decoder := GRPCHPACKDecoder new.
	headers := decoder decodeHeaderBlock:
		#[ 16r40 16r0A 99 117 115 116 111 109 45 107 101 121 16r0D 99 117 115 116 111 109 45 104 101 97 100 101 114 ].
	self assert: headers equals: { 'custom-key' -> 'custom-header' }
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testEncoderWritesHuffmanPayloadForKnownExample [

	| bytes codec |
	codec := GRPCHPACKHuffmanCodec new.
	bytes := codec encode: 'www.example.com' asByteArray.
	self
		assert: bytes
		equals: #[ 16rF1 16rE3 16rC2 16rE5 16rF2 16r3A 16r6B 16rA0 16rAB 16r90 16rF4 16rFF ]
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testEncoderWritesLiteralWithoutIndexingForPathPseudoHeader [

	| encoder bytes |
	encoder := GRPCHPACKEncoder new.
	bytes := encoder encodeHeaderBlock: { ':path' -> '/sample/path' }.
	self assert: bytes equals: #[ 16r04 16r0C 47 115 97 109 112 108 101 47 112 97 116 104 ]
]

{ #category : 'tests' }
GRPCHPACKCodecTest >> testEncoderWriterRoundTripsDynamicIndexedHeader [

	| decoder encoder first second |
	encoder := GRPCHPACKEncoder new.
	decoder := GRPCHPACKDecoder new.
	first := encoder encodeHeaderBlock: { 'custom-key' -> 'custom-header' }.
	second := encoder encodeHeaderBlock: { 'custom-key' -> 'custom-header' }.
	self
		assert: (decoder decodeHeaderBlock: first)
		equals: { 'custom-key' -> 'custom-header' }.
	self assert: second equals: #[ 16rBE ]
]
