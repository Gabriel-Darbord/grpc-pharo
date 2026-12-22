"
I write HTTP/2 frames on a binary stream, and encode their headers. One of me serves one connection, since the headers refer to those before them.

	writer := GRPCHTTP2FrameWriter new.
	bytes := ByteArray streamContents: [ :stream |
		         writer
			         writeClientConnectionPrefaceOn: stream;
			         writeFrame: GRPCHTTP2SettingsFrame acknowledgment on: stream ]
"
Class {
	#name : 'GRPCHTTP2FrameWriter',
	#superclass : 'Object',
	#instVars : [
		'hpackEncoder',
		'maxFrameSize'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'constants' }
GRPCHTTP2FrameWriter class >> connectionPreface [

	^ 'PRI * HTTP/2.0', String crlf, String crlf, 'SM', String crlf, String crlf
]

{ #category : 'constants' }
GRPCHTTP2FrameWriter class >> defaultMaxFrameSize [

	^ 16384
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeClientConnectionPrefaceOn: aWriteStream [

	aWriteStream nextPutAll: self class connectionPreface asByteArray
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeDataFrame: aGRPCHTTP2DataFrame on: aWriteStream [

	| payload offset remaining |
	payload := aGRPCHTTP2DataFrame payload.
	offset := 1.
	remaining := payload size.
	remaining = 0 ifTrue: [
		self
			writeFrameHeaderLength: 0
			type: 0
			flags: (aGRPCHTTP2DataFrame endStream ifTrue: [ 1 ] ifFalse: [ 0 ])
			streamId: aGRPCHTTP2DataFrame streamId
			on: aWriteStream.
		^ self ].
	[ remaining > 0 ] whileTrue: [
		| chunkSize chunkFlags |
		chunkSize := self maxFrameSize min: remaining.
		chunkFlags := remaining = chunkSize
			ifTrue: [ aGRPCHTTP2DataFrame endStream ifTrue: [ 1 ] ifFalse: [ 0 ] ]
			ifFalse: [ 0 ].
		self
			writeFrameHeaderLength: chunkSize
			type: 0
			flags: chunkFlags
			streamId: aGRPCHTTP2DataFrame streamId
			on: aWriteStream.
		aWriteStream
			nextPutAll:
			(payload copyFrom: offset to: offset + chunkSize - 1).
		offset := offset + chunkSize.
		remaining := remaining - chunkSize ]
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeFrame: aGRPCHTTP2Frame on: aWriteStream [

	aGRPCHTTP2Frame writeOn: aWriteStream using: self
]

{ #category : 'private' }
GRPCHTTP2FrameWriter >> writeFrameHeaderLength: length type: typeInteger flags: flagsInteger streamId: streamIdInteger on: aWriteStream [

	length > self maxFrameSize ifTrue: [
		GRPCProtocolError signal: 'HTTP/2 frame exceeds configured max frame size' ].
	self writeMedium: length on: aWriteStream.
	aWriteStream
		nextPut: typeInteger;
		nextPut: flagsInteger.
	self writeUInt32: (streamIdInteger bitAnd: 16r7FFFFFFF) on: aWriteStream
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeGoAwayFrame: aGRPCHTTP2GoAwayFrame on: aWriteStream [

	| debugData |
	debugData := aGRPCHTTP2GoAwayFrame debugData ifNil: [ #[ ] ].
	self
		writeFrameHeaderLength: 8 + debugData size
		type: 7
		flags: 0
		streamId: 0
		on: aWriteStream.
	self writeUInt32: (aGRPCHTTP2GoAwayFrame lastStreamId bitAnd: 16r7FFFFFFF) on: aWriteStream.
	self writeUInt32: aGRPCHTTP2GoAwayFrame errorCode on: aWriteStream.
	aWriteStream nextPutAll: debugData
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeHeadersFrame: aGRPCHTTP2HeadersFrame on: aWriteStream [

	| encodedHeaders firstChunkLength flags remaining offset |
	encodedHeaders := hpackEncoder encodeHeaderBlock: aGRPCHTTP2HeadersFrame headers.
	firstChunkLength := self maxFrameSize min: encodedHeaders size.
	flags := encodedHeaders size = firstChunkLength ifTrue: [ 4 ] ifFalse: [ 0 ].
	aGRPCHTTP2HeadersFrame endStream ifTrue: [ flags := flags bitOr: 1 ].
	self
		writeFrameHeaderLength: firstChunkLength
		type: 1
		flags: flags
		streamId: aGRPCHTTP2HeadersFrame streamId
		on: aWriteStream.
	aWriteStream nextPutAll: (encodedHeaders first: firstChunkLength).
	offset := firstChunkLength + 1.
	remaining := encodedHeaders size - firstChunkLength.
	[ remaining > 0 ] whileTrue: [
		| chunkSize continuationFlags |
		chunkSize := self maxFrameSize min: remaining.
		continuationFlags := remaining = chunkSize ifTrue: [ 4 ] ifFalse: [ 0 ].
		self
			writeFrameHeaderLength: chunkSize
			type: 9
			flags: continuationFlags
			streamId: aGRPCHTTP2HeadersFrame streamId
			on: aWriteStream.
		aWriteStream
			nextPutAll:
			(encodedHeaders copyFrom: offset to: offset + chunkSize - 1).
		offset := offset + chunkSize.
		remaining := remaining - chunkSize ]
]

{ #category : 'initialization' }
GRPCHTTP2FrameWriter >> initialize [

	super initialize.
	hpackEncoder := GRPCHPACKEncoder new.
	maxFrameSize := self class defaultMaxFrameSize
]

{ #category : 'accessing' }
GRPCHTTP2FrameWriter >> headerTableSizeSetting: anInteger [

	hpackEncoder headerTableSizeSetting: anInteger
]

{ #category : 'accessing' }
GRPCHTTP2FrameWriter >> maxFrameSize [

	^ maxFrameSize
]

{ #category : 'accessing' }
GRPCHTTP2FrameWriter >> maxFrameSize: anInteger [

	maxFrameSize := anInteger
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeMedium: anInteger on: aWriteStream [

	aWriteStream
		nextPut: ((anInteger bitShift: -16) bitAnd: 16rFF);
		nextPut: ((anInteger bitShift: -8) bitAnd: 16rFF);
		nextPut: (anInteger bitAnd: 16rFF)
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writePingFrame: aGRPCHTTP2PingFrame on: aWriteStream [

	self
		writeFrameHeaderLength: 8
		type: 6
		flags: (aGRPCHTTP2PingFrame acknowledgment ifTrue: [ 1 ] ifFalse: [ 0 ])
		streamId: 0
		on: aWriteStream.
	self writeUInt32: aGRPCHTTP2PingFrame payload1 on: aWriteStream.
	self writeUInt32: aGRPCHTTP2PingFrame payload2 on: aWriteStream
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeRstStreamFrame: aGRPCHTTP2RstStreamFrame on: aWriteStream [

	self
		writeFrameHeaderLength: 4
		type: 3
		flags: 0
		streamId: aGRPCHTTP2RstStreamFrame streamId
		on: aWriteStream.
	self writeUInt32: aGRPCHTTP2RstStreamFrame errorCode on: aWriteStream
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeSettingsFrame: aGRPCHTTP2SettingsFrame on: aWriteStream [

	aGRPCHTTP2SettingsFrame acknowledgment
		ifTrue: [
			self writeFrameHeaderLength: 0 type: 4 flags: 1 streamId: 0 on: aWriteStream.
			^ self ].
	self
		writeFrameHeaderLength: aGRPCHTTP2SettingsFrame settings size * 6
		type: 4
		flags: 0
		streamId: 0
		on: aWriteStream.
	aGRPCHTTP2SettingsFrame settings entriesDo: [ :id :value |
		self writeUInt16: id on: aWriteStream.
		self writeUInt32: value on: aWriteStream ]
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeUInt16: anInteger on: aWriteStream [

	aWriteStream
		nextPut: ((anInteger bitShift: -8) bitAnd: 16rFF);
		nextPut: (anInteger bitAnd: 16rFF)
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeUInt32: anInteger on: aWriteStream [

	24 to: 0 by: -8 do: [ :shift |
		aWriteStream nextPut: ((anInteger bitShift: shift negated) bitAnd: 16rFF) ]
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeWindowUpdateFrame: aGRPCHTTP2WindowUpdateFrame on: aWriteStream [

	self
		writeFrameHeaderLength: 4
		type: 8
		flags: 0
		streamId: aGRPCHTTP2WindowUpdateFrame streamId
		on: aWriteStream.
	self writeUInt32: (aGRPCHTTP2WindowUpdateFrame increment bitAnd: 16r7FFFFFFF) on: aWriteStream
]
