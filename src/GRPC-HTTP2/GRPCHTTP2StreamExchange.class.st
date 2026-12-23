"
I am the exchange of a call that stays open. I hold one message to send, and the bytes the server sent and nobody has taken.

The server gets credit for a byte only once the client takes it. So what I hold never grows past the window of the stream, whatever the number and the size of the messages.

	exchange startMessage: #[ 1 2 3 ].
	exchange nextDataFrameOfAtMost: 16384.
	exchange receiveData: aGRPCHTTP2DataFrame.
	exchange assembleMessage.
	exchange hasMessage ifTrue: [ exchange removeMessageFrame payload ]

I do not wait and I do not lock. GRPCHTTP2StreamingCall does both.
"
Class {
	#name : 'GRPCHTTP2StreamExchange',
	#superclass : 'GRPCHTTP2Exchange',
	#instVars : [
		'unread',
		'assembler',
		'outgoing',
		'isEndRequested',
		'isEndSent'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'receiving' }
GRPCHTTP2StreamExchange >> assembleMessage [
	"Puts the next message together, as far as its bytes are here, and notes what the server may send in their place."

	[ assembler isComplete or: [ unread isEmpty ] ] whileFalse: [ receiveWindow release: (assembler takeFrom: unread) ]
]

{ #category : 'accessing' }
GRPCHTTP2StreamExchange >> credit [
	"How many bytes to give back to the server now for my stream. A server that has ended its side needs none."

	^ self isFinished
		  ifTrue: [ 0 ]
		  ifFalse: [ receiveWindow takeCredit ]
]

{ #category : 'receiving' }
GRPCHTTP2StreamExchange >> dropMessages [

	unread removeAll.
	assembler reset
]

{ #category : 'sending' }
GRPCHTTP2StreamExchange >> endRequest [
	"No message follows the one I hold."

	isEndRequested := true
]

{ #category : 'testing' }
GRPCHTTP2StreamExchange >> hasDataFor: anInteger [
	"The frame that only ends my side is empty, and needs no room."

	isEndSent ifTrue: [ ^ false ].
	^ self hasUnsentBytes
		  ifTrue: [ (anInteger min: sendWindow available) > 0 ]
		  ifFalse: [ isEndRequested ]
]

{ #category : 'testing' }
GRPCHTTP2StreamExchange >> hasMessage [
	"Whether a whole message is here"

	^ assembler isComplete
]

{ #category : 'testing' }
GRPCHTTP2StreamExchange >> hasPartOfMessage [
	"Whether the start of a message is here, and not its end"

	^ (assembler isEmpty or: [ assembler isComplete ]) not
]

{ #category : 'testing' }
GRPCHTTP2StreamExchange >> hasResponseHeaders [

	^ accumulator hasHeaders
]

{ #category : 'private' }
GRPCHTTP2StreamExchange >> hasUnsentBytes [

	^ outgoing isNotNil and: [ outgoing atEnd not ]
]

{ #category : 'accessing' }
GRPCHTTP2StreamExchange >> initialMetadata [

	^ accumulator isTrailersOnly
		  ifTrue: [ GRPCMetadata new ]
		  ifFalse: [ accumulator partialResponse initialMetadata ]
]

{ #category : 'initialization' }
GRPCHTTP2StreamExchange >> initialize [

	super initialize.
	unread := GRPCByteQueue new.
	accumulator writePayloadOn: unread.
	isEndRequested := isEndSent := false
]

{ #category : 'testing' }
GRPCHTTP2StreamExchange >> isAnswered [
	"Whether the server has said how the call ended. An answer that is not gRPC, such as the page of a proxy, says so with its headers."

	^ accumulator isComplete or: [ accumulator hasHeaders and: [ accumulator isGRPC not ] ]
]

{ #category : 'testing' }
GRPCHTTP2StreamExchange >> isEndRequested [

	^ isEndRequested
]

{ #category : 'testing' }
GRPCHTTP2StreamExchange >> isRequestSent [

	^ isEndSent
]

{ #category : 'testing' }
GRPCHTTP2StreamExchange >> isSending [

	^ outgoing isNotNil
]

{ #category : 'testing' }
GRPCHTTP2StreamExchange >> isSending: aReadStream [
	"Whether this message, which startMessage: answered, is still to write"

	^ outgoing == aReadStream
]

{ #category : 'sending' }
GRPCHTTP2StreamExchange >> nextDataFrameOfAtMost: anInteger [
	"The next bytes of the message, as many as the number given and my window allow"

	| payload |
	payload := outgoing ifNil: [ #[  ] ] ifNotNil: [ outgoing next: (anInteger min: sendWindow available) ].
	sendWindow spend: payload size.
	isEndSent := isEndRequested and: [ self hasUnsentBytes not ].
	^ GRPCHTTP2DataFrame streamId: streamId payload: payload endStream: isEndSent
]

{ #category : 'sending' }
GRPCHTTP2StreamExchange >> noteWritten [
	"All the frames I gave are written. When they end the message, there is room for another."

	self hasUnsentBytes ifFalse: [ outgoing := nil ]
]

{ #category : 'receiving' }
GRPCHTTP2StreamExchange >> receiveData: aGRPCHTTP2DataFrame [
	"The padding is of no use to anyone, so the server gets it back at once."

	receiveWindow hold: aGRPCHTTP2DataFrame flowControlledSize.
	accumulator consumeDataFrame: aGRPCHTTP2DataFrame.
	receiveWindow release: aGRPCHTTP2DataFrame flowControlledSize - aGRPCHTTP2DataFrame payload size.
	^ self credit
]

{ #category : 'receiving' }
GRPCHTTP2StreamExchange >> removeMessageFrame [

	^ assembler removeFrame
]

{ #category : 'initialization' }
GRPCHTTP2StreamExchange >> setStreamId: anInteger request: aGRPCRequest sendWindowSize: sizeInteger [

	super setStreamId: anInteger request: aGRPCRequest sendWindowSize: sizeInteger.
	assembler := GRPCMessageAssembler maximumSize: aGRPCRequest maxResponseSize
]

{ #category : 'sending' }
GRPCHTTP2StreamExchange >> startMessage: aByteArray [
	"Answers the bytes to write, by which the sender knows its message."

	^ outgoing := (GRPCMessageFramer frameMessage: aByteArray compressed: request usesMessageCompression) readStream
]

{ #category : 'accessing' }
GRPCHTTP2StreamExchange >> status [

	^ accumulator partialResponse status
]

{ #category : 'accessing' }
GRPCHTTP2StreamExchange >> trailingMetadata [

	^ accumulator partialResponse trailingMetadata
]

{ #category : 'accessing' }
GRPCHTTP2StreamExchange >> unreadSize [
	"How many bytes are here that nobody has taken"

	^ unread size
]
