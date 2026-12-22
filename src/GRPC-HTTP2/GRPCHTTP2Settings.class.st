"
I am the values of a SETTINGS frame, by their numbers in RFC 9113, 6.5.2. Those this library follows are 1, the size of the header table, 4, the initial window of a stream, and 5, the size of the largest frame.

	settings := GRPCHTTP2Settings new.
	settings at: 4 put: 65535.
	settings at: 4 ifPresent: [ :size | size ]

A frame can give a setting several times. Each value takes effect, one after the other (RFC 9113, 6.5.3), so I keep them all in their order:

	settings := GRPCHTTP2Settings withAssociations: { 1 -> 0. 1 -> 4096 }.
	settings entriesDo: [ :number :value | value ]
"
Class {
	#name : 'GRPCHTTP2Settings',
	#superclass : 'Object',
	#instVars : [
		'entries'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2Settings class >> withAssociation: anAssociation [

	^ self new
		  at: anAssociation key put: anAssociation value;
		  yourself
]

{ #category : 'instance creation' }
GRPCHTTP2Settings class >> withAssociations: aCollection [
	"The numbers of the settings with their values. A number can come several times."

	^ self new setAssociations: aCollection
]

{ #category : 'accessing' }
GRPCHTTP2Settings >> at: anInteger ifAbsent: aBlock [
	"Answers the last value, the one that counts in the end."

	entries reverseDo: [ :each | each key = anInteger ifTrue: [ ^ each value ] ].
	^ aBlock value
]

{ #category : 'accessing' }
GRPCHTTP2Settings >> at: anInteger ifPresent: aBlock [

	aBlock value: (self at: anInteger ifAbsent: [ ^ self ])
]

{ #category : 'accessing' }
GRPCHTTP2Settings >> at: anInteger put: aValue [
	"Replaces the values the setting already has."

	entries removeAllSuchThat: [ :each | each key = anInteger ].
	entries add: anInteger -> aValue
]

{ #category : 'enumerating' }
GRPCHTTP2Settings >> entriesDo: aBlock [
	"In their order. The block takes the number of a setting and a value."

	entries do: [ :each | aBlock value: each key value: each value ]
]

{ #category : 'accessing' }
GRPCHTTP2Settings >> headerTableSize [

	^ self at: 1 ifAbsent: [ nil ]
]

{ #category : 'initialization' }
GRPCHTTP2Settings >> initialize [

	super initialize.
	entries := OrderedCollection new
]

{ #category : 'initialization' }
GRPCHTTP2Settings >> setAssociations: aCollection [

	entries := aCollection asOrderedCollection
]

{ #category : 'accessing' }
GRPCHTTP2Settings >> size [

	^ entries size
]
