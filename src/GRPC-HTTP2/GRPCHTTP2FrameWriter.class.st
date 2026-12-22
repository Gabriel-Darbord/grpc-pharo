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
	"What a client sends first on a connection (RFC 9113, 3.4)"

	^ 'PRI * HTTP/2.0{1}{1}SM{1}{1}' format: { String crlf }
]

{ #category : 'constants' }
GRPCHTTP2FrameWriter class >> defaultMaxFrameSize [

	^ 16384
]

{ #category : 'private' }
GRPCHTTP2FrameWriter >> checkLengthOf: aGRPCHTTP2FrameHeader [

	aGRPCHTTP2FrameHeader length > maxFrameSize ifTrue: [ GRPCProtocolError signal: 'HTTP/2 frame exceeds configured max frame size' ]
]

{ #category : 'accessing' }
GRPCHTTP2FrameWriter >> headerTableSizeSetting: anInteger [

	hpackEncoder headerTableSizeSetting: anInteger
]

{ #category : 'initialization' }
GRPCHTTP2FrameWriter >> initialize [

	super initialize.
	hpackEncoder := GRPCHPACKEncoder new.
	maxFrameSize := self class defaultMaxFrameSize
]

{ #category : 'accessing' }
GRPCHTTP2FrameWriter >> maxFrameSize [

	^ maxFrameSize
]

{ #category : 'accessing' }
GRPCHTTP2FrameWriter >> maxFrameSize: anInteger [

	maxFrameSize := anInteger
]

{ #category : 'private' }
GRPCHTTP2FrameWriter >> piecesOf: aByteArray do: aBlock [
	"Cuts the bytes into pieces that a frame can hold. The block takes a piece, and whether it is the last one. No bytes make one empty piece."

	| stream |
	stream := aByteArray readStream.
	[
		aBlock value: (stream next: maxFrameSize) value: stream atEnd.
		stream atEnd ] whileFalse
]

{ #category : 'private' }
GRPCHTTP2FrameWriter >> uInt32: anInteger [

	^ anInteger asByteArrayOfSize: 4
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeClientConnectionPrefaceOn: aWriteStream [

	aWriteStream nextPutAll: self class connectionPreface asByteArray
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeDataFrame: aGRPCHTTP2DataFrame on: aWriteStream [

	self piecesOf: aGRPCHTTP2DataFrame payload do: [ :piece :isLast |
		| header |
		header := GRPCHTTP2FrameHeader type: GRPCHTTP2DataFrame type streamId: aGRPCHTTP2DataFrame streamId length: piece size.
		(isLast and: [ aGRPCHTTP2DataFrame endStream ]) ifTrue: [ header beEndStream ].
		self writeHeader: header payload: piece on: aWriteStream ]
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeFrame: aGRPCHTTP2Frame on: aWriteStream [

	aGRPCHTTP2Frame writeOn: aWriteStream using: self
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeGoAwayFrame: aGRPCHTTP2GoAwayFrame on: aWriteStream [

	| payload |
	payload := (self uInt32: aGRPCHTTP2GoAwayFrame lastStreamId) , (self uInt32: aGRPCHTTP2GoAwayFrame errorCode)
	           , (aGRPCHTTP2GoAwayFrame debugData ifNil: [ #[  ] ]).
	self
		writeType: GRPCHTTP2GoAwayFrame type
		streamId: 0
		payload: payload
		on: aWriteStream
]

{ #category : 'private' }
GRPCHTTP2FrameWriter >> writeHeader: aGRPCHTTP2FrameHeader payload: aByteArray on: aWriteStream [

	self checkLengthOf: aGRPCHTTP2FrameHeader.
	aWriteStream
		nextPutAll: aGRPCHTTP2FrameHeader asByteArray;
		nextPutAll: aByteArray
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeHeadersFrame: aGRPCHTTP2HeadersFrame on: aWriteStream [
	"What does not fit in the frame goes in CONTINUATION frames. Only the first frame says whether the stream ends."

	| type |
	type := GRPCHTTP2HeadersFrame type.
	self piecesOf: (hpackEncoder encodeHeaderBlock: aGRPCHTTP2HeadersFrame headers) do: [ :piece :isLast |
		| header |
		header := GRPCHTTP2FrameHeader type: type streamId: aGRPCHTTP2HeadersFrame streamId length: piece size.
		(aGRPCHTTP2HeadersFrame endStream and: [ type = GRPCHTTP2HeadersFrame type ]) ifTrue: [ header beEndStream ].
		isLast ifTrue: [ header beEndHeaders ].
		self writeHeader: header payload: piece on: aWriteStream.
		type := GRPCHTTP2HeadersFrame continuationType ]
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writePingFrame: aGRPCHTTP2PingFrame on: aWriteStream [

	| header payload |
	payload := (self uInt32: aGRPCHTTP2PingFrame payload1) , (self uInt32: aGRPCHTTP2PingFrame payload2).
	header := GRPCHTTP2FrameHeader type: GRPCHTTP2PingFrame type streamId: 0 length: payload size.
	aGRPCHTTP2PingFrame acknowledgment ifTrue: [ header beAcknowledgment ].
	self writeHeader: header payload: payload on: aWriteStream
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeRstStreamFrame: aGRPCHTTP2RstStreamFrame on: aWriteStream [

	self
		writeType: GRPCHTTP2RstStreamFrame type
		streamId: aGRPCHTTP2RstStreamFrame streamId
		payload: (self uInt32: aGRPCHTTP2RstStreamFrame errorCode)
		on: aWriteStream
]

{ #category : 'private' }
GRPCHTTP2FrameWriter >> writeSettingsAcknowledgmentOn: aWriteStream [

	| header |
	header := GRPCHTTP2FrameHeader type: GRPCHTTP2SettingsFrame type streamId: 0 length: 0.
	header beAcknowledgment.
	self writeHeader: header payload: #[  ] on: aWriteStream
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeSettingsFrame: aGRPCHTTP2SettingsFrame on: aWriteStream [

	aGRPCHTTP2SettingsFrame acknowledgment ifTrue: [ ^ self writeSettingsAcknowledgmentOn: aWriteStream ].
	self
		writeType: GRPCHTTP2SettingsFrame type
		streamId: 0
		payload: (ByteArray streamContents: [ :stream |
			 aGRPCHTTP2SettingsFrame settings entriesDo: [ :id :value |
				 stream
					 nextPutAll: (id asByteArrayOfSize: 2);
					 nextPutAll: (self uInt32: value) ] ])
		on: aWriteStream
]

{ #category : 'private' }
GRPCHTTP2FrameWriter >> writeType: typeInteger streamId: streamInteger payload: aByteArray on: aWriteStream [
	"Writes a frame without any flag."

	self
		writeHeader: (GRPCHTTP2FrameHeader type: typeInteger streamId: streamInteger length: aByteArray size)
		payload: aByteArray
		on: aWriteStream
]

{ #category : 'writing' }
GRPCHTTP2FrameWriter >> writeWindowUpdateFrame: aGRPCHTTP2WindowUpdateFrame on: aWriteStream [

	self
		writeType: GRPCHTTP2WindowUpdateFrame type
		streamId: aGRPCHTTP2WindowUpdateFrame streamId
		payload: (self uInt32: aGRPCHTTP2WindowUpdateFrame increment)
		on: aWriteStream
]
