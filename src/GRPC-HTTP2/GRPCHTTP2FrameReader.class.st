Class {
	#name : 'GRPCHTTP2FrameReader',
	#superclass : 'Object',
	#instVars : [
		'hpackDecoder',
		'remainingDataSize'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'reading' }
GRPCHTTP2FrameReader >> readClientConnectionPrefaceFrom: aReadStream [

	| expected actual |
	expected := GRPCHTTP2FrameWriter connectionPreface asByteArray.
	actual := aReadStream next: expected size.
	actual = expected ifFalse: [
		GRPCProtocolError signal: 'Invalid HTTP/2 client connection preface' ]
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readControlFrameType: type length: length flags: flags streamId: streamId from: aReadStream [

	type = 3 ifTrue: [
		length = 4 ifFalse: [ GRPCProtocolError signal: 'Invalid RST_STREAM frame length' ].
		^ GRPCHTTP2RstStreamFrame
			streamId: streamId
			errorCode: (self readUInt32From: aReadStream) ].
	type = 6 ifTrue: [
		length = 8 ifFalse: [ GRPCProtocolError signal: 'Invalid PING frame length' ].
		^ GRPCHTTP2PingFrame
			ack: ((flags bitAnd: 1) = 1)
			payload1: (self readUInt32From: aReadStream)
			payload2: (self readUInt32From: aReadStream) ].
	type = 7 ifTrue: [
		| lastStreamId errorCode debugData |
		length < 8 ifTrue: [ GRPCProtocolError signal: 'Invalid GOAWAY frame length' ].
		lastStreamId := (self readUInt32From: aReadStream) bitAnd: 16r7FFFFFFF.
		errorCode := self readUInt32From: aReadStream.
		debugData := aReadStream next: length - 8.
		^ GRPCHTTP2GoAwayFrame
			lastStreamId: lastStreamId
			errorCode: errorCode
			debugData: debugData ].
	type = 8 ifTrue: [
		length = 4 ifFalse: [ GRPCProtocolError signal: 'Invalid WINDOW_UPDATE frame length' ].
		^ GRPCHTTP2WindowUpdateFrame
			streamId: streamId
			increment: ((self readUInt32From: aReadStream) bitAnd: 16r7FFFFFFF) ].
	aReadStream skip: length.
	^ nil
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readDataFrameLength: length flags: flags streamId: streamId from: aReadStream [

	| payload |
	remainingDataSize ifNotNil: [
		length > remainingDataSize ifTrue: [ GRPCMessageTooLarge signal: 'gRPC response exceeds its maximum message size' ].
		remainingDataSize := remainingDataSize - length ].
	payload := aReadStream next: length.
	payload size = length ifFalse: [
		GRPCProtocolError signal: 'Truncated DATA frame payload' ].
	^ GRPCHTTP2DataFrame
		streamId: streamId
		payload: payload
		endStream: ((flags bitAnd: 1) = 1)
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readHeaderBlockLength: length flags: flags streamId: streamId from: aReadStream [

	| fragment allFragments currentFlags currentType currentLength currentStreamId |
	fragment := aReadStream next: length.
	fragment size = length ifFalse: [
		GRPCProtocolError signal: 'Truncated HEADERS frame payload' ].
	allFragments := ByteArray streamContents: [ :stream |
		stream nextPutAll: fragment ].
	currentFlags := flags.
	[ (currentFlags bitAnd: 4) = 4 ] whileFalse: [
		currentLength := self readMediumFrom: aReadStream.
		currentType := aReadStream next.
		currentFlags := aReadStream next.
		currentStreamId := (self readUInt32From: aReadStream) bitAnd: 16r7FFFFFFF.
		(currentType = 9 and: [ currentStreamId = streamId ]) ifFalse: [
			GRPCProtocolError signal: 'Expected CONTINUATION frame for HEADERS block' ].
		allFragments := ByteArray streamContents: [ :stream |
			stream
				nextPutAll: allFragments;
				nextPutAll: (aReadStream next: currentLength) ] ].
	^ GRPCHTTP2HeadersFrame
		streamId: streamId
		headers: (hpackDecoder decodeHeaderBlock: allFragments)
		endStream: ((flags bitAnd: 1) = 1)
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readHeadersFrameLength: length flags: flags streamId: streamId from: aReadStream [

	streamId = 0 ifTrue: [ GRPCProtocolError signal: 'HEADERS frames require non-zero stream ids' ].
	^ self
		readHeaderBlockLength: length
		flags: flags
		streamId: streamId
		from: aReadStream
]

{ #category : 'initialization' }
GRPCHTTP2FrameReader >> initialize [

	super initialize.
	hpackDecoder := GRPCHPACKDecoder new
]

{ #category : 'reading' }
GRPCHTTP2FrameReader >> readNextFrameFrom: aReadStream [

	| length type flags streamId |
	aReadStream atEnd ifTrue: [ ^ nil ].
	length := self readMediumFrom: aReadStream.
	type := aReadStream next.
	flags := aReadStream next.
	streamId := (self readUInt32From: aReadStream) bitAnd: 16r7FFFFFFF.
	type = 0 ifTrue: [
		^ self
			readDataFrameLength: length
			flags: flags
			streamId: streamId
			from: aReadStream ].
	type = 1 ifTrue: [
		^ self
			readHeadersFrameLength: length
			flags: flags
			streamId: streamId
			from: aReadStream ].
	type = 4 ifTrue: [
		^ self
			readSettingsFrameLength: length
			flags: flags
			streamId: streamId
			from: aReadStream ].
	^ self
		readControlFrameType: type
		length: length
		flags: flags
		streamId: streamId
		from: aReadStream
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readMediumFrom: aReadStream [

	| bytes |
	bytes := aReadStream next: 3.
	bytes size = 3 ifFalse: [
		GRPCProtocolError signal: 'Truncated HTTP/2 frame header' ].
	^ ((bytes first bitShift: 16)
		bitOr: (bytes second bitShift: 8))
		bitOr: bytes third
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readSettingsFrameLength: length flags: flags streamId: streamId from: aReadStream [

	| settings |
	streamId = 0 ifFalse: [
		GRPCProtocolError signal: 'SETTINGS frames require stream id 0' ].
	((flags bitAnd: 1) = 1) ifTrue: [
		length = 0 ifFalse: [ GRPCProtocolError signal: 'SETTINGS ack frames must be empty' ].
		^ GRPCHTTP2SettingsFrame acknowledgment ].
	(length \\ 6) = 0 ifFalse: [
		GRPCProtocolError signal: 'SETTINGS payload length must be a multiple of 6' ].
	settings := GRPCHTTP2Settings new.
	1 to: length // 6 do: [ :ignored |
		| id value |
		id := self readUInt16From: aReadStream.
		value := self readUInt32From: aReadStream.
		settings at: id put: value ].
	settings headerTableSize ifNotNil: [ :size |
		hpackDecoder headerTableSizeSetting: size ].
	^ GRPCHTTP2SettingsFrame settings: settings
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readUInt16From: aReadStream [

	| bytes |
	bytes := aReadStream next: 2.
	bytes size = 2 ifFalse: [
		GRPCProtocolError signal: 'Truncated HTTP/2 uint16 value' ].
	^ (bytes first bitShift: 8) bitOr: bytes second
]

{ #category : 'private' }
GRPCHTTP2FrameReader >> readUInt32From: aReadStream [

	| bytes |
	bytes := aReadStream next: 4.
	bytes size = 4 ifFalse: [
		GRPCProtocolError signal: 'Truncated HTTP/2 uint32 value' ].
	^ (((bytes first bitShift: 24)
		bitOr: (bytes second bitShift: 16))
		bitOr: (bytes third bitShift: 8))
		bitOr: bytes fourth
]

{ #category : 'accessing' }
GRPCHTTP2FrameReader >> maximumDataSize: anInteger [

	remainingDataSize := anInteger
]
