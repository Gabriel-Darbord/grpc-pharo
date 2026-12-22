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
GRPCInteropTest >> dataOfSize: anInteger stream: anId [

	^ self frameOfType: 0 stream: anId payload: (ByteArray new: anInteger)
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
GRPCInteropTest >> textsOf: aCase withMessages: messages [
	"What is wrong with an answer that holds these messages"

	aCase calls
		removeAll;
		add: (GRPCInteropCall new response: (self okResponseWithMessages: messages)).
	^ aCase happenedTexts
]

{ #category : 'private' }
GRPCInteropTest >> windowUpdateBy: anInteger stream: anId [

	^ self frameOfType: 8 stream: anId payload: (ByteArray streamContents: [ :stream | stream nextNumber: 4 put: anInteger ])
]
