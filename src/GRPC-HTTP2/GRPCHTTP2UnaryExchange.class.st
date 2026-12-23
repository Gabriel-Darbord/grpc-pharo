"
I am one unary call on its own HTTP/2 stream: the bytes of the request that are still to send, the windows of the stream, and the response as it arrives.

The connection drives me. It asks me for DATA frames while the server gives room, and hands me the frames of my stream. I am finished when the response is complete, or when the server reset the stream. The first can happen before the whole request is sent.

	exchange := GRPCHTTP2UnaryExchange
		            streamId: 1
		            request: aGRPCRequest
		            sendWindowSize: GRPCHTTP2FlowWindow defaultSize.
	exchange nextDataFrameOfAtMost: 16384.
"
Class {
	#name : 'GRPCHTTP2UnaryExchange',
	#superclass : 'GRPCHTTP2Exchange',
	#instVars : [
		'unsentBytes'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'testing' }
GRPCHTTP2UnaryExchange >> hasDataFor: anInteger [

	^ self isRequestSent not and: [ (anInteger min: sendWindow available) > 0 ]
]

{ #category : 'testing' }
GRPCHTTP2UnaryExchange >> isRequestSent [

	^ unsentBytes atEnd
]

{ #category : 'sending' }
GRPCHTTP2UnaryExchange >> nextDataFrameOfAtMost: anInteger [
	"The next bytes of the request, as many as the number given and my window allow. The last frame ends the request."

	| payload |
	payload := unsentBytes next: (anInteger min: sendWindow available).
	sendWindow spend: payload size.
	^ GRPCHTTP2DataFrame streamId: streamId payload: payload endStream: unsentBytes atEnd
]

{ #category : 'receiving' }
GRPCHTTP2UnaryExchange >> receiveData: aGRPCHTTP2DataFrame [
	"Answers how many bytes to give back to the server for my stream."

	receiveWindow spend: aGRPCHTTP2DataFrame flowControlledSize.
	accumulator consumeDataFrame: aGRPCHTTP2DataFrame.
	^ accumulator isComplete
		  ifTrue: [ 0 ]
		  ifFalse: [ receiveWindow takeCredit ]
]

{ #category : 'accessing' }
GRPCHTTP2UnaryExchange >> response [
	"The response with its message decompressed. Signals an error when the server reset the stream instead of answering, or when its message is wrong."

	self isReset ifTrue: [ self resetError signal ].
	^ accumulator response
		  checkIsUnary;
		  decompressMessagesUpTo: request maxDecompressedSize;
		  yourself
]

{ #category : 'initialization' }
GRPCHTTP2UnaryExchange >> setStreamId: anInteger request: aGRPCRequest sendWindowSize: sizeInteger [

	super setStreamId: anInteger request: aGRPCRequest sendWindowSize: sizeInteger.
	unsentBytes := aGRPCRequest framedPayload readStream
]
