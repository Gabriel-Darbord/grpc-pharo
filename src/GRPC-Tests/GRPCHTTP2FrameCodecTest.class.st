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
