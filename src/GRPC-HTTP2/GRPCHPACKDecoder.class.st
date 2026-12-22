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

	(aString anySatisfy: [ :eachCharacter | eachCharacter between: $A and: $Z ]) ifTrue: [
		GRPCProtocolError signal: 'HPACK header names must be lowercase in HTTP/2' ]
]

{ #category : 'accessing' }
GRPCHPACKDecoder >> decodeHeaderBlock: aByteArray [
	"Answers associations of a header name with its value, in their order."

	| stream |
	stream := aByteArray readStream.
	decodedFields removeAll.
	[ stream atEnd ] whileFalse: [ self readHeaderFrom: stream ].
	^ decodedFields collect: [ :each | each asAssociation ] as: Array
]

{ #category : 'private' }
GRPCHPACKDecoder >> fieldAtTableIndex: anInteger [
	"The dynamic table comes after the static one, whose first index is 1."

	| staticTable |
	staticTable := GRPCHPACKHeaderField staticTable.
	anInteger = 0 ifTrue: [ GRPCProtocolError signal: 'Invalid HPACK index 0' ].
	^ staticTable at: anInteger ifAbsent: [ dynamicTable fieldAtOffset: anInteger - staticTable size - 1 ]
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
GRPCHPACKDecoder >> readHeaderFrom: aReadStream [
	"The first bits say what follows, and the other bits of that byte start its number (RFC 7541, 6)."

	| firstByte |
	firstByte := aReadStream next.
	firstByte >= 16r80 ifTrue: [ ^ self readIndexedFieldFrom: aReadStream firstByte: firstByte ].
	firstByte >= 16r40 ifTrue: [ ^ self readLiteralKeptInTableFrom: aReadStream firstByte: firstByte ].
	firstByte >= 16r20 ifTrue: [ ^ self readTableSizeUpdateFrom: aReadStream firstByte: firstByte ].
	self addDecodedField: (self readLiteralFrom: aReadStream firstByte: firstByte prefixMask: 16r0F)
]

{ #category : 'private' }
GRPCHPACKDecoder >> readIndexedFieldFrom: aReadStream firstByte: anInteger [

	self addDecodedField: (self fieldAtTableIndex: (self readIntegerFrom: aReadStream firstByte: anInteger prefixMask: 16r7F))
]

{ #category : 'private' }
GRPCHPACKDecoder >> readIntegerFrom: aReadStream firstByte: firstByte prefixMask: prefixMask [

	| prefix result shift nextByte |
	prefix := firstByte bitAnd: prefixMask.
	prefix < prefixMask ifTrue: [ ^ prefix ].
	result := prefixMask.
	shift := 0.
	[
		aReadStream atEnd ifTrue: [ GRPCProtocolError signal: 'Truncated HPACK integer' ].
		nextByte := aReadStream next.
		nextByte >= 16r80 ] whileTrue: [
			result := result + ((nextByte bitAnd: 16r7F) bitShift: shift).
			shift := shift + 7.
			shift >= 28 ifTrue: [ GRPCProtocolError signal: 'HPACK integer overflow' ] ].
	^ result + (nextByte bitShift: shift)
]

{ #category : 'private' }
GRPCHPACKDecoder >> readLiteralFrom: aReadStream firstByte: firstByte prefixMask: prefixMask [

	| index |
	index := self readIntegerFrom: aReadStream firstByte: firstByte prefixMask: prefixMask.
	^ GRPCHPACKHeaderField
		  name: (index = 0
			   ifTrue: [ self readNewNameFrom: aReadStream ]
			   ifFalse: [ (self fieldAtTableIndex: index) name ])
		  value: (self readStringFrom: aReadStream)
]

{ #category : 'private' }
GRPCHPACKDecoder >> readLiteralKeptInTableFrom: aReadStream firstByte: anInteger [

	| field |
	field := self readLiteralFrom: aReadStream firstByte: anInteger prefixMask: 16r3F.
	dynamicTable insert: field.
	self addDecodedField: field
]

{ #category : 'private' }
GRPCHPACKDecoder >> readNewNameFrom: aReadStream [

	| name |
	name := self readStringFrom: aReadStream.
	self checkLowercaseName: name.
	^ name
]

{ #category : 'private' }
GRPCHPACKDecoder >> readStringFrom: aReadStream [

	| bytes firstByte length |
	aReadStream atEnd ifTrue: [ GRPCProtocolError signal: 'Missing HPACK string length' ].
	firstByte := aReadStream next.
	length := self readIntegerFrom: aReadStream firstByte: firstByte prefixMask: 16r7F.
	bytes := aReadStream next: length.
	bytes size = length ifFalse: [ GRPCProtocolError signal: 'Truncated HPACK string bytes' ].
	firstByte >= 16r80 ifTrue: [ bytes := GRPCHPACKHuffmanCodec default decode: bytes ].
	^ bytes asString
]

{ #category : 'private' }
GRPCHPACKDecoder >> readTableSizeUpdateFrom: aReadStream firstByte: anInteger [

	| size |
	decodedFields ifNotEmpty: [ GRPCProtocolError signal: 'HPACK dynamic table size update after the start of a header block' ].
	size := self readIntegerFrom: aReadStream firstByte: anInteger prefixMask: 16r1F.
	size > headerTableSizeSetting ifTrue: [ GRPCProtocolError signal: 'Invalid HPACK dynamic table size update' ].
	dynamicTable maxByteCount: size
]
