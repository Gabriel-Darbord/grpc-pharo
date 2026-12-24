"
I check which error the server finds in each frame that breaks a rule of RFC 9113.
"
Class {
	#name : 'GRPCHTTP2ServerFrameReaderTest',
	#superclass : 'TestCase',
	#instVars : [
		'reader'
	],
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'helpers' }
GRPCHTTP2ServerFrameReaderTest >> assert: aByteArray endsConnectionWith: codeInteger [

	| error |
	error := [
		         self read: aByteArray.
		         nil ]
		         on: GRPCHTTP2ConnectionError
		         do: [ :signalled | signalled ].
	self assert: error isNotNil description: 'No error was signalled'.
	self assert: error code equals: codeInteger
]

{ #category : 'helpers' }
GRPCHTTP2ServerFrameReaderTest >> assert: aByteArray resetsStream: streamInteger with: codeInteger [

	| error |
	error := [
		         self read: aByteArray.
		         nil ]
		         on: GRPCHTTP2StreamError
		         do: [ :signalled | signalled ].
	self assert: error isNotNil description: 'No error was signalled'.
	self assert: error code equals: codeInteger.
	self assert: error streamId equals: streamInteger
]

{ #category : 'helpers' }
GRPCHTTP2ServerFrameReaderTest >> blockOf: associations [

	^ GRPCHPACKEncoder new encodeHeaderBlock: associations
]

{ #category : 'helpers' }
GRPCHTTP2ServerFrameReaderTest >> frame: typeInteger flags: flagsInteger streamId: streamInteger payload: aByteArray [

	^ GRPCHTTP2RawClient
		  bytesOfType: typeInteger
		  flags: flagsInteger
		  streamId: streamInteger
		  payload: aByteArray
]

{ #category : 'helpers' }
GRPCHTTP2ServerFrameReaderTest >> read: aByteArray [

	^ reader readNextFrameFrom: aByteArray readStream
]

{ #category : 'running' }
GRPCHTTP2ServerFrameReaderTest >> setUp [

	super setUp.
	reader := GRPCHTTP2ServerFrameReader new.
	reader maximumHeaderListSize: 1000
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testContinuationAlone [

	self
		assert: (self
				 frame: 9
				 flags: 4
				 streamId: 1
				 payload: #[  ])
		endsConnectionWith: 1
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testDataOnConnection [

	self
		assert: (self
				 frame: 0
				 flags: 0
				 streamId: 0
				 payload: #[ 1 ])
		endsConnectionWith: 1
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testFrameLargerThanAllowed [

	self
		assert: (self
				 frame: 0
				 flags: 0
				 streamId: 1
				 payload: (ByteArray new: 16385))
		endsConnectionWith: 6
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testGoAway [

	self
		assert: (self
				 frame: 7
				 flags: 0
				 streamId: 1
				 payload: (ByteArray new: 8))
		endsConnectionWith: 1.
	self
		assert: (self
				 frame: 7
				 flags: 0
				 streamId: 0
				 payload: (ByteArray new: 7))
		endsConnectionWith: 6
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testHeadersInParts [

	| block frame |
	block := self blockOf: {
			         ('first' -> 'one').
			         ('second' -> 'two') }.
	frame := self read: (self
			          frame: 1
			          flags: 1
			          streamId: 1
			          payload: (block first: 4)) , (self
			          frame: 9
			          flags: 0
			          streamId: 1
			          payload: #[  ]) , (self
			          frame: 9
			          flags: 4
			          streamId: 1
			          payload: (block allButFirst: 4)).
	self assert: frame headers equals: {
			('first' -> 'one').
			('second' -> 'two') }.
	self assert: frame endStream
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testHeadersInterruptedByAnotherFrame [

	self
		assert: (self
				 frame: 1
				 flags: 0
				 streamId: 1
				 payload: #[  ]) , (self
				 frame: 6
				 flags: 0
				 streamId: 0
				 payload: (ByteArray new: 8))
		endsConnectionWith: 1
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testHeadersInterruptedByAnotherStream [

	self
		assert: (self
				 frame: 1
				 flags: 0
				 streamId: 1
				 payload: #[  ]) , (self
				 frame: 9
				 flags: 4
				 streamId: 3
				 payload: #[  ])
		endsConnectionWith: 1
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testHeadersOnConnection [

	self
		assert: (self
				 frame: 1
				 flags: 4
				 streamId: 0
				 payload: (self blockOf: { ('a' -> 'b') }))
		endsConnectionWith: 1
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testHeadersThatCannotBeDecoded [
	"An index far past the tables"

	self
		assert: (self
				 frame: 1
				 flags: 4
				 streamId: 1
				 payload: #[ 255 255 1 ])
		endsConnectionWith: 9
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testHeadersThatDependOnThemselves [
	"The headers are decoded all the same, for the table of the connection."

	self
		assert: (self
				 frame: 1
				 flags: 16r24
				 streamId: 3
				 payload: #[ 0 0 0 3 10 ] , (self blockOf: { ('a' -> 'b') }))
		resetsStream: 3
		with: 1
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testHeadersTooLargeAreNotKept [

	| frame |
	frame := self read: (self
			          frame: 1
			          flags: 5
			          streamId: 1
			          payload: (self blockOf: { ('large' -> (String new: 2000 withAll: $a)) })).
	self assert: frame class equals: GRPCHTTP2OversizedHeadersFrame.
	self assertEmpty: frame headers.
	frame := self read: (self
			          frame: 1
			          flags: 5
			          streamId: 3
			          payload: (self blockOf: { ('small' -> 'a') })).
	self assert: frame headers equals: { ('small' -> 'a') }
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testHeadersWithoutEnd [
	"Empty frames cost the client nine bytes each, and would never end (CVE-2024-27316)."

	| bytes |
	bytes := ByteArray streamContents: [ :output |
			         output nextPutAll: (self
					          frame: 1
					          flags: 0
					          streamId: 1
					          payload: #[  ]).
			         300 timesRepeat: [
					         output nextPutAll: (self
							          frame: 9
							          flags: 0
							          streamId: 1
							          payload: #[  ]) ] ].
	self assert: bytes endsConnectionWith: 11
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testPaddingLargerThanFrame [

	self
		assert: (self
				 frame: 0
				 flags: 8
				 streamId: 1
				 payload: #[ 5 1 2 ])
		endsConnectionWith: 1
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testPing [

	self
		assert: (self
				 frame: 6
				 flags: 0
				 streamId: 1
				 payload: (ByteArray new: 8))
		endsConnectionWith: 1.
	self
		assert: (self
				 frame: 6
				 flags: 0
				 streamId: 0
				 payload: (ByteArray new: 7))
		endsConnectionWith: 6
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testPreface [

	reader readClientConnectionPrefaceFrom: GRPCHTTP2FrameWriter connectionPreface asByteArray readStream.
	self should: [ reader readClientConnectionPrefaceFrom: 'GET / HTTP/1.1' asByteArray readStream ] raise: GRPCHTTP2ConnectionError
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testPriority [

	self
		assert: (self read: (self
					  frame: 2
					  flags: 0
					  streamId: 1
					  payload: #[ 0 0 0 0 10 ])) class
		equals: GRPCHTTP2SkippedFrame.
	self
		assert: (self
				 frame: 2
				 flags: 0
				 streamId: 0
				 payload: #[ 0 0 0 0 10 ])
		endsConnectionWith: 1.
	self
		assert: (self
				 frame: 2
				 flags: 0
				 streamId: 1
				 payload: #[ 0 0 0 0 ])
		resetsStream: 1
		with: 6.
	self
		assert: (self
				 frame: 2
				 flags: 0
				 streamId: 1
				 payload: #[ 0 0 0 1 10 ])
		resetsStream: 1
		with: 1
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testPushPromise [

	self
		assert: (self
				 frame: 5
				 flags: 4
				 streamId: 1
				 payload: #[ 0 0 0 2 ])
		endsConnectionWith: 1
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testReset [

	self
		assert: (self
				 frame: 3
				 flags: 0
				 streamId: 0
				 payload: #[ 0 0 0 0 ])
		endsConnectionWith: 1.
	self
		assert: (self
				 frame: 3
				 flags: 0
				 streamId: 1
				 payload: #[ 0 0 0 ])
		endsConnectionWith: 6
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testSettings [

	self
		assert: (self
				 frame: 4
				 flags: 0
				 streamId: 1
				 payload: #[  ])
		endsConnectionWith: 1.
	self
		assert: (self
				 frame: 4
				 flags: 0
				 streamId: 0
				 payload: #[ 0 1 0 ])
		endsConnectionWith: 6.
	self
		assert: (self
				 frame: 4
				 flags: 1
				 streamId: 0
				 payload: #[ 0 1 0 0 0 0 ])
		endsConnectionWith: 6
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testSmallBlockOfLargeHeaders [
	"One header in the table, and then one byte for each time it is repeated"

	| frame large |
	large := self blockOf: { ('large' -> (String new: 400 withAll: $a)) }.
	self
		deny: (self read: (self
					  frame: 1
					  flags: 5
					  streamId: 1
					  payload: large)) class
		equals: GRPCHTTP2OversizedHeadersFrame.
	frame := self read: (self
			          frame: 1
			          flags: 5
			          streamId: 3
			          payload: (ByteArray new: 500 withAll: 16rBE)).
	self assert: frame class equals: GRPCHTTP2OversizedHeadersFrame
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testUnknownFrame [
	"RFC 9113, 4.1: ignored"

	self
		assert: (self read: (self
					  frame: 200
					  flags: 255
					  streamId: 1
					  payload: #[ 1 2 3 ])) class
		equals: GRPCHTTP2SkippedFrame
]

{ #category : 'tests' }
GRPCHTTP2ServerFrameReaderTest >> testWindowUpdate [

	self
		assert: (self
				 frame: 8
				 flags: 0
				 streamId: 1
				 payload: #[ 0 0 1 ])
		endsConnectionWith: 6
]
