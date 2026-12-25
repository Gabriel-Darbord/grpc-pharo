"
I test how the server reads what a client still sends when nobody needs it.

	GRPCHTTP2ServerFrameStreamTest run: #testDiscardingLeavesTimeForOthers
"
Class {
	#name : 'GRPCHTTP2ServerFrameStreamTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'tests' }
GRPCHTTP2ServerFrameStreamTest >> testDiscardingLeavesTimeForOthers [
	"The process that discards has a higher priority than the calls of the others."

	| done socket turns |
	socket := GRPCEndlessSocket new.
	done := Semaphore new.
	turns := 0.
	[
		(GRPCHTTP2ServerFrameStream on: socket) discardInputFor: 100.
		done signal ] forkAt: Processor activePriority + 1.
	[ done isSignaled ] whileFalse: [
			turns := turns + 1.
			Processor yield ].
	self assert: socket readCount > 1.
	self assert: turns > 100
]
