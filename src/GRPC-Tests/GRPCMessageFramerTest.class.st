"
I check the five bytes that gRPC puts before each message.
"
Class {
	#name : 'GRPCMessageFramerTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCMessageFramerTest >> testFramesRoundTripMultipleMessages [

	| frames |
	frames := GRPCMessageFramer readFramesFromBytes: (GRPCMessageFramer frameMessage: 'one' asByteArray compressed: false)
		          , (GRPCMessageFramer frameMessage: 'two' asByteArray compressed: true).
	self assert: (frames collect: [ :each | each payload -> each isCompressed ]) equals: {
		('one' asByteArray -> false).
		('two' asByteArray -> true) }
]

{ #category : 'tests' }
GRPCMessageFramerTest >> testRejectsABrokenEnvelope [

	| bytes |
	bytes := GRPCMessageFramer frameMessage: 'hello' asByteArray compressed: false.
	{
		(bytes allButLast -> 'message payload').
		((bytes first: 3) -> 'length prefix').
		(#[ 2 0 0 0 0 ] -> 'compressed flag') } do: [ :each |
			self
				should: [ GRPCMessageFramer readFramesFromBytes: each key ]
				raise: GRPCProtocolError
				whoseDescriptionIncludes: each value
				description: 'The error names the part' ]
]

{ #category : 'tests' }
GRPCMessageFramerTest >> testWritesTheLengthInFourBytes [

	self assert: ((GRPCMessageFramer frameMessage: (ByteArray new: 70000) compressed: true) first: 5) equals: #[ 1 0 1 17 112 ]
]
