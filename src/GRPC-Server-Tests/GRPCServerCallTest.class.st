"
I check what a handler can do in a call, and how a call ends. The numbers are the status codes of gRPC.
"
Class {
	#name : 'GRPCServerCallTest',
	#superclass : 'GRPCServerTestCase',
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'helpers' }
GRPCServerCallTest >> assert: aGRPCHTTP2RawClient endsWith: anInteger [
	"The status is alone, or comes after the messages."

	| headers |
	[
		headers := (aGRPCHTTP2RawClient next: GRPCHTTP2HeadersFrame) headers.
		headers anySatisfy: [ :each | each key = 'grpc-status' ] ] whileFalse.
	self assert: (headers detect: [ :each | each key = 'grpc-status' ]) value equals: anInteger printString
]

{ #category : 'helpers' }
GRPCServerCallTest >> assert: aGRPCStatus is: anInteger saying: aString [

	self assert: aGRPCStatus code equals: anInteger.
	self assert: aGRPCStatus message equals: aString
]

{ #category : 'helpers' }
GRPCServerCallTest >> clientCalling: aString with: associations [
	"One that has sent the headers of a call, these ones too"

	| client |
	client := self rawClient.
	client openStream: 1 headers: (client headersFor: '/demo.Test/' , aString) , associations endStream: false.
	^ client
]

{ #category : 'helpers' }
GRPCServerCallTest >> gzip: aByteArray [

	^ ByteArray streamContents: [ :output |
			  (GZipWriteStream on: output)
				  nextPutAll: aByteArray;
				  close ]
]

{ #category : 'tests - shapes' }
GRPCServerCallTest >> testBidirectional [
	"The answer to a message comes before the next message is sent."

	self serve: 'Talk' bidirectional: [ :call | call messagesDo: [ :each | call send: each reversed ] ].
	self stream: 'Talk' during: [ :call |
			1 to: 20 do: [ :each |
					call send: {
							each.
							0 } asByteArray.
					self assert: call receive equals: {
							0.
							each } asByteArray ].
			call endSending.
			self assert: call receive isNil ]
]

{ #category : 'tests - end' }
GRPCServerCallTest >> testCallerThatIsWaitedForTooLong [

	server limits clientWaitSeconds: 0.1.
	self serve: 'Wait' bidirectional: [ :call | call receive ].
	self stream: 'Wait' during: [ :call |
			self assert: call receive isNil.
			self assert: call status is: 4 saying: 'The server has waited 0.1 seconds for the client' ]
]

{ #category : 'tests - end' }
GRPCServerCallTest >> testCancelEndsHandlerThatComputes [

	| started |
	started := Semaphore new.
	self serve: 'Loop' bidirectional: [ :call |
			started signal.
			[ true ] whileTrue ].
	self stream: 'Loop' during: [ :call |
			started wait.
			call cancel ].
	self waitUntil: [ server runningCallCount = 0 ]
]

{ #category : 'tests - end' }
GRPCServerCallTest >> testCancelEndsHandlerThatWaits [

	| cleaned started |
	cleaned := false.
	started := Semaphore new.
	self serve: 'Wait' bidirectional: [ :call |
			[
				started signal.
				call receive ] ensure: [ cleaned := true ] ].
	self stream: 'Wait' during: [ :call |
			started wait.
			call cancel ].
	self waitUntil: [ cleaned and: [ server runningCallCount = 0 ] ].
	self assertEmpty: errors
]

{ #category : 'tests - shapes' }
GRPCServerCallTest >> testClientStreaming [

	self serve: 'Size' clientStreaming: [ :call |
			| size |
			size := 0.
			call messagesDo: [ :each | size := size + each size ].
			ByteArray with: size ].
	self stream: 'Size' during: [ :call |
			call
				send: #[ 1 2 ];
				send: #[  ];
				send: #[ 3 ];
				endSending.
			self assert: call receive equals: #[ 3 ].
			self assert: call receive isNil.
			self assert: call status isOk ]
]

{ #category : 'tests - compression' }
GRPCServerCallTest >> testCompressedAnswer [

	self serve: 'Zip' unary: [ :message :call |
			call messageEncoding: 'gzip'.
			self gzip: message ].
	self assert: (self call: 'Zip' with: #[ 1 2 3 ]) payload equals: #[ 1 2 3 ]
]

{ #category : 'tests - compression' }
GRPCServerCallTest >> testCompressedAnswerThatTheCallerCannotRead [

	| request |
	self serve: 'Zip' unary: [ :message :call |
			call messageEncoding: 'gzip'.
			self gzip: message ].
	request := self request: 'Zip' with: #[  ].
	request acceptedMessageEncodings: #( 'identity' ).
	self assert: (self channel executeUnaryRequest: request) status code equals: 2.
	self assert: errors size equals: 1
]

{ #category : 'tests - compression' }
GRPCServerCallTest >> testCompressedRequest [

	| request |
	self serve: 'Echo' unary: [ :message :call | message ].
	request := self request: 'Echo' with: (self gzip: #[ 1 2 3 ]).
	request messageEncoding: 'gzip'.
	self assert: (self channel executeUnaryRequest: request) payload equals: #[ 1 2 3 ]
]

{ #category : 'tests - compression' }
GRPCServerCallTest >> testCompressedRequestThatGrowsTooLarge [

	| request |
	server limits maximumMessageSize: 1000.
	self serve: 'Echo' unary: [ :message :call | message ].
	request := self request: 'Echo' with: (self gzip: (ByteArray new: 1001)).
	request messageEncoding: 'gzip'.
	self
		assert: (self channel executeUnaryRequest: request) status
		is: 8
		saying: 'A message is larger than the 1000 bytes that this server accepts'
]

{ #category : 'tests - request' }
GRPCServerCallTest >> testDamagedRequest [
	"A flag that does not exist, a message that is cut, half an envelope, and a compressed message without an encoding"

	self serve: 'Echo' unary: [ :message :call | message ].
	{
		#[ 2 0 0 0 0 ].
		#[ 0 0 0 0 5 1 2 ].
		#[ 0 0 0 ].
		#[ 1 0 0 0 1 1 ] } do: [ :each |
			| client |
			client := self clientCalling: 'Echo' with: {  }.
			client send: (GRPCHTTP2DataFrame streamId: 1 payload: each endStream: true).
			self assert: client endsWith: 13 ].
	self assertEmpty: errors
]

{ #category : 'tests - end' }
GRPCServerCallTest >> testDeadlineAnswersStatus [
	"For a client that does not count the time itself"

	self serve: 'Sleep' bidirectional: [ :call | (Delay forSeconds: 60) wait ].
	self assert: (self clientCalling: 'Sleep' with: { ('grpc-timeout' -> '100m') }) endsWith: 4
]

{ #category : 'tests - end' }
GRPCServerCallTest >> testDeadlineEndsHandler [

	| cleaned continued request |
	cleaned := continued := false.
	self serve: 'Sleep' unary: [ :message :call |
			[
				(Delay forSeconds: 60) wait.
				continued := true ] ensure: [ cleaned := true ].
			message ].
	request := self request: 'Sleep' with: #[  ].
	request timeoutNanos: 100 * 1000 * 1000.
	self should: [ self channel executeUnaryRequest: request ] raise: GRPCDeadlineExceeded.
	self waitUntil: [ cleaned ].
	self deny: continued
]

{ #category : 'tests - shapes' }
GRPCServerCallTest >> testEmptyMessage [

	self serve: 'Echo' unary: [ :message :call | message ].
	self assert: (self call: 'Echo' with: #[  ]) payload equals: #[  ]
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testErrorInTheBlockForErrors [

	server onError: [ :error | Error signal: 'An error on purpose, of a test' ].
	self serve: 'Fail' unary: [ :message :call | Error signal ].
	self assert: (self call: 'Fail' with: #[  ]) status code equals: 2
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testErrorOfHandlerIsNotShown [

	self serve: 'Fail' unary: [ :message :call | Error signal: 'The password is 1234' ].
	self assert: (self call: 'Fail' with: #[  ]) status is: 2 saying: 'The handler of the call failed'.
	self assert: errors size equals: 1.
	self assert: errors first messageText equals: 'The password is 1234'
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testExceptionOfHandlerThatIsNoError [
	"It would end a virtual machine without a window, and the calls of all others with it."

	Smalltalk isInteractive ifTrue: [ ^ self skip: 'It opens a debugger here' ].
	self serve: 'Fail' unary: [ :message :call | Exception new signal: 'secret' ].
	self assert: (self call: 'Fail' with: #[  ]) status is: 2 saying: 'The handler of the call failed'.
	self assert: errors first messageText equals: 'secret'
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testHaltInHandler [

	Smalltalk isInteractive ifTrue: [ ^ self skip: 'It opens a debugger here' ].
	self serve: 'Halt' unary: [ :message :call | Halt now ].
	self assert: (self call: 'Halt' with: #[  ]) status is: 2 saying: 'The handler of the call failed'.
	self assert: errors size equals: 1
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testHaltInTheBlockForErrors [

	Smalltalk isInteractive ifTrue: [ ^ self skip: 'It opens a debugger here' ].
	server onError: [ :error :call | Halt now ].
	self serve: 'Fail' unary: [ :message :call | 1 / 0 ].
	self assert: (self call: 'Fail' with: #[  ]) status is: 2 saying: 'The handler of the call failed'
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testHaltWhileCleaningUp [

	| client started |
	Smalltalk isInteractive ifTrue: [ ^ self skip: 'It opens a debugger here' ].
	started := Semaphore new.
	self serve: 'Wait' bidirectional: [ :call |
			[
				started signal.
				call receive ] ensure: [ Halt now ] ].
	client := self rawClient.
	client openStream: 1 path: '/demo.Test/Wait' endStream: false.
	started wait.
	client send: (GRPCHTTP2RstStreamFrame streamId: 1 errorCode: 8).
	self waitUntil: [ server openCallCount = 0 ].
	self assert: errors size equals: 1
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testHandlerThatDoesNotAnswerBytes [

	self serve: 'Text' unary: [ :message :call | 'text' ].
	self assert: (self call: 'Text' with: #[  ]) status code equals: 2.
	self assert: errors size equals: 1
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testHandlerThatEndsItsProcess [

	self serve: 'End' unary: [ :message :call | Processor terminateActive ].
	self assert: (self call: 'End' with: #[  ]) status is: 2 saying: 'The handler ended without an answer'
]

{ #category : 'tests - metadata' }
GRPCServerCallTest >> testInitialMetadataBeforeMessages [

	| go |
	go := Semaphore new.
	self serve: 'Wait' bidirectional: [ :call |
			call initialMetadata addKey: 'x-ready' value: 'yes'.
			call sendInitialMetadata.
			go wait ].
	self stream: 'Wait' during: [ :call |
			self assert: (call initialMetadata valueAt: 'x-ready' ifAbsent: [ ]) equals: 'yes'.
			go signal.
			call endSending.
			self assert: call receive isNil ]
]

{ #category : 'tests - shapes' }
GRPCServerCallTest >> testLargeMessage [
	"Larger than every window"

	| message |
	message := ByteArray new: 1000000 withAll: 7.
	self serve: 'Echo' unary: [ :each :call | each ].
	self assert: (self call: 'Echo' with: message) payload equals: message
]

{ #category : 'tests - request' }
GRPCServerCallTest >> testMalformedTimeout [

	self serve: 'Echo' unary: [ :message :call | message ].
	#( '' '10' 'S' '-1S' '1x' '123456789S' ) do: [ :each |
		self assert: (self clientCalling: 'Echo' with: { ('grpc-timeout' -> each) }) endsWith: 13 ]
]

{ #category : 'tests - request' }
GRPCServerCallTest >> testMessageTooLarge [
	"The length alone is enough. The server does not wait for the bytes."

	| client |
	server limits maximumMessageSize: 100.
	self serve: 'Echo' unary: [ :message :call | message ].
	self assert: (self call: 'Echo' with: (ByteArray new: 100)) status isOk.
	client := self clientCalling: 'Echo' with: {  }.
	client send: (GRPCHTTP2DataFrame streamId: 1 payload: #[ 0 0 0 0 101 ] endStream: false).
	self assert: client endsWith: 8
]

{ #category : 'tests - metadata' }
GRPCServerCallTest >> testMetadata [

	| request response |
	self serve: 'Echo' unary: [ :message :call |
			call initialMetadata addKey: 'x-first' value: (call metadata valueAt: 'x-text' ifAbsent: [ 'none' ]).
			call trailingMetadata addKey: 'x-last-bin' value: (call metadata valueAt: 'x-bytes-bin' ifAbsent: [ #[  ] ]).
			message ].
	request := self request: 'Echo' with: #[  ].
	request metadata
		addKey: 'x-text' value: 'text';
		addKey: 'x-bytes-bin' value: #[ 0 255 ].
	response := self channel executeUnaryRequest: request.
	self assert: (response initialMetadata valueAt: 'x-first' ifAbsent: [ ]) equals: 'text'.
	self assert: (response trailingMetadata valueAt: 'x-last-bin' ifAbsent: [ ]) equals: #[ 0 255 ]
]

{ #category : 'tests - metadata' }
GRPCServerCallTest >> testMetadataOfProtocolIsNotShown [
	"The handler sees what the caller added, and not the headers of HTTP and gRPC."

	self serve: 'Keys' unary: [ :message :call | (' ' join: (call metadata entries collect: [ :each | each key ])) utf8Encoded ].
	self assert: (self call: 'Keys' with: #[  ]) payload utf8Decoded equals: 'user-agent'
]

{ #category : 'tests - metadata' }
GRPCServerCallTest >> testMetadataThatIsNotBase64 [

	self serve: 'Echo' unary: [ :message :call | message ].
	self assert: (self clientCalling: 'Echo' with: { ('x-bin' -> 'YWJjZ') }) endsWith: 13
]

{ #category : 'tests - metadata' }
GRPCServerCallTest >> testNamesOfTheCall [

	self serve: 'Name' unary: [ :message :call |
			(' ' join: {
					 call serviceName.
					 call methodName.
					 call path }) utf8Encoded ].
	self assert: (self call: 'Name' with: #[  ]) payload utf8Decoded equals: 'demo.Test Name /demo.Test/Name'
]

{ #category : 'tests - shapes' }
GRPCServerCallTest >> testNotExactlyOneMessage [

	self serve: 'Echo' unary: [ :message :call | message ].
	#( 0 2 ) do: [ :count |
			self stream: 'Echo' during: [ :call |
					count timesRepeat: [ call send: #[ 1 ] ].
					call endSending.
					self assert: call receive isNil.
					self assert: call status code equals: 12 ] ]
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testNotificationInHandler [
	"Nobody listens, and the handler goes on."

	self serve: 'Tell' unary: [ :message :call |
			Notification signal: 'a word'.
			message ].
	self assert: (self call: 'Tell' with: #[ 1 ]) payload equals: #[ 1 ].
	self assertEmpty: errors
]

{ #category : 'tests - shapes' }
GRPCServerCallTest >> testReceiveAndSendInTwoProcesses [

	self serve: 'Both' bidirectional: [ :call |
			| done sender |
			done := Semaphore new.
			sender := [
				          100 timesRepeat: [ call send: (ByteArray new: 1000) ].
				          done signal ] fork.
			[
				call messagesDo: [ :each |  ].
				done wait ] ensure: [ sender terminate ] ].
	self stream: 'Both' during: [ :call |
			| count |
			count := 0.
			100 timesRepeat: [ call send: (ByteArray new: 1000) ].
			call
				endSending;
				messagesDo: [ :each | count := count + 1 ].
			self assert: count equals: 100 ]
]

{ #category : 'tests - end' }
GRPCServerCallTest >> testRemainingTime [

	| remaining |
	self serve: 'Time' unary: [ :message :call |
			remaining := call remainingMilliseconds.
			message ].
	self call: 'Time' with: #[  ].
	self assert: (remaining between: 1 and: 5000).
	self channel executeUnaryRequest: (GRPCRequest service: 'demo.Test' method: 'Time' payload: #[  ]).
	self assert: remaining isNil
]

{ #category : 'tests - end' }
GRPCServerCallTest >> testSendInOtherProcessAfterEnd [
	"A process that the handler left behind learns that the call is over."

	| ended |
	self serve: 'Leave' serverStreaming: [ :message :call |
			[
				[
					[ true ] whileTrue: [
							call send: #[ 1 ].
							(Delay forMilliseconds: 5) wait ] ]
					on: GRPCCallEnded
					do: [ :error | ended := call isEnded ] ] fork.
			(Delay forMilliseconds: 20) wait ].
	self stream: 'Leave' during: [ :call |
			call
				send: #[  ];
				endSending;
				messagesDo: [ :each |  ] ].
	self waitUntil: [ ended isNotNil ].
	self assert: ended
]

{ #category : 'tests - shapes' }
GRPCServerCallTest >> testServerStreaming [

	self serve: 'Split' serverStreaming: [ :message :call | message do: [ :each | call send: (ByteArray with: each) ] ].
	self stream: 'Split' during: [ :call |
			| received |
			received := OrderedCollection new.
			call
				send: #[ 1 2 3 ];
				endSending;
				messagesDo: [ :each | received add: each ].
			self assert: received asArray equals: {
					#[ 1 ].
					#[ 2 ].
					#[ 3 ] }.
			self assert: call status isOk ]
]

{ #category : 'tests - end' }
GRPCServerCallTest >> testSlowReaderMakesHandlerWait [
	"The client opens a window of 65535 bytes and reads nothing. The rest stays below the buffer and one message."

	| client sent size |
	sent := 0.
	self serve: 'Pour' bidirectional: [ :call |
			1000 timesRepeat: [
					call send: (ByteArray new: 10000).
					sent := sent + 10005 ] ].
	client := self clientCalling: 'Pour' with: {  }.
	client readFor: 300.
	size := (client framesOf: GRPCHTTP2DataFrame) sum: [ :each | each payload size ].
	self assert: size equals: 65535.
	self assert: (sent between: size and: size + server limits sendBufferSize + 10005).
	client send: (GRPCHTTP2RstStreamFrame streamId: 1 errorCode: 8).
	self waitUntil: [ server runningCallCount = 0 ]
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testStatusAfterMessages [

	self serve: 'Fail' serverStreaming: [ :message :call |
			call send: #[ 1 ].
			GRPCStatusError signalCode: 9 message: 'Enough' ].
	self stream: 'Fail' during: [ :call |
			call
				send: #[  ];
				endSending.
			self assert: call receive equals: #[ 1 ].
			self assert: call receive isNil.
			self assert: call status is: 9 saying: 'Enough' ]
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testStatusOfHandler [

	| text |
	text := '100% ''' , (String with: (Character value: 233) with: (Character value: 8364)) , ''''.
	self serve: 'Fail' unary: [ :message :call | GRPCStatusError signalCode: 5 message: text ].
	self assert: (self call: 'Fail' with: #[  ]) status is: 5 saying: text.
	self assertEmpty: errors
]

{ #category : 'tests - shapes' }
GRPCServerCallTest >> testUnary [

	| response |
	self serve: 'Reverse' unary: [ :message :call | message reversed ].
	response := self call: 'Reverse' with: #[ 1 2 3 ].
	self assert: response payload equals: #[ 3 2 1 ].
	self assert: response status isOk
]

{ #category : 'tests - shapes' }
GRPCServerCallTest >> testUnaryWithoutCall [
	"A block that does not need the call does not have to take it."

	self serve: 'Reverse' unary: [ :message | message reversed ].
	self assert: (self call: 'Reverse' with: #[ 1 2 3 ]) payload equals: #[ 3 2 1 ]
]

{ #category : 'tests - compression' }
GRPCServerCallTest >> testUnknownEncodingOfRequest [
	"The answer names the encodings that the server reads."

	| client |
	self serve: 'Echo' unary: [ :message :call | message ].
	client := self clientCalling: 'Echo' with: { ('grpc-encoding' -> 'snappy') }.
	self assert: client endsWith: 12.
	self assert: ((client framesOf: GRPCHTTP2HeadersFrame) last headers anySatisfy: [ :each |
			 each key = 'grpc-accept-encoding' and: [ each value includesSubstring: 'gzip' ] ])
]

{ #category : 'tests - status' }
GRPCServerCallTest >> testUnknownMethod [

	self serve: 'Echo' unary: [ :message :call | message ].
	self assert: (self call: 'None' with: #[  ]) status is: 12 saying: 'unknown method None for service demo.Test'.
	self
		assert: (self channel executeUnaryRequest: (GRPCRequest service: 'demo.None' method: 'Echo' payload: #[  ])) status
		is: 12
		saying: 'unknown service demo.None'
]
