"
I keep bytes until someone takes them, in the order in which they came. I use one array, however small the pieces are.

	queue := GRPCByteQueue new.
	queue nextPutAll: #[ 1 2 3 4 ].
	queue next: 3. ""#[ 1 2 3 ]""
	queue size ""1""

My array grows to hold what I am given and never shrinks. The one who fills me sets the bound.
"
Class {
	#name : 'GRPCByteQueue',
	#superclass : 'Object',
	#instVars : [
		'bytes',
		'start',
		'size'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'initialization' }
GRPCByteQueue >> initialize [

	super initialize.
	bytes := ByteArray new: 1024.
	start := 1.
	size := 0
]

{ #category : 'testing' }
GRPCByteQueue >> isEmpty [

	^ size = 0
]

{ #category : 'private' }
GRPCByteQueue >> makeRoomFor: anInteger [
	"Moves the bytes to the front, in a larger array when this one is too small."

	| target |
	target := size + anInteger > bytes size
		          ifTrue: [ ByteArray new: (size + anInteger max: bytes size * 2) ]
		          ifFalse: [ bytes ].
	target
		replaceFrom: 1
		to: size
		with: bytes
		startingAt: start.
	bytes := target.
	start := 1
]

{ #category : 'accessing' }
GRPCByteQueue >> next: anInteger [
	"Takes this many bytes, or all there are when there are fewer."

	| count taken |
	count := anInteger min: size.
	taken := bytes copyFrom: start to: start + count - 1.
	start := start + count.
	size := size - count.
	size = 0 ifTrue: [ start := 1 ].
	^ taken
]

{ #category : 'accessing' }
GRPCByteQueue >> next: count into: aByteArray startingAt: anInteger [
	"Send me only when I have so many bytes."

	aByteArray
		replaceFrom: anInteger
		to: anInteger + count - 1
		with: (self next: count)
		startingAt: 1
]

{ #category : 'accessing' }
GRPCByteQueue >> nextPutAll: aByteArray [

	start + size + aByteArray size - 1 > bytes size ifTrue: [ self makeRoomFor: aByteArray size ].
	bytes
		replaceFrom: start + size
		to: start + size + aByteArray size - 1
		with: aByteArray
		startingAt: 1.
	size := size + aByteArray size
]

{ #category : 'removing' }
GRPCByteQueue >> removeAll [

	start := 1.
	size := 0
]

{ #category : 'accessing' }
GRPCByteQueue >> size [

	^ size
]
