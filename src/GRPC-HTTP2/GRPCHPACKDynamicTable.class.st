"
I am the table of recent headers that both sides of a connection keep, the newest first. When a new header does not fit, the oldest ones leave.

	table := GRPCHPACKDynamicTable new.
	table insert: (GRPCHPACKHeaderField name: 'x-tenant' value: 'blue').
	table nameIndexOf: 'x-tenant'

My size is counted in bytes as RFC 7541 says, 4.1.
"
Class {
	#name : 'GRPCHPACKDynamicTable',
	#superclass : 'Object',
	#instVars : [
		'entries',
		'maxByteCount',
		'byteCount'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'initialization' }
GRPCHPACKDynamicTable >> clear [

	entries removeAll.
	byteCount := 0
]

{ #category : 'accessing' }
GRPCHPACKDynamicTable >> exactIndexOf: aGRPCHPACKHeaderField [

	entries withIndexDo: [ :eachEntry :index |
		eachEntry = aGRPCHPACKHeaderField ifTrue: [ ^ index ] ].
	^ nil
]

{ #category : 'accessing' }
GRPCHPACKDynamicTable >> fieldAtOffset: anInteger [

	^ entries at: anInteger + 1 ifAbsent: [
		GRPCProtocolError signal: 'Invalid HPACK dynamic table index' ]
]

{ #category : 'initialization' }
GRPCHPACKDynamicTable >> initialize [

	super initialize.
	entries := OrderedCollection new.
	maxByteCount := 4096.
	byteCount := 0
]

{ #category : 'adding' }
GRPCHPACKDynamicTable >> insert: aGRPCHPACKHeaderField [

	| delta |
	delta := aGRPCHPACKHeaderField hpackSize.
	delta > self maxByteCount ifTrue: [
		self clear.
		^ self ].
	entries addFirst: aGRPCHPACKHeaderField.
	byteCount := byteCount + delta.
	self trimToSize
]

{ #category : 'accessing' }
GRPCHPACKDynamicTable >> maxByteCount [

	^ maxByteCount
]

{ #category : 'accessing' }
GRPCHPACKDynamicTable >> maxByteCount: anInteger [

	maxByteCount := anInteger.
	self trimToSize
]

{ #category : 'accessing' }
GRPCHPACKDynamicTable >> nameIndexOf: aNameString [

	entries withIndexDo: [ :eachEntry :index |
		eachEntry name = aNameString ifTrue: [ ^ index ] ].
	^ nil
]

{ #category : 'private' }
GRPCHPACKDynamicTable >> trimToSize [

	[ byteCount > self maxByteCount and: [ entries isNotEmpty ] ] whileTrue: [
		| removed |
		removed := entries removeLast.
		byteCount := byteCount - removed hpackSize ]
]
