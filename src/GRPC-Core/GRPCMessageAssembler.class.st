"
I put the messages of a stream together from bytes that come in pieces of any size. A piece can end in the middle of an envelope, or hold several messages.

	assembler := GRPCMessageAssembler maximumSize: 4 * 1024 * 1024.
	assembler takeFrom: aGRPCByteQueue. ""how many bytes it took""
	assembler isComplete ifTrue: [ assembler removeFrame payload ]

I take no more than one message at a time, so the next one waits in the queue. I read the size of a message first and refuse one that is too large before I take it. nil sets no limit.
"
Class {
	#name : 'GRPCMessageAssembler',
	#superclass : 'Object',
	#instVars : [
		'maximumSize',
		'head',
		'payloadSize',
		'payload'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'instance creation' }
GRPCMessageAssembler class >> maximumSize: anIntegerOrNil [

	^ self new setMaximumSize: anIntegerOrNil
]

{ #category : 'testing' }
GRPCMessageAssembler >> isComplete [
	"Whether a whole message is here"

	^ payloadSize isNotNil and: [ payload position = payloadSize ]
]

{ #category : 'testing' }
GRPCMessageAssembler >> isEmpty [
	"Whether nothing of a message is here"

	^ head isEmpty
]

{ #category : 'accessing' }
GRPCMessageAssembler >> removeFrame [
	"Answers the message, and starts on the next one. Ask me when I am complete."

	| frame |
	frame := GRPCMessageFrame payload: payload contents compressed: head first = 1.
	self reset.
	^ frame
]

{ #category : 'private' }
GRPCMessageAssembler >> reset [

	head := #[  ].
	payloadSize := nil.
	payload := nil
]

{ #category : 'initialization' }
GRPCMessageAssembler >> setMaximumSize: anIntegerOrNil [

	maximumSize := anIntegerOrNil.
	self reset
]

{ #category : 'private' }
GRPCMessageAssembler >> signalTooLarge: anInteger [

	GRPCMessageTooLarge signal:
		('The server sent a message of {1} bytes, and the request accepts {2}. It sets the limit with maxResponseSize:' format: {
				 anInteger.
				 maximumSize })
]

{ #category : 'accessing' }
GRPCMessageAssembler >> takeFrom: aGRPCByteQueue [
	"Takes what the message still needs, as far as it is there. Answers how many bytes that is."

	| available |
	available := aGRPCByteQueue size.
	payloadSize ifNil: [ self takeHeadFrom: aGRPCByteQueue ].
	payloadSize ifNotNil: [ payload nextPutAll: (aGRPCByteQueue next: payloadSize - payload position) ].
	^ available - aGRPCByteQueue size
]

{ #category : 'private' }
GRPCMessageAssembler >> takeHeadFrom: aGRPCByteQueue [
	"One byte says whether the message is compressed, and four give its size. I note the size only when I accept it, so a message I refuse is never complete."

	| size |
	head := head , (aGRPCByteQueue next: 5 - head size).
	(head isEmpty or: [ head first <= 1 ]) ifFalse: [ GRPCProtocolError signal: 'Invalid gRPC compressed flag' ].
	head size = 5 ifFalse: [ ^ self ].
	size := head unsignedLongAt: 2 bigEndian: true.
	(maximumSize isNotNil and: [ size > maximumSize ]) ifTrue: [ self signalTooLarge: size ].
	"The size is only a promise, so the room grows with what comes."
	payload := WriteStream on: (ByteArray new: (size min: 65536)).
	payloadSize := size
]
