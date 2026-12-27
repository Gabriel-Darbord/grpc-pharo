"
I put the messages of a stream together from bytes that come in pieces of any size. A piece can end in the middle of an envelope, or hold several messages.

	queue := H2ByteQueue new.
	queue nextPutAll: #[ 0 0 0 0 3 1 2 3 ] startingAt: 1 count: 8.
	assembler := GRPCMessageAssembler maximumSize: 4 * 1024 * 1024.
	assembler takeFrom: queue. ""8, how many bytes it took""
	assembler isComplete ifTrue: [ assembler removeFrame payload ] ""#[ 1 2 3 ]""

I take no more than one message at a time, so the next one waits in the queue. I read the size of a message first and refuse one that is too large before I take it. nil sets no limit.

- head: the envelope, as far as it is here;
- payload and filled: the message, and how many of its bytes are here.
"
Class {
	#name : 'GRPCMessageAssembler',
	#superclass : 'Object',
	#instVars : [
		'maximumSize',
		'head',
		'payloadSize',
		'payload',
		'filled'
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

	^ payloadSize isNotNil and: [ filled = payloadSize ]
]

{ #category : 'testing' }
GRPCMessageAssembler >> isEmpty [
	"Whether nothing of a message is here"

	^ head isEmpty
]

{ #category : 'private' }
GRPCMessageAssembler >> makeRoomFor: count [
	"The size is only a promise, so the room grows with what comes. When the message is complete, it fills its array."

	| larger |
	filled + count <= payload size ifTrue: [ ^ self ].
	larger := ByteArray new: ((filled + count max: payload size * 2) min: payloadSize).
	larger
		replaceFrom: 1
		to: filled
		with: payload
		startingAt: 1.
	payload := larger
]

{ #category : 'accessing' }
GRPCMessageAssembler >> removeFrame [
	"Answers the message, and starts on the next one. Ask me when I am complete."

	| frame |
	frame := GRPCMessageFrame payload: payload compressed: head first = 1.
	self reset.
	^ frame
]

{ #category : 'removing' }
GRPCMessageAssembler >> reset [

	head := #[  ].
	payloadSize := nil.
	payload := nil.
	filled := 0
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
GRPCMessageAssembler >> takeFrom: aByteQueue [
	"Takes what the message still needs, as far as it is there. Answers how many bytes that is."

	| available |
	available := aByteQueue size.
	payloadSize ifNil: [ self takeHeadFrom: aByteQueue ].
	payloadSize ifNotNil: [ self takePayloadFrom: aByteQueue ].
	^ available - aByteQueue size
]

{ #category : 'private' }
GRPCMessageAssembler >> takeHeadFrom: aByteQueue [
	"One byte says whether the message is compressed, and four give its size. I note the size only when I accept it, so a message I refuse is never complete."

	| part size |
	part := ByteArray new: (5 - head size min: aByteQueue size).
	aByteQueue next: part size into: part startingAt: 1.
	head := head , part.
	(head isEmpty or: [ head first <= 1 ]) ifFalse: [ GRPCProtocolError signal: 'Invalid gRPC compressed flag' ].
	head size = 5 ifFalse: [ ^ self ].
	size := head unsignedLongAt: 2 bigEndian: true.
	(maximumSize isNotNil and: [ size > maximumSize ]) ifTrue: [ self signalTooLarge: size ].
	payload := ByteArray new: (size min: 65536).
	payloadSize := size
]

{ #category : 'private' }
GRPCMessageAssembler >> takePayloadFrom: aByteQueue [

	| count |
	count := payloadSize - filled min: aByteQueue size.
	self makeRoomFor: count.
	aByteQueue next: count into: payload startingAt: filled + 1.
	filled := filled + count
]
