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
		'inOneWrite',
		'referenceName'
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
	"One for each reported way the calls failed, in the order of the report. A failure I do not know has the unknown cause: it must be looked at, not guessed."

	| found |
	found := (self reportedCalls reject: [ :each | self isPassedBy: each ] thenCollect: [ :each | GRPCInteropCause of: each ]) asSet.
	^ GRPCInteropCause all select: [ :each | found includes: each ]
]

{ #category : 'evidence' }
GRPCInteropCase >> causesSeen [
	"What ended any of my failed calls, however rare, and the faults my calls show without having ended by them"

	| found |
	found := (self failures collect: [ :each | GRPCInteropCause of: each ]) asSet.
	^ GRPCInteropCause all select: [ :cause |
		  (found includes: cause) or: [ calls anySatisfy: [ :each | cause isShownBy: each ] ] ]
]

{ #category : 'evidence' }
GRPCInteropCase >> envelopedRequestSize [

	^ message size + GRPCInteropMessage envelopeSize
]

{ #category : 'reporting' }
GRPCInteropCase >> endings [
	"How often the calls ended in each way. For the console: past the window the counts differ from run to run."

	^ (calls collect: [ :each | self textForCall: each ]) asBag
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
	"The different ways the reported calls ended"

	^ (self reportedCalls collect: [ :each |
		   (self textForCall: each) , (each isRaced
			    ifTrue: [ self raceText ]
			    ifFalse: [ '' ]) ]) asSet asSortedCollection asArray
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
			  observations allSatisfy: [ :each | each second = (self valueOf: each in: response) ] ]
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

	name := referenceName := aString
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
GRPCInteropCase >> observeMessages: anInteger [
	"A unary call that succeeds has exactly one message, one that fails has none."

	self observe: 'messages' expect: anInteger by: [ :response | response messageFrames size ]
]

{ #category : 'expectations' }
GRPCInteropCase >> observeStatus: aString [

	self observe: 'status' expect: aString by: [ :response | response status codeName ]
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

{ #category : 'private' }
GRPCInteropCase >> raceText [

	^ self resetsInExcess = 0
		  ifTrue: [ ', as often as the other ending of the race' ]
		  ifFalse: [ ', the more frequent ending of the race' ]
]

{ #category : 'evidence' }
GRPCInteropCase >> reportedCalls [
	"All my calls, but where a race in the server gave its two endings, those with the more frequent one only: the other may come or not from one run to the next. When neither is more frequent, both are reported. Any other ending is reported, were it of a single call."

	| excess |
	excess := self resetsInExcess.
	excess = 0 ifTrue: [ ^ calls ].
	^ calls reject: [ :each | each isRaced and: [ each endedOnFlowControlReset ~= (excess > 0) ] ]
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

{ #category : 'private' }
GRPCInteropCase >> resetsInExcess [
	"How many more calls the race ended by a reset than by a WINDOW_UPDATE"

	| raced resets |
	raced := calls select: [ :each | each isRaced ].
	resets := raced count: [ :each | each endedOnFlowControlReset ].
	^ resets * 2 - raced size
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

	aCall response ifNotNil: [ :response | ^ self textFor: [ :each | self valueOf: each in: response ] ].
	aCall error ifNotNil: [ :error | ^ 'Signals `' , error class name , '`: ' , error messageText asString ].
	^ 'Hangs. ' , ((GRPCInteropCause of: aCall) stopText ifNil: [ 'See the cause.' ])
]

{ #category : 'private' }
GRPCInteropCase >> valueOf: anObservation in: aGRPCResponse [
	"An answer that cannot be read is a value too, and never the one expected."

	^ [ anObservation third value: aGRPCResponse ]
		  on: Error
		  do: [ :error | 'unreadable: ' , error messageText asString ]
]
