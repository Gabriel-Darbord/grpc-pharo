"
I am one line of the report: a request, what its answer must hold, and how the calls that made it ended.

What the answer must hold is a list of named observations, each with the value expected and a block that reads the value from a GRPCResponse. A call passes when every observation gives the expected value.
"
Class {
	#name : 'GRPCInteropCase',
	#superclass : 'Object',
	#instVars : [
		'name',
		'method',
		'service',
		'message',
		'metadata',
		'observations',
		'responseBodySize',
		'calls',
		'inOneWrite'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropCase class >> named: aString [

	^ self new
		  name: aString;
		  yourself
]

{ #category : 'evidence' }
GRPCInteropCase >> calls [

	^ calls
]

{ #category : 'evidence' }
GRPCInteropCase >> causes [
	"One for each way the calls failed, in the order of the report. A failure I do not know has the unknown cause: it must be looked at, not guessed."

	| found |
	found := (self failures flatCollect: [ :each | GRPCInteropCause of: each ]) asSet.
	^ GRPCInteropCause all select: [ :each | found includes: each ]
]

{ #category : 'evidence' }
GRPCInteropCase >> envelopedRequestSize [

	^ message size + GRPCInteropMessage envelopeSize
]

{ #category : 'reporting' }
GRPCInteropCase >> expectedText [

	^ self textFor: [ :each | each second ]
]

{ #category : 'evidence' }
GRPCInteropCase >> failures [

	^ calls reject: [ :each | self isPassedBy: each ]
]

{ #category : 'reporting' }
GRPCInteropCase >> happenedTexts [
	"The different ways the calls ended, without how often"

	^ (calls collect: [ :each | self textForCall: each ]) asSet asSortedCollection asArray
]

{ #category : 'initialization' }
GRPCInteropCase >> initialize [

	super initialize.
	service := 'grpc.testing.TestService'.
	method := 'UnaryCall'.
	message := #[  ].
	metadata := GRPCMetadata new.
	observations := OrderedCollection new.
	calls := OrderedCollection new.
	inOneWrite := false
]

{ #category : 'accessing' }
GRPCInteropCase >> inOneWrite [
	"Give the request to TCP in one piece, see GRPCInteropWire>>#holdWrites."

	inOneWrite := true
]

{ #category : 'testing' }
GRPCInteropCase >> isInOneWrite [

	^ inOneWrite
]

{ #category : 'testing' }
GRPCInteropCase >> isPassed [

	^ calls isNotEmpty and: [ self failures isEmpty ]
]

{ #category : 'testing' }
GRPCInteropCase >> isPassedBy: aCall [

	^ aCall response
		  ifNil: [ false ]
		  ifNotNil: [ :response |
			  observations allSatisfy: [ :each | each second = (each third value: response) ] ]
]

{ #category : 'accessing' }
GRPCInteropCase >> message [

	^ message
]

{ #category : 'accessing' }
GRPCInteropCase >> message: aByteArray [

	message := aByteArray
]

{ #category : 'accessing' }
GRPCInteropCase >> metadataAt: aString put: aValue [

	metadata addKey: aString value: aValue
]

{ #category : 'accessing' }
GRPCInteropCase >> method: aString [

	method := aString
]

{ #category : 'accessing' }
GRPCInteropCase >> name [

	^ name
]

{ #category : 'accessing' }
GRPCInteropCase >> name: aString [

	name := aString
]

{ #category : 'expectations' }
GRPCInteropCase >> observe: aString expect: anObject by: aBlock [

	observations add: {
			aString.
			anObject.
			aBlock }
]

{ #category : 'expectations' }
GRPCInteropCase >> observeBodySize: anInteger [

	responseBodySize := anInteger.
	self observe: 'payload body bytes' expect: anInteger by: [ :response |
		GRPCInteropMessage bodySizeOfResponse: (response payload ifNil: [ #[  ] ]) ]
]

{ #category : 'expectations' }
GRPCInteropCase >> observeStatus: aString [

	self observe: 'status' expect: aString by: [ :response | response status codeName ]
]

{ #category : 'private' }
GRPCInteropCase >> request [

	^ (GRPCRequest service: service method: method payload: message)
		  metadata: metadata;
		  yourself
]

{ #category : 'accessing' }
GRPCInteropCase >> responseBodySize [
	"The size asked of the server, or nil when the case does not look at it"

	^ responseBodySize
]

{ #category : 'executing' }
GRPCInteropCase >> runAgainst: aGRPCEndpoint times: anInteger within: aDuration [
	"A call that hangs is the last one: it says what the others would, and costs all of its time limit."

	anInteger timesRepeat: [
		| call |
		call := GRPCInteropCall request: self request inOneWrite: inOneWrite.
		calls add: call.
		call runAgainst: aGRPCEndpoint within: aDuration.
		call hung ifTrue: [ ^ self ] ]
]

{ #category : 'accessing' }
GRPCInteropCase >> service: aString [

	service := aString
]

{ #category : 'private' }
GRPCInteropCase >> textFor: aBlock [

	^ ', ' join: (observations collect: [ :each |
			   | value |
			   value := aBlock value: each.
			   each first , ' ' , (value isInteger
				    ifTrue: [ GRPCInteropReport integer: value ]
				    ifFalse: [ '`' , (value isString
						      ifTrue: [ STON toString: value ]
						      ifFalse: [ value printString ]) , '`' ]) ])
]

{ #category : 'private' }
GRPCInteropCase >> textForCall: aCall [

	aCall response ifNotNil: [ :response | ^ self textFor: [ :each | each third value: response ] ].
	"Which of the two ways a call past the window ends is a race in the server, so that a run may miss one of them."
	(aCall isBeyondWindow and: [ aCall endedOnWindowUpdate or: [ aCall endedOnFlowControlReset ] ]) ifTrue: [
		^ 'Fails in one of two ways, by a race in the server: signals `GRPCProtocolError` on a WINDOW_UPDATE of the stream, or `GRPCTransportError` on an RST_STREAM with error code 3' ].
	aCall error ifNotNil: [ :error | ^ 'Signals `' , error class name , '`: ' , error messageText asString ].
	^ 'Hangs. ' , (GRPCInteropCause of: aCall) first stopText
]
