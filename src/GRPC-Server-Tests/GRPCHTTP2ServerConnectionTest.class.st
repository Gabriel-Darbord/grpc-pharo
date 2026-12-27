"
I check the server side of HTTP/2 against a client that sends each frame by hand, also the wrong ones. The numbers of the errors are those of RFC 9113, 7.
"
Class {
	#name : 'GRPCHTTP2ServerConnectionTest',
	#superclass : 'GRPCServerTestCase',
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'helpers' }
GRPCHTTP2ServerConnectionTest >> assert: aGRPCHTTP2RawClient isClosedWith: codeInteger [

	| last |
	last := aGRPCHTTP2RawClient lastFrame.
	self assert: last class equals: H2GoAwayFrame.
	self assert: last code equals: codeInteger
]

{ #category : 'helpers' }
GRPCHTTP2ServerConnectionTest >> assert: aGRPCHTTP2RawClient isReset: streamInteger with: codeInteger [
	"The connection goes on."

	| frame |
	frame := aGRPCHTTP2RawClient next: H2ResetFrame.
	self assert: frame streamId equals: streamInteger.
	self assert: frame code equals: codeInteger.
	aGRPCHTTP2RawClient ping
]

{ #category : 'helpers' }
GRPCHTTP2ServerConnectionTest >> assertHeaders: associations resetWith: codeInteger [

	| client |
	client := self rawClient.
	client openStream: 1 headers: associations endStream: true.
	self assert: client isReset: 1 with: codeInteger
]

{ #category : 'helpers' }
GRPCHTTP2ServerConnectionTest >> assertStatus: anInteger in: anH2HeadersFrame [

	self assert: anH2HeadersFrame isEndOfStream.
	self assert: (anH2HeadersFrame headers detect: [ :each | each name = 'grpc-status' ]) value equals: anInteger printString
]

{ #category : 'helpers' }
GRPCHTTP2ServerConnectionTest >> headers [

	^ GRPCHTTP2RawClient new headersFor: '/demo.Test/Echo'
]

{ #category : 'running' }
GRPCHTTP2ServerConnectionTest >> setUp [

	super setUp.
	self serve: 'Echo' unary: [ :message :call | message ].
	self serve: 'Wait' bidirectional: [ :call | (Delay forSeconds: 60) wait ]
]

{ #category : 'tests - streams' }
GRPCHTTP2ServerConnectionTest >> testAnswerBeforeEndOfRequest [
	"The client learns that it can stop sending."

	| client |
	client := self rawClient.
	client openStream: 1 path: '/demo.Test/None' endStream: false.
	self assertStatus: 12 in: (client next: H2HeadersFrame).
	self assert: client isReset: 1 with: 0.
	client
		sendMessage: #[ 1 ] onStream: 1 endStream: false;
		ping
]

{ #category : 'tests - start' }
GRPCHTTP2ServerConnectionTest >> testClientThatDoesNotSpeakHTTP2 [

	| client |
	client := self newRawClient.
	client sendBytes: 'GET /a/longer/path HTTP/1.1' asByteArray.
	self assert: client isClosedWith: 1
]

{ #category : 'tests - life' }
GRPCHTTP2ServerConnectionTest >> testClientThatLeavesEndsItsCalls [

	| client ended |
	ended := false.
	self serve: 'Clean' bidirectional: [ :call | [ (Delay forSeconds: 60) wait ] ensure: [ ended := true ] ].
	client := self rawClient.
	client
		openStream: 1 path: '/demo.Test/Clean' endStream: false;
		ping;
		close.
	self waitUntil: [ ended ]
]

{ #category : 'tests - start' }
GRPCHTTP2ServerConnectionTest >> testClientThatSaysNothing [
	"4 is SETTINGS_TIMEOUT."

	| client |
	server limits handshakeSeconds: 0.1.
	client := self newRawClient.
	self assert: client isClosedWith: 4
]

{ #category : 'tests - start' }
GRPCHTTP2ServerConnectionTest >> testClientThatStartsWithoutSettings [

	| client |
	client := self newRawClient.
	client sendBytes: H2Connection preface.
	client
		sendFrameOfType: 6
		flags: 0
		streamId: 0
		payload: (ByteArray new: 8).
	self assert: client isClosedWith: 1
]

{ #category : 'tests - streams' }
GRPCHTTP2ServerConnectionTest >> testDataAfterEndOfRequest [

	| client |
	client := self rawClient.
	client
		openStream: 1 path: '/demo.Test/Wait' endStream: true;
		sendMessage: #[ 1 ] onStream: 1 endStream: true.
	self assert: client isReset: 1 with: 5
]

{ #category : 'tests - flow control' }
GRPCHTTP2ServerConnectionTest >> testDataPastTheWindow [
	"The handler does not read, so the server gives nothing back."

	| client left |
	client := self rawClient.
	client openStream: 1 path: '/demo.Test/Wait' endStream: false.
	left := (client next: H2SettingsFrame) entries asDictionary at: 4.
	[ left > 0 ] whileTrue: [
			| size |
			size := left min: 16384.
			client send: (H2DataFrame streamId: 1 bytes: (ByteArray new: size) endStream: false).
			left := left - size ].
	client ping.
	self assertEmpty: (client framesOf: H2ResetFrame).
	self assertEmpty: ((client framesOf: H2WindowUpdateFrame) select: [ :each | each streamId = 1 ]).
	client send: (H2DataFrame streamId: 1 bytes: #[ 1 ] endStream: false).
	self assert: client isReset: 1 with: 3
]

{ #category : 'tests - streams' }
GRPCHTTP2ServerConnectionTest >> testEmptyDataWithoutEnd [

	| client |
	server limits
		resetAllowance: 10;
		resetsPerSecond: 0.
	client := self rawClient.
	client openStream: 1 path: '/demo.Test/Wait' endStream: false.
	11 timesRepeat: [ client send: (H2DataFrame streamId: 1 bytes: #[  ] endStream: false) ].
	self assert: client isClosedWith: 11
]

{ #category : 'tests - life' }
GRPCHTTP2ServerConnectionTest >> testFrameThatDoesNotEnd [

	| client |
	server limits transferSeconds: 0.1.
	client := self rawClient.
	client sendBytes: #[ 0 0 8 6 ].
	client lastFrame.
	self waitUntil: [ server connectionCount = 0 ]
]

{ #category : 'tests - streams' }
GRPCHTTP2ServerConnectionTest >> testFramesOnStreamThatIsNotOpen [

	{
		(H2DataFrame streamId: 1 bytes: #[ 1 ] endStream: false).
		(H2ResetFrame streamId: 1 code: 8).
		(H2WindowUpdateFrame streamId: 1 increment: 1) } do: [ :each |
			| client |
			client := self rawClient.
			client send: each.
			self assert: client isClosedWith: 1 ]
]

{ #category : 'tests - headers' }
GRPCHTTP2ServerConnectionTest >> testFramesThatNoClientMaySend [
	"CONTINUATION without HEADERS before it, and PUSH_PROMISE"

	{
		(9 -> #[  ]).
		(5 -> #[ 0 0 0 2 ]) } do: [ :each |
			| client |
			client := self rawClient.
			client
				sendFrameOfType: each key
				flags: 4
				streamId: 1
				payload: each value.
			self assert: client isClosedWith: 1 ]
]

{ #category : 'tests - life' }
GRPCHTTP2ServerConnectionTest >> testGoAwayOfClient [
	"The client still gets the answers it waits for."

	| client |
	client := self rawClient.
	client
		openStream: 1 path: '/demo.Test/Echo' endStream: false;
		send: (H2GoAwayFrame lastStreamId: 0 code: 0 text: '');
		sendMessage: #[ 1 ] onStream: 1 endStream: true.
	client next: H2DataFrame.
	self assertStatus: 0 in: (client next: H2HeadersFrame)
]

{ #category : 'tests - headers' }
GRPCHTTP2ServerConnectionTest >> testHeadersInterruptedByAnotherStream [

	| client |
	client := self rawClient.
	client
		sendFrameOfType: 1
		flags: 0
		streamId: 1
		payload: #[  ];
		sendFrameOfType: 9
		flags: 4
		streamId: 3
		payload: #[  ].
	self assert: client isClosedWith: 1
]

{ #category : 'tests - streams' }
GRPCHTTP2ServerConnectionTest >> testHeadersOnStreamThatHasEnded [

	| client |
	client := self rawClient.
	client
		openStream: 1 path: '/demo.Test/Echo' endStream: false;
		sendMessage: #[ 1 ] onStream: 1 endStream: true.
	client next: H2DataFrame.
	client next: H2HeadersFrame.
	client openStream: 1 path: '/demo.Test/Echo' endStream: true.
	self assert: client isClosedWith: 5
]

{ #category : 'tests - headers' }
GRPCHTTP2ServerConnectionTest >> testHeadersThatDependOnThemselves [

	| client |
	client := self rawClient.
	client
		sendFrameOfType: 1
		flags: 16r25
		streamId: 3
		payload: #[ 0 0 0 3 10 ] , (HPACKEncoder new encode: (GRPCHTTP2HeaderFields fromAssociations: self headers)).
	self assert: client isReset: 3 with: 1
]

{ #category : 'tests - headers' }
GRPCHTTP2ServerConnectionTest >> testHeadersTooLarge [

	| client |
	server limits maximumHeaderListSize: 1000.
	client := self rawClient.
	client openStream: 1 headers: (self headers copyWith: 'x-large' -> (String new: 1000 withAll: $a)) endStream: true.
	self assertStatus: 8 in: (client next: H2HeadersFrame).
	client ping
]

{ #category : 'tests - life' }
GRPCHTTP2ServerConnectionTest >> testIdleConnectionIsClosed [
	"The server says until which stream it has listened, so the client knows that it can send a later request again."

	| client |
	server limits idleSeconds: 0.1.
	client := self rawClient.
	self assert: client isClosedWith: 0.
	self assert: client frames last lastStreamId equals: 0
]

{ #category : 'tests - headers' }
GRPCHTTP2ServerConnectionTest >> testMissingHeaders [

	#( ':method' ':scheme' ':path' ':authority' ) do: [ :name |
		self assertHeaders: (self headers reject: [ :each | each key = name ]) resetWith: 1 ]
]

{ #category : 'tests - headers' }
GRPCHTTP2ServerConnectionTest >> testNotGRPC [

	| client answer |
	client := self rawClient.
	client
		openStream: 1
		headers: {
				(':method' -> 'GET').
				(':scheme' -> 'http').
				(':path' -> '/').
				(':authority' -> 'localhost') }
		endStream: true.
	answer := client next: H2HeadersFrame.
	self assert: answer headers first name equals: ':status'.
	self assert: answer headers first value equals: '415'.
	self assert: ((client next: H2DataFrame) bytes asString includesSubstring: 'gRPC')
]

{ #category : 'tests - life' }
GRPCHTTP2ServerConnectionTest >> testPing [

	| client frame |
	client := self rawClient.
	client send: (GRPCHTTP2TestFrames ping: 123456).
	frame := client next: H2PingFrame.
	self assert: frame isAcknowledgment.
	self assert: frame payload equals: (123456 asByteArrayOfSize: 8)
]

{ #category : 'tests - life' }
GRPCHTTP2ServerConnectionTest >> testQuietClientIsAsked [

	| client ping |
	server limits keepAliveSeconds: 0.1.
	client := self rawClient.
	ping := client next: H2PingFrame.
	self deny: ping isAcknowledgment.
	self assert: server connectionCount equals: 1
]

{ #category : 'tests - life' }
GRPCHTTP2ServerConnectionTest >> testQuietClientThatDoesNotAnswer [

	| client |
	server limits
		keepAliveSeconds: 0.1;
		keepAliveAnswerSeconds: 0.1.
	client := self rawClient.
	client lastFrame.
	self waitUntil: [ server connectionCount = 0 ]
]

{ #category : 'tests - start' }
GRPCHTTP2ServerConnectionTest >> testSettings [

	| client settings |
	client := self rawClient.
	settings := (client next: H2SettingsFrame) entries asDictionary.
	self assert: (settings at: 3 ifAbsent: [ ]) equals: server limits maximumCallsPerConnection.
	self assert: (settings at: 6 ifAbsent: [ ]) equals: server limits maximumHeaderListSize.
	self assert: (client next: H2SettingsFrame) isAcknowledgment
]

{ #category : 'tests - flow control' }
GRPCHTTP2ServerConnectionTest >> testSmallWindowOfClient [

	| client |
	client := self newRawClient.
	client
		greetWith: { (4 -> 10) };
		openStream: 1 path: '/demo.Test/Echo' endStream: false;
		sendMessage: (ByteArray new: 20) onStream: 1 endStream: true.
	self assert: (client next: H2DataFrame) bytes size equals: 10.
	client ping.
	self assert: (client framesOf: H2DataFrame) size equals: 1.
	client send: (H2WindowUpdateFrame streamId: 1 increment: 5).
	self assert: (client next: H2DataFrame) bytes size equals: 5.
	client send: (GRPCHTTP2TestFrames settings: { (4 -> 100) }).
	self assert: (client next: H2DataFrame) bytes size equals: 10.
	self assertStatus: 0 in: (client next: H2HeadersFrame)
]

{ #category : 'tests - streams' }
GRPCHTTP2ServerConnectionTest >> testStreamWithEvenNumber [

	| client |
	client := self rawClient.
	client openStream: 2 path: '/demo.Test/Echo' endStream: true.
	self assert: client isClosedWith: 1
]

{ #category : 'tests - streams' }
GRPCHTTP2ServerConnectionTest >> testStreamWithSmallerNumber [

	| client |
	client := self rawClient.
	client
		openStream: 5 path: '/demo.Test/Wait' endStream: false;
		openStream: 3 path: '/demo.Test/Wait' endStream: false.
	self assert: client isClosedWith: 1.
	self assert: client frames last lastStreamId equals: 5
]

{ #category : 'tests - streams' }
GRPCHTTP2ServerConnectionTest >> testStreamsThatAreCancelledWithoutEnd [
	"The rapid reset attack (CVE-2023-44487)"

	| client |
	server limits
		resetAllowance: 10;
		resetsPerSecond: 0.
	client := self rawClient.
	1 to: 21 by: 2 do: [ :each |
			client
				openStream: each path: '/demo.Test/Wait' endStream: false;
				send: (H2ResetFrame streamId: each code: 8) ].
	self assert: client isClosedWith: 11
]

{ #category : 'tests - streams' }
GRPCHTTP2ServerConnectionTest >> testTooManyCallsOfAllClients [

	| first second |
	server limits maximumCalls: 1.
	first := self rawClient.
	second := self rawClient.
	first
		openStream: 1 path: '/demo.Test/Wait' endStream: false;
		ping.
	second openStream: 1 path: '/demo.Test/Wait' endStream: false.
	self assert: second isReset: 1 with: 7
]

{ #category : 'tests - streams' }
GRPCHTTP2ServerConnectionTest >> testTooManyStreams [
	"REFUSED_STREAM, so the client knows that it can try again"

	| client |
	server limits maximumCallsPerConnection: 1.
	client := self rawClient.
	client
		openStream: 1 path: '/demo.Test/Wait' endStream: false;
		openStream: 3 path: '/demo.Test/Wait' endStream: false.
	self assert: client isReset: 3 with: 7.
	client send: (H2ResetFrame streamId: 1 code: 8).
	self waitUntil: [ server runningCallCount = 0 ].
	client openStream: 5 path: '/demo.Test/Echo' endStream: true.
	self assertStatus: 12 in: (client next: H2HeadersFrame)
]

{ #category : 'tests - headers' }
GRPCHTTP2ServerConnectionTest >> testTrailersThatDoNotEnd [

	| client |
	client := self rawClient.
	client
		openStream: 1 path: '/demo.Test/Wait' endStream: false;
		openStream: 1 headers: { ('x-more' -> 'a') } endStream: false.
	self assert: client isReset: 1 with: 1
]

{ #category : 'tests - headers' }
GRPCHTTP2ServerConnectionTest >> testUppercaseHeader [
	"Written by hand, because the encoder of the client puts names in lowercase"

	| block client |
	block := (HPACKEncoder new encode: (GRPCHTTP2HeaderFields fromAssociations: self headers)) , #[ 0 1 ] , 'A' asByteArray , #[ 1 ]
	         , 'b' asByteArray.
	client := self rawClient.
	client
		sendFrameOfType: 1
		flags: 5
		streamId: 1
		payload: block.
	self assert: client isReset: 1 with: 1
]

{ #category : 'tests - flow control' }
GRPCHTTP2ServerConnectionTest >> testWindowThatShrinksBelowZero [

	| client |
	client := self newRawClient.
	client
		greetWith: { (4 -> 10) };
		openStream: 1 path: '/demo.Test/Echo' endStream: false;
		sendMessage: (ByteArray new: 20) onStream: 1 endStream: true.
	client next: H2DataFrame.
	client
		send: (GRPCHTTP2TestFrames settings: { (4 -> 3) });
		send: (H2WindowUpdateFrame streamId: 1 increment: 7);
		ping.
	self assert: (client framesOf: H2DataFrame) size equals: 1.
	client send: (H2WindowUpdateFrame streamId: 1 increment: 1).
	self assert: (client next: H2DataFrame) bytes size equals: 1
]

{ #category : 'tests - flow control' }
GRPCHTTP2ServerConnectionTest >> testWindowTooLarge [

	| client |
	client := self rawClient.
	client
		openStream: 1 path: '/demo.Test/Wait' endStream: false;
		send: (H2WindowUpdateFrame streamId: 1 increment: 16r7FFFFFFF).
	self assert: client isReset: 1 with: 3.
	client send: (H2WindowUpdateFrame streamId: 0 increment: 16r7FFFFFFF).
	self assert: client isClosedWith: 3
]

{ #category : 'tests - flow control' }
GRPCHTTP2ServerConnectionTest >> testWindowUpdateOfZero [

	| client |
	client := self rawClient.
	client
		openStream: 1 path: '/demo.Test/Wait' endStream: false;
		send: (H2WindowUpdateFrame streamId: 1 increment: 0).
	self assert: client isReset: 1 with: 1.
	client send: (H2WindowUpdateFrame streamId: 0 increment: 0).
	self assert: client isClosedWith: 1
]

{ #category : 'tests - headers' }
GRPCHTTP2ServerConnectionTest >> testWrongContentLength [

	| client |
	client := self rawClient.
	client
		openStream: 1 headers: (self headers copyWith: 'content-length' -> '100') endStream: false;
		sendMessage: #[ 1 ] onStream: 1 endStream: true.
	self assert: client isReset: 1 with: 1
]

{ #category : 'tests - headers' }
GRPCHTTP2ServerConnectionTest >> testWrongHeaders [

	{
		('connection' -> 'close').
		('transfer-encoding' -> 'chunked').
		('te' -> 'gzip').
		(':path' -> '/again').
		(':status' -> '200').
		(':unknown' -> 'a').
		('with space' -> 'a').
		('x-value' -> (String with: $a with: Character cr with: $b)) } do: [ :each |
		self assertHeaders: (self headers copyWith: each) resetWith: 1 ]
]

{ #category : 'tests - start' }
GRPCHTTP2ServerConnectionTest >> testWrongSettings [

	{
		(2 -> 2 -> 1).
		(4 -> 16r80000000 -> 3).
		(5 -> 100 -> 1) } do: [ :each |
			| client |
			client := self newRawClient.
			client greetWith: { each key }.
			self assert: client isClosedWith: each value ]
]
