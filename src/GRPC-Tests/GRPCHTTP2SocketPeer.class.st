"
I am an HTTP/2 server on a real socket of this machine, and I do nothing by myself. A test tells me what to send and when to read, so it decides who waits for whom.

	peer := GRPCHTTP2SocketPeer new.
	connection := peer connect.
	call := connection openStream: request defaultMetadata: GRPCMetadata new userAgent: nil.
	peer
		sendHeaders;
		sendMessage: #[ 1 2 3 ].
	call receive.
	peer nextMessage.
	peer close

I count both windows in both directions, as the frames go by. A client that sends more than I allowed fails the test. So does a wait of mine that lasts too long.

What the test and I cannot do in turns, I do in a process of my own, see inBackground:.
"
Class {
	#name : 'GRPCHTTP2SocketPeer',
	#superclass : 'Object',
	#instVars : [
		'listener',
		'stream',
		'socket',
		'accepting',
		'frames',
		'assembler',
		'received',
		'lastMessage',
		'initialWindowSize',
		'requestCredit',
		'responseCredit',
		'isStarted',
		'isRequestEnded',
		'lastStreamId',
		'helpers',
		'errors',
		'codec',
		'windowSize'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'connecting' }
GRPCHTTP2SocketPeer >> accept [
	"Waits for the next client in the background, and sends it my settings."

	self inBackground: [
		self acceptWith: [ self send: (GRPCHTTP2TestFrames settings: { 4 -> initialWindowSize }) ] ]
]

{ #category : 'connecting' }
GRPCHTTP2SocketPeer >> acceptInSilence [
	"The client then waits for my settings."

	self inBackground: [ self acceptWith: [ ] ]
]

{ #category : 'connecting' }
GRPCHTTP2SocketPeer >> acceptWith: aBlock [

	socket := listener waitForAcceptFor: 5.
	stream := self newStream.
	aBlock value.
	accepting signal
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> answerUnaryCall [
	"Echoes the message."

	| message |
	self waitForNextCall.
	message := self nextMessage.
	self
		sendHeaders;
		sendMessage: message;
		sendOk
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> changeInitialWindowSizeTo: anInteger [

	self waitForCall.
	requestCredit at: lastStreamId put: (requestCredit at: lastStreamId) + anInteger - initialWindowSize.
	initialWindowSize := anInteger.
	self send: (GRPCHTTP2TestFrames settings: { 4 -> anInteger })
]

{ #category : 'connecting' }
GRPCHTTP2SocketPeer >> close [
	"Then fails the test when something went wrong in the background."

	helpers do: [ :each | each terminate ].
	socket ifNotNil: [ socket destroy ].
	listener destroy.
	errors do: [ :each | TestResult failure signal: 'The peer failed: ' , each description ]
]

{ #category : 'connecting' }
GRPCHTTP2SocketPeer >> connect [
	"Answers a new connection to me."

	self forgetClient.
	self accept.
	^ self transport connectTo: self endpoint
]

{ #category : 'connecting' }
GRPCHTTP2SocketPeer >> disconnect [
	"The client loses its connection. I first read what it has sent, for the system can throw away what is on its way to a client that sent me something I never read."

	self readFor: 50.
	socket closeAndDestroy
]

{ #category : 'connecting' }
GRPCHTTP2SocketPeer >> endpoint [

	^ GRPCEndpoint scheme: 'http' host: '127.0.0.1' port: listener localPort
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> envelopeOf: aByteArray [

	^ GRPCMessageFramer frameMessage: aByteArray compressed: false
]

{ #category : 'initialization' }
GRPCHTTP2SocketPeer >> forgetClient [
	"Ready for a new one"

	socket ifNotNil: [ socket destroy ].
	accepting := Semaphore new.
	codec := GRPCHTTP2TestFrames new.
	frames := OrderedCollection new.
	received := H2ByteQueue new.
	assembler := GRPCMessageAssembler maximumSize: nil.
	isRequestEnded := false.
	isStarted := false.
	lastStreamId := 0.
	windowSize := 65535.
	requestCredit := Dictionary with: 0 -> 65535.
	responseCredit := Dictionary with: 0 -> 65535
]

{ #category : 'accessing' }
GRPCHTTP2SocketPeer >> framesOf: aClass [
	"What I have read of one type"

	^ frames select: [ :each | each class = aClass ]
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> grant: anInteger [
	"Room for the client, on the stream and on the connection"

	self
		grant: anInteger onStream: 0;
		grant: anInteger onStream: lastStreamId
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> grant: anInteger onStream: streamId [

	requestCredit at: streamId put: (requestCredit at: streamId) + anInteger.
	self send: (H2WindowUpdateFrame streamId: streamId increment: anInteger)
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> gzipEnvelopeOf: aByteArray [

	^ GRPCMessageFramer
		  frameMessage: (ByteArray streamContents: [ :output |
					   (GZipWriteStream on: output)
						   nextPutAll: aByteArray;
						   close ])
		  compressed: true
]

{ #category : 'connecting' }
GRPCHTTP2SocketPeer >> inBackground: aBlock [
	"An error of the block is an error of the test, see close."

	| process |
	process := [
		           [ aBlock value ]
			           on: Error , TestResult failure
			           do: [ :error | errors add: error freeze ] ] newProcess.
	process
		name: 'the peer';
		priority: Processor activePriority + 1.
	helpers add: process.
	process resume
]

{ #category : 'initialization' }
GRPCHTTP2SocketPeer >> initialWindowSize: anInteger [
	"What a client may send on a stream before I say more. It learns it when it connects."

	initialWindowSize := anInteger
]

{ #category : 'initialization' }
GRPCHTTP2SocketPeer >> initialize [

	super initialize.
	listener := self newListener.
	initialWindowSize := 65535.
	helpers := OrderedCollection new.
	errors := OrderedCollection new.
	self forgetClient
]

{ #category : 'testing' }
GRPCHTTP2SocketPeer >> isRequestEnded [

	^ isRequestEnded
]

{ #category : 'testing' }
GRPCHTTP2SocketPeer >> lastMessageIsCompressed [

	^ lastMessage isCompressed
]

{ #category : 'accessing' }
GRPCHTTP2SocketPeer >> lastStreamId [

	^ lastStreamId
]

{ #category : 'private' }
GRPCHTTP2SocketPeer >> newListener [

	^ GRPCHTTP2TestListener newOnLoopback
]

{ #category : 'private' }
GRPCHTTP2SocketPeer >> newStream [
	"To the client that is on the socket"

	^ (ZdcSocketStream on: socket)
		  timeout: 5;
		  yourself
]

{ #category : 'reading' }
GRPCHTTP2SocketPeer >> nextFrameOf: aClass [

	| frame |
	[ (frame := self readFrame) class = aClass ] whileFalse.
	^ frame
]

{ #category : 'reading' }
GRPCHTTP2SocketPeer >> nextMessage [
	"Waits for the next message of the client."

	self readUntil: [
			received isEmpty ifFalse: [ assembler takeFrom: received ].
			assembler isComplete ].
	^ (lastMessage := assembler removeFrame) payload
]

{ #category : 'reading' }
GRPCHTTP2SocketPeer >> readFor: milliseconds [
	"Whatever comes in this time, for a test that expects nothing more"

	| start |
	self waitForClient.
	start := Time millisecondClockValue.
	[ (Time millisecondsSince: start) < milliseconds ] whileTrue: [
			stream isDataAvailable
				ifTrue: [ self readFrame ]
				ifFalse: [ (Delay forMilliseconds: 5) wait ] ]
]

{ #category : 'reading' }
GRPCHTTP2SocketPeer >> readFrame [
	"Waits for the client. It must not leave before the test is over."

	| frame |
	frame := self readFrameOrNil.
	frame ifNil: [ TestResult failure signal: 'The client has closed the connection' ].
	frames add: frame.
	frame receivedBy: self.
	^ frame
]

{ #category : 'reading' }
GRPCHTTP2SocketPeer >> readFrameOrNil [
	"Answers nil when the client has left."

	self waitForClient.
	^ [
		  isStarted ifFalse: [
				  isStarted := true.
				  codec skipPrefaceFrom: stream ].
		  codec nextFrom: stream ]
		  on: ConnectionClosed
		  do: [ nil ]
]

{ #category : 'reading' }
GRPCHTTP2SocketPeer >> readUntil: aBlock [

	| start |
	start := Time millisecondClockValue.
	[ aBlock value ] whileFalse: [
			(Time millisecondsSince: start) > 10000 ifTrue: [ TestResult failure signal: 'The client keeps the peer waiting' ].
			self readFrame ]
]

{ #category : 'receiving' }
GRPCHTTP2SocketPeer >> receiveData: anH2DataFrame [

	| bytes |
	bytes := anH2DataFrame bytes.
	#( 0 ) , { anH2DataFrame streamId } do: [ :id |
			requestCredit at: id put: (requestCredit at: id) - bytes size.
			(bytes isNotEmpty and: [ (requestCredit at: id) < 0 ]) ifTrue: [
				TestResult failure signal: 'The client sends more than its window allows' ] ].
	received nextPutAll: bytes startingAt: 1 count: bytes size.
	isRequestEnded := anH2DataFrame isEndOfStream
]

{ #category : 'receiving' }
GRPCHTTP2SocketPeer >> receiveGoAway: anH2GoAwayFrame [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2SocketPeer >> receiveHeaders: anH2HeadersFrame [

	lastStreamId := anH2HeadersFrame streamId.
	requestCredit at: lastStreamId put: initialWindowSize.
	responseCredit at: lastStreamId put: windowSize.
	received := H2ByteQueue new.
	assembler := GRPCMessageAssembler maximumSize: nil.
	isRequestEnded := anH2HeadersFrame isEndOfStream
]

{ #category : 'receiving' }
GRPCHTTP2SocketPeer >> receivePing: anH2PingFrame [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2SocketPeer >> receivePingAcknowledgment: anH2PingFrame [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2SocketPeer >> receiveReset: anH2ResetFrame [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2SocketPeer >> receiveSettings: anH2SettingsFrame [
	"They come before the first call, so no open stream changes its window."

	windowSize := (Dictionary newFrom: anH2SettingsFrame entries) at: 4 ifAbsent: [ 65535 ]
]

{ #category : 'receiving' }
GRPCHTTP2SocketPeer >> receiveSettingsAcknowledgment [
	"A test finds it with framesOf:."

	
]

{ #category : 'receiving' }
GRPCHTTP2SocketPeer >> receiveWindowUpdate: anH2WindowUpdateFrame [
	"The client makes the window of the connection larger before the first call."

	| id |
	id := anH2WindowUpdateFrame streamId.
	responseCredit at: id put: (responseCredit at: id) + anH2WindowUpdateFrame increment.
	(responseCredit at: id) > (id = 0
		 ifTrue: [ H2Limits new connectionWindow ]
		 ifFalse: [ windowSize ]) ifTrue: [ TestResult failure signal: 'The client gives back more than it was sent' ]
]

{ #category : 'accessing' }
GRPCHTTP2SocketPeer >> receivedSize [
	"How many bytes of the request are here that no message has taken"

	^ received size
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> reset: anInteger [

	self waitForCall.
	self send: (H2ResetFrame streamId: lastStreamId code: anInteger)
]

{ #category : 'accessing' }
GRPCHTTP2SocketPeer >> responseCredit [
	"How much I may send now on the stream of the last call"

	^ (responseCredit at: 0) min: (responseCredit at: lastStreamId)
]

{ #category : 'accessing' }
GRPCHTTP2SocketPeer >> responseCreditOfConnection [

	^ responseCredit at: 0
]

{ #category : 'accessing' }
GRPCHTTP2SocketPeer >> responseCreditOfStream [
	"nil before a call"

	^ responseCredit at: lastStreamId
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> send: anH2Frame [

	self sendBytes: (codec bytesOf: anH2Frame)
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> sendBytes: aByteArray [

	stream
		nextPutAll: aByteArray;
		flush
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> sendData: aByteArray [
	"In one frame. Waits for credit first."

	self takeCredit: aByteArray size.
	self send: (H2DataFrame streamId: lastStreamId bytes: aByteArray endStream: false)
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> sendData: aByteArray pausingFor: aBlock [
	"In one frame, of which the client has only half while the block runs"

	| bytes |
	self takeCredit: aByteArray size.
	bytes := codec bytesOf: (H2DataFrame streamId: lastStreamId bytes: aByteArray endStream: false).
	self sendBytes: (bytes first: bytes size // 2).
	aBlock value.
	self sendBytes: (bytes allButFirst: bytes size // 2)
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> sendHeaders [

	self sendHeaders: {  }
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> sendHeaders: associations [
	"The start of an answer, with these fields besides"

	self
		sendHeaders: {
				(':status' -> '200').
				('content-type' -> 'application/grpc') } , associations
		endStream: false
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> sendHeaders: associations endStream: aBoolean [

	self waitForCall.
	self send: (GRPCHTTP2TestFrames headers: associations streamId: lastStreamId endStream: aBoolean)
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> sendMessage: aByteArray [

	self sendData: (self envelopeOf: aByteArray)
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> sendOk [

	self sendTrailers: { ('grpc-status' -> '0') }
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> sendPadding: anInteger [
	"A frame of DATA with nothing but that many bytes of padding. Its size is one byte more."

	self waitForCall.
	self readUntil: [ self responseCredit > anInteger ].
	#( 0 ) , { lastStreamId } do: [ :id | responseCredit at: id put: (responseCredit at: id) - anInteger - 1 ].
	self sendBytes: (ByteArray streamContents: [ :output |
				 output
					 nextNumber: 3 put: anInteger + 1;
					 nextPut: H2DataFrame typeCode;
					 nextPut: 8;
					 nextNumber: 4 put: lastStreamId;
					 nextPut: anInteger;
					 nextPutAll: (ByteArray new: anInteger) ])
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> sendTrailers: associations [

	self sendHeaders: associations endStream: true
]

{ #category : 'sending' }
GRPCHTTP2SocketPeer >> takeCredit: anInteger [
	"Waits until the client allows that many bytes on the stream of the last call."

	self waitForCall.
	self readUntil: [ self responseCredit >= anInteger ].
	#( 0 ) , { lastStreamId } do: [ :id | responseCredit at: id put: (responseCredit at: id) - anInteger ]
]

{ #category : 'accessing' }
GRPCHTTP2SocketPeer >> transport [
	"A new one, for a client of mine"

	^ GRPCHTTP2Transport new
]

{ #category : 'reading' }
GRPCHTTP2SocketPeer >> waitForCall [
	"Reads the headers of a call, unless one is here."

	self readUntil: [ lastStreamId > 0 ]
]

{ #category : 'connecting' }
GRPCHTTP2SocketPeer >> waitForClient [

	(accepting waitTimeoutSeconds: 5) ifTrue: [ TestResult failure signal: 'No client connects' ].
	accepting signal
]

{ #category : 'reading' }
GRPCHTTP2SocketPeer >> waitForEndOfRequest [

	self readUntil: [ isRequestEnded ]
]

{ #category : 'reading' }
GRPCHTTP2SocketPeer >> waitForNextCall [

	| previous |
	previous := lastStreamId.
	self readUntil: [ lastStreamId > previous ]
]

{ #category : 'reading' }
GRPCHTTP2SocketPeer >> waitUntilDisconnected [
	"Reads what the client still sent before it left."

	[ [ self readFrameOrNil isNotNil ] whileTrue ]
		on: NetworkError
		do: [ :error | error return ]
]
