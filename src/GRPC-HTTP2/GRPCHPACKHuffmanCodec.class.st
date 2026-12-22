"
I write and read strings in the Huffman code of HPACK (RFC 7541, appendix B), which gives fewer bits to the characters that are common in headers.

	codec := GRPCHPACKHuffmanCodec default.
	(codec decode: (codec encode: 'www.example.com' asByteArray)) asString
"
Class {
	#name : 'GRPCHPACKHuffmanCodec',
	#superclass : 'Object',
	#instVars : [
		'root'
	],
	#classVars : [
		'Default'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'private' }
GRPCHPACKHuffmanCodec class >> codeLengths [

	^ #(
		13 23 28 28 28 28 28 28 28 24 30 28 28 30 28 28
		28 28 28 28 28 28 30 28 28 28 28 28 28 28 28 28
		6 10 10 12 13 6 8 11 10 10 8 11 8 6 6 6
		5 5 5 6 6 6 6 6 6 6 7 8 15 6 12 10
		13 6 7 7 7 7 7 7 7 7 7 7 7 7 7 7
		7 7 7 7 7 7 7 7 8 7 8 13 19 13 14 6
		15 5 6 5 6 5 6 6 6 5 7 7 6 6 6 5
		6 7 6 5 5 6 7 7 7 7 7 15 11 14 13 28
		20 22 20 20 22 22 22 23 22 23 23 23 23 23 24 23
		24 24 22 23 24 23 23 23 23 21 22 23 22 23 23 24
		22 21 20 22 22 23 23 21 23 22 22 24 21 22 23 23
		21 21 22 21 23 22 23 23 20 22 22 22 23 22 22 23
		26 26 20 19 22 23 22 25 26 26 26 27 27 26 24 25
		19 21 26 27 27 26 27 24 21 21 26 26 28 27 27 27
		20 24 20 21 22 21 21 23 22 22 25 25 24 24 26 23
		26 27 26 26 27 27 27 27 27 28 27 27 27 27 27 26 )
]

{ #category : 'private' }
GRPCHPACKHuffmanCodec class >> codes [

	^ #(
		16r1FF8 16r7FFFD8 16rFFFFFE2 16rFFFFFE3 16rFFFFFE4 16rFFFFFE5 16rFFFFFE6 16rFFFFFE7 16rFFFFFE8 16rFFFFEA 16r3FFFFFFC 16rFFFFFE9 16rFFFFFEA 16r3FFFFFFD 16rFFFFFEB 16rFFFFFEC
		16rFFFFFED 16rFFFFFEE 16rFFFFFEF 16rFFFFFF0 16rFFFFFF1 16rFFFFFF2 16r3FFFFFFE 16rFFFFFF3 16rFFFFFF4 16rFFFFFF5 16rFFFFFF6 16rFFFFFF7 16rFFFFFF8 16rFFFFFF9 16rFFFFFFA 16rFFFFFFB
		16r14 16r3F8 16r3F9 16rFFA 16r1FF9 16r15 16rF8 16r7FA 16r3FA 16r3FB 16rF9 16r7FB 16rFA 16r16 16r17 16r18 16r0 16r1 16r2 16r19 16r1A 16r1B 16r1C 16r1D 16r1E 16r1F 16r5C 16rFB 16r7FFC 16r20 16rFFB 16r3FC
		16r1FFA 16r21 16r5D 16r5E 16r5F 16r60 16r61 16r62 16r63 16r64 16r65 16r66 16r67 16r68 16r69 16r6A 16r6B 16r6C 16r6D 16r6E 16r6F 16r70 16r71 16r72 16rFC 16r73 16rFD 16r1FFB 16r7FFF0 16r1FFC 16r3FFC
		16r22 16r7FFD 16r3 16r23 16r4 16r24 16r5 16r25 16r26 16r27 16r6 16r74 16r75 16r28 16r29 16r2A 16r7 16r2B 16r76 16r2C 16r8 16r9 16r2D 16r77 16r78 16r79 16r7A 16r7B 16r7FFE 16r7FC 16r3FFD 16r1FFD
		16rFFFFFFC 16rFFFE6 16r3FFFD2 16rFFFE7 16rFFFE8 16r3FFFD3 16r3FFFD4 16r3FFFD5 16r7FFFD9 16r3FFFD6 16r7FFFDA 16r7FFFDB 16r7FFFDC 16r7FFFDD 16r7FFFDE 16rFFFFEB 16r7FFFDF 16rFFFFEC 16rFFFFED 16r3FFFD7 16r7FFFE0 16rFFFFEE 16r7FFFE1 16r7FFFE2 16r7FFFE3 16r7FFFE4 16r1FFFDC 16r3FFFD8 16r7FFFE5 16r3FFFD9 16r7FFFE6 16r7FFFE7 16rFFFFEF 16r3FFFDA
		16r1FFFDD 16rFFFE9 16r3FFFDB 16r3FFFDC 16r7FFFE8 16r7FFFE9 16r1FFFDE 16r7FFFEA 16r3FFFDD 16r3FFFDE 16rFFFFF0 16r1FFFDF 16r3FFFDF 16r7FFFEB 16r7FFFEC 16r1FFFE0 16r1FFFE1 16r3FFFE0 16r1FFFE2 16r7FFFED 16r3FFFE1 16r7FFFEE 16r7FFFEF 16rFFFEA 16r3FFFE2 16r3FFFE3 16r3FFFE4 16r7FFFF0 16r3FFFE5 16r3FFFE6 16r7FFFF1 16r3FFFFE0 16r3FFFFE1 16rFFFEB 16r7FFF1 16r3FFFE7
		16r7FFFF2 16r3FFFE8 16r1FFFFEC 16r3FFFFE2 16r3FFFFE3 16r3FFFFE4 16r7FFFFDE 16r7FFFFDF 16r3FFFFE5 16rFFFFF1 16r1FFFFED 16r7FFF2 16r1FFFE3 16r3FFFFE6 16r7FFFFE0 16r7FFFFE1 16r3FFFFE7 16r7FFFFE2 16rFFFFF2 16r1FFFE4 16r1FFFE5 16r3FFFFE8 16r3FFFFE9 16rFFFFFFD 16r7FFFFE3 16r7FFFFE4 16r7FFFFE5 16rFFFEC 16rFFFFF3 16rFFFED 16r1FFFE6 16r3FFFE9 16r1FFFE7 16r1FFFE8 16r7FFFF3 16r3FFFEA
		16r3FFFEB 16r1FFFFEE 16r1FFFFEF 16rFFFFF4 16rFFFFF5 16r3FFFFEA 16r7FFFF4 16r3FFFFEB 16r7FFFFE6 16r3FFFFEC 16r3FFFFED 16r7FFFFE7 16r7FFFFE8 16r7FFFFE9 16r7FFFFEA 16r7FFFFEB 16rFFFFFFE 16r7FFFFEC 16r7FFFFED 16r7FFFFEE 16r7FFFFEF 16r7FFFFF0 16r3FFFFEE )
]

{ #category : 'instance creation' }
GRPCHPACKHuffmanCodec class >> default [

	^ Default ifNil: [ Default := self new ]
]

{ #category : 'class initialization' }
GRPCHPACKHuffmanCodec class >> initialize [
	"Pharo sends this when it loads me. A codec that v0.1.0 left in the image has no tree to decode with."

	Default := nil
]

{ #category : 'private' }
GRPCHPACKHuffmanCodec >> addCodeFor: symbolIndex code: codeInteger bitLength: bitLength [

	| currentNode remainingBits terminalNode shift start count |
	terminalNode := GRPCHPACKHuffmanNode new.
	terminalNode makeTerminalSymbol: symbolIndex bits: bitLength.
	currentNode := root.
	remainingBits := bitLength.
	[ remainingBits > 8 ] whileTrue: [
		| tableIndex nextNode |
		remainingBits := remainingBits - 8.
		tableIndex := (codeInteger bitShift: remainingBits negated) bitAnd: 16rFF.
		nextNode := currentNode childAt: tableIndex.
		nextNode ifNil: [
			nextNode := GRPCHPACKHuffmanNode new.
			nextNode makeInternal.
			currentNode childAt: tableIndex put: nextNode ].
		currentNode := nextNode ].
	shift := 8 - remainingBits.
	start := (codeInteger bitShift: shift) bitAnd: 16rFF.
	count := 1 bitShift: shift.
	0 to: count - 1 do: [ :offset | currentNode childAt: start + offset put: terminalNode ]
]

{ #category : 'private' }
GRPCHPACKHuffmanCodec >> buildTree [

	root := GRPCHPACKHuffmanNode new.
	root makeInternal.
	self class codes withIndexDo: [ :code :index |
		self addCodeFor: index - 1 code: code bitLength: (self class codeLengths at: index) ]
]

{ #category : 'decoding' }
GRPCHPACKHuffmanCodec >> decode: aByteArray [
	"The tree takes eight bits at a step. A code can end inside of them, and what is left starts the next code."

	| bits bitCount node |
	bits := bitCount := 0.
	node := root.
	^ ByteArray streamContents: [ :output |
		  aByteArray do: [ :byte |
			  bits := (bits bitShift: 8) bitOr: byte.
			  bitCount := bitCount + 8.
			  [ bitCount >= 8 ] whileTrue: [
				  node := (node childAt: ((bits bitShift: 8 - bitCount) bitAnd: 255)) ifNil: [ self signalInvalidCode ].
				  node isTerminal
					  ifTrue: [
						  output nextPut: node symbol.
						  bitCount := bitCount - node terminalBits.
						  node := root ]
					  ifFalse: [ bitCount := bitCount - 8 ].
				  bits := bits bitAnd: (1 bitShift: bitCount) - 1 ] ].
		  self
			  decodeLast: bitCount
			  of: bits
			  from: node
			  on: output ]
]

{ #category : 'private' }
GRPCHPACKHuffmanCodec >> decodeLast: countInteger of: bitsInteger from: aNode on: aWriteStream [
	"Fewer than eight bits are left. They hold the end of the last code, short codes, and the padding: the first bits of the end-of-string code, which are all ones."

	| bitCount bits child node |
	bitCount := countInteger.
	bits := bitsInteger.
	node := aNode.
	[
		child := node childAt: ((bits bitShift: 8 - bitCount) bitAnd: 255).
		bitCount > 0 and: [ child isNotNil and: [ child isTerminal and: [ child terminalBits <= bitCount ] ] ] ] whileTrue: [
			aWriteStream nextPut: child symbol.
			bitCount := bitCount - child terminalBits.
			bits := bits bitAnd: (1 bitShift: bitCount) - 1.
			node := root ].
	(node == root and: [ bits = ((1 bitShift: bitCount) - 1) ]) ifFalse: [ self signalInvalidCode ]
]

{ #category : 'encoding' }
GRPCHPACKHuffmanCodec >> encode: aByteArray [

	| current bitCount |
	^ ByteArray streamContents: [ :stream |
		  current := 0.
		  bitCount := 0.
		  aByteArray do: [ :eachByte |
			  | code length |
			  code := self class codes at: eachByte + 1.
			  length := self class codeLengths at: eachByte + 1.
			  current := (current bitShift: length) bitOr: code.
			  bitCount := bitCount + length.
			  [ bitCount >= 8 ] whileTrue: [
				  bitCount := bitCount - 8.
				  stream nextPut: ((current bitShift: bitCount negated) bitAnd: 16rFF) ] ].
		  bitCount > 0 ifTrue: [
			  current := current bitShift: 8 - bitCount.
			  current := current bitOr: (16rFF bitShift: bitCount negated).
			  stream nextPut: (current bitAnd: 16rFF) ] ]
]

{ #category : 'encoding' }
GRPCHPACKHuffmanCodec >> encodedLengthOf: aByteArray [

	| bitLength codeLengths |
	codeLengths := self class codeLengths.
	bitLength := aByteArray inject: 0 into: [ :sum :each | sum + (codeLengths at: each + 1) ].
	^ bitLength + 7 // 8
]

{ #category : 'initialization' }
GRPCHPACKHuffmanCodec >> initialize [

	super initialize.
	self buildTree
]

{ #category : 'private' }
GRPCHPACKHuffmanCodec >> signalInvalidCode [

	GRPCProtocolError signal: 'Invalid Huffman code in an HPACK string'
]
