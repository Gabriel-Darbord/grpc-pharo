"
I read the header blocks of one HTTP/2 connection, which are compressed with HPACK (RFC 7541). A block refers to those before it, so I must read all of them, in their order.

	decoder := GRPCHPACKDecoder new.
	decoder decodeHeaderBlock: #[ 16r88 ] ""an Array with ':status' -> '200'""
"
Class {
	#name : 'GRPCHPACKDecoder',
	#superclass : 'Object',
	#instVars : [
		'headerTableSizeSetting',
		'dynamicTable',
		'decodedFields'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'private' }
GRPCHPACKDecoder >> addDecodedField: aGRPCHPACKHeaderField [

	decodedFields add: aGRPCHPACKHeaderField
]

{ #category : 'private' }
GRPCHPACKDecoder >> checkLowercaseName: aString [

	(aString anySatisfy: [ :eachCharacter | eachCharacter between: $A and: $Z ])
		ifTrue: [
			GRPCProtocolError
				signal: 'HPACK header names must be lowercase in HTTP/2' ]
]

{ #category : 'accessing' }
GRPCHPACKDecoder >> decodeHeaderBlock: aByteArray [

	| stream |
	stream := aByteArray readStream.
	decodedFields removeAll.
	[ stream atEnd ] whileFalse: [
		self readHeaderFrom: stream ].
	^ (decodedFields collect: [ :each | each asAssociation ]) asArray
]

{ #category : 'private' }
GRPCHPACKDecoder >> fieldAtStaticIndex: anInteger [

	^ GRPCHPACKHeaderField staticTable at: anInteger ifAbsent: [
		GRPCProtocolError signal: 'Invalid HPACK static index' ]
]

{ #category : 'private' }
GRPCHPACKDecoder >> fieldAtTableIndex: anInteger [

	anInteger <= GRPCHPACKHeaderField staticTable size
		ifTrue: [ ^ self fieldAtStaticIndex: anInteger ].
	^ dynamicTable
		fieldAtOffset: anInteger - GRPCHPACKHeaderField staticTable size - 1
]

{ #category : 'accessing' }
GRPCHPACKDecoder >> headerTableSizeSetting: anInteger [
	"The largest dynamic table I allow. The peer says which size it uses at the start of a header block."

	headerTableSizeSetting := anInteger
]

{ #category : 'initialization' }
GRPCHPACKDecoder >> initialize [

	super initialize.
	dynamicTable := GRPCHPACKDynamicTable new.
	decodedFields := OrderedCollection new.
	headerTableSizeSetting := 4096
]

{ #category : 'private' }
GRPCHPACKDecoder >> readFieldNameAtIndex: anInteger [

	^ (self fieldAtTableIndex: anInteger) name
]

{ #category : 'private' }
GRPCHPACKDecoder >> readHeaderFrom: aReadStream [

	| firstByte index |
	firstByte := aReadStream next.
	firstByte = 16r80 ifTrue: [
		GRPCProtocolError signal: 'Invalid HPACK index 0' ].
	(firstByte bitAnd: 16r80) = 16r80 ifTrue: [
		index := self readIntegerFrom: aReadStream firstByte: firstByte prefixMask: 16r7F.
		self addDecodedField: (self fieldAtTableIndex: index).
		^ self ].
	firstByte = 16r40 ifTrue: [ ^ self readLiteralWithIndexingNewNameFrom: aReadStream ].
	(firstByte bitAnd: 16r40) = 16r40 ifTrue: [
		index := self readIntegerFrom: aReadStream firstByte: firstByte prefixMask: 16r3F.
		^ self readLiteralWithIndexingNameIndex: index from: aReadStream ].
	(firstByte bitAnd: 16r20) = 16r20 ifTrue: [
		decodedFields isEmpty ifFalse: [
			GRPCProtocolError signal: 'HPACK dynamic table size update after the start of a header block' ].
		index := self readIntegerFrom: aReadStream firstByte: firstByte prefixMask: 16r1F.
		(index between: 0 and: headerTableSizeSetting)
			ifFalse: [ GRPCProtocolError signal: 'Invalid HPACK dynamic table size update' ].
		dynamicTable maxByteCount: index.
		^ self ].
	(firstByte = 16r10 or: [ firstByte = 0 ])
		ifTrue: [ ^ self readLiteralWithoutIndexingNewNameFrom: aReadStream ].
	index := self readIntegerFrom: aReadStream firstByte: firstByte prefixMask: 16r0F.
	self readLiteralWithoutIndexingNameIndex: index from: aReadStream
]

{ #category : 'private' }
GRPCHPACKDecoder >> readIntegerFrom: aReadStream firstByte: firstByte prefixMask: prefixMask [

	| prefix result shift nextByte |
	prefix := firstByte bitAnd: prefixMask.
	prefix < prefixMask ifTrue: [ ^ prefix ].
	result := prefixMask.
	shift := 0.
	[
		aReadStream atEnd ifTrue: [
			GRPCProtocolError signal: 'Truncated HPACK integer' ].
		nextByte := aReadStream next.
		(nextByte bitAnd: 16r80) = 16r80 ]
		whileTrue: [
			result := result + ((nextByte bitAnd: 16r7F) bitShift: shift).
			shift := shift + 7.
			shift >= 28 ifTrue: [
				GRPCProtocolError signal: 'HPACK integer overflow' ] ].
	^ result + (nextByte bitShift: shift)
]

{ #category : 'private' }
GRPCHPACKDecoder >> readLiteralWithoutIndexingNameIndex: anInteger from: aReadStream [

	| field |
	field := GRPCHPACKHeaderField
		name: (self readFieldNameAtIndex: anInteger)
		value: (self readStringFrom: aReadStream).
	self addDecodedField: field
]

{ #category : 'private' }
GRPCHPACKDecoder >> readLiteralWithoutIndexingNewNameFrom: aReadStream [

	| name field |
	name := self readStringFrom: aReadStream.
	self checkLowercaseName: name.
	field := GRPCHPACKHeaderField name: name value: (self readStringFrom: aReadStream).
	self addDecodedField: field
]

{ #category : 'private' }
GRPCHPACKDecoder >> readLiteralWithIndexingNameIndex: anInteger from: aReadStream [

	| field |
	field := GRPCHPACKHeaderField
		name: (self readFieldNameAtIndex: anInteger)
		value: (self readStringFrom: aReadStream).
	dynamicTable insert: field.
	self addDecodedField: field
]

{ #category : 'private' }
GRPCHPACKDecoder >> readLiteralWithIndexingNewNameFrom: aReadStream [

	| name field |
	name := self readStringFrom: aReadStream.
	self checkLowercaseName: name.
	field := GRPCHPACKHeaderField name: name value: (self readStringFrom: aReadStream).
	dynamicTable insert: field.
	self addDecodedField: field
]

{ #category : 'private' }
GRPCHPACKDecoder >> readStringFrom: aReadStream [

	| bytes firstByte huffman length |
	aReadStream atEnd ifTrue: [
		GRPCProtocolError signal: 'Missing HPACK string length' ].
	firstByte := aReadStream next.
	huffman := (firstByte bitAnd: 16r80) = 16r80.
	length := self readIntegerFrom: aReadStream firstByte: firstByte prefixMask: 16r7F.
	bytes := aReadStream next: length.
	bytes size = length ifFalse: [
		GRPCProtocolError signal: 'Truncated HPACK string bytes' ].
	huffman ifTrue: [ bytes := GRPCHPACKHuffmanCodec default decode: bytes ].
	^ bytes asString
]
