"
I run calls that stay open against GRPCHTTP2SocketPeer, whose side of the call each test plays.

After each test I check that the client has left no process behind.
"
Class {
	#name : 'GRPCHTTP2StreamingTest',
	#superclass : 'TestCase',
	#instVars : [
		'peer',
		'connection',
		'call'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> assertReceiveFailsWith: aClass saying: aString usable: aBoolean [
	"The handler of the program must already find the connection as it stays."

	| signaled usable |
	signaled := usable := nil.
	[ call receive ]
		on: Error
		do: [ :error |
				usable := connection isUsable.
				signaled := error ].
	self assert: signaled class equals: aClass.
	self assert: (signaled messageText includesSubstring: aString) description: signaled messageText.
	self assert: usable equals: aBoolean.
	self assert: connection isUsable equals: aBoolean.
	self assert: connection isClosed equals: aBoolean not.
	self should: [ call receive ] raise: aClass.
	self should: [ call status ] raise: aClass
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> assertTakesAnotherCall [
	"What a connection that says it is usable must do. The limit is for the answer of this call, whatever still comes for the one before."

	| response |
	self assert: connection isUsable.
	peer inBackground: [ peer answerUnaryCall ].
	response := connection
		            executeUnaryRequest: ((GRPCRequest service: 'test.Service' method: 'Call' payload: #[ 7 8 9 ])
				             maxResponseSize: 3;
				             yourself)
		            defaultMetadata: GRPCMetadata new
		            userAgent: nil.
	self assert: response status isOk.
	self assert: response payload equals: #[ 7 8 9 ].
	self assert: connection isUsable
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> assertWaits: anAssociation [

	self assertEmpty: anAssociation value
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> bytes: anInteger [

	^ (1 to: anInteger) collect: [ :each | each \\ 251 ] as: ByteArray
]

{ #category : 'tests - channel' }
GRPCHTTP2StreamingTest >> channel [

	^ GRPCChannel endpoint: peer endpoint transport: peer transport
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> clientProcesses [
	"Those that wait for the deadline of a call"

	^ Process allSubInstances select: [ :each |
		  (each name isString and: [ each name endsWith: 'of /test.Service/Stream' ]) and: [ each isTerminated not ] ]
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> clientSockets [
	"Those that are still open to my peer, of any connection"

	^ Socket allSubInstances select: [ :each | each isConnected and: [ each remotePort = peer endpoint port ] ]
]

{ #category : 'accessing' }
GRPCHTTP2StreamingTest >> defaultTimeLimit [
	"Some of my tests make many calls."

	^ 30 seconds
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> inBackground: aBlock [
	"Runs the block in a process that waits for the server, see inBackground:at:."

	^ self inBackground: aBlock at: Processor activePriority + 1
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> inBackground: aBlock at: anInteger [
	"Runs the block in a process of that priority. Answers an association: its key is signalled at the end, and its value is a collection with what the block answered, or with the class of its error."

	| result |
	result := Semaphore new -> OrderedCollection new.
	[
		result value add: ([ aBlock value ]
				 on: Error
				 do: [ :error | error class ]).
		result key signal ] forkAt: anInteger.
	^ result
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> messagesOf: aGRPCStreamingCall [

	^ Array streamContents: [ :output | aGRPCStreamingCall messagesDo: [ :each | output nextPut: each ] ]
]

{ #category : 'private' }
GRPCHTTP2StreamingTest >> newPeer [

	^ GRPCHTTP2SocketPeer new
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> open [

	^ self open: self request
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> open: aGRPCRequest [
	"The first call also makes the connection."

	connection ifNil: [ connection := peer connect ].
	^ call := connection openStream: aGRPCRequest defaultMetadata: GRPCMetadata new userAgent: nil
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> request [

	^ GRPCRequest service: 'test.Service' method: 'Stream'
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> requestEndingAfter: milliseconds [

	^ self request
		  timeoutNanos: milliseconds * 1000000;
		  yourself
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> resultOf: anAssociation [

	(anAssociation key waitTimeoutSeconds: 5) ifTrue: [ self fail: 'A process still waits' ].
	^ anAssociation value first
]

{ #category : 'running' }
GRPCHTTP2StreamingTest >> setUp [

	super setUp.
	peer := self newPeer
]

{ #category : 'running' }
GRPCHTTP2StreamingTest >> tearDown [

	call ifNotNil: [ call cancel ].
	connection ifNotNil: [
			connection close.
			self waitUntil: [ connection isOver ] ].
	peer close.
	self assertEmpty: self clientProcesses.
	super tearDown
]

{ #category : 'tests - receiving' }
GRPCHTTP2StreamingTest >> testAnswerThatIsNotGRPCGivesItsStatus [
	"Such as the page of a proxy, whose end nobody waits for"

	self open.
	peer
		sendHeaders: {
				(':status' -> '503').
				('content-type' -> 'text/html') }
		endStream: false;
		sendData: 'Try later' asByteArray.
	self assert: call receive equals: nil.
	self assert: call status codeName equals: 'UNAVAILABLE'.
	self assert: (peer nextFrameOf: H2ResetFrame) streamId equals: 1.
	self assertTakesAnotherCall
]

{ #category : 'tests - receiving' }
GRPCHTTP2StreamingTest >> testAnswerWithoutMessagesHasOnlyTrailers [

	self open.
	peer
		sendHeaders: {
				(':status' -> '200').
				('content-type' -> 'application/grpc').
				('grpc-status' -> '7').
				('why' -> 'no') }
		endStream: true.
	self assertEmpty: call initialMetadata.
	self assert: call receive equals: nil.
	self assert: call status codeName equals: 'PERMISSION_DENIED'.
	self assert: (call trailingMetadata valueAt: 'why' ifAbsent: [ ]) equals: 'no'.
	self assertTakesAnotherCall
]

{ #category : 'tests - both directions' }
GRPCHTTP2StreamingTest >> testAnswersPingWhileASenderWaits [

	peer initialWindowSize: 0.
	self open.
	self inBackground: [ call send: #[ 1 ] ].
	peer waitForCall.
	peer send: (GRPCHTTP2TestFrames ping: 34).
	self assert: (peer nextFrameOf: H2PingFrame) payload equals: (34 asByteArrayOfSize: 8).
	self assertEmpty: (peer framesOf: H2DataFrame)
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testCancelAfterTheEndChangesNothing [

	self open.
	peer
		sendHeaders;
		sendOk.
	self assert: call receive equals: nil.
	call cancel.
	self assert: call status isOk
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testCancelDropsWhatWasNotReceived [

	self open.
	peer
		sendHeaders;
		sendMessage: #[ 1 ];
		sendMessage: #[ 2 ].
	self assert: call receive equals: #[ 1 ].
	call cancel.
	call cancel.
	self assert: call receive equals: nil.
	self deny: (call send: #[ 1 ]).
	self assert: call status codeName equals: 'CANCELLED'
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testCancelInTheMiddleOfAFrame [

	self open.
	peer sendHeaders.
	peer sendData: (ByteArray new: 16000) pausingFor: [
			self wait: 100 milliSeconds.
			self inBackground: [ call cancel ].
			self wait: 100 milliSeconds ].
	call cancel.
	self assertTakesAnotherCall
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testCancelWakesThoseWhoWait [

	| received sent |
	peer initialWindowSize: 0.
	self open.
	received := self inBackground: [ call receive ].
	sent := self inBackground: [ call send: #[ 1 ] ].
	self wait: 20 milliSeconds.
	self assertWaits: received.
	self assertWaits: sent.
	call cancel.
	self assert: (self resultOf: received) equals: nil.
	self deny: (self resultOf: sent).
	self assert: call status codeName equals: 'CANCELLED'.
	self assertEmpty: call trailingMetadata.
	self assert: (peer nextFrameOf: H2ResetFrame) code equals: 8.
	peer changeInitialWindowSizeTo: 65535.
	self assertTakesAnotherCall
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testCancelsAgainAndAgain [
	"On one connection, while a process waits to send or to receive"

	| waiting |
	peer initialWindowSize: 3.
	1 to: 100 do: [ :index |
			self open.
			waiting := self inBackground: [
					           index odd
						           ifTrue: [ call receive ]
						           ifFalse: [ call send: #[ 1 ] ] ].
			index \\ 3 = 0 ifTrue: [ peer waitForNextCall ].
			call cancel.
			self assert: (self resultOf: waiting) equals: (index odd ifFalse: [ false ]).
			self assertEmpty: self clientProcesses.
			self assert: connection isUsable ].
	peer changeInitialWindowSizeTo: 65535.
	self assertTakesAnotherCall
]

{ #category : 'tests - channel' }
GRPCHTTP2StreamingTest >> testChannelEndsTheCallWhenItsBlockFails [

	peer accept.
	self
		should: [
				self channel openStream: self request during: [ :each |
						call := each.
						peer waitForCall.
						Error signal: 'mine' ] ]
		raise: Error
		whoseDescriptionIncludes: 'mine'
		description: 'The error of the block goes on'.
	self assertEmpty: self clientProcesses.
	peer waitUntilDisconnected
]

{ #category : 'tests - channel' }
GRPCHTTP2StreamingTest >> testChannelEndsTheCallWhenItsProcessIsTerminated [

	| opened process |
	peer accept.
	opened := Semaphore new.
	process := [
		           self channel openStream: self request during: [ :each |
				           opened signal.
				           each receive ] ] forkAt: Processor activePriority + 1.
	self deny: (opened waitTimeoutSeconds: 5).
	process terminate.
	self assertEmpty: self clientProcesses.
	peer waitUntilDisconnected
]

{ #category : 'tests - channel' }
GRPCHTTP2StreamingTest >> testChannelEndsTheCallWithItsBlock [

	peer accept.
	self
		assert: (self channel openStream: self request during: [ :each |
					 call := each.
					 peer
						 sendHeaders;
						 sendMessage: #[ 1 ].
					 each receive ])
		equals: #[ 1 ].
	self assert: call status codeName equals: 'CANCELLED'.
	peer waitUntilDisconnected
]

{ #category : 'tests - channel' }
GRPCHTTP2StreamingTest >> testChannelLeavesNoSocketOpenAfterAStream [
	"The sockets of many calls would pile up. The peer does not close its side."

	peer accept.
	self channel openStream: self request during: [ :stream |
			self denyEmpty: self clientSockets.
			peer
				sendHeaders;
				sendOk.
			self assert: stream receive isNil.
			self assert: stream status isOk ].
	self assertEmpty: self clientSockets
]

{ #category : 'tests - channel' }
GRPCHTTP2StreamingTest >> testChannelLeavesNoSocketOpenAfterAUnaryCall [
	"The sockets of many calls would pile up. The peer does not close its side."

	| response |
	peer accept.
	peer inBackground: [ peer answerUnaryCall ].
	response := self channel executeUnaryRequest: (GRPCRequest service: 'test.Service' method: 'Call' payload: #[ 1 2 3 ]).
	self assertEmpty: self clientSockets.
	self assert: response payload equals: #[ 1 2 3 ]
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testClosedConnectionEndsAUnaryCall [
	"The program closes it from another process. The call runs before that process, in turns with it, and after it."

	#( 1 0 -1 ) do: [ :difference |
			| result |
			connection := peer connect.
			result := self
				          inBackground: [
						          connection
							          executeUnaryRequest: (GRPCRequest service: 'test.Service' method: 'Call' payload: #[ 1 ])
							          defaultMetadata: GRPCMetadata new
							          userAgent: nil ]
				          at: Processor activePriority + difference.
			peer waitForEndOfRequest.
			self wait: 20 milliSeconds.
			connection close.
			self assert: (self resultOf: result) equals: GRPCTransportError ]
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testClosedConnectionEndsItsCall [
	"The program closes it while the call is open."

	| result |
	self open.
	result := self inBackground: [ call receive ].
	connection close.
	self assert: (self resultOf: result) equals: GRPCTransportError.
	self assertEmpty: self clientProcesses
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testDeadlineCoversTheOpening [
	"The server says nothing, not even its settings."

	peer acceptInSilence.
	connection := peer transport connectTo: peer endpoint.
	self should: [ self open: (self requestEndingAfter: 100) ] raise: GRPCDeadlineExceeded.
	self assert: connection isClosed.
	peer waitUntilDisconnected
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testDeadlineEndsACallThatIsBusy [
	"Each message comes in time, but the call as a whole does not end."

	self open: (self requestEndingAfter: 500).
	peer inBackground: [
			peer sendHeaders.
			[
				[
					peer sendMessage: #[ 1 ].
					self wait: 5 milliSeconds ] repeat ]
				on: NetworkError
				do: [ :error | error return ] ].
	self should: [ call messagesDo: [ :each | self assert: each equals: #[ 1 ] ] ] raise: GRPCDeadlineExceeded
]

{ #category : 'tests - channel' }
GRPCHTTP2StreamingTest >> testDeadlineOfAChannelCoversTheConnection [

	peer acceptInSilence.
	self should: [ self channel openStream: (self requestEndingAfter: 100) ] raise: GRPCDeadlineExceeded.
	peer waitUntilDisconnected
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testDeadlinePassesAgainAndAgain [
	"On a slow machine it can pass while the call opens."

	1 to: 30 do: [ :index |
			connection := nil.
			peer initialWindowSize: (index odd
					 ifTrue: [ 0 ]
					 ifFalse: [ 1000 ]).
			self
				should: [
						self open: (self requestEndingAfter: 20 + index).
						index odd
							ifTrue: [ call send: #[ 1 ] ]
							ifFalse: [ call receive ] ]
				raise: GRPCDeadlineExceeded.
			self assert: connection isClosed.
			self assertEmpty: self clientProcesses.
			peer waitUntilDisconnected ]
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testDeadlineWakesThoseWhoWait [

	| received sent start |
	peer initialWindowSize: 0.
	start := Time millisecondClockValue.
	self open: (self requestEndingAfter: 500).
	received := self inBackground: [ call receive ].
	sent := self inBackground: [ call send: #[ 1 ] ].
	self assert: (self resultOf: received) equals: GRPCDeadlineExceeded.
	self assert: (self resultOf: sent) equals: GRPCDeadlineExceeded.
	self assert: ((Time millisecondsSince: start) between: 490 and: 5000).
	self
		assertReceiveFailsWith: GRPCDeadlineExceeded
		saying: '/test.Service/Stream took longer than its deadline of 500 ms'
		usable: false.
	peer waitUntilDisconnected
]

{ #category : 'tests - sending' }
GRPCHTTP2StreamingTest >> testEndsOnlyItsOwnSide [

	self open.
	call send: #[ 1 ].
	call endSending.
	call endSending.
	self assert: peer nextMessage equals: #[ 1 ].
	peer
		waitForEndOfRequest;
		sendHeaders;
		sendMessage: #[ 2 ].
	self assert: call receive equals: #[ 2 ].
	self assert: call status equals: nil.
	peer
		sendMessage: #[ 3 ];
		sendOk.
	self assert: call receive equals: #[ 3 ].
	self assert: call receive equals: nil.
	self assertTakesAnotherCall.
	self assertEmpty: (peer framesOf: H2ResetFrame)
]

{ #category : 'tests - sending' }
GRPCHTTP2StreamingTest >> testFollowsAWindowThatTheServerChanges [
	"Smaller than what is sent already, and then larger again"

	| result |
	peer initialWindowSize: 100.
	self open.
	result := self inBackground: [ call send: (self bytes: 200) ].
	peer readUntil: [ peer receivedSize = 100 ].
	peer
		changeInitialWindowSizeTo: 10;
		grant: 80 onStream: 1;
		readFor: 50.
	self assert: peer receivedSize equals: 100.
	peer
		changeInitialWindowSizeTo: 30;
		readUntil: [ peer receivedSize = 110 ];
		readFor: 50.
	self assert: peer receivedSize equals: 110.
	self assertWaits: result.
	peer changeInitialWindowSizeTo: 1000.
	self assert: peer nextMessage equals: (self bytes: 200).
	self assert: (self resultOf: result).
	self assert: ((peer framesOf: H2SettingsFrame) count: [ :each | each isAcknowledgment ]) >= 3
]

{ #category : 'tests - flow control' }
GRPCHTTP2StreamingTest >> testGivesNoRoomForWhatNobodyReceives [
	"The server can fill the window of the stream, and no more. The connection has room for others, and the server its answers."

	self open.
	peer sendHeaders.
	64 timesRepeat: [ peer sendMessage: (ByteArray new: 4091) ].
	peer
		send: (GRPCHTTP2TestFrames ping: 12);
		readUntil: [ (peer framesOf: H2PingFrame) isNotEmpty ].
	peer readFor: 50.
	self assert: peer responseCreditOfStream equals: 0.
	self assert: peer responseCreditOfConnection > 500000.
	#( 131072 262144 ) do: [ :credit |
			32 timesRepeat: [ call receive ].
			peer
				readUntil: [ peer responseCreditOfStream >= credit ];
				readFor: 50.
			self assert: peer responseCreditOfStream equals: credit ]
]

{ #category : 'tests - flow control' }
GRPCHTTP2StreamingTest >> testGivesPaddingBack [
	"Also when nobody receives"

	self open.
	peer sendHeaders.
	600 timesRepeat: [ peer sendPadding: 255 ].
	peer readUntil: [ peer responseCreditOfStream > 200000 ].
	peer sendMessage: #[ 1 ].
	self assert: call receive equals: #[ 1 ]
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testGoAwayLetsTheCallEnd [

	self open.
	peer
		waitForCall;
		send: (H2GoAwayFrame lastStreamId: 1 code: 0 text: '');
		sendHeaders;
		sendMessage: #[ 1 ];
		sendOk.
	self assert: (self messagesOf: call) equals: #( #[ 1 ] ).
	self assert: call status isOk.
	self deny: connection isUsable
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testGoAwayThatDoesNotCoverTheCallEndsIt [

	self open.
	peer
		waitForCall;
		send: (H2GoAwayFrame lastStreamId: 0 code: 0 text: '').
	self assertReceiveFailsWith: GRPCTransportError saying: 'GOAWAY' usable: false
]

{ #category : 'tests - receiving' }
GRPCHTTP2StreamingTest >> testKeepsMetadataApart [

	self open.
	peer sendHeaders: { ('when' -> 'first') }.
	self assert: (call initialMetadata valueAt: 'when' ifAbsent: [ ]) equals: 'first'.
	self assert: call trailingMetadata equals: nil.
	peer
		sendMessage: #[ 1 ];
		sendTrailers: {
				('grpc-status' -> '5').
				('grpc-message' -> 'gone').
				('when' -> 'last') }.
	self wait: 50 milliSeconds.
	self assert: call status isNil description: 'A message is still to receive'.
	self assert: call trailingMetadata equals: nil.
	self assert: call receive equals: #[ 1 ].
	self assert: call receive equals: nil.
	self assert: call status codeName equals: 'NOT_FOUND'.
	self assert: call status message equals: 'gone'.
	self assert: (call initialMetadata valueAt: 'when' ifAbsent: [ ]) equals: 'first'.
	self assert: (call trailingMetadata valueAt: 'when' ifAbsent: [ ]) equals: 'last'
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testLostConnectionComesAfterTheMessagesBeforeIt [

	self open.
	peer
		sendHeaders;
		sendMessage: #[ 1 ];
		disconnect.
	self assert: call receive equals: #[ 1 ].
	self assertReceiveFailsWith: GRPCTransportError saying: peer endpoint authority usable: false
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testLostConnectionWakesASender [

	| result |
	peer initialWindowSize: 0.
	self open.
	result := self inBackground: [ call send: #[ 1 ] ].
	peer
		waitForCall;
		disconnect.
	self assert: (self resultOf: result) equals: GRPCTransportError
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testMessageCutByTheEnd [
	"With OK it is a mistake of the server. Any other status explains itself."

	self open.
	peer
		sendHeaders;
		sendData: #[ 0 0 0 0 5 1 2 ];
		sendTrailers: { ('grpc-status' -> '13') }.
	self assert: call receive equals: nil.
	self assert: call status codeName equals: 'INTERNAL'.
	self open.
	peer
		waitForNextCall;
		sendHeaders;
		sendMessage: #[ 1 ];
		sendData: #[ 0 0 ];
		sendOk.
	self assert: call receive equals: #[ 1 ].
	self assertReceiveFailsWith: GRPCProtocolError saying: 'in the middle of a message' usable: true.
	self assertTakesAnotherCall
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testMessageThatGrowsTooLarge [

	self open: (self request
			 maxResponseSize: 1000;
			 yourself).
	peer
		sendHeaders: { ('grpc-encoding' -> 'gzip') };
		sendData: (peer gzipEnvelopeOf: (ByteArray new: 1001)).
	self assertReceiveFailsWith: GRPCMessageTooLarge saying: '1000' usable: true.
	self assertTakesAnotherCall
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testMessageThatIsDamaged [
	"Also when the server has already said that all went well"

	self open.
	peer
		sendHeaders: { ('grpc-encoding' -> 'gzip') };
		sendData: #[ 1 0 0 0 2 1 2 ];
		sendOk.
	self wait: 30 milliSeconds.
	self assertReceiveFailsWith: GRPCProtocolError saying: 'gzip' usable: true.
	self assertTakesAnotherCall
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testMessageThatIsDamagedBeforeAReset [
	"The reset stays the reason, and no message follows an error."

	self open.
	peer
		sendHeaders: { ('grpc-encoding' -> 'gzip') };
		sendData: (GRPCMessageFramer frameMessage: #[ 1 2 3 ] compressed: true);
		sendMessage: #[ 1 ];
		reset: 2.
	self waitUntil: [ connection isUsable ].
	self assertReceiveFailsWith: GRPCTransportError saying: 'INTERNAL_ERROR' usable: true.
	self assertTakesAnotherCall
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testMessageThatIsTooLarge [
	"Refused by its size, before it comes"

	self open: (self request
			 maxResponseSize: 10;
			 yourself).
	peer
		sendHeaders;
		sendMessage: (ByteArray new: 10);
		sendData: #[ 0 0 0 0 11 ].
	self assert: call receive size equals: 10.
	self assertReceiveFailsWith: GRPCMessageTooLarge saying: '11 bytes' usable: true.
	self assert: (peer nextFrameOf: H2ResetFrame) code equals: 8.
	self assertTakesAnotherCall
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testMessageThatIsTooLargeAndStillComes [
	"The server had sent it before it learned that the client refuses it."

	self open: (self request
			 maxResponseSize: 1000;
			 yourself).
	peer
		sendHeaders;
		sendData: #[ 0 0 0 7 208 ].
	self assertReceiveFailsWith: GRPCMessageTooLarge saying: '2000 bytes' usable: true.
	peer sendData: (ByteArray new: 2000).
	self assertTakesAnotherCall
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testMessageThatIsTooLargeBeforeAReset [
	"The reset is known first, for the client had not received so far."

	self open: (self request
			 maxResponseSize: 10;
			 yourself).
	peer
		sendHeaders;
		sendMessage: #[ 1 ];
		sendData: #[ 0 0 0 0 11 ];
		reset: 2.
	self waitUntil: [ connection isUsable ].
	self assert: call receive equals: #[ 1 ].
	self assertReceiveFailsWith: GRPCTransportError saying: 'INTERNAL_ERROR' usable: true.
	self assertTakesAnotherCall
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testMessageThatIsTooLargeBeforeTheConnectionIsLost [

	self open: (self request
			 maxResponseSize: 10;
			 yourself).
	peer
		sendHeaders;
		sendMessage: #[ 1 ];
		sendData: #[ 0 0 0 0 11 ];
		disconnect.
	self waitUntil: [ connection isClosed ].
	self assert: call receive equals: #[ 1 ].
	self assertReceiveFailsWith: GRPCTransportError saying: peer endpoint authority usable: false
]

{ #category : 'tests - both directions' }
GRPCHTTP2StreamingTest >> testOneProcessSendsWhileAnotherReceives [
	"More than both windows hold, in both directions, against a peer that echoes"

	| messages result |
	messages := (1 to: 400) collect: [ :each | self bytes: each * 41 \\ 3000 ].
	self open.
	peer inBackground: [
			peer sendHeaders.
			messages do: [ :each |
					| message |
					message := peer nextMessage.
					peer grant: message size + 5.
					peer sendMessage: message ].
			peer
				waitForEndOfRequest;
				sendOk ].
	result := self inBackground: [
			          messages do: [ :each | call send: each ].
			          call endSending.
			          true ].
	self assert: (self messagesOf: call) equals: messages.
	self assert: (self resultOf: result).
	self assertTakesAnotherCall
]

{ #category : 'tests - both directions' }
GRPCHTTP2StreamingTest >> testPingsWithoutEndCloseTheConnection [
	"Each write has many of them. A peer that writes them one by one hardly lets the client run, for both are in one image."

	| pings |
	self open.
	peer waitForCall.
	pings := ByteArray streamContents: [ :output |
		         100 timesRepeat: [ output nextPutAll: (GRPCHTTP2TestFrames new bytesOf: (GRPCHTTP2TestFrames ping: 34)) ] ].
	peer inBackground: [
			[ [ peer sendBytes: pings ] repeat ]
				on: NetworkError
				do: [ :error | error return ] ].
	self waitUntil: [ connection isClosed ].
	self assertReceiveFailsWith: GRPCProtocolError saying: 'ENHANCE_YOUR_CALM' usable: false
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testProcessThatIsTerminatedLeavesTheCallInOrder [

	| process |
	self open.
	peer sendHeaders.
	20 timesRepeat: [
			process := [ call receive ] forkAt: Processor activePriority + 1.
			process terminate.
			[ call receive ] valueWithin: 1 milliSecond onTimeout: [ ] ].
	peer sendMessage: #[ 1 ].
	self assert: call receive equals: #[ 1 ]
]

{ #category : 'tests - receiving' }
GRPCHTTP2StreamingTest >> testReceiversThatWaitLeaveTheProcessorToOthers [
	"Also to a process of a lower priority. They have mine, so that I can end them when they do not."

	| received turn |
	self open.
	peer sendHeaders.
	received := OrderedCollection new.
	2 timesRepeat: [ [ received add: call receive ] fork ].
	self wait: 50 milliSeconds.
	turn := Semaphore new.
	[ turn signal ] forkAt: Processor activePriority - 1.
	self deny: (turn waitTimeoutSeconds: 2).
	self assertEmpty: received
]

{ #category : 'tests - receiving' }
GRPCHTTP2StreamingTest >> testReceivesAMessageAsSoonAsItIsWhole [

	| envelope result |
	self open.
	envelope := peer envelopeOf: #[ 1 2 3 ].
	peer
		sendHeaders;
		sendData: envelope , #[ 0 0 ].
	self assert: call receive equals: #[ 1 2 3 ].
	result := self inBackground: [ call receive ].
	peer sendData: #[ 0 0 2 4 ].
	self wait: 50 milliSeconds.
	self assertWaits: result.
	self assert: call status equals: nil.
	peer sendData: #[ 5 ].
	self assert: (self resultOf: result) equals: #[ 4 5 ].
	peer sendOk.
	self assert: call receive equals: nil.
	self assert: call receive equals: nil.
	self assert: call status isOk
]

{ #category : 'tests - flow control' }
GRPCHTTP2StreamingTest >> testReceivesAMessageLargerThanTheWindow [

	| message |
	message := self bytes: 300000.
	self open.
	peer inBackground: [
			peer sendHeaders.
			(peer envelopeOf: message) readStream in: [ :envelope |
				[ envelope atEnd ] whileFalse: [ peer sendData: (envelope next: 10000) ] ].
			peer sendOk ].
	self assert: call receive equals: message.
	self assert: call receive equals: nil
]

{ #category : 'tests - receiving' }
GRPCHTTP2StreamingTest >> testReceivesMessagesCutAtEveryByte [
	"Plain, compressed and empty, in two frames that meet at each byte in turn"

	| bytes |
	bytes := (peer envelopeOf: #[ 1 2 3 ]) , (peer gzipEnvelopeOf: (ByteArray new: 1000 withAll: 7)) , (peer envelopeOf: #[  ])
	         , (peer gzipEnvelopeOf: #[  ]) , (peer envelopeOf: #[ 9 ]).
	1 to: bytes size - 1 do: [ :cut |
			self open.
			peer inBackground: [
					peer
						waitForNextCall;
						sendHeaders: { ('grpc-encoding' -> 'gzip') };
						sendData: (bytes first: cut);
						sendData: (bytes allButFirst: cut);
						sendOk ].
			self assert: (self messagesOf: call) equals: {
					#[ 1 2 3 ].
					(ByteArray new: 1000 withAll: 7).
					#[  ].
					#[  ].
					#[ 9 ] }.
			self assert: call status isOk ].
	self assertTakesAnotherCall
]

{ #category : 'tests - receiving' }
GRPCHTTP2StreamingTest >> testReceivesMessagesSentByteByByte [

	| bytes |
	bytes := (peer envelopeOf: #[ 1 2 3 ]) , (peer gzipEnvelopeOf: #[ 4 5 ]) , (peer envelopeOf: #[  ]).
	self open.
	peer sendHeaders: { ('grpc-encoding' -> 'gzip') }.
	bytes do: [ :each | peer sendData: { each } asByteArray ].
	peer sendOk.
	self assert: (self messagesOf: call) equals: #( #[ 1 2 3 ] #[ 4 5 ] #[  ] )
]

{ #category : 'tests - flow control' }
GRPCHTTP2StreamingTest >> testReceivesMoreThanTheWindowsHold [
	"Slowly at first. The peer fails when it gets more room than it used."

	| messages |
	messages := (1 to: 300) collect: [ :each | self bytes: each * 37 \\ 5000 ].
	self open.
	peer inBackground: [
			peer sendHeaders.
			messages do: [ :each | peer sendMessage: each ].
			peer sendOk ].
	messages withIndexDo: [ :each :index |
			index < 20 ifTrue: [ self wait: 5 milliSeconds ].
			self assert: call receive equals: each ].
	self assert: call receive equals: nil.
	self assertTakesAnotherCall
]

{ #category : 'tests - receiving' }
GRPCHTTP2StreamingTest >> testReceivesSeveralMessagesOfOneFrame [

	self open.
	peer
		sendHeaders;
		sendData: (peer envelopeOf: #[ 1 ]) , (peer envelopeOf: #[  ]) , (peer envelopeOf: #[ 2 3 ]).
	self assert: call receive equals: #[ 1 ].
	self assert: call receive equals: #[  ].
	self assert: call receive equals: #[ 2 3 ].
	peer sendOk.
	self assert: call receive equals: nil
]

{ #category : 'tests - both directions' }
GRPCHTTP2StreamingTest >> testReceivesWhileItCannotSend [

	| result |
	peer initialWindowSize: 0.
	self open.
	result := self inBackground: [ call send: #[ 1 ] ].
	peer sendHeaders.
	100 timesRepeat: [
			peer sendMessage: #[ 2 ].
			self assert: call receive equals: #[ 2 ] ].
	self assertWaits: result.
	peer grant: 6 onStream: 1.
	self assert: (self resultOf: result)
]

{ #category : 'tests - sending' }
GRPCHTTP2StreamingTest >> testRefusesAMessageAfterTheEnd [

	self open.
	call endSending.
	self
		should: [ call send: #[ 1 ] ]
		raise: GRPCProtocolError
		whoseDescriptionIncludes: 'after it said that none follows'
		description: 'The mistake of the program is not an answer of the server'.
	peer
		sendHeaders;
		sendOk.
	self assert: call receive equals: nil
]

{ #category : 'tests - flow control' }
GRPCHTTP2StreamingTest >> testRefusesDataPastTheWindow [
	"Nobody receives before all of it is there, for that would give room."

	self open.
	peer sendHeaders.
	17 timesRepeat: [ peer send: (H2DataFrame streamId: 1 bytes: (ByteArray new: 16384 withAll: 1) endStream: false) ].
	self waitUntil: [ connection isClosed ].
	self assertReceiveFailsWith: GRPCProtocolError saying: 'FLOW_CONTROL_ERROR' usable: false
]

{ #category : 'tests - sending' }
GRPCHTTP2StreamingTest >> testRefusesWhatIsNotBytes [

	self open.
	self should: [ call send: 'text' ] raise: GRPCProtocolError.
	self
		should: [
		connection openStream: (GRPCRequest service: 'a' method: 'b' payload: #[ 1 ]) defaultMetadata: GRPCMetadata new userAgent: nil ]
		raise: GRPCProtocolError
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testResetComesAfterTheMessagesBeforeIt [

	self open.
	peer
		sendHeaders;
		sendMessage: #[ 1 ];
		sendMessage: #[ 2 ];
		reset: 2.
	self wait: 30 milliSeconds.
	self assert: call receive equals: #[ 1 ].
	self assert: call receive equals: #[ 2 ].
	self assertReceiveFailsWith: GRPCTransportError saying: 'INTERNAL_ERROR (2)' usable: true.
	self assertTakesAnotherCall
]

{ #category : 'tests - sending' }
GRPCHTTP2StreamingTest >> testSaysThatItsMessagesAreCompressed [
	"The program compresses them, as for a unary call."

	self open: (self request
			 messageEncoding: 'gzip';
			 yourself).
	call send: #[ 1 2 ].
	self assert: peer nextMessage equals: #[ 1 2 ].
	self assert: peer lastMessageIsCompressed
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testSendsAUnaryCallOnlyToAServerThatIsThere [
	"With TLS 1.3 a server refuses the certificate of the client after the handshake. It must not have the metadata of the call then."

	| result |
	peer acceptInSilence.
	connection := peer transport connectTo: peer endpoint.
	result := self inBackground: [
			          (connection
				           executeUnaryRequest: (GRPCRequest service: 'test.Service' method: 'Call' payload: #[ 7 ])
				           defaultMetadata: GRPCMetadata new
				           userAgent: nil) payload ].
	peer readFor: 50.
	self assertEmpty: (peer framesOf: H2HeadersFrame).
	peer
		send: (GRPCHTTP2TestFrames settings: {  });
		answerUnaryCall.
	self assert: (self resultOf: result) equals: #[ 7 ]
]

{ #category : 'tests - both directions' }
GRPCHTTP2StreamingTest >> testSendsAgainWhenTheServerReadsAgain [
	"The windows are open, but the server leaves the bytes on the way until the system takes no more. The client receives meanwhile."

	| message result start |
	message := self bytes: 6 * 1024 * 1024.
	peer initialWindowSize: 100000000.
	self open.
	peer
		sendHeaders;
		grant: 100000000 onStream: 0.
	result := self inBackground: [ call send: message ].
	20 timesRepeat: [
			peer sendMessage: #[ 1 ].
			self assert: call receive equals: #[ 1 ].
			self wait: 5 milliSeconds ].
	self assertWaits: result.
	start := Time millisecondClockValue.
	self assert: peer nextMessage = message description: 'The bytes have changed on their way'.
	self assert: (self resultOf: result).
	self assert: (Time millisecondsSince: start) < 5000.
	peer sendOk.
	self assert: call receive equals: nil.
	self assertTakesAnotherCall
]

{ #category : 'tests - sending' }
GRPCHTTP2StreamingTest >> testSendsOneMessageAtATime [

	self open.
	self assert: (call send: #[ 1 2 ]).
	self assert: peer nextMessage equals: #[ 1 2 ].
	self assert: (call send: #[  ]).
	self assert: peer nextMessage equals: #[  ].
	self deny: peer isRequestEnded
]

{ #category : 'tests - both directions' }
GRPCHTTP2StreamingTest >> testSendsWhileNobodyReceives [
	"The two directions do not hold each other up."

	self open.
	peer sendHeaders.
	15 timesRepeat: [ peer sendMessage: (ByteArray new: 4091) ].
	20 timesRepeat: [
			call send: (self bytes: 3000).
			self assert: peer nextMessage equals: (self bytes: 3000) ].
	self assert: call receive size equals: 4091
]

{ #category : 'tests - sending' }
GRPCHTTP2StreamingTest >> testSendsWithinTheWindowOfTheConnection [

	| result |
	peer initialWindowSize: 1000000.
	self open.
	result := self inBackground: [ call send: (self bytes: 100000) ].
	peer readUntil: [ peer receivedSize = 65535 ].
	peer readFor: 50.
	self assert: peer receivedSize equals: 65535.
	self assertWaits: result.
	peer grant: 100000 onStream: 0.
	self assert: peer nextMessage equals: (self bytes: 100000).
	self assert: (self resultOf: result)
]

{ #category : 'tests - sending' }
GRPCHTTP2StreamingTest >> testSendsWithinTheWindowOfTheStream [

	| result |
	peer initialWindowSize: 10.
	self open.
	result := self inBackground: [ call send: (self bytes: 20) ].
	peer
		readUntil: [ peer receivedSize = 10 ];
		readFor: 50.
	self assert: peer receivedSize equals: 10.
	self assertWaits: result.
	peer
		grant: 14 onStream: 1;
		readUntil: [ peer receivedSize = 24 ];
		readFor: 50.
	self assertWaits: result.
	peer grant: 1 onStream: 1.
	self assert: peer nextMessage equals: (self bytes: 20).
	self assert: (self resultOf: result)
]

{ #category : 'tests - sending' }
GRPCHTTP2StreamingTest >> testServerCanAnswerBeforeItHasEverything [

	| result |
	peer initialWindowSize: 10.
	self open.
	result := self inBackground: [ call send: (self bytes: 100) ].
	peer readUntil: [ peer receivedSize = 10 ].
	peer sendTrailers: {
			(':status' -> '200').
			('content-type' -> 'application/grpc').
			('grpc-status' -> '8') }.
	self deny: (self resultOf: result).
	self deny: (call send: #[ 1 ]).
	self assert: call receive equals: nil.
	self assert: call status codeName equals: 'RESOURCE_EXHAUSTED'.
	self assert: (peer nextFrameOf: H2ResetFrame) streamId equals: 1.
	self assertTakesAnotherCall
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testServerThatCancelsAtTheDeadlineMeansTheDeadline [
	"It counts too, and can be a little faster."

	self open: (self requestEndingAfter: 60000).
	peer reset: 8.
	self assertReceiveFailsWith: GRPCTransportError saying: 'CANCEL (8)' usable: true.
	self open: (self requestEndingAfter: 300).
	peer waitForNextCall.
	self wait: 297 milliSeconds.
	peer reset: 8.
	self should: [ call receive ] raise: GRPCDeadlineExceeded
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testTakesOneCallAtATime [

	self open.
	self
		should: [ connection openStream: self request defaultMetadata: GRPCMetadata new userAgent: nil ]
		raise: GRPCTransportError
		whoseDescriptionIncludes: 'one call at a time'
		description: 'The error says why'.
	self deny: connection isUsable.
	peer
		sendHeaders;
		sendMessage: #[ 1 ].
	self assert: call receive equals: #[ 1 ]
]

{ #category : 'tests - both directions' }
GRPCHTTP2StreamingTest >> testTwoProcessesThatSendTakeTurns [

	| results messages |
	peer initialWindowSize: 7.
	self open.
	results := (1 to: 5) collect: [ :each | self inBackground: [ call send: (ByteArray new: 10 withAll: each) ] ].
	peer waitForCall.
	messages := (1 to: 5) collect: [ :each |
			            peer grant: 15.
			            peer nextMessage ].
	self assertCollection: messages hasSameElements: ((1 to: 5) collect: [ :each | ByteArray new: 10 withAll: each ]).
	results do: [ :each | self assert: (self resultOf: each) ]
]

{ #category : 'tests - ending' }
GRPCHTTP2StreamingTest >> testWhatComesAfterACancelIsForNobody [
	"The server learns late that the call is over. Its bytes still count for the connection, so ten calls take more than its window."

	10 timesRepeat: [
			self open.
			peer
				waitForNextCall;
				sendHeaders.
			call initialMetadata.
			call cancel.
			10 timesRepeat: [ peer sendData: (ByteArray new: 16000) ].
			peer sendOk ].
	self assertTakesAnotherCall.
	self assert: call status codeName equals: 'CANCELLED'
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> wait: aDuration [

	aDuration asDelay wait
]

{ #category : 'helpers' }
GRPCHTTP2StreamingTest >> waitUntil: aBlock [
	"The time limit of the test ends it otherwise."

	aBlock whileFalse: [ self wait: 5 milliSeconds ]
]
