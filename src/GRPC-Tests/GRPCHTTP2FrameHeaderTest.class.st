"
I check the nine bytes that start a frame. GRPCHTTP2FrameCodecTest checks whole frames.
"
Class {
	#name : 'GRPCHTTP2FrameHeaderTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCHTTP2FrameHeaderTest >> testReadsItsBytes [
	"The first bit of the stream id is reserved, and does not belong to it."

	| header |
	header := GRPCHTTP2FrameHeader fromBytes: #[ 1 17 112 1 16r2C 16r80 0 1 1 ].
	self assert: header length equals: 70000.
	self assert: header type equals: GRPCHTTP2HeadersFrame type.
	self assert: header streamId equals: 257.
	self deny: header isEndStream.
	self assert: header isEndHeaders.
	self assert: header isPadded.
	self assert: header hasPriority
]

{ #category : 'tests' }
GRPCHTTP2FrameHeaderTest >> testWritesItsBytes [

	| header |
	header := GRPCHTTP2FrameHeader type: GRPCHTTP2HeadersFrame type streamId: 257 length: 70000.
	self assert: header asByteArray equals: #[ 1 17 112 1 0 0 0 1 1 ].
	header
		beEndHeaders;
		beEndStream.
	self assert: header asByteArray equals: #[ 1 17 112 1 5 0 0 1 1 ]
]
