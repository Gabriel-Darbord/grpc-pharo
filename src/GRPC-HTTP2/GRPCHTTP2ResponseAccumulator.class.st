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

{ #category : 'accumulating' }
GRPCHTTP2ResponseAccumulator >> consumeDataFrame: aGRPCHTTP2DataFrame [

	response httpStatus ifNil: [ GRPCProtocolError signal: 'The server sent DATA before the headers of its response' ].
	payload nextPutAll: aGRPCHTTP2DataFrame payload.
	complete := aGRPCHTTP2DataFrame endStream
]

{ #category : 'accumulating' }
GRPCHTTP2ResponseAccumulator >> consumeHeadersFrame: aGRPCHTTP2HeadersFrame [
	"The first ones start the response, and the next ones are its trailers."

	response httpStatus
		ifNil: [ self startResponse: aGRPCHTTP2HeadersFrame ]
		ifNotNil: [ self endResponse: aGRPCHTTP2HeadersFrame ]
]

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> endResponse: aGRPCHTTP2HeadersFrame [

	aGRPCHTTP2HeadersFrame endStream ifFalse: [ GRPCProtocolError signal: 'The server sent trailers that do not end its response' ].
	response trailingMetadata: (self metadataFromHeaders: aGRPCHTTP2HeadersFrame headers).
	complete := true
]

{ #category : 'testing' }
GRPCHTTP2ResponseAccumulator >> hasHeaders [

	^ response httpStatus isNotNil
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

{ #category : 'testing' }
GRPCHTTP2ResponseAccumulator >> isGRPC [
	"Whether the headers can start a gRPC response. A server that leaves out the type is given the benefit of the doubt."

	^ response httpStatus = 200 and: [ response contentType isNil or: [ response contentType beginsWith: 'application/grpc' ] ]
]

{ #category : 'testing' }
GRPCHTTP2ResponseAccumulator >> isTrailersOnly [
	"Whether the first headers were also the last ones"

	^ complete and: [ response initialMetadata == response trailingMetadata ]
]

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> metadataFromHeaders: headers [

	^ GRPCMetadata fromHttpHeaderAssociations: (headers reject: [ :each | each key beginsWith: ':' ])
]

{ #category : 'accessing' }
GRPCHTTP2ResponseAccumulator >> partialResponse [
	"What is known so far, without the messages"

	^ response
]

{ #category : 'accessing' }
GRPCHTTP2ResponseAccumulator >> response [
	"Ask me once I am complete. The body of a call that failed is not read. It can be the page of a proxy, or a message that was cut, and only the status says what happened."

	response status isOk ifTrue: [ response messageFrames: (GRPCMessageFramer readFramesFromBytes: payload contents) ].
	^ response
]

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> startResponse: aGRPCHTTP2HeadersFrame [
	"A status from 100 to 199 only says that the response is still to come (RFC 9113, 8.1). Headers that also end the stream are the trailers too, when they have a 'grpc-status'."

	| metadata status |
	status := self statusIn: aGRPCHTTP2HeadersFrame headers.
	status ifNil: [ GRPCProtocolError signal: 'The server sent a response without an HTTP status' ].
	(status between: 100 and: 199) ifTrue: [
		aGRPCHTTP2HeadersFrame endStream ifTrue: [
			GRPCProtocolError signal: ('The server ended its response with the HTTP status {1}' format: { status }) ].
		^ self ].
	metadata := self metadataFromHeaders: aGRPCHTTP2HeadersFrame headers.
	self startResponseWithStatus: status metadata: metadata.
	aGRPCHTTP2HeadersFrame endStream ifFalse: [ ^ self ].
	(metadata allValuesAt: 'grpc-status') ifNotEmpty: [ response trailingMetadata: metadata ].
	complete := true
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

{ #category : 'initialization' }
GRPCHTTP2ResponseAccumulator >> writePayloadOn: aGRPCByteQueue [
	"In place of keeping it. My response then has no messages."

	payload := aGRPCByteQueue
]
