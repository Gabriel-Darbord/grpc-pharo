"
I check that messages come out whole, whatever the pieces.
"
Class {
	#name : 'GRPCMessageAssemblerTest',
	#superclass : 'TestCase',
	#instVars : [
		'queue',
		'assembler'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCMessageAssemblerTest >> give: aByteArray [

	queue nextPutAll: aByteArray startingAt: 1 count: aByteArray size
]

{ #category : 'running' }
GRPCMessageAssemblerTest >> setUp [

	super setUp.
	queue := H2ByteQueue new.
	assembler := GRPCMessageAssembler maximumSize: 10
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testPutsAMessageTogetherByteByByte [

	#[ 1 0 0 0 3 7 8 9 ] do: [ :each |
			self deny: assembler isComplete.
			self give: { each } asByteArray.
			self assert: (assembler takeFrom: queue) equals: 1.
			self deny: assembler isEmpty ].
	self assert: assembler isComplete.
	self assert: assembler removeFrame payload equals: #[ 7 8 9 ]
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testRefusesAFlagItDoesNotKnow [

	self give: #[ 2 ].
	self should: [ assembler takeFrom: queue ] raise: GRPCProtocolError
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testRefusesASizeAboveTheLimit [
	"With the envelope, before any byte of the message is here"

	self give: #[ 0 0 0 0 10 ].
	assembler takeFrom: queue.
	assembler reset.
	self give: #[ 0 0 0 0 11 ].
	self
		should: [ assembler takeFrom: queue ]
		raise: GRPCMessageTooLarge
		whoseDescriptionIncludes: '11 bytes, and the request accepts 10'
		description: 'The error names both sizes'
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testRefusesASizeAboveTheLimitEachTime [
	"A message it has refused is never complete."

	self give: #[ 0 0 0 0 11 7 ].
	2 timesRepeat: [
			self should: [ assembler takeFrom: queue ] raise: GRPCMessageTooLarge.
			self deny: assembler isComplete ]
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testTakesNoRoomForAPromise [
	"A server can announce a very large message and send nothing."

	assembler := GRPCMessageAssembler maximumSize: nil.
	self give: #[ 0 255 255 255 255 ].
	assembler takeFrom: queue.
	self deny: assembler isComplete.
	self assert: (assembler instVarNamed: 'payload') size <= 65536
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testTakesOneMessageAtATime [

	self give: #[ 0 0 0 0 2 7 8 1 0 0 0 0 0 ].
	self assert: (assembler takeFrom: queue) equals: 7.
	self assert: assembler isComplete.
	self assert: (assembler takeFrom: queue) equals: 0.
	assembler removeFrame in: [ :frame |
			self assert: frame payload equals: #[ 7 8 ].
			self deny: frame isCompressed ].
	self assertEmpty: assembler.
	self assert: (assembler takeFrom: queue) equals: 5.
	assembler removeFrame in: [ :frame |
			self assertEmpty: frame payload.
			self assert: frame isCompressed ].
	self assert: queue size equals: 1
]
