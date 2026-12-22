"
I am a step in the tree that GRPCHPACKHuffmanCodec decodes with. An internal node has a child for each value of the next eight bits. A terminal node has a symbol, and the number of those bits that belong to it.

	node := GRPCHPACKHuffmanNode new.
	node makeTerminalSymbol: 97 bits: 5
"
Class {
	#name : 'GRPCHPACKHuffmanNode',
	#superclass : 'Object',
	#instVars : [
		'children',
		'symbol',
		'terminalBits'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'accessing' }
GRPCHPACKHuffmanNode >> childAt: anInteger [

	^ children at: anInteger + 1
]

{ #category : 'accessing' }
GRPCHPACKHuffmanNode >> childAt: anInteger put: aNode [

	children at: anInteger + 1 put: aNode
]

{ #category : 'testing' }
GRPCHPACKHuffmanNode >> isTerminal [

	^ children isNil
]

{ #category : 'initialization' }
GRPCHPACKHuffmanNode >> makeInternal [

	children := Array new: 256.
	symbol := nil.
	terminalBits := 0
]

{ #category : 'initialization' }
GRPCHPACKHuffmanNode >> makeTerminalSymbol: anInteger bits: bitCount [

	children := nil.
	symbol := anInteger.
	terminalBits := bitCount bitAnd: 7.
	terminalBits = 0 ifTrue: [ terminalBits := 8 ]
]

{ #category : 'accessing' }
GRPCHPACKHuffmanNode >> symbol [

	^ symbol
]

{ #category : 'accessing' }
GRPCHPACKHuffmanNode >> terminalBits [

	^ terminalBits
]
