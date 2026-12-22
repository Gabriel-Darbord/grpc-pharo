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
GRPCHTTP2FrameReader >> checkIsConnectionFrame: aString streamId: streamId [

	streamId = 0 ifFalse: [ GRPCProtocolError signal: aString , ' frames require stream id 0' ]
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> checkIsStreamFrame: aString streamId: streamId [

	streamId = 0 ifTrue: [ GRPCProtocolError signal: aString , ' frames require non-zero stream ids' ]
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> checkSize: aByteArray is: anInteger of: aString [

	aByteArray size = anInteger ifFalse: [ GRPCProtocolError signal: 'Invalid ' , aString , ' frame length' ]
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> frameOfType: type flags: flags streamId: streamId length: length from: aReadStream [
	"Answers nil for a frame to skip: PRIORITY, or a type I do not know."

	| payload |
	type = 0 ifTrue: [ ^ self readDataFrameLength: length flags: flags streamId: streamId from: aReadStream ].
	payload := self readBytes: length from: aReadStream.
	type = 1 ifTrue: [ ^ self headersFrameWith: payload flags: flags streamId: streamId from: aReadStream ].
	type = 3 ifTrue: [ ^ self resetFrameWith: payload streamId: streamId ].
	type = 4 ifTrue: [ ^ self settingsFrameWith: payload flags: flags streamId: streamId ].
	type = 5 ifTrue: [ GRPCProtocolError signal: 'The server sent PUSH_PROMISE, which this client disabled' ].
	type = 6 ifTrue: [ ^ self pingFrameWith: payload flags: flags streamId: streamId ].
	type = 7 ifTrue: [ ^ self goAwayFrameWith: payload streamId: streamId ].
	type = 8 ifTrue: [ ^ self windowUpdateFrameWith: payload streamId: streamId ].
	type = 9 ifTrue: [ GRPCProtocolError signal: 'CONTINUATION frame without a HEADERS block' ].
	^ nil
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> goAwayFrameWith: payload streamId: streamId [

	self checkIsConnectionFrame: 'GOAWAY' streamId: streamId.
	payload size < 8 ifTrue: [ GRPCProtocolError signal: 'Invalid GOAWAY frame length' ].
	^ GRPCHTTP2GoAwayFrame
		  lastStreamId: ((self uInt32In: payload at: 1) bitAnd: 16r7FFFFFFF)
		  errorCode: (self uInt32In: payload at: 5)
		  debugData: (payload allButFirst: 8)
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> headersFrameWith: payload flags: flags streamId: streamId from: aReadStream [

	| block currentFlags |
	self checkIsStreamFrame: 'HEADERS' streamId: streamId.
	currentFlags := flags.
	block := ByteArray streamContents: [ :stream |
		         stream nextPutAll: (self headerFragmentIn: payload flags: flags).
		         [ currentFlags anyMask: 4 ] whileFalse: [
			         | header |
			         header := self readFrameHeaderFrom: aReadStream.
			         ((header at: 4) = 9 and: [ (self streamIdIn: header) = streamId ]) ifFalse: [
				         GRPCProtocolError signal: 'Expected CONTINUATION frame for HEADERS block' ].
			         currentFlags := header at: 5.
			         stream nextPutAll: (self readBytes: (self lengthIn: header) from: aReadStream) ] ].
	^ GRPCHTTP2HeadersFrame
		  streamId: streamId
		  headers: (hpackDecoder decodeHeaderBlock: block)
		  endStream: (flags anyMask: 1)
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> headerFragmentIn: payload flags: flags [
	"Without the padding and the priority that can surround it"

	| start stop |
	start := 1.
	stop := payload size.
	(flags anyMask: 8) ifTrue: [
		start := 2.
		stop := stop - (payload at: 1 ifAbsent: [ self signalInvalidPadding ]) ].
	(flags anyMask: 32) ifTrue: [ start := start + 5 ].
	start > (stop + 1) ifTrue: [ self signalInvalidPadding ].
	^ payload copyFrom: start to: stop
]

{ #category : 'initialization' }
GRPCHTTP2FrameReader >> initialize [

	super initialize.
	hpackDecoder := GRPCHPACKDecoder new.
	maxFrameSize := GRPCHTTP2FrameWriter defaultMaxFrameSize
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> lengthIn: header [

	| length |
	length := (((header at: 1) bitShift: 16) bitOr: ((header at: 2) bitShift: 8)) bitOr: (header at: 3).
	length > maxFrameSize ifTrue: [
		GRPCProtocolError signal: 'The peer sent a frame of ' , length printString , ' bytes, larger than allowed (FRAME_SIZE_ERROR)' ].
	^ length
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
GRPCHTTP2FrameReader >> pingFrameWith: payload flags: flags streamId: streamId [

	self checkIsConnectionFrame: 'PING' streamId: streamId.
	self checkSize: payload is: 8 of: 'PING'.
	^ GRPCHTTP2PingFrame
		  ack: (flags anyMask: 1)
		  payload1: (self uInt32In: payload at: 1)
		  payload2: (self uInt32In: payload at: 5)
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
	actual = expected ifFalse: [
		GRPCProtocolError signal: 'Invalid HTTP/2 client connection preface' ]
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readDataFrameLength: length flags: flags streamId: streamId from: aReadStream [

	| paddingSize paddingFieldSize payload |
	self checkIsStreamFrame: 'DATA' streamId: streamId.
	paddingSize := paddingFieldSize := 0.
	(flags anyMask: 8) ifTrue: [
		length = 0 ifTrue: [ self signalInvalidPadding ].
		paddingFieldSize := 1.
		paddingSize := (self readBytes: 1 from: aReadStream) first.
		paddingSize < length ifFalse: [ self signalInvalidPadding ] ].
	self spendDataSize: length - paddingFieldSize - paddingSize.
	payload := self readBytes: length - paddingFieldSize - paddingSize from: aReadStream.
	self readBytes: paddingSize from: aReadStream.
	^ (GRPCHTTP2DataFrame streamId: streamId payload: payload endStream: (flags anyMask: 1))
		  paddingSize: paddingFieldSize + paddingSize;
		  yourself
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readFrameHeaderFrom: aReadStream [

	^ self readBytes: 9 from: aReadStream
]

{ #category : 'reading' }
GRPCHTTP2FrameReader >> readNextFrameFrom: aReadStream [
	"Answers nil when the stream has ended."

	| firstByte frame |
	[
	firstByte := aReadStream next: 1.
	firstByte isEmpty ifTrue: [ ^ nil ].
	frame := self readFrameWithHeader: firstByte , (self readBytes: 8 from: aReadStream) from: aReadStream.
	frame isNil ] whileTrue.
	^ frame
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readFrameWithHeader: header from: aReadStream [

	^ self
		  frameOfType: (header at: 4)
		  flags: (header at: 5)
		  streamId: (self streamIdIn: header)
		  length: (self lengthIn: header)
		  from: aReadStream
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> resetFrameWith: payload streamId: streamId [

	self checkIsStreamFrame: 'RST_STREAM' streamId: streamId.
	self checkSize: payload is: 4 of: 'RST_STREAM'.
	^ GRPCHTTP2RstStreamFrame streamId: streamId errorCode: (self uInt32In: payload at: 1)
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> settingsFrameWith: payload flags: flags streamId: streamId [

	| settings |
	self checkIsConnectionFrame: 'SETTINGS' streamId: streamId.
	(flags anyMask: 1) ifTrue: [
		payload isEmpty ifFalse: [ GRPCProtocolError signal: 'SETTINGS ack frames must be empty' ].
		^ GRPCHTTP2SettingsFrame acknowledgment ].
	payload size \\ 6 = 0 ifFalse: [
		GRPCProtocolError signal: 'SETTINGS payload length must be a multiple of 6' ].
	settings := GRPCHTTP2Settings new.
	1 to: payload size by: 6 do: [ :index |
		settings
			at: (((payload at: index) bitShift: 8) bitOr: (payload at: index + 1))
			put: (self uInt32In: payload at: index + 2) ].
	^ GRPCHTTP2SettingsFrame settings: settings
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
GRPCHTTP2FrameReader >> spendDataSize: anInteger [

	remainingDataSize ifNil: [ ^ self ].
	anInteger > remainingDataSize ifTrue: [
		GRPCMessageTooLarge signal: 'gRPC response exceeds its maximum message size' ].
	remainingDataSize := remainingDataSize - anInteger
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> streamIdIn: header [

	^ (self uInt32In: header at: 6) bitAnd: 16r7FFFFFFF
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> uInt32In: aByteArray at: index [

	^ ((((aByteArray at: index) bitShift: 24)
		   bitOr: ((aByteArray at: index + 1) bitShift: 16))
		   bitOr: ((aByteArray at: index + 2) bitShift: 8))
		  bitOr: (aByteArray at: index + 3)
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> windowUpdateFrameWith: payload streamId: streamId [

	self checkSize: payload is: 4 of: 'WINDOW_UPDATE'.
	^ GRPCHTTP2WindowUpdateFrame
		  streamId: streamId
		  increment: ((self uInt32In: payload at: 1) bitAnd: 16r7FFFFFFF)
]
