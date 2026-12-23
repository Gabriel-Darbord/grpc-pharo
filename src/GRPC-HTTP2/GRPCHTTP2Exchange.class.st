"
I am one call on its own HTTP/2 stream: the windows of the stream, and what the server has answered so far.

The connection drives me. It asks me for DATA frames while the server gives room, and hands me the frames of my stream. I am finished when the server has ended its side, or has reset the stream. That can happen before the whole request is sent.

	[ exchange isFinished ] whileFalse: [ aGRPCHTTP2Frame receivedBy: aGRPCHTTP2Connection ]

GRPCHTTP2UnaryExchange sends one message and reads one. GRPCHTTP2StreamExchange does so again and again, in both directions.
"
Class {
	#name : 'GRPCHTTP2Exchange',
	#superclass : 'Object',
	#instVars : [
		'streamId',
		'request',
		'sendWindow',
		'receiveWindow',
		'accumulator',
		'resetCode'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2Exchange class >> streamId: anInteger request: aGRPCRequest sendWindowSize: sizeInteger [

	^ self new setStreamId: anInteger request: aGRPCRequest sendWindowSize: sizeInteger
]

{ #category : 'testing' }
GRPCHTTP2Exchange >> hasDataFor: anInteger [
	"Whether I can give a DATA frame when the connection still has room for this many bytes"

	self subclassResponsibility
]

{ #category : 'initialization' }
GRPCHTTP2Exchange >> initialize [

	super initialize.
	receiveWindow := GRPCHTTP2ReceiveWindow new.
	accumulator := GRPCHTTP2ResponseAccumulator new
]

{ #category : 'testing' }
GRPCHTTP2Exchange >> isCancelledByServer [

	^ resetCode = GRPCHTTP2ErrorCode cancel
]

{ #category : 'testing' }
GRPCHTTP2Exchange >> isFinished [

	^ self isReset or: [ accumulator isComplete ]
]

{ #category : 'testing' }
GRPCHTTP2Exchange >> isRequestSent [
	"Whether my side of the stream is ended"

	self subclassResponsibility
]

{ #category : 'testing' }
GRPCHTTP2Exchange >> isReset [

	^ resetCode isNotNil
]

{ #category : 'sending' }
GRPCHTTP2Exchange >> nextDataFrameOfAtMost: anInteger [

	self subclassResponsibility
]

{ #category : 'receiving' }
GRPCHTTP2Exchange >> receiveData: aGRPCHTTP2DataFrame [
	"Answers how many bytes to give back to the server for my stream."

	self subclassResponsibility
]

{ #category : 'receiving' }
GRPCHTTP2Exchange >> receiveHeaders: aGRPCHTTP2HeadersFrame [

	accumulator consumeHeadersFrame: aGRPCHTTP2HeadersFrame
]

{ #category : 'accessing' }
GRPCHTTP2Exchange >> resetError [
	"Not signalled yet"

	^ GRPCTransportError new
		  messageText: (String streamContents: [ :stream |
						   stream
							   nextPutAll: 'The server reset the call ';
							   nextPutAll: request path;
							   nextPutAll: ' (RST_STREAM) with ';
							   nextPutAll: (GRPCHTTP2ErrorCode describe: resetCode).
						   resetCode = GRPCHTTP2ErrorCode refusedStream ifTrue: [ stream nextPutAll: ', before it started on the call' ] ]);
		  yourself
]

{ #category : 'receiving' }
GRPCHTTP2Exchange >> resetWithCode: anInteger [

	resetCode := anInteger
]

{ #category : 'accessing' }
GRPCHTTP2Exchange >> sendWindow [

	^ sendWindow
]

{ #category : 'initialization' }
GRPCHTTP2Exchange >> setStreamId: anInteger request: aGRPCRequest sendWindowSize: sizeInteger [

	streamId := anInteger.
	request := aGRPCRequest.
	sendWindow := GRPCHTTP2FlowWindow size: sizeInteger
]

{ #category : 'accessing' }
GRPCHTTP2Exchange >> streamId [

	^ streamId
]
