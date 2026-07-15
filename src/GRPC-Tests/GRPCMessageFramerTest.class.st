Class {
	#name : 'GRPCMessageFramerTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCMessageFramerTest >> testFramesRoundTripMultipleMessages [

	| bytes frames |
	bytes := ByteArray streamContents: [ :stream |
		stream
			nextPutAll: (GRPCMessageFramer frameMessage: 'one' asByteArray compressed: false);
			nextPutAll: (GRPCMessageFramer frameMessage: 'two' asByteArray compressed: true) ].
	frames := GRPCMessageFramer readFramesFromBytes: bytes.
	self assert: frames size equals: 2.
	self deny: frames first isCompressed.
	self assert: frames first payload equals: 'one' asByteArray.
	self assert: frames second isCompressed.
	self assert: frames second payload equals: 'two' asByteArray
]

{ #category : 'tests' }
GRPCMessageFramerTest >> testRejectsTruncatedPayload [

	| bytes |
	bytes := GRPCMessageFramer frameMessage: 'hello' asByteArray compressed: false.
	self
		should: [ GRPCMessageFramer readFramesFromBytes: bytes allButLast ]
		raise: GRPCProtocolError
]
