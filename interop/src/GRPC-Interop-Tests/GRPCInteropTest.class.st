"
I check that the harness judges an answer and tells an ending as it should, on answers and frames made up here. I need no server; interop/run.sh runs me before the cases.
"
Class {
	#name : 'GRPCInteropTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Interop-Tests',
	#package : 'GRPC-Interop-Tests'
}

{ #category : 'private' }
GRPCInteropTest >> caseWithCalls: aCollection [

	| case |
	case := self runner uploadCases first.
	case calls addAll: aCollection.
	^ case
]

{ #category : 'private' }
GRPCInteropTest >> failedCallSending: anInteger thenReading: aFrame [
	"A call that wrote a DATA frame of the size given, read the frame given, and signalled"

	^ (GRPCInteropCall request: nil inOneWrite: false)
		  setResponse: nil
		  error: (GRPCProtocolError new messageText: aFrame typeName)
		  frames: {
				  (GRPCInteropFrame sent: true type: 0 flags: 1 streamId: 1 payload: (ByteArray new: anInteger)).
				  aFrame }
]

{ #category : 'private' }
GRPCInteropTest >> okResponseWithMessages: aCollection [

	^ GRPCResponse new
		  status: GRPCStatus ok;
		  messageFrames: (aCollection collect: [ :each | GRPCMessageFrame payload: each compressed: false ]);
		  yourself
]

{ #category : 'private' }
GRPCInteropTest >> reportWithCalls: aCollection [
	"The text of a report in which every case had the calls given"

	| environment runner |
	runner := self runner.
	runner allCases do: [ :each | each calls addAll: aCollection ].
	environment := Dictionary new.
	runner standardCases do: [ :each |
		each referenceName ifNotNil: [ :name | environment at: 'INTEROP_REFERENCE_' , name put: 'pass' ] ].
	#( 'INTEROP_COMMIT' 'INTEROP_GRPC_GO' 'INTEROP_PHARO' ) do: [ :each | environment at: each put: 'any' ].
	environment at: 'INTEROP_CHECKOUT' put: FileSystem memory root.
	^ String streamContents: [ :stream |
		  (GRPCInteropReport on: runner)
			  environment: environment;
			  writeOn: stream ]
]

{ #category : 'private' }
GRPCInteropTest >> resetCode: anInteger [

	^ GRPCInteropFrame sent: false type: 3 flags: 0 streamId: 1 payload: {
			  0.
			  0.
			  0.
			  anInteger } asByteArray
]

{ #category : 'private' }
GRPCInteropTest >> runner [

	^ GRPCInteropRunner endpoint: nil
]

{ #category : 'private' }
GRPCInteropTest >> should: aCase pass: aBoolean withMessages: aCollection [

	| call |
	call := (GRPCInteropCall request: nil inOneWrite: false)
		        setResponse: (self okResponseWithMessages: aCollection)
		        error: nil
		        frames: #(  ).
	self assert: (aCase isPassedBy: call) equals: aBoolean
]

{ #category : 'tests' }
GRPCInteropTest >> testDecodeRefusesTruncatedBytes [

	| whole |
	whole := GRPCInteropMessage requestWithBodySize: 300.
	self assert: (GRPCInteropMessage bodySizeOfResponse: #[ 10 3 18 1 0 ]) equals: 1.
	1 to: whole size - 1 do: [ :size | self should: [ GRPCInteropMessage decode: (whole first: size) ] raise: Error ].
	self should: [ GRPCInteropMessage bodySizeOfResponse: #[ 10 3 18 2 0 ] ] raise: Error
]

{ #category : 'tests' }
GRPCInteropTest >> testDownloadNeedsItsWholeBody [
	"The answer has the layout of a request with a body, but for the number of its field."

	| case whole |
	case := self runner downloadCases fourth.
	self assert: case responseBodySize equals: 65522.
	whole := GRPCInteropMessage field: 1 bytes: (GRPCInteropMessage field: 2 bytes: (ByteArray new: 65522)).
	self should: case pass: true withMessages: { whole }.
	self should: case pass: false withMessages: { whole allButLast }.
	self should: case pass: false withMessages: { (GRPCInteropMessage field: 1 bytes: (GRPCInteropMessage field: 2 bytes: (ByteArray new: 65523)) allButLast) }
]

{ #category : 'tests' }
GRPCInteropTest >> testOkNeedsExactlyOneMessage [

	{
		self runner standardCases first.
		self runner uploadCases first } do: [ :each |
		self should: each pass: false withMessages: #(  ).
		self should: each pass: true withMessages: #( #[  ] ).
		self should: each pass: false withMessages: #( #[  ] #[  ] ) ]
]

{ #category : 'tests' }
GRPCInteropTest >> testRaceReportsItsCommonEnding [

	| reset update case |
	reset := self failedCallSending: 65536 thenReading: (self resetCode: 3).
	update := self failedCallSending: 65536 thenReading: self windowUpdate.
	case := self caseWithCalls: {
			        update.
			        update.
			        reset }.
	self assert: (case causes collect: [ :each | each letter ]) equals: #( 'A' ).
	self assert: case happenedTexts size equals: 1.
	self assert: (case happenedTexts first includesSubstring: 'WINDOW_UPDATE').
	self assert: (case endings occurrencesOf: 'Signals `GRPCProtocolError`: RST_STREAM') equals: 1.
	case := self caseWithCalls: {
			        update.
			        reset.
			        reset }.
	self assert: (case causes collect: [ :each | each letter ]) equals: #( 'B' ).
	self assert: (case happenedTexts first includesSubstring: 'RST_STREAM')
]

{ #category : 'tests' }
GRPCInteropTest >> testEvenRaceReportsBothEndings [

	| case |
	case := self caseWithCalls: {
			        (self failedCallSending: 65536 thenReading: self windowUpdate).
			        (self failedCallSending: 65536 thenReading: (self resetCode: 3)) }.
	self assert: (case causes collect: [ :each | each letter ]) equals: #( 'A' 'B' ).
	self assert: case happenedTexts size equals: 2.
	self assert: (case happenedTexts noneSatisfy: [ :each | each includesSubstring: 'more frequent' ])
]

{ #category : 'tests' }
GRPCInteropTest >> testOverrunIsReportedHoweverRareItsReset [
	"The causes, the verdicts and the next steps agree, when the reset is in the minority everywhere and when it never comes."

	| reset update |
	update := self failedCallSending: 65536 thenReading: self windowUpdate.
	reset := self failedCallSending: 65536 thenReading: (self resetCode: 3).
	{
		{ update. update. reset }.
		{ update } } do: [ :calls |
		| report |
		report := self reportWithCalls: calls.
		self assert: (report includesSubstring: 'Confirmed: cause B').
		self assert: (report includesSubstring: '### B. ').
		self assert: (report includesSubstring: '- B. ') ].
	"Within the window there is no overrun to report."
	self deny: ((self reportWithCalls: { (self failedCallSending: 16383 thenReading: self windowUpdate) }) includesSubstring: 'cause B |')
]

{ #category : 'tests' }
GRPCInteropTest >> testRareUnknownEndingIsReported [
	"The rule for the race hides no other failure."

	| case update |
	update := self failedCallSending: 65536 thenReading: self windowUpdate.
	case := self caseWithCalls: {
			        update.
			        update.
			        (self failedCallSending: 65536 thenReading: (self resetCode: 2)) }.
	self assert: (case causes collect: [ :each | each letter ]) equals: #( 'A' '?' ).
	self assert: case happenedTexts size equals: 2
]

{ #category : 'private' }
GRPCInteropTest >> windowUpdate [

	^ GRPCInteropFrame sent: false type: 8 flags: 0 streamId: 1 payload: #[ 0 0 64 0 ]
]
