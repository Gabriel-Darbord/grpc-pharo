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
	#superclass : 'Object',
	#instVars : [
		'streamId',
		'request',
		'unsentBytes',
		'sendWindow',
		'receiveWindow',
		'accumulator',
		'resetCode'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2UnaryExchange class >> streamId: anInteger request: aGRPCRequest sendWindowSize: sizeInteger [

	^ self new setStreamId: anInteger request: aGRPCRequest sendWindowSize: sizeInteger
]

{ #category : 'initialization' }
GRPCHTTP2UnaryExchange >> initialize [

	super initialize.
	receiveWindow := GRPCHTTP2ReceiveWindow new.
	accumulator := GRPCHTTP2ResponseAccumulator new
]

{ #category : 'testing' }
GRPCHTTP2UnaryExchange >> isFinished [

	^ self isReset or: [ accumulator isComplete ]
]

{ #category : 'testing' }
GRPCHTTP2UnaryExchange >> isRequestSent [

	^ unsentBytes atEnd
]

{ #category : 'testing' }
GRPCHTTP2UnaryExchange >> isReset [

	^ resetCode isNotNil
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

{ #category : 'receiving' }
GRPCHTTP2UnaryExchange >> receiveHeaders: aGRPCHTTP2HeadersFrame [

	accumulator consumeHeadersFrame: aGRPCHTTP2HeadersFrame
]

{ #category : 'receiving' }
GRPCHTTP2UnaryExchange >> resetWithCode: anInteger [

	resetCode := anInteger
]

{ #category : 'accessing' }
GRPCHTTP2UnaryExchange >> response [
	"The response with its message decompressed. Signals an error when the server reset the stream instead of answering, or when its message is wrong."

	resetCode ifNotNil: [ self signalReset ].
	^ accumulator response
		  checkIsUnary;
		  decompressMessagesUpTo: request maxDecompressedSize;
		  yourself
]

{ #category : 'accessing' }
GRPCHTTP2UnaryExchange >> sendWindow [

	^ sendWindow
]

{ #category : 'initialization' }
GRPCHTTP2UnaryExchange >> setStreamId: anInteger request: aGRPCRequest sendWindowSize: sizeInteger [

	streamId := anInteger.
	request := aGRPCRequest.
	unsentBytes := aGRPCRequest framedPayload readStream.
	sendWindow := GRPCHTTP2FlowWindow size: sizeInteger
]

{ #category : 'private' }
GRPCHTTP2UnaryExchange >> signalReset [

	GRPCTransportError signal: (String streamContents: [ :stream |
		 stream
			 nextPutAll: 'The server reset the call ';
			 nextPutAll: request path;
			 nextPutAll: ' (RST_STREAM) with ';
			 nextPutAll: (GRPCHTTP2ErrorCode describe: resetCode).
		 resetCode = GRPCHTTP2ErrorCode refusedStream ifTrue: [ stream nextPutAll: ', before it started on the call' ] ])
]

{ #category : 'accessing' }
GRPCHTTP2UnaryExchange >> streamId [

	^ streamId
]
