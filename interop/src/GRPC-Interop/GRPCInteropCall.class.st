"
I am one call of a case, made on a connection of its own and stopped when its time is up. I keep how it ended, which frames went by, and where in the library it ended:

- response: what the library answered, when it answered;
- error: what the library signalled, when it signalled;
- neither: the call hung until I stopped it.

#stack holds the methods of the library that were active at the signal or at the stop, innermost first.
"
Class {
	#name : 'GRPCInteropCall',
	#superclass : 'Object',
	#instVars : [
		'request',
		'response',
		'error',
		'stack',
		'wire',
		'frames',
		'inOneWrite'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'accessing' }
GRPCInteropCall class >> initialWindowSize [
	"What HTTP/2 grants each side, on the connection and on each stream, until it says otherwise (RFC 9113, 6.9.2)"

	^ 65535
]

{ #category : 'instance creation' }
GRPCInteropCall class >> request: aGRPCRequest inOneWrite: aBoolean [

	^ self new setRequest: aGRPCRequest inOneWrite: aBoolean
]

{ #category : 'private' }
GRPCInteropCall >> channelTo: aGRPCEndpoint [

	| transport |
	transport := GRPCHTTP2Transport new.
	transport streamFactory: [ :endpoint |
		wire := GRPCInteropWire on: (transport
				         openDefaultStreamTo: endpoint
				         timeoutSeconds: transport defaultSocketTimeoutSeconds).
		inOneWrite ifTrue: [ wire holdWrites ].
		wire ].
	^ GRPCChannel endpoint: aGRPCEndpoint transport: transport
]

{ #category : 'evidence' }
GRPCInteropCall >> bytesBeyondWindow [
	"The most DATA bytes the client had written beyond what the server had allowed by then, going by the frames the client had read. The windows of the connection and of its only stream are followed separately, and the narrower one counts."

	| connectionWindow streamWindow initialWindow beyond |
	connectionWindow := streamWindow := initialWindow := self class initialWindowSize.
	beyond := 0.
	self frames do: [ :each |
		each isSent
			ifTrue: [
				each isData ifTrue: [
					connectionWindow := connectionWindow - each size.
					streamWindow := streamWindow - each size.
					beyond := beyond max: (connectionWindow min: streamWindow) negated ] ]
			ifFalse: [
				each isWindowUpdate ifTrue: [
					each streamId = 0
						ifTrue: [ connectionWindow := connectionWindow + each increment ]
						ifFalse: [ streamWindow := streamWindow + each increment ] ].
				each isSettings ifTrue: [
					each initialWindowSizeIfPresent: [ :size |
						streamWindow := streamWindow + size - initialWindow.
						initialWindow := size ] ] ] ].
	^ beyond
]

{ #category : 'evidence' }
GRPCInteropCall >> dataBytesReceived [

	^ self received inject: 0 into: [ :sum :each |
		  each isData
			  ifTrue: [ sum + each size ]
			  ifFalse: [ sum ] ]
]

{ #category : 'testing' }
GRPCInteropCall >> endedOnFlowControlReset [
	"The server gave up the stream with FLOW_CONTROL_ERROR."

	^ self received
		  ifEmpty: [ false ]
		  ifNotEmpty: [ :received | received last isResetOfStream and: [ received last errorCode = 3 ] ]
]

{ #category : 'testing' }
GRPCInteropCall >> endedOnWindowUpdate [
	"The library signalled right after it read a WINDOW_UPDATE for the call's stream."

	^ error isNotNil and: [
		  self received ifEmpty: [ false ] ifNotEmpty: [ :received |
			  received last isWindowUpdate and: [ received last streamId ~= 0 ] ] ]
]

{ #category : 'accessing' }
GRPCInteropCall >> error [

	^ error
]

{ #category : 'accessing' }
GRPCInteropCall >> frames [

	^ frames ifNil: [ frames := wire ifNil: [ #(  ) ] ifNotNil: [ wire frames ] ]
]

{ #category : 'evidence' }
GRPCInteropCall >> framesReadWhileWritingData [
	"How many of the server's frames the client read between its first and its last DATA frame"

	| dataIndices |
	dataIndices := (1 to: self frames size) select: [ :index |
		               | frame |
		               frame := self frames at: index.
		               frame isSent and: [ frame isData ] ].
	dataIndices isEmpty ifTrue: [ ^ 0 ].
	^ (self frames copyFrom: dataIndices first to: dataIndices last) count: [ :each | each isSent not ]
]

{ #category : 'testing' }
GRPCInteropCall >> hung [

	^ response isNil and: [ error isNil ]
]

{ #category : 'testing' }
GRPCInteropCall >> isBeyondWindow [

	^ self bytesBeyondWindow > 0
]

{ #category : 'private' }
GRPCInteropCall >> libraryMethodsFrom: aContext [

	^ (aContext stack
		   select: [ :each | each method package name beginsWith: 'GRPC-' ]
		   thenCollect: [ :each | each method method ]) reject: [ :each | each package name = 'GRPC-Interop' ]
]

{ #category : 'testing' }
GRPCInteropCall >> isRaced [
	"Past the window, grpc-go either widens it, and the call ends on the WINDOW_UPDATE, or resets the stream. Which one is a race between two goroutines of the server."

	^ self isBeyondWindow and: [ self endedOnWindowUpdate or: [ self endedOnFlowControlReset ] ]
]

{ #category : 'evidence' }
GRPCInteropCall >> received [

	^ self frames reject: [ :each | each isSent ]
]

{ #category : 'accessing' }
GRPCInteropCall >> request [

	^ request
]

{ #category : 'accessing' }
GRPCInteropCall >> response [

	^ response
]

{ #category : 'executing' }
GRPCInteropCall >> runAgainst: aGRPCEndpoint within: aDuration [

	| channel done process |
	channel := self channelTo: aGRPCEndpoint.
	done := Semaphore new.
	process := [
	           [ response := channel executeUnaryRequest: request ]
		           on: Error
		           do: [ :signalled |
			           error := signalled.
			           stack := self libraryMethodsFrom: signalled signalerContext ].
	           done signal ] newProcess.
	process
		priority: Processor userBackgroundPriority;
		resume.
	(done waitTimeoutMilliseconds: aDuration asMilliSeconds) ifTrue: [
		stack := self libraryMethodsFrom: process suspendedContext.
		process terminate ]
]

{ #category : 'initialization' }
GRPCInteropCall >> setRequest: aGRPCRequest inOneWrite: aBoolean [

	request := aGRPCRequest.
	inOneWrite := aBoolean
]

{ #category : 'initialization' }
GRPCInteropCall >> setResponse: aGRPCResponse error: anError frames: aCollection [
	"An ending made up, for the tests"

	response := aGRPCResponse.
	error := anError.
	frames := aCollection
]

{ #category : 'accessing' }
GRPCInteropCall >> stack [

	^ stack ifNil: [ #(  ) ]
]

{ #category : 'evidence' }
GRPCInteropCall >> windowUpdatesReceivedOnStream: aBoolean [

	^ self received count: [ :each | each isWindowUpdate and: [ (each streamId ~= 0) = aBoolean ] ]
]

{ #category : 'evidence' }
GRPCInteropCall >> windowUpdatesSent [

	^ self frames count: [ :each | each isSent and: [ each isWindowUpdate ] ]
]
