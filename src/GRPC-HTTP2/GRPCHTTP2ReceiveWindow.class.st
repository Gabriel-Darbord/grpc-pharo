"
I am the window this side gives to the peer. I count the bytes that were read, and say when to give them back.

I give them back once they make half of the window. The peer then always has room to go on, and does not get a WINDOW_UPDATE for each frame.

	window := GRPCHTTP2ReceiveWindow new.
	window spend: 1000.
	window takeCredit. ""0, too few to tell the peer""
	window spend: 40000.
	window takeCredit. ""41000, to send in a WINDOW_UPDATE""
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

{ #category : 'initialization' }
GRPCHTTP2ReceiveWindow >> initialize [

	super initialize.
	spent := 0
]

{ #category : 'accessing' }
GRPCHTTP2ReceiveWindow >> spend: anInteger [

	anInteger > size ifTrue: [
		GRPCProtocolError signal: 'The peer sent more DATA than its flow control window allows (FLOW_CONTROL_ERROR)' ].
	super spend: anInteger.
	spent := spent + anInteger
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
