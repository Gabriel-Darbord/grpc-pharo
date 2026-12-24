"
I check that the harness judges a call as it should, on answers and frames made up here. I need no server: interop/run.sh runs me before the cases.
"
Class {
	#name : 'GRPCInteropTest',
	#superclass : 'TestCase',
	#instVars : [
		'runner'
	],
	#category : 'GRPC-Interop-Tests',
	#package : 'GRPC-Interop-Tests'
}

{ #category : 'private' }
GRPCInteropTest >> answerWithBodySizes: sizes [

	^ GRPCInteropStreamAnswer new
		  status: GRPCStatus ok;
		  messages:
			  (sizes collect: [ :each | GRPCInteropMessage field: 1 bytes: (GRPCInteropMessage field: 2 bytes: (ByteArray new: each)) ]);
		  yourself
]

{ #category : 'private' }
GRPCInteropTest >> dataOfSize: anInteger stream: anId [

	^ self frameOfType: 0 stream: anId payload: (ByteArray new: anInteger)
]

{ #category : 'helpers' }
GRPCInteropTest >> end: aGRPCInteropHandshakeCase with: aBlock seen: aNumberOfBytes calls: aNumberOfCalls [
	"The block is the call."

	aGRPCInteropHandshakeCase
		run: aBlock times: 1 within: 1 second;
		noteSeen: (Dictionary newFromPairs: {
						 'bytes'.
						 aNumberOfBytes.
						 'calls'.
						 aNumberOfCalls.
						 'open'.
						 0 })
]

{ #category : 'private' }
GRPCInteropTest >> frameOfType: typeInteger stream: anId payload: aByteArray [

	^ ByteArray streamContents: [ :stream |
		  stream
			  nextNumber: 3 put: aByteArray size;
			  nextPut: typeInteger;
			  nextPut: 0;
			  nextNumber: 4 put: anId;
			  nextPutAll: aByteArray ]
]

{ #category : 'helpers' }
GRPCInteropTest >> handshakeCaseThatPasses: aBoolean goClient: aString [

	^ GRPCInteropHandshakeCase
		  from: (Dictionary newFromPairs: {
					   'name'.
					   'a server'.
					   'port'.
					   443.
					   'serverName'.
					   'localhost'.
					   'authorities'.
					   'authority.pem'.
					   'certificate'.
					   ''.
					   'passes'.
					   aBoolean.
					   'goClient'.
					   aString })
		  servers: (GRPCInteropTLSServers in: FileSystem memory root driverUrl: '')
]

{ #category : 'private' }
GRPCInteropTest >> okResponseWithMessages: messages [

	^ GRPCResponse new
		  status: GRPCStatus ok;
		  messageFrames: (messages collect: [ :each | GRPCMessageFrame payload: each compressed: false ]);
		  yourself
]

{ #category : 'running' }
GRPCInteropTest >> setUp [

	super setUp.
	runner := GRPCInteropRunner endpoint: nil
]

{ #category : 'private' }
GRPCInteropTest >> settingsWithInitialWindow: anInteger [

	^ self frameOfType: 4 stream: 0 payload: (ByteArray streamContents: [ :stream |
		   stream
			   nextNumber: 2 put: 4;
			   nextNumber: 4 put: anInteger ])
]

{ #category : 'tests' }
GRPCInteropTest >> testBodySizeOfResponse [

	self assert: (GRPCInteropMessage bodySizeOfResponse: #[  ]) equals: 0.
	self assert: (GRPCInteropMessage bodySizeOfResponse: #[ 10 3 18 1 0 ]) equals: 1.
	self
		should: [ GRPCInteropMessage bodySizeOfResponse: #[ 10 3 18 2 0 ] ]
		raise: Error
		whoseDescriptionIncludes: 'Truncated protobuf field'
		description: 'A payload that is cut short is read as a whole one'
]

{ #category : 'tests' }
GRPCInteropTest >> testCallKeepsWhatWasSignalled [

	| call |
	call := GRPCInteropCall new.
	call run: [ GRPCProtocolError signal: 'no' ] within: 1 second.
	self deny: call hasHung.
	self assert: (call textFor: #(  )) equals: 'Signals GRPCProtocolError: no'
]

{ #category : 'tests' }
GRPCInteropTest >> testCallThatHangsIsStopped [

	| call unwound |
	unwound := false.
	call := GRPCInteropCall new.
	call run: [ [ Semaphore new wait ] ensure: [ unwound := true ] ] within: 50 milliSeconds.
	self assert: call hasHung.
	self assert: unwound
]

{ #category : 'tests' }
GRPCInteropTest >> testCaseFailsWhenItsClientWritesPastTheWindow [
	"Also when the server forgives it, and answers"

	| case |
	case := runner uploadCases first.
	self assertEmpty: (self textsOf: case withMessages: #( #[  ] )).
	(case recorder record: nil) noteSent: (self dataOfSize: 65536 stream: 1).
	case recorder finishWire.
	self assert: case happenedTexts equals: #( 'Sends 1 bytes past the window of the server' ).
	self deny: case isPassed
]

{ #category : 'tests' }
GRPCInteropTest >> testCaseNeedsACall [

	self deny: runner uploadCases first isPassed
]

{ #category : 'tests' }
GRPCInteropTest >> testDecodeRefusesTruncatedBytes [

	| whole |
	whole := GRPCInteropMessage requestWithBodySize: 300.
	1 to: whole size - 1 do: [ :size |
		self
			should: [ GRPCInteropMessage decode: (whole first: size) ]
			raise: Error
			whoseDescriptionIncludes: 'Truncated protobuf'
			description: ('The first {1} bytes are read as a whole message' format: { size }) ]
]

{ #category : 'tests' }
GRPCInteropTest >> testDownloadNeedsItsWholeBody [
	"The answer has the layout of a request with a body, but for the number of its field."

	| case whole longer |
	case := runner downloadCases fourth.
	self assert: case responseBodySize equals: 65522.
	whole := GRPCInteropMessage field: 1 bytes: (GRPCInteropMessage field: 2 bytes: (ByteArray new: 65522)).
	longer := GRPCInteropMessage field: 1 bytes: (GRPCInteropMessage field: 2 bytes: (ByteArray new: 65523)).
	self assertEmpty: (self textsOf: case withMessages: { whole }).
	self
		assert: (self textsOf: case withMessages: { longer })
		equals: #( 'status `''OK''`, messages `1`, payload body bytes `65523`' ).
	{
		whole allButLast.
		longer allButLast } do: [ :truncated |
			self
				assert: (self textsOf: case withMessages: { truncated })
				equals: #( 'status `''OK''`, messages `1`, payload body bytes `''unreadable: Error: Truncated protobuf field''`' ) ]
]

{ #category : 'tests - TLS' }
GRPCInteropTest >> testGoClientHasToAgree [

	| case |
	case := self handshakeCaseThatPasses: true goClient: 'refuses'.
	self
		end: case
		with: [ self okResponseWithMessages: #( #[  ] ) ]
		seen: 100
		calls: 1.
	self assertEmpty: case happenedTexts.
	self deny: case isPassed
]

{ #category : 'tests' }
GRPCInteropTest >> testHealthStatusOfResponse [

	self assert: (GRPCInteropMessage healthStatusOfResponse: #[  ]) equals: 'UNKNOWN'.
	self assert: (GRPCInteropMessage healthStatusOfResponse: #[ 8 3 ]) equals: 'SERVICE_UNKNOWN'
]

{ #category : 'tests' }
GRPCInteropTest >> testNewInitialWindowChangesOpenStreams [

	| wire |
	wire := GRPCInteropWire on: nil.
	wire
		noteSent: (self dataOfSize: 100 stream: 1);
		noteReceived: (self settingsWithInitialWindow: 103);
		noteSent: (self dataOfSize: 5 stream: 1).
	self assert: wire bytesBeyondWindow equals: 2
]

{ #category : 'tests' }
GRPCInteropTest >> testOkNeedsExactlyOneMessage [

	{
		runner standardCases first.
		runner uploadCases first } do: [ :case |
			self assertEmpty: (self textsOf: case withMessages: #( #[  ] )).
			self denyEmpty: (self textsOf: case withMessages: #(  )).
			self denyEmpty: (self textsOf: case withMessages: #( #[  ] #[  ] )) ]
]

{ #category : 'tests' }
GRPCInteropTest >> testRunnerNamesTheStandardCasesThatDidNotRun [
	"Also one that is there and made no call"

	| missing |
	missing := runner missingCaseNames.
	self assert: missing size equals: 16.
	runner standardCases do: [ :each | each calls add: GRPCInteropCall new ].
	runner streamCases do: [ :each | each calls add: GRPCInteropCall new ].
	self assertEmpty: runner missingCaseNames.
	(runner streamCases detect: [ :each | each name = 'ping_pong' ]) calls removeAll.
	self assert: runner missingCaseNames asArray equals: #( 'ping_pong (stream)' ).
	self deny: runner hasPassed
]

{ #category : 'tests - TLS' }
GRPCInteropTest >> testServerMustBeRefusedBeforeItReadsAnything [

	| case refusal |
	refusal := [ GRPCTransportError signal: 'No' ].
	case := self handshakeCaseThatPasses: false goClient: 'refuses'.
	self
		end: case
		with: refusal
		seen: 0
		calls: 0.
	self assert: case isPassed.
	self
		end: case
		with: refusal
		seen: 1
		calls: 0.
	self deny: case isPassed
]

{ #category : 'tests - TLS' }
GRPCInteropTest >> testServerMustBeRefusedWithTheErrorOfTheTransport [

	| case |
	case := self handshakeCaseThatPasses: false goClient: 'refuses'.
	self
		end: case
		with: [ Error signal: 'No' ]
		seen: 0
		calls: 0.
	self deny: case isPassed
]

{ #category : 'tests - TLS' }
GRPCInteropTest >> testServerThatIsAcceptedByMistakeFails [

	| case |
	case := self handshakeCaseThatPasses: false goClient: 'refuses'.
	self
		end: case
		with: [ self okResponseWithMessages: #( #[  ] ) ]
		seen: 100
		calls: 1.
	self deny: case isPassed.
	self assert: (case happenedTexts includes: 'The server is accepted')
]

{ #category : 'tests' }
GRPCInteropTest >> testStreamNeedsItsMessagesInOrder [

	| case |
	case := GRPCInteropStreamCases new serverStreaming.
	self assertEmpty: (self textsOf: case withAnswer: (self answerWithBodySizes: #( 31415 9 2653 58979 ))).
	#( #( 31415 9 2653 ) #( 9 31415 2653 58979 ) #( 31415 9 2653 58979 0 ) #(  ) ) do: [ :sizes |
		self denyEmpty: (self textsOf: case withAnswer: (self answerWithBodySizes: sizes)) ]
]

{ #category : 'tests' }
GRPCInteropTest >> testStreamedDeadlineCountsAsItsStatus [

	| case answer |
	case := GRPCInteropStreamCases new timeoutOnSleepingServer.
	answer := case answerOf: [ GRPCDeadlineExceeded signal: 'late' ].
	self assert: answer status codeName equals: 'DEADLINE_EXCEEDED'.
	self assertEmpty: (self textsOf: case withAnswer: answer).
	self denyEmpty: (self textsOf: case withAnswer: (self answerWithBodySizes: #(  )))
]

{ #category : 'tests' }
GRPCInteropTest >> testStreamedMessagesAreEncodedAsTheDescriptionsAsk [

	self assert: (GRPCInteropMessage streamingRequestWithResponseSize: 9) equals: #[ 18 2 8 9 ].
	self assert: (GRPCInteropMessage streamingInputWithBodySize: 2) equals: #[ 10 4 18 2 0 0 ].
	self assert: (GRPCInteropMessage aggregatedSizeOfResponse: #[ 8 172 2 ]) equals: 300.
	self assert: (GRPCInteropMessage healthRequestFor: 'ab') equals: #[ 10 2 97 98 ]
]

{ #category : 'tests' }
GRPCInteropTest >> testWatchNeedsEachStatusAndTheEndOnTheServer [

	| case answer |
	case := (GRPCInteropHealth endpoint: nil driverUrl: nil) watchCase.
	answer := GRPCInteropStreamAnswer new
		          status: (GRPCStatus code: 1 message: '' details: nil);
		          messages: #( #[ 8 3 ] #[ 8 1 ] #[ 8 2 ] );
		          yourself.
	self denyEmpty: (self textsOf: case withAnswer: answer).
	answer note: 'context canceled' as: 'the server saw'.
	self assertEmpty: (self textsOf: case withAnswer: answer).
	answer messages: #( #[ 8 3 ] #[ 8 2 ] ).
	self denyEmpty: (self textsOf: case withAnswer: answer)
]

{ #category : 'tests' }
GRPCInteropTest >> testWireCutsFramesThatArriveInPieces [

	| bytes wire |
	bytes := self dataOfSize: 20 stream: 1.
	wire := GRPCInteropWire on: nil.
	wire
		noteReceived: (bytes first: 5);
		noteSent: (self dataOfSize: 3 stream: 1);
		noteReceived: (bytes allButFirst: 5) , (bytes first: 12);
		noteReceived: (bytes allButFirst: 12).
	self assert: (wire frames collect: [ :each | each size ]) equals: #( 3 20 20 ).
	self assert: wire dataBytesSent equals: 3.
	self assert: wire dataBytesRead equals: 40
]

{ #category : 'tests' }
GRPCInteropTest >> testWireFollowsTheWindowsOfTheServer [
	"The window of the stream starts at 100, by the SETTINGS. Credit counts from when the client has read it."

	| wire |
	wire := GRPCInteropWire on: nil.
	wire
		noteSent: GRPCHTTP2FrameWriter connectionPreface asByteArray;
		noteReceived: (self settingsWithInitialWindow: 100);
		noteSent: (self dataOfSize: 100 stream: 1);
		noteReceived: (self windowUpdateBy: 5 stream: 1);
		noteSent: (self dataOfSize: 5 stream: 1);
		noteSent: (self dataOfSize: 100 stream: 3).
	self assert: wire bytesBeyondWindow equals: 0.
	wire
		noteSent: (self dataOfSize: 7 stream: 3);
		noteReceived: (self windowUpdateBy: 9 stream: 3).
	self assert: wire bytesBeyondWindow equals: 7
]

{ #category : 'private' }
GRPCInteropTest >> textsOf: aCase withAnswer: aGRPCResponse [
	"What is wrong with this answer"

	aCase calls
		removeAll;
		add: (GRPCInteropCall new response: aGRPCResponse).
	^ aCase happenedTexts
]

{ #category : 'private' }
GRPCInteropTest >> textsOf: aCase withMessages: messages [
	"What is wrong with an answer that holds these messages"

	^ self textsOf: aCase withAnswer: (self okResponseWithMessages: messages)
]

{ #category : 'private' }
GRPCInteropTest >> windowUpdateBy: anInteger stream: anId [

	^ self frameOfType: 8 stream: anId payload: (ByteArray streamContents: [ :stream | stream nextNumber: 4 put: anInteger ])
]
