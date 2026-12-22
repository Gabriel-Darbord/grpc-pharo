"
I run calls against GRPCHTTP2FakeServer, and check what the client sends and what it tells its caller.
"
Class {
	#name : 'GRPCHTTP2ConnectionTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'connection'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCHTTP2ConnectionTest >> answerGzipOf: aByteArray [

	self answerGzipOf: aByteArray times: 1
]

{ #category : 'helpers' }
GRPCHTTP2ConnectionTest >> answerGzipOf: aByteArray times: anInteger [

	| frame |
	frame := GRPCMessageFramer
		         frameMessage: (ByteArray streamContents: [ :stream |
			          (GZipWriteStream on: stream)
				          nextPutAll: aByteArray;
				          close ])
		         compressed: true.
	server
		responseHeaders: {
			(':status' -> '200').
			('content-type' -> 'application/grpc+proto').
			('grpc-encoding' -> 'gzip') };
		answer: [ :message | ByteArray streamContents: [ :stream | anInteger timesRepeat: [ stream nextPutAll: frame ] ] ]
]

{ #category : 'helpers' }
GRPCHTTP2ConnectionTest >> assertCallFailsWith: aClass saying: strings [
	"The class must be the very one: a subclass would mean something else to the caller. The handler of the caller already knows whether the connection takes another call."

	| signaled usable |
	signaled := nil.
	usable := nil.
	[ self call: #[ 1 2 3 ] ]
		on: Error
		do: [ :error |
			signaled := error.
			usable := connection isUsable ].
	self assert: signaled class equals: aClass.
	self assert: usable equals: connection isUsable.
	strings do: [ :each |
		self assert: (signaled messageText includesSubstring: each) description: ('{1} should say: {2}' format: {
			 signaled messageText.
			 each }) ]
]

{ #category : 'helpers' }
GRPCHTTP2ConnectionTest >> assertEchoes: aByteArray [

	| response |
	response := self call: aByteArray.
	self assert: response status isOk.
	self assert: response payload equals: aByteArray
]

{ #category : 'helpers' }
GRPCHTTP2ConnectionTest >> bytes: anInteger [

	^ (1 to: anInteger) collect: [ :each | each \\ 251 ] as: ByteArray
]

{ #category : 'helpers' }
GRPCHTTP2ConnectionTest >> call: aByteArray [

	^ connection
		  executeUnaryRequest: (GRPCRequest service: 'test.Service' method: 'Call' payload: aByteArray)
		  defaultMetadata: GRPCMetadata new
		  userAgent: nil
]

{ #category : 'helpers' }
GRPCHTTP2ConnectionTest >> dataSizes [
	"How many bytes were in each DATA frame of the client"

	^ server dataFrames collect: [ :each | each payload size ] as: Array
]

{ #category : 'running' }
GRPCHTTP2ConnectionTest >> setUp [

	super setUp.
	server := GRPCHTTP2FakeServer new.
	connection := GRPCHTTP2Connection endpoint: (GRPCEndpoint scheme: 'http' host: 'server.local' port: 50051) stream: server stream
]

{ #category : 'tests - settings' }
GRPCHTTP2ConnectionTest >> testAnswersPingWhileItSends [

	| answers |
	server
		initialWindowSize: 100;
		step: [ :peer | peer send: (GRPCHTTP2PingFrame ack: false payload1: 12 payload2: 34) ].
	self assertEchoes: (self bytes: 200).
	answers := server framesOf: GRPCHTTP2PingFrame.
	self assert: answers size equals: 1.
	self assert: answers first acknowledgment.
	self assert: answers first payload1 equals: 12.
	self assert: answers first payload2 equals: 34
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testClosedConnectionGivesAnErrorThatSaysSo [

	server step: [ :peer | peer endConnection ].
	self assertCallFailsWith: GRPCTransportError saying: { 'server.local:50051'. 'closed the connection' }.
	self assert: server isClosed.
	self deny: connection isUsable
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testClosedConnectionInTheMiddleOfAFrameGivesAnErrorThatSaysSo [

	server step: [ :peer |
		peer
			sendBytes: #[ 0 0 9 1 4 ];
			endConnection ].
	self assertCallFailsWith: GRPCTransportError saying: { 'closed in the middle of a frame' }.
	self assert: server isClosed
]

{ #category : 'tests - compression' }
GRPCHTTP2ConnectionTest >> testCompressedResponseKeepsToTheLimitOfTheRequest [
	"The message is small on the wire. The connection has read all of it, so it stays usable."

	| request |
	self answerGzipOf: (ByteArray new: 100000).
	request := GRPCRequest service: 'test.Service' method: 'Call' payload: #[  ].
	request maxResponseSize: 99999.
	self
		should: [ connection executeUnaryRequest: request defaultMetadata: GRPCMetadata new userAgent: nil ]
		raise: GRPCMessageTooLarge.
	request maxResponseSize: 100000.
	self
		assert: (connection executeUnaryRequest: request defaultMetadata: GRPCMetadata new userAgent: nil) payload size
		equals: 100000
]

{ #category : 'tests - flow control' }
GRPCHTTP2ConnectionTest >> testCreditForAFinishedCallIsIgnored [

	self assertEchoes: #[ 1 ].
	server step: [ :peer |
		peer
			send: (GRPCHTTP2WindowUpdateFrame streamId: 1 increment: 10);
			send: (GRPCHTTP2RstStreamFrame streamId: 1 errorCode: 0) ].
	self assertEchoes: #[ 2 ]
]

{ #category : 'tests - flow control' }
GRPCHTTP2ConnectionTest >> testCreditForAStreamNeverOpenedIsAnError [

	server step: [ :peer | peer send: (GRPCHTTP2WindowUpdateFrame streamId: 7 increment: 10) ].
	self assertCallFailsWith: GRPCProtocolError saying: { 'stream 7' }.
	self assert: server isClosed
]

{ #category : 'tests - flow control' }
GRPCHTTP2ConnectionTest >> testCreditThatOverflowsAWindowIsAnError [

	server step: [ :peer | peer send: (GRPCHTTP2WindowUpdateFrame streamId: 0 increment: GRPCHTTP2FlowWindow maximumSize) ].
	self assertCallFailsWith: GRPCProtocolError saying: { 'FLOW_CONTROL_ERROR' }.
	self assert: server isClosed
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testDamagedMessageKeepsTheConnection [
	"The envelope promises nine bytes, and the stream ends after one. Nothing is wrong with the frames of HTTP/2."

	server answer: [ :message | #[ 0 0 0 0 9 1 ] ].
	self assertCallFailsWith: GRPCProtocolError saying: { 'Truncated gRPC message' }.
	self assert: connection isUsable
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testEarlyResponseStopsTheRequestAndKeepsTheConnection [
	"A server that refuses a call often answers before it has read the request."

	| response |
	server
		initialWindowSize: 1000;
		step: [ :peer |
			peer sendTrailers: {
				(':status' -> '200').
				('grpc-status' -> '8').
				('grpc-message' -> 'too large') } ].
	response := self call: (self bytes: 5000).
	self assert: response status codeName equals: 'RESOURCE_EXHAUSTED'.
	self
		assert: ((server framesOf: GRPCHTTP2RstStreamFrame) collect: [ :each | each errorCode ] as: Array)
		equals: { GRPCHTTP2ErrorCode cancel }.
	self assertEchoes: (self bytes: 5000)
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testGoAwayThatAWriteMissedIsStillReported [
	"The server says why it leaves and closes, while the client still writes."

	server onData: [ :peer |
		peer send: (GRPCHTTP2GoAwayFrame lastStreamId: 1 errorCode: 11 debugData: 'too_many_pings' asByteArray).
		ConnectionClosed signal: 'Cannot write data' ].
	self assertCallFailsWith: GRPCTransportError saying: { 'closed the connection'. 'ENHANCE_YOUR_CALM (11)'. 'too_many_pings' }.
	self assert: server isClosed
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testGoAwayThatDoesNotCoverTheCallSaysTheServerDidNotTakeIt [

	server step: [ :peer | peer send: (GRPCHTTP2GoAwayFrame lastStreamId: 0 errorCode: 0 debugData: #[  ]) ].
	self assertCallFailsWith: GRPCTransportError saying: { 'did not take the call'. 'NO_ERROR (0)' }.
	self assert: server isClosed
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testGoAwayWithAnErrorSaysWhy [

	server step: [ :peer | peer send: (GRPCHTTP2GoAwayFrame lastStreamId: 1 errorCode: 11 debugData: 'too_many_pings' asByteArray) ].
	self assertCallFailsWith: GRPCTransportError saying: { 'GOAWAY'. 'ENHANCE_YOUR_CALM (11)'. 'too_many_pings' }.
	self assert: server isClosed.
	self deny: connection isUsable
]

{ #category : 'tests - flow control' }
GRPCHTTP2ConnectionTest >> testGoesOnSendingAfterAFrameThatHasNoUse [
	"PRIORITY, then a frame of a type that nobody knows. The server waits for the rest of the request, and sends nothing more."

	server onData: [ :peer | peer sendBytes: #[ 0 0 5 2 0 0 0 0 1 0 0 0 0 1 ] , #[ 0 0 0 250 0 0 0 0 0 ] ].
	self assertEchoes: (self bytes: 40000)
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testGracefulGoAwayEndsTheCallAndRefusesTheNext [

	server step: [ :peer | peer send: (GRPCHTTP2GoAwayFrame lastStreamId: 1 errorCode: 0 debugData: #[  ]) ].
	self assertEchoes: #[ 1 2 ].
	self deny: connection isUsable.
	self assertCallFailsWith: GRPCTransportError saying: { 'takes no new call'. 'GOAWAY' }.
	self assert: (server framesOf: GRPCHTTP2HeadersFrame) size equals: 1
]

{ #category : 'tests - settings' }
GRPCHTTP2ConnectionTest >> testHeaderTableSizeOfTheServerLimitsOnlyWhatIsSent [
	"The second response uses the table that the client keeps for it, which the setting is not about."

	server
		setting: 1 to: 0;
		responseHeaders: {
			(':status' -> '200').
			('x-kept' -> 'in the table') }.
	2 timesRepeat: [ self assert: ((self call: #[ 1 ]) initialMetadata valueAt: 'x-kept' ifAbsent: [ nil ]) equals: 'in the table' ]
]

{ #category : 'tests - settings' }
GRPCHTTP2ConnectionTest >> testKeepsToTheLargestFrameOfTheServer [
	"The envelope of the message takes five bytes."

	server
		initialWindowSize: 100000;
		setting: 5 to: 20000.
	self assertEchoes: (self bytes: 50000).
	self assert: self dataSizes equals: #( 20000 20000 10005 )
]

{ #category : 'tests - flow control' }
GRPCHTTP2ConnectionTest >> testLoweredInitialWindowStopsTheOpenStream [
	"The window of the stream goes below zero, so the first credit is not yet enough."

	server
		initialWindowSize: 1000;
		credit: 300;
		step: [ :peer |
			peer
				changeInitialWindowSizeTo: 500;
				grant: 400 onStream: peer streamId ].
	self assertEchoes: (self bytes: 3000).
	self assert: (self dataSizes first: 2) equals: #( 1000 200 )
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testNetworkErrorIsATransportError [

	server step: [ :peer | ConnectionTimedOut signal: 'Data receive timed out.' ].
	self assertCallFailsWith: GRPCTransportError saying: { 'failed: Data receive timed out.' }.
	self assert: server isClosed
]

{ #category : 'tests - flow control' }
GRPCHTTP2ConnectionTest >> testRaisedInitialWindowLetsTheOpenStreamGoOn [

	server
		initialWindowSize: 100;
		step: [ :peer | peer changeInitialWindowSizeTo: 10000 ].
	self assertEchoes: (self bytes: 5000).
	self assert: self dataSizes equals: #( 100 4905 )
]

{ #category : 'tests - compression' }
GRPCHTTP2ConnectionTest >> testReadsCompressedResponse [

	| response |
	self answerGzipOf: 'a response in gzip' asByteArray.
	response := self call: #[  ].
	self assert: response payload equals: 'a response in gzip' asByteArray.
	self deny: response messageFrames first isCompressed
]

{ #category : 'tests - flow control' }
GRPCHTTP2ConnectionTest >> testReadsResponseLargerThanTheReceiveWindow [

	| large |
	large := self bytes: 300000.
	server answer: [ :message | GRPCMessageFramer frameMessage: large compressed: false ].
	self assert: (self call: #[  ]) payload equals: large
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testRefusedStreamSaysTheServerDidNotStart [

	server step: [ :peer | peer send: (GRPCHTTP2RstStreamFrame streamId: 1 errorCode: 7) ].
	self assertCallFailsWith: GRPCTransportError saying: { 'REFUSED_STREAM (7)'. 'before it started' }
]

{ #category : 'tests - settings' }
GRPCHTTP2ConnectionTest >> testRefusesALargestFrameOutOfBounds [

	server setting: 5 to: 100.
	self assertCallFailsWith: GRPCProtocolError saying: { 'largest frame size'. '100' }.
	self assert: server isClosed
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testRefusesASuccessWithoutAMessage [

	server answer: [ :message | #[  ] ].
	self assertCallFailsWith: GRPCProtocolError saying: { 'no message' }.
	self assert: connection isUsable
]

{ #category : 'tests - compression' }
GRPCHTTP2ConnectionTest >> testRefusesSeveralMessagesBeforeItReadsThem [
	"Each one keeps to the limit, but not all of them together."

	| request |
	self answerGzipOf: (ByteArray new: 800) times: 3.
	request := GRPCRequest service: 'test.Service' method: 'Call' payload: #[  ].
	request maxResponseSize: 1024.
	self
		should: [ connection executeUnaryRequest: request defaultMetadata: GRPCMetadata new userAgent: nil ]
		raise: GRPCProtocolError
		whoseDescriptionIncludes: '3 messages'
		description: 'A unary call has one response'.
	self assert: connection isUsable
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testResetSaysWhyAndKeepsTheConnection [

	server step: [ :peer | peer send: (GRPCHTTP2RstStreamFrame streamId: 1 errorCode: 2) ].
	self assertCallFailsWith: GRPCTransportError saying: { 'reset'. '/test.Service/Call'. 'INTERNAL_ERROR (2)' }.
	self deny: server isClosed.
	self assert: connection isUsable.
	self assertEchoes: #[ 4 5 6 ]
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testResetStopsTheRequestAtOnce [
	"There is credit for the whole request. The client reads the reset before it goes on, and does not answer it with another."

	server onData: [ :peer | peer send: (GRPCHTTP2RstStreamFrame streamId: 1 errorCode: 11) ].
	self
		should: [ self call: (ByteArray new: 60000) ]
		raise: GRPCTransportError
		whoseDescriptionIncludes: 'ENHANCE_YOUR_CALM (11)'
		description: 'The error says why'.
	self assert: server dataFrames size equals: 1.
	self assertEmpty: (server framesOf: GRPCHTTP2RstStreamFrame).
	self assert: connection isUsable
]

{ #category : 'tests - flow control' }
GRPCHTTP2ConnectionTest >> testRunsSeveralCallsOnOneConnection [
	"Together they use up both windows of the connection several times."

	5 timesRepeat: [ self assertEchoes: (self bytes: 50000) ].
	self assert: ((server framesOf: GRPCHTTP2HeadersFrame) collect: [ :each | each streamId ] as: Array) equals: #( 1 3 5 7 9 ).
	self deny: server isClosed
]

{ #category : 'tests - flow control' }
GRPCHTTP2ConnectionTest >> testSendsNoMoreThanAVerySmallWindow [

	server
		initialWindowSize: 10;
		credit: 7.
	3 timesRepeat: [ self assertEchoes: (self bytes: 100) ]
]

{ #category : 'tests - flow control' }
GRPCHTTP2ConnectionTest >> testSendsNoMoreThanTheWindowOfTheConnection [

	server initialWindowSize: 1000000.
	self assertEchoes: (self bytes: 200000)
]

{ #category : 'tests - settings' }
GRPCHTTP2ConnectionTest >> testServerMustStartWithItsSettings [

	server firstFrame: (GRPCHTTP2PingFrame ack: false payload1: 0 payload2: 0).
	self assertCallFailsWith: GRPCProtocolError saying: { 'did not start with its SETTINGS' }.
	self assert: server isClosed
]

{ #category : 'tests - errors' }
GRPCHTTP2ConnectionTest >> testTakesNoCallInTheHandlerOfAnErrorThatClosesIt [
	"The response is too large, and the rest of it is still on its way."

	| request second |
	server answer: [ :message | GRPCMessageFramer frameMessage: (self bytes: 100) compressed: false ].
	request := GRPCRequest service: 'test.Service' method: 'Call' payload: #[  ].
	request maxResponseSize: 10.
	second := nil.
	[ connection executeUnaryRequest: request defaultMetadata: GRPCMetadata new userAgent: nil ]
		on: GRPCMessageTooLarge
		do: [
			[ self call: #[  ] ]
				on: Error
				do: [ :error | second := error messageText ] ].
	self assert: second equals: 'The connection to server.local:50051 is closed'
]

{ #category : 'tests - flow control' }
GRPCHTTP2ConnectionTest >> testWaitsForAWindowThatStartsAtZero [

	server
		initialWindowSize: 0;
		credit: 1.
	self assertEchoes: #[ 9 8 7 ].
	self assert: self dataSizes equals: (Array new: 8 withAll: 1)
]
