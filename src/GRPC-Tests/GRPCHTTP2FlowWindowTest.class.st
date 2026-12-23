"
I check the counting of GRPCHTTP2FlowWindow and GRPCHTTP2ReceiveWindow. GRPCHTTP2ConnectionTest checks that a call respects it.
"
Class {
	#name : 'GRPCHTTP2FlowWindowTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'tests' }
GRPCHTTP2FlowWindowTest >> testGivesBackWhatWasReadOnceItIsHalfOfTheWindow [

	| window |
	window := GRPCHTTP2ReceiveWindow new.
	window spend: 32767.
	self assert: window takeCredit equals: 0.
	window spend: 1.
	self assert: window takeCredit equals: 32768.
	self assert: window available equals: 65535.
	self assert: window takeCredit equals: 0
]

{ #category : 'tests' }
GRPCHTTP2FlowWindowTest >> testGrowsNoFurtherThanTheLargestSize [

	| window |
	window := GRPCHTTP2FlowWindow size: 1.
	window extendBy: GRPCHTTP2FlowWindow maximumSize - 1.
	self assert: window available equals: GRPCHTTP2FlowWindow maximumSize.
	self should: [ window extendBy: 1 ] raise: GRPCProtocolError
]

{ #category : 'tests' }
GRPCHTTP2FlowWindowTest >> testHasNothingToGiveBelowZero [

	| window |
	window := GRPCHTTP2FlowWindow size: 10.
	window extendBy: -30.
	self assert: window available equals: 0.
	window extendBy: 25.
	self assert: window available equals: 5
]

{ #category : 'tests' }
GRPCHTTP2FlowWindowTest >> testReceiveWindowGivesBackOnlyWhatIsReleased [

	| window |
	window := GRPCHTTP2ReceiveWindow new.
	window hold: 65535.
	self assert: window takeCredit equals: 0.
	self should: [ window hold: 1 ] raise: GRPCProtocolError.
	window release: 32767.
	self assert: window takeCredit equals: 0.
	window release: 1.
	self assert: window takeCredit equals: 32768.
	window hold: 32768.
	self should: [ window hold: 1 ] raise: GRPCProtocolError
]

{ #category : 'tests' }
GRPCHTTP2FlowWindowTest >> testRefusesMoreThanItGave [

	| window |
	window := GRPCHTTP2ReceiveWindow new.
	window spend: 65535.
	self should: [ window spend: 1 ] raise: GRPCProtocolError
]
