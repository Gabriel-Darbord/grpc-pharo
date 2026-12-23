"
I check that bytes come out as they went in, whatever the pieces.
"
Class {
	#name : 'GRPCByteQueueTest',
	#superclass : 'TestCase',
	#instVars : [
		'queue'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'running' }
GRPCByteQueueTest >> setUp [

	super setUp.
	queue := GRPCByteQueue new
]

{ #category : 'tests' }
GRPCByteQueueTest >> testGivesWhatThereIs [

	self assertEmpty: queue.
	self assert: (queue next: 3) equals: #[  ].
	queue nextPutAll: #[ 1 2 3 ].
	self assert: (queue next: 0) equals: #[  ].
	self assert: (queue next: 2) equals: #[ 1 2 ].
	self assert: (queue next: 5) equals: #[ 3 ].
	self assertEmpty: queue
]

{ #category : 'tests' }
GRPCByteQueueTest >> testKeepsTheOrderWhileItGrows [
	"The pieces that go in and those that come out have other sizes."

	| given taken next |
	given := ByteArray new writeStream.
	taken := ByteArray new writeStream.
	next := 0.
	1 to: 300 do: [ :size |
			| piece |
			piece := (1 to: size) collect: [ :each | next := next + 1 \\ 256 ] as: ByteArray.
			given nextPutAll: piece.
			queue nextPutAll: piece.
			taken nextPutAll: (queue next: size * 7 \\ 211).
			self assert: queue size equals: given position - taken position ].
	taken nextPutAll: (queue next: queue size).
	self assert: taken contents equals: given contents
]

{ #category : 'tests' }
GRPCByteQueueTest >> testRemoveAll [

	queue
		nextPutAll: #[ 1 2 ];
		removeAll;
		nextPutAll: #[ 3 ].
	self assert: (queue next: 5) equals: #[ 3 ]
]

{ #category : 'tests' }
GRPCByteQueueTest >> testUsesItsRoomAgain [
	"As many bytes go through it as one likes. It only has room for what waits."

	queue nextPutAll: (ByteArray new: 1000).
	500 timesRepeat: [
			queue nextPutAll: (ByteArray new: 1000).
			queue next: 1000 ].
	self assert: queue size equals: 1000.
	self assert: (queue instVarNamed: 'bytes') size <= 4096
]
