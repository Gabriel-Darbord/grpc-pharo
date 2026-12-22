"
I am one line of the report: a request, what its answer must hold, and how the calls that made it ended.

What the answer must hold is a list of named observations, each with the value expected and a block that reads the value from a GRPCResponse. I pass when every observation of every call gives the expected value, and the client never sent more than the server allowed.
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
		'referenceName',
		'onOneConnection',
		'wire',
		'hangText',
		'bytesBeyondWindow'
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
GRPCInteropCase >> bytesBeyondWindow [
	"The most that any of my calls wrote past the window of the server"

	^ bytesBeyondWindow
]

{ #category : 'accessing' }
GRPCInteropCase >> bytesBeyondWindow: anInteger [

	bytesBeyondWindow := anInteger
]

{ #category : 'evidence' }
GRPCInteropCase >> calls [

	^ calls
]

{ #category : 'evidence' }
GRPCInteropCase >> envelopedRequestSize [

	^ message size + GRPCInteropMessage envelopeSize
]

{ #category : 'reporting' }
GRPCInteropCase >> expectedText [

	^ self textFor: [ :each | each second ]
]

{ #category : 'reporting' }
GRPCInteropCase >> happenedTexts [
	"The different ways I failed"

	| texts |
	texts := (calls reject: [ :each | self isPassedBy: each ] thenCollect: [ :each | self textForCall: each ]) asSet.
	bytesBeyondWindow > 0 ifTrue: [
		texts add: 'Sends ' , (GRPCInteropReport integer: bytesBeyondWindow) , ' bytes past the window of the server' ].
	^ texts asSortedCollection asArray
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
	inOneWrite := onOneConnection := false.
	bytesBeyondWindow := 0
]

{ #category : 'accessing' }
GRPCInteropCase >> inOneWrite [
	"Give the bytes to TCP in one piece, see GRPCInteropWire>>#holdWrites."

	inOneWrite := true
]

{ #category : 'testing' }
GRPCInteropCase >> isInOneWrite [

	^ inOneWrite
]

{ #category : 'testing' }
GRPCInteropCase >> isPassed [

	^ calls isNotEmpty and: [ self happenedTexts isEmpty ]
]

{ #category : 'testing' }
GRPCInteropCase >> isPassedBy: aCall [

	^ aCall response
		  ifNil: [ false ]
		  ifNotNil: [ :response |
			  observations allSatisfy: [ :each | each second = (self valueOf: each in: response) ] ]
]

{ #category : 'private' }
GRPCInteropCase >> measureWire [
	"Keeps the number, and forgets the bytes, which can be many."

	wire ifNil: [ ^ self ].
	bytesBeyondWindow := bytesBeyondWindow max: wire bytesBeyondWindow.
	wire := nil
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
GRPCInteropCase >> onOneConnection [
	"Make all my calls on one connection, instead of one connection for each."

	onOneConnection := true
]

{ #category : 'private' }
GRPCInteropCase >> recordingTransport [

	| transport |
	transport := GRPCHTTP2Transport new.
	^ transport
		  streamFactory: [ :endpoint |
			  self measureWire.
			  wire := GRPCInteropWire on: (transport openDefaultStreamTo: endpoint timeoutSeconds: transport defaultSocketTimeoutSeconds).
			  inOneWrite ifTrue: [ wire holdWrites ].
			  wire ];
		  yourself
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

	| transport connection execution |
	transport := self recordingTransport.
	execution := onOneConnection
		             ifTrue: [
			             connection := transport connectTo: aGRPCEndpoint.
			             [ connection executeUnaryRequest: self request defaultMetadata: GRPCMetadata new userAgent: nil ] ]
		             ifFalse: [
			             [ (GRPCChannel endpoint: aGRPCEndpoint transport: transport) executeUnaryRequest: self request ] ].
	[
	1 to: anInteger do: [ :index |
		| call |
		call := calls add: GRPCInteropCall new.
		call run: execution within: aDuration.
		call hung ifTrue: [
			hangText := 'Hangs in call ' , index printString , '. ' , self wireText.
			^ self ] ] ] ensure: [
		self measureWire.
		connection ifNotNil: [ connection close ] ]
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
	^ hangText
]

{ #category : 'private' }
GRPCInteropCase >> valueOf: anObservation in: aGRPCResponse [
	"An answer that cannot be read is a value too, and never the one expected."

	^ [ anObservation third value: aGRPCResponse ]
		  on: Error
		  do: [ :error | 'unreadable: ' , error messageText asString ]
]

{ #category : 'private' }
GRPCInteropCase >> wireText [
	"Where a call that hangs has stopped"

	wire ifNil: [ ^ 'The client did not connect.' ].
	^ 'Until then the client sent ' , (GRPCInteropReport integer: (wire dataBytesSent: true)) , ' bytes of DATA and read '
	  , (GRPCInteropReport integer: (wire dataBytesSent: false)) , '.'
]
