"
I check the frames that are written and read, those of a careless server among them.
"
Class {
	#name : 'GRPCHTTP2FrameCodecTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCHTTP2FrameCodecTest >> bytesOf: frames [

	^ self bytesOf: frames writtenBy: GRPCHTTP2FrameWriter new
]

{ #category : 'helpers' }
GRPCHTTP2FrameCodecTest >> bytesOf: frames writtenBy: aGRPCHTTP2FrameWriter [

	^ ByteArray streamContents: [ :stream | frames do: [ :each | aGRPCHTTP2FrameWriter writeFrame: each on: stream ] ]
]

{ #category : 'helpers' }
GRPCHTTP2FrameCodecTest >> read: aByteArray [

	^ GRPCHTTP2FrameReader new readNextFrameFrom: aByteArray readStream
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testAnswersNilAtTheEnd [

	self assert: (self read: #[  ]) equals: nil
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testCountsNoBytesOfAnotherStreamForTheLimit [

	| reader stream |
	stream := (self bytesOf: {
			           (GRPCHTTP2DataFrame streamId: 1 payload: #[ 1 2 3 ] endStream: true).
			           (GRPCHTTP2DataFrame streamId: 3 payload: #[ 4 5 ] endStream: false).
			           (GRPCHTTP2DataFrame streamId: 3 payload: #[ 6 ] endStream: true) }) readStream.
	reader := GRPCHTTP2FrameReader new.
	reader maximumDataSize: 2 onStream: 3.
	self assert: (reader readNextFrameFrom: stream) payload equals: #[ 1 2 3 ].
	self assert: (reader readNextFrameFrom: stream) payload equals: #[ 4 5 ].
	self should: [ reader readNextFrameFrom: stream ] raise: GRPCMessageTooLarge
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testCountsTheBytesOfAllDataFramesForTheLimit [

	| reader stream |
	stream := (self bytesOf: {
			           (GRPCHTTP2DataFrame streamId: 1 payload: #[ 1 2 ] endStream: false).
			           (GRPCHTTP2DataFrame streamId: 1 payload: #[ 3 ] endStream: true) }) readStream.
	reader := GRPCHTTP2FrameReader new.
	reader maximumDataSize: 3 onStream: 1.
	self assert: (reader readNextFrameFrom: stream) payload equals: #[ 1 2 ].
	self assert: (reader readNextFrameFrom: stream) payload equals: #[ 3 ].
	reader maximumDataSize: 2 onStream: 1.
	stream reset.
	reader readNextFrameFrom: stream.
	self should: [ reader readNextFrameFrom: stream ] raise: GRPCMessageTooLarge
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testKeepsEachValueOfASetting [

	| settings values |
	settings := (self read: #[ 0 0 18 4 0 0 0 0 0 0 1 0 0 0 0 0 4 0 0 0 9 0 1 0 0 16 0 ]) settings.
	values := OrderedCollection new.
	settings entriesDo: [ :number :value | values add: number -> value ].
	self assert: values asArray equals: {
		(1 -> 0).
		(4 -> 9).
		(1 -> 4096) }.
	self assert: settings headerTableSize equals: 4096.
	settings at: 1 put: 5.
	self assert: settings size equals: 2
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testReadsPaddedData [
	"Two bytes of padding, and the byte that says so, count for flow control but are no content."

	| frame |
	frame := self read: #[ 0 0 5 0 9 0 0 0 1 2 104 105 0 0 ].
	self assert: frame payload equals: 'hi' asByteArray.
	self assert: frame endStream.
	self assert: frame flowControlledSize equals: 5
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testReadsPaddedHeadersWithPriority [

	| frame |
	frame := self read: #[ 0 0 9 1 44 0 0 0 1 2 0 0 0 0 16 16r88 0 0 ].
	self assert: frame headers equals: { (':status' -> '200') }
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testRefusesFrameLargerThanAllowed [

	self
		should: [ self read: #[ 0 64 1 0 0 0 0 0 1 ] ]
		raise: GRPCProtocolError
		whoseDescriptionIncludes: 'FRAME_SIZE_ERROR'
		description: 'The length comes before the payload, so nothing more is read'
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testRefusesFramesAServerMayNotSend [
	"PUSH_PROMISE, a CONTINUATION on its own, DATA on stream 0, SETTINGS on stream 1, and more padding than payload"

	{
		#[ 0 0 4 5 4 0 0 0 1 0 0 0 2 ].
		#[ 0 0 0 9 4 0 0 0 1 ].
		#[ 0 0 0 0 0 0 0 0 0 ].
		#[ 0 0 0 4 0 0 0 0 1 ].
		#[ 0 0 2 0 8 0 0 0 1 2 0 ].
		#[ 0 0 2 1 12 0 0 0 1 2 0 ] } do: [ :each | self should: [ self read: each ] raise: GRPCProtocolError ]
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testRefusesTheContinuationOfAnotherStream [
	"A HEADERS frame of stream 1 that has not ended, then a CONTINUATION that ends the headers"

	| headers |
	headers := #[ 0 0 1 1 0 0 0 0 1 16r88 ].
	self assert: (self read: headers , #[ 0 0 0 9 4 0 0 0 1 ]) headers equals: { (':status' -> '200') }.
	self should: [ self read: headers , #[ 0 0 0 9 4 0 0 0 3 ] ] raise: GRPCProtocolError
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testRejectsOversizedDataBeforeReadingPayload [

	| reader stream |
	stream := (self bytesOf: { (GRPCHTTP2DataFrame streamId: 1 payload: #[ 1 2 3 ] endStream: true) }) readStream.
	reader := GRPCHTTP2FrameReader new.
	reader maximumDataSize: 2 onStream: 1.
	self should: [ reader readNextFrameFrom: stream ] raise: GRPCMessageTooLarge.
	self assert: stream upToEnd equals: #[ 1 2 3 ]
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testRoundTripsDataFrame [

	| frame |
	frame := self read: (self bytesOf: { (GRPCHTTP2DataFrame streamId: 3 payload: 'hello' asByteArray endStream: true) }).
	self assert: frame class equals: GRPCHTTP2DataFrame.
	self assert: frame streamId equals: 3.
	self assert: frame endStream.
	self assert: frame payload equals: 'hello' asByteArray
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testRoundTripsHeadersAcrossContinuationFrames [

	| bytes frame headers writer |
	headers := {
		           (':method' -> 'POST').
		           (':path' -> '/opentelemetry.proto.collector.trace.v1.TraceService/Export').
		           ('content-type' -> 'application/grpc+proto').
		           ('te' -> 'trailers') }.
	writer := GRPCHTTP2FrameWriter new.
	writer maxFrameSize: 8.
	bytes := self bytesOf: { (GRPCHTTP2HeadersFrame streamId: 1 headers: headers endStream: false) } writtenBy: writer.
	self assert: (bytes first: 9) equals: #[ 0 0 8 1 0 0 0 0 1 ].
	self assert: (bytes copyFrom: 18 to: 26) equals: #[ 0 0 8 9 0 0 0 0 1 ].
	frame := self read: bytes.
	self assert: frame class equals: GRPCHTTP2HeadersFrame.
	self assert: frame streamId equals: 1.
	self deny: frame endStream.
	self assert: frame headers equals: headers
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testRoundTripsSettingsFrame [

	| frame settings |
	settings := GRPCHTTP2Settings new.
	settings
		at: 1 put: 0;
		at: 5 put: 16384.
	frame := self read: (self bytesOf: { (GRPCHTTP2SettingsFrame settings: settings) }).
	self assert: frame class equals: GRPCHTTP2SettingsFrame.
	self deny: frame acknowledgment.
	self assert: frame settings size equals: 2.
	self assert: (frame settings at: 1 ifAbsent: [ nil ]) equals: 0.
	self assert: (frame settings at: 5 ifAbsent: [ nil ]) equals: 16384
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testSaysWhenTheConnectionEndsInsideOfAFrame [

	{
		#[ 0 0 ].
		#[ 0 0 4 3 0 0 0 0 1 0 ].
		#[ 0 0 4 0 0 0 0 0 1 1 2 ] } do: [ :each | self should: [ self read: each ] raise: GRPCTransportError ]
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testSkipsFramesOfAnUnknownType [
	"PRIORITY, then a type nobody knows. Each one is read alone, with the whole of its payload."

	| ping reader stream |
	ping := #[ 0 0 8 6 0 0 0 0 0 0 0 0 1 0 0 0 2 ].
	stream := (#[ 0 0 5 2 0 0 0 0 1 0 0 0 0 1 ] , #[ 0 0 2 16rEE 0 0 0 0 0 7 7 ] , ping) readStream.
	reader := GRPCHTTP2FrameReader new.
	self assert: (reader readNextFrameFrom: stream) class equals: GRPCHTTP2SkippedFrame.
	self assert: (reader readNextFrameFrom: stream) class equals: GRPCHTTP2SkippedFrame.
	self assert: stream upToEnd equals: ping
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testWritesClientConnectionPreface [
	"The bytes are those of RFC 9113, 3.4."

	self
		assert: (ByteArray streamContents: [ :stream | GRPCHTTP2FrameWriter new writeClientConnectionPrefaceOn: stream ])
		equals: (ByteArray readHexFrom: '505249202a20485454502f322e300d0a0d0a534d0d0a0d0a')
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testWritesDataLargerThanAFrameInSeveral [
	"Only the last one ends the stream. DATA without content is one empty frame."

	| writer |
	writer := GRPCHTTP2FrameWriter new.
	writer maxFrameSize: 2.
	self
		assert: (self bytesOf: { (GRPCHTTP2DataFrame streamId: 1 payload: #[ 7 8 9 ] endStream: true) } writtenBy: writer)
		equals: #[ 0 0 2 0 0 0 0 0 1 7 8 ] , #[ 0 0 1 0 1 0 0 0 1 9 ].
	self
		assert: (self bytesOf: { (GRPCHTTP2DataFrame streamId: 1 payload: #[  ] endStream: true) } writtenBy: writer)
		equals: #[ 0 0 0 0 1 0 0 0 1 ]
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testWritesTheFramesOfAConnection [

	self
		assert: (self bytesOf: { (GRPCHTTP2GoAwayFrame lastStreamId: 3 errorCode: 11 debugData: 'hi' asByteArray) })
		equals: #[ 0 0 10 7 0 0 0 0 0 0 0 0 3 0 0 0 11 104 105 ].
	self
		assert: (self bytesOf: { (GRPCHTTP2PingFrame ack: true payload1: 1 payload2: 2) })
		equals: #[ 0 0 8 6 1 0 0 0 0 0 0 0 1 0 0 0 2 ].
	self assert: (self bytesOf: { GRPCHTTP2SettingsFrame acknowledgment }) equals: #[ 0 0 0 4 1 0 0 0 0 ].
	self
		assert: (self bytesOf: { (GRPCHTTP2WindowUpdateFrame streamId: 0 increment: 70000) })
		equals: #[ 0 0 4 8 0 0 0 0 0 0 1 17 112 ].
	self assert: (self bytesOf: { (GRPCHTTP2RstStreamFrame streamId: 5 errorCode: 8) }) equals: #[ 0 0 4 3 0 0 0 0 5 0 0 0 8 ]
]
