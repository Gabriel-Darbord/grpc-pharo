"
I build a GRPCResponse from the frames of one stream: headers, then data, then trailers. A server that has only an error to say sends the headers alone.

	accumulator := GRPCHTTP2ResponseAccumulator new.
	accumulator consumeHeadersFrame: (GRPCHTTP2HeadersFrame
			 streamId: 1
			 headers: { ':status' -> '200'. 'grpc-status' -> '5' }
			 endStream: true).
	accumulator isComplete. ""true""
	accumulator response status codeName ""'NOT_FOUND'""
"
Class {
	#name : 'GRPCHTTP2ResponseAccumulator',
	#superclass : 'Object',
	#instVars : [
		'response',
		'complete',
		'payload'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> completeResponse [

	payload contents ifNotEmpty: [ :bytes | response messageFrames: (GRPCMessageFramer readFramesFromBytes: bytes) ].
	complete := true
]

{ #category : 'accumulating' }
GRPCHTTP2ResponseAccumulator >> consumeDataFrame: aGRPCHTTP2DataFrame [

	response httpStatus ifNil: [ GRPCProtocolError signal: 'The server sent DATA before the headers of its response' ].
	payload nextPutAll: aGRPCHTTP2DataFrame payload.
	aGRPCHTTP2DataFrame endStream ifTrue: [ self completeResponse ]
]

{ #category : 'accumulating' }
GRPCHTTP2ResponseAccumulator >> consumeHeadersFrame: aGRPCHTTP2HeadersFrame [
	"The headers that start a response have a status, and trailers have none. Headers with a 'grpc-status' that end the stream are both."

	| metadata status |
	metadata := self metadataFromHeaders: aGRPCHTTP2HeadersFrame headers.
	status := self statusIn: aGRPCHTTP2HeadersFrame headers.
	(response httpStatus isNil and: [ status isNotNil ])
		ifTrue: [
			self startResponseWithStatus: status metadata: metadata.
			(aGRPCHTTP2HeadersFrame endStream and: [ (metadata allValuesAt: 'grpc-status') isNotEmpty ]) ifTrue: [
				response trailingMetadata: metadata ] ]
		ifFalse: [ response trailingMetadata: metadata ].
	aGRPCHTTP2HeadersFrame endStream ifTrue: [ self completeResponse ]
]

{ #category : 'initialization' }
GRPCHTTP2ResponseAccumulator >> initialize [

	super initialize.
	response := GRPCResponse new.
	payload := WriteStream on: #[  ].
	complete := false
]

{ #category : 'testing' }
GRPCHTTP2ResponseAccumulator >> isComplete [

	^ complete
]

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> metadataFromHeaders: headers [

	^ GRPCMetadata fromHttpHeaderAssociations: (headers reject: [ :each | each key beginsWith: ':' ])
]

{ #category : 'accessing' }
GRPCHTTP2ResponseAccumulator >> response [

	^ response
]

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> startResponseWithStatus: anInteger metadata: aGRPCMetadata [

	response
		httpStatus: anInteger;
		contentType: (aGRPCMetadata valueAt: 'content-type' ifAbsent: [ nil ]);
		initialMetadata: aGRPCMetadata
]

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> statusIn: headers [
	"Answers nil when no header gives the HTTP status."

	^ headers detect: [ :each | each key = ':status' ] ifFound: [ :header | header value asInteger ] ifNone: [ nil ]
]
