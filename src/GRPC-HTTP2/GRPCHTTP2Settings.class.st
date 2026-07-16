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

{ #category : 'accessing' }
GRPCHTTP2Settings >> at: anInteger ifAbsent: aBlock [

	^ entries at: anInteger ifAbsent: aBlock
]

{ #category : 'accessing' }
GRPCHTTP2Settings >> at: anInteger ifPresent: aBlock [

	entries at: anInteger ifPresent: aBlock
]

{ #category : 'accessing' }
GRPCHTTP2Settings >> at: anInteger put: aValue [

	entries at: anInteger put: aValue
]

{ #category : 'enumerating' }
GRPCHTTP2Settings >> entriesDo: aBlock [

	entries keysAndValuesDo: aBlock
]

{ #category : 'accessing' }
GRPCHTTP2Settings >> headerTableSize [

	^ self at: 1 ifAbsent: [ nil ]
]

{ #category : 'initialization' }
GRPCHTTP2Settings >> initialize [

	super initialize.
	entries := Dictionary new
]

{ #category : 'accessing' }
GRPCHTTP2Settings >> size [

	^ entries size
]
