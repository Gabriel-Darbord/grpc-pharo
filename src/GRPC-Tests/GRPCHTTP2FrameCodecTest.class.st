"
I check the frames that are written and read, those of a careless server among them.
"
Class {
	#name : 'GRPCHTTP2FrameCodecTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testRoundTripsDataFrame [

	| bytes frame reader writer |
	writer := GRPCHTTP2FrameWriter new.
	bytes := ByteArray streamContents: [ :stream |
		writer
			writeFrame:
			(GRPCHTTP2DataFrame streamId: 3 payload: 'hello' asByteArray endStream: true)
			on: stream ].
	reader := GRPCHTTP2FrameReader new.
	frame := reader readNextFrameFrom: bytes readStream.
	self assert: frame class equals: GRPCHTTP2DataFrame.
	self assert: frame streamId equals: 3.
	self assert: frame endStream.
	self assert: frame payload equals: 'hello' asByteArray
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testRoundTripsHeadersAcrossContinuationFrames [

	| bytes frame reader writer |
	writer := GRPCHTTP2FrameWriter new.
	writer maxFrameSize: 8.
	bytes := ByteArray streamContents: [ :stream |
		writer
			writeFrame:
			(GRPCHTTP2HeadersFrame
				streamId: 1
				headers: {
						':method' -> 'POST'.
						':path' -> '/opentelemetry.proto.collector.trace.v1.TraceService/Export'.
						'content-type' -> 'application/grpc+proto'.
						'te' -> 'trailers' }
				endStream: false)
			on: stream ].
	reader := GRPCHTTP2FrameReader new.
	frame := reader readNextFrameFrom: bytes readStream.
	self assert: frame class equals: GRPCHTTP2HeadersFrame.
	self assert: frame streamId equals: 1.
	self deny: frame endStream.
	self assert: frame headers first equals: ':method' -> 'POST'.
	self assert: (frame headers anySatisfy: [ :each |
		each = ('te' -> 'trailers') ])
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testRoundTripsSettingsFrame [

	| bytes frame reader settings writer |
	writer := GRPCHTTP2FrameWriter new.
	settings := GRPCHTTP2Settings new.
	settings
		at: 1 put: 0;
		at: 5 put: 16384.
	bytes := ByteArray streamContents: [ :stream |
		writer
			writeFrame: (GRPCHTTP2SettingsFrame settings: settings)
			on: stream ].
	reader := GRPCHTTP2FrameReader new.
	frame := reader readNextFrameFrom: bytes readStream.
	self assert: frame class equals: GRPCHTTP2SettingsFrame.
	self deny: frame acknowledgment.
	self assert: (frame settings at: 1 ifAbsent: [ nil ]) equals: 0.
	self assert: (frame settings at: 5 ifAbsent: [ nil ]) equals: 16384
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testWritesClientConnectionPreface [

	| bytes writer |
	writer := GRPCHTTP2FrameWriter new.
	bytes := ByteArray streamContents: [ :stream |
		writer writeClientConnectionPrefaceOn: stream ].
	self
		assert: bytes
		equals: 'PRI * HTTP/2.0', String crlf, String crlf, 'SM', String crlf, String crlf asByteArray
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testDataLimitAccumulatesAcrossFramesAndAllowsExactBoundary [

	| bytes reader stream |
	bytes := ByteArray streamContents: [ :output |
		GRPCHTTP2FrameWriter new
			writeFrame: (GRPCHTTP2DataFrame streamId: 1 payload: #[1 2] endStream: false) on: output;
			writeFrame: (GRPCHTTP2DataFrame streamId: 1 payload: #[3] endStream: true) on: output ].
	reader := GRPCHTTP2FrameReader new maximumDataSize: 3.
	stream := bytes readStream.
	self assert: (reader readNextFrameFrom: stream) payload equals: #[1 2].
	self assert: (reader readNextFrameFrom: stream) payload equals: #[3].
	reader maximumDataSize: 2.
	stream reset.
	reader readNextFrameFrom: stream.
	self should: [ reader readNextFrameFrom: stream ] raise: GRPCMessageTooLarge.
	self assert: stream position equals: 20
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testRejectsOversizedDataBeforeReadingPayload [

	| bytes reader stream |
	bytes := ByteArray streamContents: [ :output |
		GRPCHTTP2FrameWriter new writeFrame: (GRPCHTTP2DataFrame streamId: 1 payload: #[1 2 3] endStream: true) on: output ].
	reader := GRPCHTTP2FrameReader new maximumDataSize: 2.
	stream := bytes readStream.
	self should: [ reader readNextFrameFrom: stream ] raise: GRPCMessageTooLarge.
	self assert: stream position equals: 9
]

{ #category : 'helpers' }
GRPCHTTP2FrameCodecTest >> read: aByteArray [

	^ GRPCHTTP2FrameReader new readNextFrameFrom: aByteArray readStream
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testAnswersNilAtTheEnd [

	self assert: (self read: #[ ]) isNil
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
GRPCHTTP2FrameCodecTest >> testSaysWhenTheConnectionEndsInsideOfAFrame [

	{
		#[ 0 0 ].
		#[ 0 0 4 3 0 0 0 0 1 0 ].
		#[ 0 0 4 0 0 0 0 0 1 1 2 ] } do: [ :each | self should: [ self read: each ] raise: GRPCTransportError ]
]

{ #category : 'tests' }
GRPCHTTP2FrameCodecTest >> testSkipsFramesOfAnUnknownType [
	"PRIORITY, then a type that HTTP/2 does not have, then PING"

	| frame |
	frame := self read:
		         #[ 0 0 5 2 0 0 0 0 1 0 0 0 0 1 ] , #[ 0 0 2 16rEE 0 0 0 0 0 7 7 ] , #[ 0 0 8 6 0 0 0 0 0 0 0 0 1 0 0 0 2 ].
	self assert: frame class equals: GRPCHTTP2PingFrame.
	self assert: frame payload2 equals: 2
]
