"
I check that the harness judges a call as it should, on answers and frames made up here. I need no server; interop/run.sh runs me before the cases.
"
Class {
	#name : 'GRPCInteropTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Interop-Tests',
	#package : 'GRPC-Interop-Tests'
}

{ #category : 'private' }
GRPCInteropTest >> frame: typeInteger stream: anId payload: aByteArray [

	^ ByteArray streamContents: [ :stream |
		  stream
			  nextPut: 0;
			  nextPut: aByteArray size // 256;
			  nextPut: aByteArray size \\ 256;
			  nextPut: typeInteger;
			  nextPutAll: #[ 0 0 0 0 ];
			  nextPut: anId;
			  nextPutAll: aByteArray ]
]

{ #category : 'private' }
GRPCInteropTest >> okResponseWithMessages: aCollection [

	^ GRPCResponse new
		  status: GRPCStatus ok;
		  messageFrames: (aCollection collect: [ :each | GRPCMessageFrame payload: each compressed: false ]);
		  yourself
]

{ #category : 'private' }
GRPCInteropTest >> runner [

	^ GRPCInteropRunner endpoint: nil
]

{ #category : 'private' }
GRPCInteropTest >> should: aCase pass: aBoolean withMessages: aCollection [

	| call |
	call := GRPCInteropCall new response: (self okResponseWithMessages: aCollection).
	self assert: (aCase isPassedBy: call) equals: aBoolean
]

{ #category : 'tests' }
GRPCInteropTest >> testCallThatHangsIsStopped [

	| call unwound |
	unwound := false.
	call := GRPCInteropCall new.
	call run: [ [ Semaphore new wait ] ensure: [ unwound := true ] ] within: 50 milliSeconds.
	self assert: call hung.
	self assert: unwound.
	call := GRPCInteropCall new.
	call run: [ Error signal: 'no' ] within: 1 second.
	self deny: call hung.
	self assert: call error messageText equals: 'no'
]

{ #category : 'tests' }
GRPCInteropTest >> testCaseFailsWhenItsClientWritesPastTheWindow [
	"Also when the server forgives it, and answers"

	| case |
	case := self runner uploadCases first.
	self deny: case isPassed.
	case calls add: (GRPCInteropCall new response: (self okResponseWithMessages: #( #[  ] ))).
	self assert: case isPassed.
	case bytesBeyondWindow: 1.
	self deny: case isPassed.
	self assert: case happenedTexts equals: #( 'Sends 1 bytes past the window of the server' )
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
GRPCInteropTest >> testWireFollowsTheWindowsOfTheServer [
	"The window of the stream starts at 100, by the SETTINGS. Credit counts from when the client has read it."

	| wire |
	wire := GRPCInteropWire on: nil.
	wire noteSent: GRPCHTTP2FrameWriter connectionPreface asByteArray.
	wire noteReceived: (self frame: 4 stream: 0 payload: #[ 0 4 0 0 0 100 ]).
	wire noteSent: (self frame: 0 stream: 1 payload: (ByteArray new: 100)).
	self assert: wire bytesBeyondWindow equals: 0.
	wire noteReceived: (self frame: 8 stream: 1 payload: #[ 0 0 0 5 ]).
	wire noteSent: (self frame: 0 stream: 1 payload: (ByteArray new: 5)).
	self assert: wire bytesBeyondWindow equals: 0.
	wire noteSent: (self frame: 0 stream: 3 payload: (ByteArray new: 100)).
	self assert: wire bytesBeyondWindow equals: 0.
	wire noteSent: (self frame: 0 stream: 3 payload: (ByteArray new: 7)).
	wire noteReceived: (self frame: 8 stream: 3 payload: #[ 0 0 0 9 ]).
	self assert: wire bytesBeyondWindow equals: 7.
	self assert: (wire dataBytesSent: true) equals: 212.
	self assert: (wire dataBytesSent: false) equals: 0
]
