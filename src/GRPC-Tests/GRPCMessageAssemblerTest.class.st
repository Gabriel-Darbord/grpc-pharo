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

{ #category : 'running' }
GRPCMessageAssemblerTest >> setUp [

	super setUp.
	queue := GRPCByteQueue new.
	assembler := GRPCMessageAssembler maximumSize: 10
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testPutsAMessageTogetherByteByByte [

	#[ 1 0 0 0 3 7 8 9 ] do: [ :each |
			self deny: assembler isComplete.
			queue nextPutAll: { each } asByteArray.
			self assert: (assembler takeFrom: queue) equals: 1.
			self deny: assembler isEmpty ].
	self assert: assembler isComplete.
	self assert: assembler removeFrame payload equals: #[ 7 8 9 ]
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testRefusesAFlagItDoesNotKnow [

	queue nextPutAll: #[ 2 ].
	self should: [ assembler takeFrom: queue ] raise: GRPCProtocolError
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testRefusesASizeAboveTheLimit [
	"With the envelope, before any byte of the message is here"

	queue nextPutAll: #[ 0 0 0 0 10 ].
	assembler takeFrom: queue.
	assembler reset.
	queue nextPutAll: #[ 0 0 0 0 11 ].
	self
		should: [ assembler takeFrom: queue ]
		raise: GRPCMessageTooLarge
		whoseDescriptionIncludes: '11 bytes, and the request accepts 10'
		description: 'The error names both sizes'
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testRefusesASizeAboveTheLimitEachTime [
	"A message it has refused is never complete."

	queue nextPutAll: #[ 0 0 0 0 11 7 ].
	2 timesRepeat: [
			self should: [ assembler takeFrom: queue ] raise: GRPCMessageTooLarge.
			self deny: assembler isComplete ]
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testTakesNoRoomForAPromise [
	"A server can announce a very large message and send nothing."

	assembler := GRPCMessageAssembler maximumSize: nil.
	queue nextPutAll: #[ 0 255 255 255 255 ].
	assembler takeFrom: queue.
	self deny: assembler isComplete.
	self assert: (assembler instVarNamed: 'payload') originalContents size <= 65536
]

{ #category : 'tests' }
GRPCMessageAssemblerTest >> testTakesOneMessageAtATime [

	queue nextPutAll: #[ 0 0 0 0 2 7 8 1 0 0 0 0 0 ].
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
	self assert: (queue next: 5) equals: #[ 0 ]
]
