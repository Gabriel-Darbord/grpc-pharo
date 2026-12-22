"
I stand between the connection under test and its socket stream, pass every byte on unchanged, and remember what went by, in the order the client wrote and read it.

While the call runs I only keep the bytes, so as not to slow the client down between two writes; #frames cuts them into frames afterwards.

Asked to #holdWrites, I pass on what the client writes in one piece, when it flushes. The bytes and their order stay the same; only the pieces TCP is given differ, which no HTTP/2 peer may depend on.

A frame is received, for me, when the client has read it: what the server sent and the client left in the socket is not mine to see.
"
Class {
	#name : 'GRPCInteropWire',
	#superclass : 'Object',
	#instVars : [
		'socketStream',
		'chunks',
		'heldBytes'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropWire class >> on: aSocketStream [

	^ self new setSocketStream: aSocketStream
]

{ #category : 'testing' }
GRPCInteropWire >> atEnd [

	^ socketStream atEnd
]

{ #category : 'initialization' }
GRPCInteropWire >> close [

	socketStream close
]

{ #category : 'accessing' }
GRPCInteropWire >> flush [

	heldBytes ifNotNil: [
		socketStream nextPutAll: heldBytes contents.
		heldBytes reset ].
	socketStream flush
]

{ #category : 'accessing' }
GRPCInteropWire >> frames [
	"The complete frames, each at the place of its last byte"

	| frames sent received |
	frames := OrderedCollection new.
	sent := ByteArray new.
	received := ByteArray new.
	chunks do: [ :each |
		each key
			ifTrue: [ sent := self takeFramesFrom: sent , each value sent: true into: frames ]
			ifFalse: [ received := self takeFramesFrom: received , each value sent: false into: frames ] ].
	^ frames asArray
]

{ #category : 'initialization' }
GRPCInteropWire >> holdWrites [

	heldBytes := WriteStream on: ByteArray new
]

{ #category : 'initialization' }
GRPCInteropWire >> initialize [

	super initialize.
	chunks := OrderedCollection new
]

{ #category : 'accessing' }
GRPCInteropWire >> next [

	| byte |
	byte := socketStream next.
	byte ifNotNil: [ chunks add: false -> (ByteArray with: byte) ].
	^ byte
]

{ #category : 'accessing' }
GRPCInteropWire >> next: anInteger [

	| bytes |
	bytes := socketStream next: anInteger.
	chunks add: false -> bytes.
	^ bytes
]

{ #category : 'accessing' }
GRPCInteropWire >> nextPut: aByte [

	chunks add: true -> (ByteArray with: aByte).
	(heldBytes ifNil: [ socketStream ]) nextPut: aByte
]

{ #category : 'accessing' }
GRPCInteropWire >> nextPutAll: aByteArray [

	chunks add: true -> aByteArray.
	(heldBytes ifNil: [ socketStream ]) nextPutAll: aByteArray
]

{ #category : 'initialization' }
GRPCInteropWire >> setSocketStream: aSocketStream [

	socketStream := aSocketStream
]

{ #category : 'accessing' }
GRPCInteropWire >> skip: anInteger [

	self next: anInteger
]

{ #category : 'private' }
GRPCInteropWire >> takeFramesFrom: aByteArray sent: aBoolean into: frames [
	"Answer the bytes that do not make a whole frame yet."

	| preface index length |
	preface := GRPCHTTP2FrameWriter connectionPreface asByteArray.
	index := (aByteArray beginsWith: preface)
		         ifTrue: [ preface size + 1 ]
		         ifFalse: [ 1 ].
	[
	aByteArray size >= (index + 8) and: [
		length := (aByteArray unsignedShortAt: index bigEndian: true) << 8 + (aByteArray at: index + 2).
		aByteArray size >= (index + 8 + length) ] ] whileTrue: [
		frames add: (GRPCInteropFrame
				 sent: aBoolean
				 type: (aByteArray at: index + 3)
				 flags: (aByteArray at: index + 4)
				 streamId: ((aByteArray unsignedLongAt: index + 5 bigEndian: true) bitAnd: 16r7FFFFFFF)
				 payload: (aByteArray copyFrom: index + 9 to: index + 8 + length)).
		index := index + 9 + length ].
	^ aByteArray copyFrom: index to: aByteArray size
]

{ #category : 'accessing' }
GRPCInteropWire >> timeout: seconds [

	socketStream timeout: seconds
]
