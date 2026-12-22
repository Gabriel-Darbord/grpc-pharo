"
I write and read the envelope that gRPC puts around each message: one byte that says whether it is compressed, and four with its size.

	bytes := GRPCMessageFramer frameMessage: #[ 1 2 3 ] compressed: false.
	(GRPCMessageFramer readFramesFromBytes: bytes) first payload
"
Class {
	#name : 'GRPCMessageFramer',
	#superclass : 'Object',
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'encoding' }
GRPCMessageFramer class >> frame: aGRPCMessageFrame [

	^ ByteArray streamContents: [ :stream |
		stream nextPut: (aGRPCMessageFrame isCompressed ifTrue: [ 1 ] ifFalse: [ 0 ]).
		self writeLength: aGRPCMessageFrame payload size on: stream.
		stream nextPutAll: aGRPCMessageFrame payload ]
]

{ #category : 'encoding' }
GRPCMessageFramer class >> frameMessage: aByteArray compressed: aBoolean [

	^ self frame: (GRPCMessageFrame payload: aByteArray compressed: aBoolean)
]

{ #category : 'decoding' }
GRPCMessageFramer class >> readFramesFrom: aReadStream [

	| frames |
	frames := OrderedCollection new.
	[ aReadStream atEnd ] whileFalse: [
		frames add: (self readSingleFrameFrom: aReadStream) ].
	^ frames asArray
]

{ #category : 'decoding' }
GRPCMessageFramer class >> readFramesFromBytes: aByteArray [

	^ self readFramesFrom: aByteArray readStream
]

{ #category : 'private' }
GRPCMessageFramer class >> readLengthFrom: aReadStream [

	| bytes |
	bytes := (1 to: 4) collect: [ :ignored |
		aReadStream atEnd ifTrue: [
			GRPCProtocolError signal: 'Truncated gRPC length prefix' ].
		aReadStream next ].
	^ (((bytes first bitShift: 24)
		bitOr: (bytes second bitShift: 16))
		bitOr: (bytes third bitShift: 8))
		bitOr: bytes fourth
]

{ #category : 'private' }
GRPCMessageFramer class >> readPayloadOfLength: anInteger from: aReadStream [

	| payload |
	payload := aReadStream next: anInteger.
	payload size = anInteger ifFalse: [
		GRPCProtocolError signal: 'Truncated gRPC message payload' ].
	^ payload
]

{ #category : 'private' }
GRPCMessageFramer class >> readSingleFrameFrom: aReadStream [

	| compressedFlag length payload |
	aReadStream atEnd ifTrue: [
		GRPCProtocolError signal: 'Missing gRPC frame data' ].
	compressedFlag := aReadStream next.
	((compressedFlag = 0) or: [ compressedFlag = 1 ]) ifFalse: [
		GRPCProtocolError signal: 'Invalid gRPC compressed flag' ].
	length := self readLengthFrom: aReadStream.
	payload := self readPayloadOfLength: length from: aReadStream.
	^ GRPCMessageFrame payload: payload compressed: compressedFlag = 1
]

{ #category : 'private' }
GRPCMessageFramer class >> writeLength: anInteger on: aWriteStream [

	anInteger < 0 ifTrue: [
		GRPCProtocolError signal: 'gRPC frame lengths must be non-negative' ].
	24 to: 0 by: -8 do: [ :shift |
		aWriteStream nextPut: ((anInteger bitShift: shift negated) bitAnd: 16rFF) ]
]
