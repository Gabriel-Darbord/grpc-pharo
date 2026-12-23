"
I am the window this side gives to the peer. I count the bytes that came, and say when to give them back.

I give them back once they make half of the window. The peer then always has room to go on, and does not get a WINDOW_UPDATE for each frame.

	window := GRPCHTTP2ReceiveWindow new.
	window spend: 1000.
	window takeCredit. ""0, too few to tell the peer""
	window spend: 40000.
	window takeCredit. ""41000, to send in a WINDOW_UPDATE""

Bytes that wait for someone to take them are held first and released later:

	window hold: 40000.
	window takeCredit. ""0, nobody has taken them""
	window release: 40000.
	window takeCredit ""40000""
"
Class {
	#name : 'GRPCHTTP2ReceiveWindow',
	#superclass : 'GRPCHTTP2FlowWindow',
	#instVars : [
		'spent'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'accessing' }
GRPCHTTP2ReceiveWindow >> hold: anInteger [
	"The bytes came, and still take room."

	anInteger > size ifTrue: [
		GRPCProtocolError signal: 'The peer sent more DATA than its flow control window allows (FLOW_CONTROL_ERROR)' ].
	size := size - anInteger
]

{ #category : 'initialization' }
GRPCHTTP2ReceiveWindow >> initialize [

	super initialize.
	spent := 0
]

{ #category : 'accessing' }
GRPCHTTP2ReceiveWindow >> release: anInteger [
	"The bytes no longer take room."

	spent := spent + anInteger
]

{ #category : 'accessing' }
GRPCHTTP2ReceiveWindow >> spend: anInteger [
	"The bytes came, and were used at once."

	self
		hold: anInteger;
		release: anInteger
]

{ #category : 'accessing' }
GRPCHTTP2ReceiveWindow >> takeCredit [
	"Answers how many bytes to give back to the peer now, and counts them as given. Answers 0 while they are few."

	| credit |
	spent * 2 < self class defaultSize ifTrue: [ ^ 0 ].
	credit := spent.
	spent := 0.
	self extendBy: credit.
	^ credit
]
