"
I measure how long calls to the interoperability server take with one transport. I exist to compare two ways to reach the same server.

	timings := GRPCInteropTimings endpoint: (GRPCEndpoint fromString: 'http://127.0.0.1:10000') transport: GRPCHTTP2Transport new.
	timings smallCall. ""a duration""
	timings all

Each number is the median of several calls, so that one slow call does not count. The first call of each kind is not counted: it also compiles the calls to the libraries.
"
Class {
	#name : 'GRPCInteropTimings',
	#superclass : 'Object',
	#instVars : [
		'endpoint',
		'transport'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropTimings class >> endpoint: aGRPCEndpoint transport: aGRPCTransport [

	^ self new
		  setEndpoint: aGRPCEndpoint transport: aGRPCTransport;
		  yourself
]

{ #category : 'measuring' }
GRPCInteropTimings >> all [
	"What was measured, with its median"

	^ {
		  ('Small call, with its connection' -> self smallCall).
		  ('Small call, on an open connection' -> self smallCallOnOpenConnection).
		  ('1,000 small calls in a row, each with its connection' -> self manySmallCalls).
		  ('1,000 small calls of 20 processes, each with its connection' -> self manySmallCallsAtOnce).
		  ('10 MB from the server' -> self largeDownload).
		  ('10 MB to the server' -> self largeUpload) }
]

{ #category : 'private' }
GRPCInteropTimings >> channel [

	^ GRPCChannel endpoint: endpoint transport: transport
]

{ #category : 'private' }
GRPCInteropTimings >> emptyRequest [

	^ GRPCRequest service: 'grpc.testing.TestService' method: 'EmptyCall' payload: #[  ]
]

{ #category : 'measuring' }
GRPCInteropTimings >> largeDownload [
	"One message"

	| request |
	request := GRPCRequest
		           service: 'grpc.testing.TestService'
		           method: 'UnaryCall'
		           payload: (GRPCInteropMessage requestWithResponseSize: self largeSize).
	request maxResponseSize: self largeSize * 2.
	^ self medianOf: 5 runs: [ self channel executeUnaryRequest: request ]
]

{ #category : 'constants' }
GRPCInteropTimings >> largeSize [
	"In bytes. 10 MB, as people count them"

	^ 10000000
]

{ #category : 'measuring' }
GRPCInteropTimings >> largeUpload [
	"Ten messages of one call, for the server reads at most 4 MB in one"

	| request message |
	request := GRPCRequest service: 'grpc.testing.TestService' method: 'StreamingInputCall' payload: #[  ].
	message := GRPCInteropMessage streamingInputWithBodySize: self largeSize // 10.
	^ self medianOf: 5 runs: [
			  self channel openStream: request during: [ :call |
					  10 timesRepeat: [ call send: message ].
					  call endSending.
					  call receive ] ]
]

{ #category : 'measuring' }
GRPCInteropTimings >> manySmallCalls [
	"The whole time, for a median of single calls hides when the image collects its garbage"

	^ self medianOf: 3 runs: [ 1000 timesRepeat: [ self channel executeUnaryRequest: self emptyRequest ] ]
]

{ #category : 'measuring' }
GRPCInteropTimings >> manySmallCallsAtOnce [
	"The whole time, as for manySmallCalls"

	^ self medianOf: 3 runs: [
			  | done failure |
			  done := Semaphore new.
			  failure := nil.
			  20 timesRepeat: [
					  [
						  [ 50 timesRepeat: [ self channel executeUnaryRequest: self emptyRequest ] ]
							  on: Error
							  do: [ :error | failure := error ].
						  done signal ] fork ].
			  20 timesRepeat: [ done wait ].
			  failure ifNotNil: [ :error | error signal ] ]
]

{ #category : 'private' }
GRPCInteropTimings >> medianOf: anInteger runs: aBlock [
	"In milliseconds"

	aBlock value.
	^ (((1 to: anInteger) collect: [ :each |
			    | start |
			    start := Time microsecondClockValue.
			    aBlock value.
			    Time microsecondClockValue - start ]) median / 1000) asFloat round: 2
]

{ #category : 'initialization' }
GRPCInteropTimings >> setEndpoint: aGRPCEndpoint transport: aGRPCTransport [

	endpoint := aGRPCEndpoint.
	transport := aGRPCTransport
]

{ #category : 'measuring' }
GRPCInteropTimings >> smallCall [
	"An empty message each way, on a connection of its own, as a channel does it"

	^ self medianOf: 50 runs: [ self channel executeUnaryRequest: self emptyRequest ]
]

{ #category : 'measuring' }
GRPCInteropTimings >> smallCallOnOpenConnection [

	| connection |
	connection := transport connectTo: endpoint.
	^ [
	  self medianOf: 200 runs: [ connection executeUnaryRequest: self emptyRequest defaultMetadata: GRPCMetadata new userAgent: nil ] ]
		  ensure: [ connection close ]
]
