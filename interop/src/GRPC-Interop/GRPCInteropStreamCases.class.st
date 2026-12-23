"
I make the standard cases whose calls stay open, with the values that interop-test-descriptions.md asks for.

	GRPCInteropStreamCases new all do: [ :each |
		each runAgainst: aGRPCEndpoint times: 1 within: 3 seconds ]

Two of them, custom_metadata and status_code_and_message, are also cases for a unary call. I make the half that uses FullDuplexCall.
"
Class {
	#name : 'GRPCInteropStreamCases',
	#superclass : 'Object',
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'accessing' }
GRPCInteropStreamCases >> all [
	"In the order of the descriptions"

	^ {
		  self clientStreaming.
		  self serverStreaming.
		  self pingPong.
		  self emptyStream.
		  self customMetadata.
		  self customMetadataOfGoClient.
		  self statusCodeAndMessage.
		  self cancelAfterBegin.
		  self cancelAfterFirstResponse.
		  self timeoutOnSleepingServer.
		  self timeoutWhileReceiving }
]

{ #category : 'cases' }
GRPCInteropStreamCases >> cancelAfterBegin [

	^ (self caseNamed: 'cancel_after_begin' method: 'StreamingInputCall')
		  script: [ :call |
				  call cancel.
				  #(  ) ];
		  observeStatus: 'CANCELLED';
		  observeMessages: 0;
		  yourself
]

{ #category : 'cases' }
GRPCInteropStreamCases >> cancelAfterFirstResponse [

	^ (self duplexCaseNamed: 'cancel_after_first_response')
		  script: [ :call |
				  | first |
				  call send: (self duplexMessageWithBodySize: 27182 responseSize: 31415).
				  first := call receive.
				  call cancel.
				  { first } ];
		  observeStatus: 'CANCELLED';
		  observeBodySizes: #( 31415 );
		  yourself
]

{ #category : 'private' }
GRPCInteropStreamCases >> caseNamed: aString method: methodString [

	^ GRPCInteropStreamCase named: aString request: (GRPCRequest service: 'grpc.testing.TestService' method: methodString)
]

{ #category : 'cases' }
GRPCInteropStreamCases >> clientStreaming [
	"The server answers with the bytes it has counted: 27,182 + 8 + 1,828 + 45,904."

	^ (self caseNamed: 'client_streaming' method: 'StreamingInputCall')
		  script: [ :call |
				  #( 27182 8 1828 45904 ) do: [ :each | call send: (GRPCInteropMessage streamingInputWithBodySize: each) ].
				  call endSending.
				  self messagesOf: call ];
		  observeStatus: 'OK';
		  observeMessages: 1;
		  observe: 'aggregated payload size'
		  expect: 74922
		  by: [ :answer | GRPCInteropMessage aggregatedSizeOfResponse: answer payload ];
		  yourself
]

{ #category : 'cases' }
GRPCInteropStreamCases >> customMetadata [

	^ self
		  echoCaseNamed: 'custom_metadata'
		  bodySize: 271828
		  responseSize: 314159
		  trailer: #[ 171 171 171 ]
]

{ #category : 'cases' }
GRPCInteropStreamCases >> customMetadataOfGoClient [
	"One byte each way"

	^ (self
		   echoCaseNamed: 'custom_metadata, as the Go client sends it'
		   bodySize: 1
		   responseSize: 1
		   trailer: #[ 10 11 10 11 10 11 ])
		  referenceName: 'custom_metadata';
		  yourself
]

{ #category : 'private' }
GRPCInteropStreamCases >> duplexCaseNamed: aString [

	^ self caseNamed: aString method: 'FullDuplexCall'
]

{ #category : 'private' }
GRPCInteropStreamCases >> duplexMessageWithBodySize: anInteger responseSize: responseInteger [

	^ (GRPCInteropMessage streamingRequestWithResponseSize: responseInteger) , (GRPCInteropMessage requestWithBodySize: anInteger)
]

{ #category : 'private' }
GRPCInteropStreamCases >> echoCaseNamed: aString bodySize: anInteger responseSize: responseInteger trailer: trailerBytes [
	"The headers are read before the first message, as a client may."

	^ (self duplexCaseNamed: aString)
		  referenceName: nil;
		  script: [ :call :answer |
				  | first |
				  call send: (self duplexMessageWithBodySize: anInteger responseSize: responseInteger).
				  answer note: (call initialMetadata allValuesAt: 'x-grpc-test-echo-initial') asArray as: 'early metadata'.
				  first := call receive.
				  call endSending.
				  { first } , (self messagesOf: call) ];
		  observeStatus: 'OK';
		  observeBodySizes: { responseInteger };
		  observeEchoOf: trailerBytes;
		  observe: 'initial metadata before the first message'
		  expect: #( 'test_initial_metadata_value' )
		  by: [ :answer | answer noteNamed: 'early metadata' ];
		  yourself
]

{ #category : 'cases' }
GRPCInteropStreamCases >> emptyStream [

	^ (self duplexCaseNamed: 'empty_stream')
		  script: [ :call |
				  call endSending.
				  self messagesOf: call ];
		  observeStatus: 'OK';
		  observeMessages: 0;
		  yourself
]

{ #category : 'private' }
GRPCInteropStreamCases >> messagesOf: aGRPCStreamingCall [

	| messages |
	messages := OrderedCollection new.
	aGRPCStreamingCall messagesDo: [ :each | messages add: each ].
	^ messages asArray
]

{ #category : 'cases' }
GRPCInteropStreamCases >> pingPong [
	"Each message is sent once the answer to the one before is here."

	^ (self duplexCaseNamed: 'ping_pong')
		  script: [ :call |
				  | received |
				  received := #( 27182 8 1828 45904 ) with: #( 31415 9 2653 58979 ) collect: [ :size :responseSize |
							              call send: (self duplexMessageWithBodySize: size responseSize: responseSize).
							              call receive ].
				  call endSending.
				  received , (self messagesOf: call) ];
		  observeStatus: 'OK';
		  observeBodySizes: #( 31415 9 2653 58979 );
		  yourself
]

{ #category : 'cases' }
GRPCInteropStreamCases >> serverStreaming [

	^ (self caseNamed: 'server_streaming' method: 'StreamingOutputCall')
		  script: [ :call |
				  call send: (ByteArray streamContents: [ :stream |
								   #( 31415 9 2653 58979 ) do: [ :each | stream nextPutAll: (GRPCInteropMessage streamingRequestWithResponseSize: each) ] ]).
				  call endSending.
				  self messagesOf: call ];
		  observeStatus: 'OK';
		  observeBodySizes: #( 31415 9 2653 58979 );
		  yourself
]

{ #category : 'accessing' }
GRPCInteropStreamCases >> sharing: aGRPCInteropCase [
	"Those that leave the connection usable, each followed by the unary case given"

	^ {
		  self pingPong.
		  self statusCodeAndMessage.
		  self cancelAfterBegin.
		  self cancelAfterFirstResponse } do: [ :each | each beFollowedBy: aGRPCInteropCase ]
]

{ #category : 'cases' }
GRPCInteropStreamCases >> statusCodeAndMessage [

	^ (self duplexCaseNamed: 'status_code_and_message')
		  script: [ :call |
				  call send: (GRPCInteropMessage requestWithStatusCode: 2 message: 'test status message').
				  call endSending.
				  self messagesOf: call ];
		  observeStatus: 'UNKNOWN';
		  observeMessages: 0;
		  observe: 'status message' expect: 'test status message' by: [ :answer | answer status message ];
		  yourself
]

{ #category : 'private' }
GRPCInteropStreamCases >> timeoutCaseNamed: aString milliseconds: anInteger [
	"The server gets a message that asks for no response, and waits for another one."

	| case |
	case := self duplexCaseNamed: aString.
	case request timeoutNanos: anInteger * 1000000.
	^ case
		  script: [ :call |
				  call send: (GRPCInteropMessage requestWithBodySize: 27182).
				  self messagesOf: call ];
		  observeStatus: 'DEADLINE_EXCEEDED';
		  observeMessages: 0;
		  yourself
]

{ #category : 'cases' }
GRPCInteropStreamCases >> timeoutOnSleepingServer [

	^ self timeoutCaseNamed: 'timeout_on_sleeping_server' milliseconds: 1
]

{ #category : 'cases' }
GRPCInteropStreamCases >> timeoutWhileReceiving [
	"After one millisecond the call is seldom open. Here it is, and the client waits for a message."

	^ (self timeoutCaseNamed: 'timeout_on_sleeping_server, after 50 ms' milliseconds: 50)
		  referenceName: nil;
		  yourself
]
