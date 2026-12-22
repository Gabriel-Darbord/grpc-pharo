"
I am a list of keys with values that goes with a request or a response, like the headers of HTTP. A key can be there more than once.

	metadata := GRPCMetadata new.
	metadata addKey: 'x-tenant' value: 'blue'.
	metadata addKey: 'x-trace-bin' value: #[ 1 2 3 ].
	metadata valueAt: 'x-tenant' ifAbsent: [ nil ]

A key is in lowercase. The value of a key that ends in -bin is a ByteArray, any other is printable ASCII.
"
Class {
	#name : 'GRPCMetadata',
	#superclass : 'Object',
	#instVars : [
		'entries'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'instance creation' }
GRPCMetadata class >> fromHttpHeaderAssociations: associations [

	| metadata |
	metadata := self new.
	associations do: [ :each |
		metadata addHttpHeaderName: each key value: each value ].
	^ metadata
]

{ #category : 'adding' }
GRPCMetadata >> addEntry: aGRPCMetadataEntry [

	entries add: aGRPCMetadataEntry
]

{ #category : 'adding' }
GRPCMetadata >> addHttpHeaderName: aKeyString value: aValue [

	| normalizedKey |
	normalizedKey := self normalizedKey: aKeyString.
	(normalizedKey endsWith: '-bin')
		ifTrue: [
			(self splitBinaryHeaderValue: aValue) do: [ :eachValue |
				self
					addEntry:
					(GRPCMetadataEntry key: normalizedKey value: (self decodeBinaryHeaderValue: eachValue)) ].
			^ self ].
	self addEntry: (GRPCMetadataEntry key: normalizedKey value: aValue asString)
]

{ #category : 'adding' }
GRPCMetadata >> addKey: aKeyString value: aValue [

	| normalizedKey originalKey |
	originalKey := aKeyString asString.
	self validateOutgoingKey: originalKey.
	normalizedKey := self normalizedKey: originalKey.
	self validateOutgoingValue: aValue forKey: normalizedKey.
	self addEntry: (GRPCMetadataEntry key: normalizedKey value: aValue)
]

{ #category : 'accessing' }
GRPCMetadata >> allValuesAt: aKeyString [

	| normalizedKey |
	normalizedKey := self normalizedKey: aKeyString.
	^ (entries
		select: [ :each | each key = normalizedKey ]
		thenCollect: [ :each | each value ]) asArray
]

{ #category : 'private' }
GRPCMetadata >> base64Decoder [

	^ ZnBase64Encoder new
		beLenient;
		yourself
]

{ #category : 'private' }
GRPCMetadata >> decodeBinaryHeaderValue: aString [

	^ self base64Decoder decode: aString
]

{ #category : 'accessing' }
GRPCMetadata >> entries [

	^ entries asArray
]

{ #category : 'accessing' }
GRPCMetadata >> httpHeaderAssociations [

	^ OrderedCollection streamContents: [ :stream |
		entries do: [ :eachEntry |
			eachEntry httpHeaderValues do: [ :eachValue |
				stream nextPut: eachEntry key -> eachValue ] ] ]
]

{ #category : 'initialization' }
GRPCMetadata >> initialize [

	super initialize.
	entries := OrderedCollection new
]

{ #category : 'testing' }
GRPCMetadata >> isEmpty [

	^ entries isEmpty
]

{ #category : 'accessing' }
GRPCMetadata >> mergedWith: anotherGRPCMetadata [

	| merged |
	merged := self class new.
	self entries do: [ :each | merged addEntry: each ].
	anotherGRPCMetadata entries do: [ :each | merged addEntry: each ].
	^ merged
]

{ #category : 'private' }
GRPCMetadata >> normalizedKey: aString [

	^ aString asString asLowercase
]

{ #category : 'accessing' }
GRPCMetadata >> size [

	^ entries size
]

{ #category : 'private' }
GRPCMetadata >> splitBinaryHeaderValue: aValue [

	^ (aValue asString findTokens: ',') collect: [ :each | each trimBoth ]
]

{ #category : 'private' }
GRPCMetadata >> validateAsciiHeaderValue: aString [

	aString isEmpty ifTrue: [
		GRPCProtocolError signal: 'gRPC ASCII metadata values must not be empty' ].
	(aString allSatisfy: [ :eachCharacter |
		 eachCharacter asciiValue between: 32 and: 126 ])
		ifFalse: [
			GRPCProtocolError
				signal: 'gRPC ASCII metadata values must be printable ASCII' ]
]

{ #category : 'private' }
GRPCMetadata >> validateOutgoingKey: aString [

	aString isEmpty ifTrue: [
		GRPCProtocolError signal: 'gRPC metadata keys must not be empty' ].
	(aString allSatisfy: [ :eachCharacter |
		 (eachCharacter between: $a and: $z)
			 or: [
				 (eachCharacter between: $0 and: $9)
					 or: [ '_-.' includes: eachCharacter ] ] ])
		ifFalse: [
			GRPCProtocolError
				signal:
				'gRPC metadata keys must contain only lowercase ASCII letters, digits, underscore, dash, or dot' ]
]

{ #category : 'private' }
GRPCMetadata >> validateOutgoingValue: aValue forKey: aKeyString [

	(aKeyString endsWith: '-bin')
		ifTrue: [
			(aValue isKindOf: ByteArray)
				ifFalse: [
					GRPCProtocolError
						signal:
						'gRPC binary metadata values must be ByteArrays for keys ending in -bin' ].
			^ self ].
	(aValue isString or: [ aValue isSymbol ]) ifFalse: [
		GRPCProtocolError
			signal: 'gRPC ASCII metadata values must be Strings or Symbols' ].
	self validateAsciiHeaderValue: aValue asString
]

{ #category : 'accessing' }
GRPCMetadata >> valueAt: aKeyString ifAbsent: aBlock [

	| normalizedKey match |
	normalizedKey := self normalizedKey: aKeyString.
	match := entries
		detect: [ :each | each key = normalizedKey ]
		ifNone: [ ^ aBlock value ].
	^ match value
]
