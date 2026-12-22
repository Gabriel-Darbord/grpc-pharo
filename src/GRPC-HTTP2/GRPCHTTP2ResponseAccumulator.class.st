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
		'payloadChunks',
		'complete'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> completeResponse [

	| payload |
	payload := ByteArray streamContents: [ :stream |
		payloadChunks do: [ :eachChunk |
			stream nextPutAll: eachChunk ] ].
	payload isEmpty ifFalse: [
		response messageFrames: (GRPCMessageFramer readFramesFromBytes: payload) ].
	complete := true
]

{ #category : 'accumulating' }
GRPCHTTP2ResponseAccumulator >> consumeDataFrame: aGRPCHTTP2DataFrame [

	response httpStatus ifNil: [ GRPCProtocolError signal: 'The server sent DATA before the headers of its response' ].
	payloadChunks add: aGRPCHTTP2DataFrame payload.
	aGRPCHTTP2DataFrame endStream ifTrue: [
		self completeResponse ]
]

{ #category : 'accumulating' }
GRPCHTTP2ResponseAccumulator >> consumeHeadersFrame: aGRPCHTTP2HeadersFrame [

	| headers metadata |
	headers := aGRPCHTTP2HeadersFrame headers.
	(response httpStatus isNil and: [ (self statusHeaderFrom: headers ifAbsent: [ nil ]) notNil ])
		ifTrue: [
			response httpStatus: (self parseStatusCode: (self statusHeaderFrom: headers ifAbsent: [ nil ])).
			response contentType: (self headerNamed: 'content-type' in: headers ifAbsent: [ nil ]).
			metadata := self metadataFromHeaders: headers.
			response initialMetadata: metadata.
			(aGRPCHTTP2HeadersFrame endStream and: [
				(self headerNamed: 'grpc-status' in: headers ifAbsent: [ nil ]) notNil ])
				ifTrue: [ response trailingMetadata: metadata ] ]
		ifFalse: [
			response trailingMetadata: (self metadataFromHeaders: headers) ].
	aGRPCHTTP2HeadersFrame endStream ifTrue: [
		self completeResponse ]
]

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> headerNamed: aKeyString in: headers ifAbsent: aBlock [

	^ headers
		detect: [ :each | each key = aKeyString ]
		ifFound: [ :match | match value ]
		ifNone: aBlock
]

{ #category : 'initialization' }
GRPCHTTP2ResponseAccumulator >> initialize [

	super initialize.
	response := GRPCResponse new.
	payloadChunks := OrderedCollection new.
	complete := false
]

{ #category : 'testing' }
GRPCHTTP2ResponseAccumulator >> isComplete [

	^ complete
]

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> metadataFromHeaders: headers [

	^ GRPCMetadata fromHttpHeaderAssociations:
		(headers reject: [ :each | each key beginsWith: ':' ])
]

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> parseStatusCode: aStringOrNil [

	aStringOrNil ifNil: [ ^ nil ].
	^ [ aStringOrNil asInteger ] on: Error do: [ nil ]
]

{ #category : 'accessing' }
GRPCHTTP2ResponseAccumulator >> response [

	^ response
]

{ #category : 'private' }
GRPCHTTP2ResponseAccumulator >> statusHeaderFrom: headers ifAbsent: aBlock [

	^ self headerNamed: ':status' in: headers ifAbsent: aBlock
]
