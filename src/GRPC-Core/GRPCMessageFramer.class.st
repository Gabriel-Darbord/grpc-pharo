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
		  stream
			  nextPut: (aGRPCMessageFrame isCompressed
				   ifTrue: [ 1 ]
				   ifFalse: [ 0 ]);
			  nextPutAll: (aGRPCMessageFrame payload size asByteArrayOfSize: 4);
			  nextPutAll: aGRPCMessageFrame payload ]
]

{ #category : 'encoding' }
GRPCMessageFramer class >> frameMessage: aByteArray compressed: aBoolean [

	^ self frame: (GRPCMessageFrame payload: aByteArray compressed: aBoolean)
]

{ #category : 'decoding' }
GRPCMessageFramer class >> readFramesFrom: aReadStream [

	| frames |
	frames := OrderedCollection new.
	[ aReadStream atEnd ] whileFalse: [ frames add: (self readSingleFrameFrom: aReadStream) ].
	^ frames asArray
]

{ #category : 'decoding' }
GRPCMessageFramer class >> readFramesFromBytes: aByteArray [

	^ self readFramesFrom: aByteArray readStream
]

{ #category : 'private' }
GRPCMessageFramer class >> readLengthFrom: aReadStream [

	| bytes |
	bytes := aReadStream next: 4.
	bytes size = 4 ifFalse: [ GRPCProtocolError signal: 'Truncated gRPC length prefix' ].
	^ bytes unsignedLongAt: 1 bigEndian: true
]

{ #category : 'private' }
GRPCMessageFramer class >> readPayloadOfLength: anInteger from: aReadStream [

	| payload |
	payload := aReadStream next: anInteger.
	payload size = anInteger ifFalse: [ GRPCProtocolError signal: 'Truncated gRPC message payload' ].
	^ payload
]

{ #category : 'private' }
GRPCMessageFramer class >> readSingleFrameFrom: aReadStream [

	| compressedFlag length payload |
	aReadStream atEnd ifTrue: [ GRPCProtocolError signal: 'Missing gRPC frame data' ].
	compressedFlag := aReadStream next.
	(compressedFlag between: 0 and: 1) ifFalse: [ GRPCProtocolError signal: 'Invalid gRPC compressed flag' ].
	length := self readLengthFrom: aReadStream.
	payload := self readPayloadOfLength: length from: aReadStream.
	^ GRPCMessageFrame payload: payload compressed: compressedFlag = 1
]
