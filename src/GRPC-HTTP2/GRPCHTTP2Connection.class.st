"
I am the client side of one HTTP/2 connection, for gRPC. H2ClientConnection does the work of HTTP/2 in two processes, one that reads and one that writes. I run calls one after the other, never two at the same time. A call is unary, or a stream that stays open.

After a call I am either usable or closed:
- An answer, a gRPC status that is not OK, and a reset of the stream leave me usable. So does an answer that came whole and whose message is wrong, such as one that grows too large once it is decompressed.
- A stream that is cancelled leaves me usable too, unless the server does not read what I still have to say to it.
- Any other error, a deadline, and the end of the process close me.
- After a GOAWAY I finish the call the server still accepts, and take no new one.

GRPCHTTP2Transport makes one of me for each call. To run several calls on one connection:

	endpoint := GRPCEndpoint fromString: 'http://127.0.0.1:4317'.
	connection := GRPCHTTP2Transport new connectTo: endpoint.
	[ responses := requests collect: [ :each |
		  connection executeUnaryRequest: each defaultMetadata: GRPCMetadata new userAgent: nil ]
	] ensure: [ connection close ]

What goes wrong in HTTP/2 ends a stream with an H2StreamEnded. #errorOf: turns that into an error of gRPC.
"
Class {
	#name : 'GRPCHTTP2Connection',
	#superclass : 'H2ClientConnection',
	#instVars : [
		'endpoint',
		'defaultTimeoutSeconds',
		'goAwayFrame'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'describing' }
GRPCHTTP2Connection class >> describeCode: anInteger [

	^ (anInteger < H2ErrorCode names size
		   ifTrue: [ '{1} ({2})' ]
		   ifFalse: [ 'unknown error code ({2})' ]) format: {
			  (H2ErrorCode nameOf: anInteger).
			  anInteger }
]

{ #category : 'instance creation' }
GRPCHTTP2Connection class >> endpoint: aGRPCEndpoint stream: aBinaryStream timeoutSeconds: anInteger [
	"For a stream of the user"

	| transport |
	transport := GRPCHTTP2StreamTransport on: aBinaryStream.
	^ (self on: transport limits: self newLimits)
		  expectInputOf: transport;
		  endpoint: aGRPCEndpoint timeoutSeconds: anInteger;
		  start;
		  yourself
]

{ #category : 'instance creation' }
GRPCHTTP2Connection class >> endpoint: aGRPCEndpoint transport: anH2Transport timeoutSeconds: anInteger [
	"Starts at once. The time is how long to wait for the server each time, in a call without a deadline."

	^ (self on: anH2Transport limits: self newLimits)
		  endpoint: aGRPCEndpoint timeoutSeconds: anInteger;
		  start;
		  yourself
]

{ #category : 'constants' }
GRPCHTTP2Connection class >> millisecondsToFinish [
	"How long the last frames of a call may take to leave"

	^ 500
]

{ #category : 'instance creation' }
GRPCHTTP2Connection class >> newLimits [
	"A server decides how often it wants to be asked whether it is there, and some close a connection that asks unbidden. So I send no PING, and stay open until somebody closes me."

	^ H2Limits new
		  keepAliveSeconds: nil;
		  idleSeconds: nil;
		  yourself
]

{ #category : 'calls' }
GRPCHTTP2Connection >> bodyOf: aStream request: aGRPCRequest [
	"A unary answer is one message in an envelope of five bytes. Answers nil when the server has reset the stream, for that leaves me usable."

	^ [ aStream readBodyOfAtMost: (aGRPCRequest maxResponseSize ifNotNil: [ :limit | limit + 5 ]) ]
		  on: H2StreamEnded
		  do: [ aStream isResetByServer ifFalse: [ aStream error signal ] ]
]

{ #category : 'ending' }
GRPCHTTP2Connection >> breakOff [
	"Closes at once, without a word to the server. It may not read, and nobody has time for it."

	isEnding ifTrue: [ ^ self ].
	self breakBecause: (H2StreamEnded code: H2ErrorCode noError text: 'This side has closed the connection').
	transport destroy
]

{ #category : 'ending' }
GRPCHTTP2Connection >> breakWith: aString [
	"A write fails as soon as the server has closed the connection. What it said before can still be here, so the process that reads gets a moment to find it."

	Processor activeProcess == writerProcess ifTrue: [
			changed
				when: [ isEnding ]
				do: [ ]
				within: self class millisecondsToFinish
				ifTimedOut: [ ] ].
	super breakWith: aString
]

{ #category : 'ending' }
GRPCHTTP2Connection >> checkFrame [
	"The network is slow or gone. The server has done nothing wrong."

	(self is: reader startedAt olderThan: limits transferSeconds) ifTrue: [ self breakWith: 'The rest of a frame does not come' ]
]

{ #category : 'ending' }
GRPCHTTP2Connection >> close [
	"The server still gets a last GOAWAY. My two processes go before the one that calls, so the socket is closed when I answer, unless the server does not read."

	self stop
]

{ #category : 'ending' }
GRPCHTTP2Connection >> closingOnFailureDuring: aBlock [
	"The handler of the caller runs before the stack unwinds, and can already ask whether I am usable. So an error closes me on its way there. A deadline and the end of the process signal no error, and close me when they unwind."

	^ [
		  aBlock
			  on: Error
			  do: [ :error |
					  self close.
					  error pass ] ] ifCurtailed: [ self breakOff ]
]

{ #category : 'streams' }
GRPCHTTP2Connection >> endStream: streamId because: aStreamError [
	"I have one call, so there is no other that could go on."

	self endWithCode: aStreamError code text: aStreamError messageText
]

{ #category : 'initialization' }
GRPCHTTP2Connection >> endpoint: aGRPCEndpoint timeoutSeconds: anInteger [

	endpoint := aGRPCEndpoint.
	defaultTimeoutSeconds := anInteger.
	self waitAtMost: anInteger
]

{ #category : 'calls' }
GRPCHTTP2Connection >> ensureUsable [
	"Says what has ended me, for that can happen between two calls or before the first one."

	goAwayFrame ifNotNil: [ self signal: 'The connection to {1} takes no new call, the server sent {2}' ].
	isEnding ifTrue: [ (self errorOf: nil) signal ].
	isDraining ifTrue: [ self signal: 'The connection to {1} is closed' ].
	self isIdle ifFalse: [ self signal: 'The connection to {1} runs a stream, and takes one call at a time' ]
]

{ #category : 'errors' }
GRPCHTTP2Connection >> errorOf: aStreamOrNil [
	"Why a call has no answer, not signalled yet. nil stands for a call that has no stream. What the server said in a GOAWAY says more than what happened then."

	| reason |
	reason := (aStreamOrNil isNil or: [ aStreamOrNil id isNil and: [ failure isNotNil ] ])
		          ifTrue: [ failure ]
		          ifFalse: [ aStreamOrNil failure ].
	goAwayFrame ifNotNil: [
			(aStreamOrNil isNil or: [ aStreamOrNil id isNil or: [ aStreamOrNil id > goAwayFrame lastStreamId ] ]) ifTrue: [
				^ self transportErrorSaying: 'The server at {1} did not take the call, it sent {2}' ].
			goAwayFrame code = H2ErrorCode noError ifFalse: [
				^ self transportErrorSaying: 'The server at {1} ended the connection with {2}' ] ].
	reason code = H2ErrorCode noError ifTrue: [ ^ self transportErrorSaying: 'The connection to {1} is closed' ].
	^ (self isFailureOfNetwork: reason)
		  ifTrue: [ self networkErrorSaying: reason messageText ]
		  ifFalse: [ self protocolErrorOf: reason ]
]

{ #category : 'calls' }
GRPCHTTP2Connection >> executeUnaryRequest: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [

	^ aGRPCRequest valueWithinDeadline: [
			  | stream body |
			  self ensureUsable.
			  self waitAtMost: (aGRPCRequest timeoutSecondsIfNone: [ defaultTimeoutSeconds ]).
			  self closingOnFailureDuring: [
					  self waitUntilEstablished.
					  stream := self newStreamOf: aGRPCRequest.
					  stream
						  sendHeaders: (self headersOf: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil)
						  message: aGRPCRequest framedPayload.
					  body := self bodyOf: stream request: aGRPCRequest ].
			  body ifNil: [ stream error signal ].
			  self responseOf: stream body: body request: aGRPCRequest ]
]

{ #category : 'initialization' }
GRPCHTTP2Connection >> expectInputOf: aGRPCHTTP2StreamTransport [

	aGRPCHTTP2StreamTransport expectsInput: [ self expectsInput ]
]

{ #category : 'testing' }
GRPCHTTP2Connection >> expectsInput [
	"Whether the server has something to say, for all that I had to write is written: its settings, or something about a call"

	^ lock critical: [ isWriterIdle and: [ isEstablished not or: [ streams anySatisfy: [ :each | each isOpened ] ] ] ]
]

{ #category : 'ending' }
GRPCHTTP2Connection >> finish [
	"Nobody needs what the server still sends after the last call, so the socket goes at once. Only an error waits a short time, so that the server hears it."

	(failure isNil or: [ failure code = H2ErrorCode noError ]) ifTrue: [ isPeerLeaving := true ].
	super finish
]

{ #category : 'ending' }
GRPCHTTP2Connection >> finishFrames [
	"After a cancel. When the server does not read, the next call could not leave either, and I close."

	| start |
	start := GRPCClock now.
	[ isWriterIdle or: [ isEnding ] ] whileFalse: [
			GRPCClock now - start > self class millisecondsToFinish ifTrue: [ ^ self breakOff ].
			5 milliSeconds wait ]
]

{ #category : 'errors' }
GRPCHTTP2Connection >> goAwayDescription [

	goAwayFrame ifNil: [ ^ '' ].
	^ String streamContents: [ :stream |
			  stream
				  nextPutAll: 'GOAWAY with ';
				  nextPutAll: (self class describeCode: goAwayFrame code).
			  goAwayFrame text ifNotEmpty: [ :text |
					  stream
						  nextPutAll: ' and the text "';
						  nextPutAll: text;
						  nextPut: $" ] ]
]

{ #category : 'calls' }
GRPCHTTP2Connection >> headersOf: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [

	^ GRPCHTTP2HeaderFields fromAssociations:
		  (aGRPCRequest headerFieldsForEndpoint: endpoint defaultMetadata: aGRPCMetadata userAgent: aStringOrNil)
]

{ #category : 'testing' }
GRPCHTTP2Connection >> isClosed [

	^ isEnding
]

{ #category : 'errors' }
GRPCHTTP2Connection >> isFailureOfNetwork: anH2StreamEnded [
	"The codes of a connection that is lost, and of a server that says nothing. The others name a rule that the server broke."

	^ {
		  H2ErrorCode cancel.
		  H2ErrorCode refusedStream.
		  H2ErrorCode settingsTimeout } includes: anH2StreamEnded code
]

{ #category : 'testing' }
GRPCHTTP2Connection >> isUsable [
	"Whether I take a new call"

	^ isDraining not and: [ self isIdle ]
]

{ #category : 'errors' }
GRPCHTTP2Connection >> networkErrorSaying: aString [

	goAwayFrame ifNotNil: [
		^ self transportErrorSaying: 'The server at {1} closed the connection before the response was complete, after it sent {2}' ].
	^ GRPCTransportError new
		  messageText: ('The connection to {1} failed: {2}' format: {
						   endpoint authority.
						   aString });
		  yourself
]

{ #category : 'calls' }
GRPCHTTP2Connection >> newStreamOf: aGRPCRequest [

	^ (GRPCHTTP2ClientStream on: self)
		  request: aGRPCRequest;
		  yourself
]

{ #category : 'calls' }
GRPCHTTP2Connection >> openStream: aGRPCRequest deadline: aGRPCDeadline defaultMetadata: aGRPCMetadata userAgent: aStringOrNil closeAtEnd: aBoolean [
	"The deadline has started already, with the search of the address when the transport opened me for this call."

	aGRPCRequest checkOpensStream.
	^ aGRPCRequest valueWithinDeadline: [
			  self ensureUsable.
			  self closingOnFailureDuring: [
					  | stream |
					  self
						  waitAtMost: (aGRPCRequest timeoutSecondsIfNone: [ defaultTimeoutSeconds ]);
						  waitUntilEstablished;
						  waitAtMost: defaultTimeoutSeconds.
					  stream := (self newStreamOf: aGRPCRequest)
						            timeout: nil;
						            deadline: aGRPCDeadline;
						            yourself.
					  stream sendHeaders: (self headersOf: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil) endStream: false.
					  aBoolean ifTrue: [ self drain ].
					  GRPCHTTP2StreamingCall on: stream request: aGRPCRequest deadline: aGRPCDeadline ] ]
]

{ #category : 'calls' }
GRPCHTTP2Connection >> openStream: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [
	"Answers a GRPCStreamingCall. I take no other call until it has ended."

	^ self
		  openStream: aGRPCRequest
		  deadline: (GRPCDeadline startNowFor: aGRPCRequest)
		  defaultMetadata: aGRPCMetadata
		  userAgent: aStringOrNil
		  closeAtEnd: false
]

{ #category : 'errors' }
GRPCHTTP2Connection >> protocolErrorOf: anH2StreamEnded [

	^ GRPCProtocolError new
		  messageText: ('The server at {1} broke a rule of HTTP/2: {2}. {3}' format: {
						   endpoint authority.
						   (self class describeCode: anH2StreamEnded code).
						   anH2StreamEnded messageText });
		  yourself
]

{ #category : 'receiving' }
GRPCHTTP2Connection >> receiveGoAway: aFrame [
	"The server takes no new stream. It still answers those up to the last one it names, unless it gives an error."

	goAwayFrame := aFrame.
	super receiveGoAway: aFrame.
	aFrame code = H2ErrorCode noError ifFalse: [
		self breakBecause: (H2StreamEnded code: aFrame code text: 'The server has ended the connection') ]
]

{ #category : 'calls' }
GRPCHTTP2Connection >> responseOf: aStream body: aByteArray request: aGRPCRequest [
	"The body of a call that failed is not read. It can be a message that was cut, and only the status says what happened."

	| response |
	response := aStream newResponse.
	response status isOk ifTrue: [ response messageFrames: (GRPCMessageFramer readFramesFromBytes: aByteArray) ].
	^ response
		  checkIsUnary;
		  decompressMessagesUpTo: aGRPCRequest maxDecompressedSize;
		  yourself
]

{ #category : 'errors' }
GRPCHTTP2Connection >> signal: aString [

	(self transportErrorSaying: aString) signal
]

{ #category : 'initialization' }
GRPCHTTP2Connection >> start [
	"My processes go before the one that calls, so that the server gets its answers."

	self startAt: (Processor activePriority + 1 min: Processor highIOPriority)
]

{ #category : 'errors' }
GRPCHTTP2Connection >> transportErrorSaying: aString [
	"In the text, {1} is the server and {2} is what its GOAWAY says."

	^ GRPCTransportError new
		  messageText: (aString format: {
						   endpoint authority.
						   self goAwayDescription });
		  yourself
]

{ #category : 'initialization' }
GRPCHTTP2Connection >> waitAtMost: seconds [
	"Each time that I wait for the server"

	limits
		handshakeSeconds: seconds;
		transferSeconds: seconds;
		stallSeconds: seconds
]

{ #category : 'calls' }
GRPCHTTP2Connection >> waitUntilEstablished [
	"Before the first call. A program that opens a stream learns at once when the server does not speak HTTP/2, or takes no connection. And a server that refuses the certificate of the client says so only after the handshake of TLS 1.3: it then gets no metadata."

	changed
		when: [ isEstablished or: [ isEnding ] ]
		do: [ ]
		within: nil
		ifTimedOut: [ ].
	isEnding ifTrue: [ (self errorOf: nil) signal ]
]
