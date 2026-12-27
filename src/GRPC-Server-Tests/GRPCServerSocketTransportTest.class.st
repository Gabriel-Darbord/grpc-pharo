"
I test how the server reads what a client still sends when nobody needs it.

	GRPCServerSocketTransportTest run: #testClosingLeavesTimeForOthers
"
Class {
	#name : 'GRPCServerSocketTransportTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'tests' }
GRPCServerSocketTransportTest >> testClosingLeavesTimeForOthers [
	"The process that closes has a higher priority than the calls of the others."

	| done socket turns |
	socket := GRPCEndlessSocket new.
	done := Semaphore new.
	turns := 0.
	[
		(GRPCServerSocketTransport on: socket) closeWithin: 100.
		done signal ] forkAt: Processor activePriority + 1.
	[ done isSignaled ] whileFalse: [
			turns := turns + 1.
			Processor yield ].
	self assert: socket readCount > 1.
	self assert: turns > 100
]
