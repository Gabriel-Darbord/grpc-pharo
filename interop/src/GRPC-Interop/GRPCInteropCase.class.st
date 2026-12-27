"
I am one line of the report: a request, what its answer must hold, and how the calls that made it ended.

	case := GRPCInteropCase
		        named: 'empty_unary'
		        request: (GRPCRequest service: 'grpc.testing.TestService' method: 'EmptyCall' payload: #[  ]).
	case
		observeStatus: 'OK';
		observeMessages: 1;
		runAgainst: (GRPCEndpoint fromString: 'http://localhost:10000') times: 10 within: 3 seconds.
	case isPassed

What the answer must hold is a list of GRPCInteropObservation. I pass when all of them are met in every call, and when the client never sent more than the server had allowed, which my GRPCInteropRecorder tells.
"
Class {
	#name : 'GRPCInteropCase',
	#superclass : 'Object',
	#instVars : [
		'name',
		'observations',
		'responseBodySize',
		'calls',
		'referenceName',
		'recorder',
		'isOnOneConnection',
		'request'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropCase class >> named: aString request: aGRPCRequest [

	^ self new
		  setName: aString request: aGRPCRequest;
		  yourself
]

{ #category : 'configuration' }
GRPCInteropCase >> beOnOneConnection [
	"Make all my calls on one connection, instead of one connection for each."

	isOnOneConnection := true
]

{ #category : 'configuration' }
GRPCInteropCase >> beOverStreams [
	"Open the connections over streams, as a user does who gives a block to streamFactory:."

	recorder useStreams
]

{ #category : 'private' }
GRPCInteropCase >> callOn: aGRPCHTTP2Connection [

	^ aGRPCHTTP2Connection executeUnaryRequest: request defaultMetadata: GRPCMetadata new userAgent: nil
]

{ #category : 'private' }
GRPCInteropCase >> callThrough: aGRPCChannel [

	^ aGRPCChannel executeUnaryRequest: request
]

{ #category : 'accessing' }
GRPCInteropCase >> calls [

	^ calls
]

{ #category : 'accessing' }
GRPCInteropCase >> envelopedRequestSize [

	^ self requestSize + GRPCInteropMessage envelopeSize
]

{ #category : 'reporting' }
GRPCInteropCase >> expectedText [

	^ ', ' join: (observations collect: [ :each | each expectedText ])
]

{ #category : 'reporting' }
GRPCInteropCase >> happenedTexts [
	"The different ways I failed"

	| texts |
	texts := calls reject: [ :each | each meets: observations ] thenCollect: [ :each | each textFor: observations ].
	recorder bytesBeyondWindow > 0 ifTrue: [
		texts add: ('Sends {1} bytes past the window of the server' format: { recorder bytesBeyondWindow asStringWithCommas }) ].
	^ texts asSet sorted
]

{ #category : 'initialization' }
GRPCInteropCase >> initialize [

	super initialize.
	observations := OrderedCollection new.
	calls := OrderedCollection new.
	recorder := GRPCInteropRecorder new.
	isOnOneConnection := false
]

{ #category : 'testing' }
GRPCInteropCase >> isOverStreams [

	^ recorder usesStreams
]

{ #category : 'testing' }
GRPCInteropCase >> isPassed [

	^ calls isNotEmpty and: [ self happenedTexts isEmpty ]
]

{ #category : 'accessing' }
GRPCInteropCase >> name [

	^ name
]

{ #category : 'expectations' }
GRPCInteropCase >> observe: aString expect: anObject by: aBlock [

	observations add: (GRPCInteropObservation named: aString expect: anObject by: aBlock)
]

{ #category : 'expectations' }
GRPCInteropCase >> observeBodySize: anInteger [

	responseBodySize := anInteger.
	self
		observe: 'payload body bytes'
		expect: anInteger
		by: [ :response | GRPCInteropMessage bodySizeOfResponse: (response payload ifNil: [ #[  ] ]) ]
]

{ #category : 'expectations' }
GRPCInteropCase >> observeMessages: anInteger [
	"A unary call that succeeds has exactly one message, one that fails has none."

	self observe: 'messages' expect: anInteger by: [ :response | response messageFrames size ]
]

{ #category : 'expectations' }
GRPCInteropCase >> observeStatus: aString [

	self observe: 'status' expect: aString by: [ :response | response status codeName ]
]

{ #category : 'accessing' }
GRPCInteropCase >> recorder [

	^ recorder
]

{ #category : 'accessing' }
GRPCInteropCase >> referenceName [
	"The case of the Go client that sends the same request, or nil. My own name unless I am told otherwise."

	^ referenceName
]

{ #category : 'accessing' }
GRPCInteropCase >> referenceName: aStringOrNil [

	referenceName := aStringOrNil
]

{ #category : 'accessing' }
GRPCInteropCase >> request [

	^ request
]

{ #category : 'accessing' }
GRPCInteropCase >> requestSize [
	"Of the message, without its envelope"

	^ request payload size
]

{ #category : 'accessing' }
GRPCInteropCase >> responseBodySize [
	"The size asked of the server, or nil when the case does not look at it"

	^ responseBodySize
]

{ #category : 'private' }
GRPCInteropCase >> run: aBlock times: anInteger within: aDuration [
	"A call that hangs is the last one: it says what the others would, and costs all of its time limit."

	anInteger timesRepeat: [
		| call |
		call := GRPCInteropCall new.
		calls add: call.
		call run: aBlock within: aDuration.
		call hasHung ifTrue: [
			call hangText: ('Hangs in call {1}. {2}' format: {
				 calls size.
				 recorder progressText }).
			^ self ] ]
]

{ #category : 'executing' }
GRPCInteropCase >> runAgainst: aGRPCEndpoint times: anInteger within: aDuration [

	[
		isOnOneConnection
			ifTrue: [ self runOnOneConnectionTo: aGRPCEndpoint times: anInteger within: aDuration ]
			ifFalse: [ self runOnConnectionsTo: aGRPCEndpoint times: anInteger within: aDuration ] ] ensure: [ recorder finishWire ]
]

{ #category : 'private' }
GRPCInteropCase >> runOnConnectionsTo: aGRPCEndpoint times: anInteger within: aDuration [

	| channel |
	channel := GRPCChannel endpoint: aGRPCEndpoint transport: recorder transport.
	self run: [ self callThrough: channel ] times: anInteger within: aDuration
]

{ #category : 'private' }
GRPCInteropCase >> runOnOneConnectionTo: aGRPCEndpoint times: anInteger within: aDuration [

	| connection |
	connection := recorder transport connectTo: aGRPCEndpoint.
	[ self run: [ self callOn: connection ] times: anInteger within: aDuration ] ensure: [ connection close ]
]

{ #category : 'initialization' }
GRPCInteropCase >> setName: aString request: aGRPCRequest [

	name := referenceName := aString.
	request := aGRPCRequest
]

{ #category : 'reporting' }
GRPCInteropCase >> title [
	"How the console names me"

	^ '{1}, sends {2} bytes' format: {
			  name.
			  self envelopedRequestSize asStringWithCommas }
]
