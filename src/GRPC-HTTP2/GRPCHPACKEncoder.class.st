"
I write the header blocks of one HTTP/2 connection, compressed with HPACK (RFC 7541). I keep the headers I have written in a table, so a header that comes again takes one byte.

	encoder := GRPCHPACKEncoder new.
	block := encoder encodeHeaderBlock: { ':method' -> 'POST'. 'x-tenant' -> 'blue' }.
	GRPCHPACKDecoder new decodeHeaderBlock: block
"
Class {
	#name : 'GRPCHPACKEncoder',
	#superclass : 'Object',
	#instVars : [
		'dynamicTable',
		'useHuffmanCompression',
		'smallestNewTableSize'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'constants' }
GRPCHPACKEncoder class >> defaultTableSize [

	^ 4096
]

{ #category : 'private' }
GRPCHPACKEncoder >> bytesForString: aString [

	^ aString asByteArray
]

{ #category : 'private' }
GRPCHPACKEncoder >> dynamicExactIndexFor: aGRPCHPACKHeaderField [

	| index |
	index := dynamicTable exactIndexOf: aGRPCHPACKHeaderField.
	index ifNil: [ ^ nil ].
	^ GRPCHPACKHeaderField staticTable size + index
]

{ #category : 'private' }
GRPCHPACKEncoder >> dynamicNameIndexFor: aNameString [

	| index |
	index := dynamicTable nameIndexOf: aNameString.
	index ifNil: [ ^ nil ].
	^ GRPCHPACKHeaderField staticTable size + index
]

{ #category : 'accessing' }
GRPCHPACKEncoder >> encodeHeaderBlock: associations [

	^ ByteArray streamContents: [ :stream |
		self writeTableSizeUpdatesOn: stream.
		associations do: [ :eachAssociation |
			self writeAssociation: eachAssociation on: stream ] ]
]

{ #category : 'accessing' }
GRPCHPACKEncoder >> headerTableSizeSetting: anInteger [
	"The peer allows a dynamic table of this size. I use no more than the default. The next header block tells the peer when my size changes (RFC 7541, 4.2)."

	| size |
	size := anInteger min: self class defaultTableSize.
	size = dynamicTable maxByteCount ifTrue: [ ^ self ].
	smallestNewTableSize := smallestNewTableSize
		                        ifNil: [ size ]
		                        ifNotNil: [ :smallest | smallest min: size ].
	dynamicTable maxByteCount: size
]

{ #category : 'initialization' }
GRPCHPACKEncoder >> initialize [

	super initialize.
	dynamicTable := GRPCHPACKDynamicTable new.
	useHuffmanCompression := false
]

{ #category : 'private' }
GRPCHPACKEncoder >> staticExactIndexFor: aGRPCHPACKHeaderField [

	GRPCHPACKHeaderField staticTable withIndexDo: [ :eachField :index |
		eachField = aGRPCHPACKHeaderField ifTrue: [ ^ index ] ].
	^ nil
]

{ #category : 'private' }
GRPCHPACKEncoder >> staticNameIndexFor: aNameString [

	^ GRPCHPACKHeaderField nameToFirstIndex at: aNameString ifAbsent: [ nil ]
]

{ #category : 'accessing' }
GRPCHPACKEncoder >> useHuffmanCompression: aBoolean [

	useHuffmanCompression := aBoolean
]

{ #category : 'private' }
GRPCHPACKEncoder >> writeAssociation: anAssociation on: aWriteStream [

	| exactIndex field name nameIndex |
	name := self octetsOf: anAssociation key asString asLowercase.
	field := GRPCHPACKHeaderField name: name value: (self octetsOf: anAssociation value asString).
	exactIndex := self staticExactIndexFor: field.
	exactIndex ifNil: [ exactIndex := self dynamicExactIndexFor: field ].
	exactIndex ifNotNil: [
		self writeInteger: exactIndex prefixMask: 16r7F bits: 16r80 on: aWriteStream.
		^ self ].
	nameIndex := self staticNameIndexFor: name.
	nameIndex ifNil: [ nameIndex := self dynamicNameIndexFor: name ].
	((name beginsWith: ':') and: [ name ~= ':authority' ])
		ifTrue: [ ^ self
				writeLiteralWithoutIndexing: field
				nameIndex: nameIndex
				on: aWriteStream ].
	self writeLiteralWithIndexing: field nameIndex: nameIndex on: aWriteStream.
	dynamicTable insert: field
]

{ #category : 'private' }
GRPCHPACKEncoder >> writeInteger: anInteger prefixMask: prefixMask bits: bits on: aWriteStream [

	anInteger < prefixMask ifTrue: [
		aWriteStream nextPut: bits + anInteger.
		^ self ].
	aWriteStream nextPut: bits + prefixMask.
	self writeVariableLengthInteger: anInteger - prefixMask on: aWriteStream
]

{ #category : 'private' }
GRPCHPACKEncoder >> writeLiteralWithIndexing: aGRPCHPACKHeaderField nameIndex: nameIndexOrNil on: aWriteStream [

	nameIndexOrNil
		ifNil: [
			aWriteStream nextPut: 16r40.
			self writeString: aGRPCHPACKHeaderField name on: aWriteStream ]
		ifNotNil: [
			self
				writeInteger: nameIndexOrNil
				prefixMask: 16r3F
				bits: 16r40
				on: aWriteStream ].
	self writeString: aGRPCHPACKHeaderField value on: aWriteStream
]

{ #category : 'private' }
GRPCHPACKEncoder >> writeLiteralWithoutIndexing: aGRPCHPACKHeaderField nameIndex: nameIndexOrNil on: aWriteStream [

	nameIndexOrNil
		ifNil: [
			aWriteStream nextPut: 0.
			self writeString: aGRPCHPACKHeaderField name on: aWriteStream ]
		ifNotNil: [
			self
				writeInteger: nameIndexOrNil
				prefixMask: 16r0F
				bits: 0
				on: aWriteStream ].
	self writeString: aGRPCHPACKHeaderField value on: aWriteStream
]

{ #category : 'private' }
GRPCHPACKEncoder >> writeString: aString on: aWriteStream [

	| bytes encodedBytes |
	bytes := self bytesForString: aString.
	(useHuffmanCompression and: [
		(GRPCHPACKHuffmanCodec default encodedLengthOf: bytes) < bytes size ])
		ifTrue: [
			encodedBytes := GRPCHPACKHuffmanCodec default encode: bytes.
			self writeInteger: encodedBytes size prefixMask: 16r7F bits: 16r80 on: aWriteStream.
			aWriteStream nextPutAll: encodedBytes.
			^ self ].
	self writeInteger: bytes size prefixMask: 16r7F bits: 0 on: aWriteStream.
	aWriteStream nextPutAll: bytes
]

{ #category : 'private' }
GRPCHPACKEncoder >> writeVariableLengthInteger: anInteger on: aWriteStream [

	| value |
	value := anInteger.
	[ value >= 16r80 ] whileTrue: [
		aWriteStream nextPut: ((value bitAnd: 16r7F) bitOr: 16r80).
		value := value bitShift: -7 ].
	aWriteStream nextPut: value
]

{ #category : 'private' }
GRPCHPACKEncoder >> octetsOf: aString [
	"One byte in each character, for sizes are counted in bytes."

	^ aString utf8Encoded asString
]

{ #category : 'private' }
GRPCHPACKEncoder >> writeTableSizeUpdatesOn: aWriteStream [
	"The smallest size since the last block comes first, for the peer has to drop the entries it does not hold."

	smallestNewTableSize ifNil: [ ^ self ].
	smallestNewTableSize < dynamicTable maxByteCount ifTrue: [
		self writeInteger: smallestNewTableSize prefixMask: 16r1F bits: 16r20 on: aWriteStream ].
	self writeInteger: dynamicTable maxByteCount prefixMask: 16r1F bits: 16r20 on: aWriteStream.
	smallestNewTableSize := nil
]
