"
I read HTTP/2 frames from a binary stream, and decode their headers.

I skip the frames of a type I do not know, as RFC 9113 asks. I refuse those a server may not send to this client. I answer nil when the stream ended between two frames.

	reader := GRPCHTTP2FrameReader new.
	reader maximumDataSize: 1024 * 1024.
	frame := reader readNextFrameFrom: socketStream

The limit on DATA holds for all frames read after it is set, and is checked before a payload is read.
"
Class {
	#name : 'GRPCHTTP2FrameReader',
	#superclass : 'Object',
	#instVars : [
		'hpackDecoder',
		'remainingDataSize',
		'maxFrameSize'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'private' }
GRPCHTTP2FrameReader >> checkIsForConnection: aGRPCHTTP2FrameHeader named: aString [

	aGRPCHTTP2FrameHeader streamId = 0 ifFalse: [ GRPCProtocolError signal: aString , ' frames require stream id 0' ]
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> checkIsForStream: aGRPCHTTP2FrameHeader named: aString [

	aGRPCHTTP2FrameHeader streamId = 0 ifTrue: [ GRPCProtocolError signal: aString , ' frames require non-zero stream ids' ]
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> checkLengthOf: aGRPCHTTP2FrameHeader is: anInteger named: aString [

	aGRPCHTTP2FrameHeader length = anInteger ifFalse: [ GRPCProtocolError signal: ('Invalid {1} frame length' format: { aString }) ]
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> headerFragmentIn: aByteArray of: aGRPCHTTP2FrameHeader [
	"Without the padding and the priority that can surround it"

	| start stop |
	start := 1.
	stop := aByteArray size.
	aGRPCHTTP2FrameHeader isPadded ifTrue: [
		start := 2.
		stop := stop - (aByteArray at: 1 ifAbsent: [ self signalInvalidPadding ]) ].
	aGRPCHTTP2FrameHeader hasPriority ifTrue: [ start := start + 5 ].
	start > (stop + 1) ifTrue: [ self signalInvalidPadding ].
	^ aByteArray copyFrom: start to: stop
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> headerIn: aByteArray [

	| header |
	header := GRPCHTTP2FrameHeader fromBytes: aByteArray.
	header length > maxFrameSize ifTrue: [
		GRPCProtocolError signal:
			('The peer sent a frame of {1} bytes, larger than allowed (FRAME_SIZE_ERROR)' format: { header length }) ].
	^ header
]

{ #category : 'initialization' }
GRPCHTTP2FrameReader >> initialize [

	super initialize.
	hpackDecoder := GRPCHPACKDecoder new.
	maxFrameSize := GRPCHTTP2FrameWriter defaultMaxFrameSize
]

{ #category : 'accessing' }
GRPCHTTP2FrameReader >> maxFrameSize: anInteger [
	"The largest frame to read. A peer may send larger ones than the default only when it is told so in SETTINGS."

	maxFrameSize := anInteger
]

{ #category : 'accessing' }
GRPCHTTP2FrameReader >> maximumDataSize: anIntegerOrNil [
	"How many bytes of DATA may follow, in all frames together. nil sets no limit."

	remainingDataSize := anIntegerOrNil
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readBytes: anInteger from: aReadStream [
	"A socket must not be asked for nothing: the VM takes the zero bytes it gets for the end of the connection."

	| bytes |
	anInteger = 0 ifTrue: [ ^ #[  ] ].
	bytes := aReadStream next: anInteger.
	bytes size = anInteger ifFalse: [ self signalCutFrame ].
	^ bytes
]

{ #category : 'reading' }
GRPCHTTP2FrameReader >> readClientConnectionPrefaceFrom: aReadStream [

	| expected actual |
	expected := GRPCHTTP2FrameWriter connectionPreface asByteArray.
	actual := aReadStream next: expected size.
	actual = expected ifFalse: [ GRPCProtocolError signal: 'Invalid HTTP/2 client connection preface' ]
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readContinuationHeaderOf: aGRPCHTTP2FrameHeader from: aReadStream [
	"No other frame may come before the end of a block of headers."

	| header |
	header := self headerIn: (self readBytes: GRPCHTTP2FrameHeader byteCount from: aReadStream).
	(header type = GRPCHTTP2HeadersFrame continuationType and: [ header streamId = aGRPCHTTP2FrameHeader streamId ]) ifFalse: [
		GRPCProtocolError signal: 'Expected CONTINUATION frame for HEADERS block' ].
	^ header
]

{ #category : 'reading - frames' }
GRPCHTTP2FrameReader >> readDataFrame: aGRPCHTTP2FrameHeader from: aReadStream [

	| paddingSize payload payloadSize |
	self checkIsForStream: aGRPCHTTP2FrameHeader named: 'DATA'.
	paddingSize := self readPaddingSizeOf: aGRPCHTTP2FrameHeader from: aReadStream.
	payloadSize := aGRPCHTTP2FrameHeader length - paddingSize.
	self spendDataSize: payloadSize.
	payload := self readBytes: payloadSize from: aReadStream.
	self readBytes: (paddingSize - 1 max: 0) from: aReadStream.
	^ (GRPCHTTP2DataFrame streamId: aGRPCHTTP2FrameHeader streamId payload: payload endStream: aGRPCHTTP2FrameHeader isEndStream)
		  paddingSize: paddingSize;
		  yourself
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readFrame: aGRPCHTTP2FrameHeader from: aReadStream [
	"Answers nil for a frame that is skipped."

	^ (GRPCHTTP2Frame classForType: aGRPCHTTP2FrameHeader type)
		  ifNil: [
			  self skipFrame: aGRPCHTTP2FrameHeader from: aReadStream.
			  nil ]
		  ifNotNil: [ :frameClass | frameClass read: aGRPCHTTP2FrameHeader from: aReadStream using: self ]
]

{ #category : 'reading - frames' }
GRPCHTTP2FrameReader >> readGoAwayFrame: aGRPCHTTP2FrameHeader from: aReadStream [

	| payload |
	self checkIsForConnection: aGRPCHTTP2FrameHeader named: 'GOAWAY'.
	aGRPCHTTP2FrameHeader length < 8 ifTrue: [ GRPCProtocolError signal: 'Invalid GOAWAY frame length' ].
	payload := self readPayloadOf: aGRPCHTTP2FrameHeader from: aReadStream.
	^ GRPCHTTP2GoAwayFrame
		  lastStreamId: ((payload unsignedLongAt: 1 bigEndian: true) bitAnd: 16r7FFFFFFF)
		  errorCode: (payload unsignedLongAt: 5 bigEndian: true)
		  debugData: (payload allButFirst: 8)
]

{ #category : 'reading - frames' }
GRPCHTTP2FrameReader >> readHeadersFrame: aGRPCHTTP2FrameHeader from: aReadStream [

	| block |
	self checkIsForStream: aGRPCHTTP2FrameHeader named: 'HEADERS'.
	block := ByteArray streamContents: [ :output |
		         | header |
		         header := aGRPCHTTP2FrameHeader.
		         output nextPutAll: (self headerFragmentIn: (self readPayloadOf: header from: aReadStream) of: header).
		         [ header isEndHeaders ] whileFalse: [
			         header := self readContinuationHeaderOf: aGRPCHTTP2FrameHeader from: aReadStream.
			         output nextPutAll: (self readPayloadOf: header from: aReadStream) ] ].
	^ GRPCHTTP2HeadersFrame
		  streamId: aGRPCHTTP2FrameHeader streamId
		  headers: (hpackDecoder decodeHeaderBlock: block)
		  endStream: aGRPCHTTP2FrameHeader isEndStream
]

{ #category : 'reading' }
GRPCHTTP2FrameReader >> readNextFrameFrom: aReadStream [
	"Answers nil when the stream has ended."

	| firstByte frame header |
	[
		firstByte := aReadStream next: 1.
		firstByte isEmpty ifTrue: [ ^ nil ].
		header := self headerIn: firstByte , (self readBytes: GRPCHTTP2FrameHeader byteCount - 1 from: aReadStream).
		frame := self readFrame: header from: aReadStream.
		frame isNil ] whileTrue.
	^ frame
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readPaddingSizeOf: aGRPCHTTP2FrameHeader from: aReadStream [
	"Answers how many bytes of a DATA frame are padding, with the byte that says so, which is read here."

	| size |
	aGRPCHTTP2FrameHeader isPadded ifFalse: [ ^ 0 ].
	aGRPCHTTP2FrameHeader length = 0 ifTrue: [ self signalInvalidPadding ].
	size := (self readBytes: 1 from: aReadStream) first + 1.
	size > aGRPCHTTP2FrameHeader length ifTrue: [ self signalInvalidPadding ].
	^ size
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readPayloadOf: aGRPCHTTP2FrameHeader from: aReadStream [

	^ self readBytes: aGRPCHTTP2FrameHeader length from: aReadStream
]

{ #category : 'reading - frames' }
GRPCHTTP2FrameReader >> readPingFrame: aGRPCHTTP2FrameHeader from: aReadStream [

	| payload |
	self
		checkIsForConnection: aGRPCHTTP2FrameHeader named: 'PING';
		checkLengthOf: aGRPCHTTP2FrameHeader is: 8 named: 'PING'.
	payload := self readPayloadOf: aGRPCHTTP2FrameHeader from: aReadStream.
	^ GRPCHTTP2PingFrame
		  ack: aGRPCHTTP2FrameHeader isAcknowledgment
		  payload1: (payload unsignedLongAt: 1 bigEndian: true)
		  payload2: (payload unsignedLongAt: 5 bigEndian: true)
]

{ #category : 'reading - frames' }
GRPCHTTP2FrameReader >> readRstStreamFrame: aGRPCHTTP2FrameHeader from: aReadStream [

	| payload |
	self
		checkIsForStream: aGRPCHTTP2FrameHeader named: 'RST_STREAM';
		checkLengthOf: aGRPCHTTP2FrameHeader is: 4 named: 'RST_STREAM'.
	payload := self readPayloadOf: aGRPCHTTP2FrameHeader from: aReadStream.
	^ GRPCHTTP2RstStreamFrame streamId: aGRPCHTTP2FrameHeader streamId errorCode: (payload unsignedLongAt: 1 bigEndian: true)
]

{ #category : 'reading - frames' }
GRPCHTTP2FrameReader >> readSettingsFrame: aGRPCHTTP2FrameHeader from: aReadStream [

	| payload settings |
	self checkIsForConnection: aGRPCHTTP2FrameHeader named: 'SETTINGS'.
	aGRPCHTTP2FrameHeader isAcknowledgment ifTrue: [
		aGRPCHTTP2FrameHeader length = 0 ifFalse: [ GRPCProtocolError signal: 'SETTINGS ack frames must be empty' ].
		^ GRPCHTTP2SettingsFrame acknowledgment ].
	aGRPCHTTP2FrameHeader length \\ 6 = 0 ifFalse: [ GRPCProtocolError signal: 'SETTINGS payload length must be a multiple of 6' ].
	payload := self readPayloadOf: aGRPCHTTP2FrameHeader from: aReadStream.
	settings := GRPCHTTP2Settings new.
	(1 to: payload size by: 6) do: [ :index |
		settings at: (payload unsignedShortAt: index bigEndian: true) put: (payload unsignedLongAt: index + 2 bigEndian: true) ].
	^ GRPCHTTP2SettingsFrame settings: settings
]

{ #category : 'reading - frames' }
GRPCHTTP2FrameReader >> readWindowUpdateFrame: aGRPCHTTP2FrameHeader from: aReadStream [

	| payload |
	self checkLengthOf: aGRPCHTTP2FrameHeader is: 4 named: 'WINDOW_UPDATE'.
	payload := self readPayloadOf: aGRPCHTTP2FrameHeader from: aReadStream.
	^ GRPCHTTP2WindowUpdateFrame
		  streamId: aGRPCHTTP2FrameHeader streamId
		  increment: ((payload unsignedLongAt: 1 bigEndian: true) bitAnd: 16r7FFFFFFF)
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> signalCutFrame [

	GRPCTransportError signal: 'The connection was closed in the middle of a frame'
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> signalInvalidPadding [

	GRPCProtocolError signal: 'The server sent a frame with more padding than its length'
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> skipFrame: aGRPCHTTP2FrameHeader from: aReadStream [
	"PRIORITY has no use here, and a type nobody knows is no error. PUSH_PROMISE has the number 5."

	aGRPCHTTP2FrameHeader type = 5 ifTrue: [ GRPCProtocolError signal: 'The server sent PUSH_PROMISE, which this client disabled' ].
	aGRPCHTTP2FrameHeader type = GRPCHTTP2HeadersFrame continuationType ifTrue: [
		GRPCProtocolError signal: 'CONTINUATION frame without a HEADERS block' ].
	self readPayloadOf: aGRPCHTTP2FrameHeader from: aReadStream
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> spendDataSize: anInteger [

	remainingDataSize ifNil: [ ^ self ].
	anInteger > remainingDataSize ifTrue: [ GRPCMessageTooLarge signal: 'gRPC response exceeds its maximum message size' ].
	remainingDataSize := remainingDataSize - anInteger
]
