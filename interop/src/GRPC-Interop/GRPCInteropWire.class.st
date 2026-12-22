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

{ #category : 'accessing' }
GRPCInteropWire class >> initialWindowSize [
	"What HTTP/2 grants each side, on the connection and on each stream, until it says otherwise (RFC 9113, 6.9.2)"

	^ 65535
]

{ #category : 'instance creation' }
GRPCInteropWire class >> on: aSocketStream [

	^ self new setSocketStream: aSocketStream
]

{ #category : 'evidence' }
GRPCInteropWire >> bytesBeyondWindow [
	"The most DATA bytes the client had written beyond what the server had allowed by then, going by the frames the client had read. The window of the connection and those of its streams are followed separately, and the narrower one counts."

	| connectionWindow streamWindows initialWindow beyond |
	connectionWindow := initialWindow := self class initialWindowSize.
	streamWindows := Dictionary new.
	beyond := 0.
	self frames do: [ :each |
		| id |
		id := each streamId.
		(each isSent and: [ each isData ]) ifTrue: [
			connectionWindow := connectionWindow - each size.
			streamWindows at: id put: (streamWindows at: id ifAbsent: [ initialWindow ]) - each size.
			beyond := beyond max: (connectionWindow min: (streamWindows at: id)) negated ].
		(each isSent not and: [ each isWindowUpdate ]) ifTrue: [
			id = 0
				ifTrue: [ connectionWindow := connectionWindow + each increment ]
				ifFalse: [ streamWindows at: id put: (streamWindows at: id ifAbsent: [ initialWindow ]) + each increment ] ].
		(each isSent not and: [ each isSettings ]) ifTrue: [
			each initialWindowSizeIfPresent: [ :size |
				streamWindows keysDo: [ :key | streamWindows at: key put: (streamWindows at: key) + size - initialWindow ].
				initialWindow := size ] ] ].
	^ beyond
]

{ #category : 'stream' }
GRPCInteropWire >> close [

	socketStream close
]

{ #category : 'evidence' }
GRPCInteropWire >> dataBytesSent: aBoolean [
	"How many bytes of DATA the client wrote, or read"

	^ self frames inject: 0 into: [ :sum :each |
		  (each isData and: [ each isSent = aBoolean ])
			  ifTrue: [ sum + each size ]
			  ifFalse: [ sum ] ]
]

{ #category : 'stream' }
GRPCInteropWire >> flush [

	heldBytes ifNotNil: [
		socketStream nextPutAll: heldBytes contents.
		heldBytes reset ].
	socketStream flush
]

{ #category : 'evidence' }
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

{ #category : 'stream' }
GRPCInteropWire >> isDataAvailable [

	^ socketStream isDataAvailable
]

{ #category : 'stream' }
GRPCInteropWire >> next: anInteger [

	| bytes |
	bytes := socketStream next: anInteger.
	self noteReceived: bytes.
	^ bytes
]

{ #category : 'stream' }
GRPCInteropWire >> nextPut: aByte [

	self noteSent: (ByteArray with: aByte).
	(heldBytes ifNil: [ socketStream ]) nextPut: aByte
]

{ #category : 'stream' }
GRPCInteropWire >> nextPutAll: aByteArray [

	self noteSent: aByteArray.
	(heldBytes ifNil: [ socketStream ]) nextPutAll: aByteArray
]

{ #category : 'recording' }
GRPCInteropWire >> noteReceived: aByteArray [

	chunks add: false -> aByteArray
]

{ #category : 'recording' }
GRPCInteropWire >> noteSent: aByteArray [

	chunks add: true -> aByteArray
]

{ #category : 'initialization' }
GRPCInteropWire >> setSocketStream: aSocketStream [

	socketStream := aSocketStream
]

{ #category : 'stream' }
GRPCInteropWire >> socket [

	^ socketStream socket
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

{ #category : 'stream' }
GRPCInteropWire >> timeout: seconds [

	socketStream timeout: seconds
]
