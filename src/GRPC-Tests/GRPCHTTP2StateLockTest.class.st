"
I check that no change is missed, and that a process that is stopped while it waits leaves the lock in order.
"
Class {
	#name : 'GRPCHTTP2StateLockTest',
	#superclass : 'TestCase',
	#instVars : [
		'lock',
		'state'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCHTTP2StateLockTest >> assertIsInOrder [
	"One process at a time, and a change wakes those who wait"

	| inside most done |
	inside := most := 0.
	done := Semaphore new.
	10 timesRepeat: [
			[
				lock critical: [
						inside := inside + 1.
						most := most max: inside.
						(Delay forMilliseconds: 1) wait.
						inside := inside - 1 ].
				done signal ] forkAt: Processor activePriority + 1 ].
	10 timesRepeat: [ self deny: (done waitTimeoutSeconds: 5) ].
	self assert: most equals: 1
]

{ #category : 'running' }
GRPCHTTP2StateLockTest >> setUp [

	super setUp.
	lock := GRPCHTTP2StateLock new.
	state := 0
]

{ #category : 'tests' }
GRPCHTTP2StateLockTest >> testAnswersTheValueOfItsBlock [

	self assert: (lock critical: [ 3 ]) equals: 3.
	self assert: (lock critical: [ 4 ] when: [ true ]) equals: 4
]

{ #category : 'tests' }
GRPCHTTP2StateLockTest >> testChangesDoNotStartItsTimeAgain [

	| changer start |
	changer := [
		           [
			           lock critical: [ state := state + 1 ].
			           (Delay forMilliseconds: 5) wait ] repeat ] forkAt: Processor activePriority + 1.
	start := Time millisecondClockValue.
	[
		self
			assert: (lock
					 critical: [ 1 ]
					 when: [ false ]
					 within: 100
					 ifTimedOut: [ 2 ])
			equals: 2 ] ensure: [ changer terminate ].
	self assert: (Time millisecondsSince: start) < 3000
]

{ #category : 'tests' }
GRPCHTTP2StateLockTest >> testStaysInOrderWhenAWaitingProcessIsStopped [

	| process |
	20 timesRepeat: [
			process := [ lock critical: [ ] when: [ false ] ] forkAt: Processor activePriority + 1.
			process terminate.
			[ lock critical: [ ] when: [ false ] ] valueWithin: 1 milliSecond onTimeout: [ ] ].
	self assertIsInOrder
]

{ #category : 'tests' }
GRPCHTTP2StateLockTest >> testStaysInOrderWhenItsBlockFails [

	self should: [ lock critical: [ GRPCProtocolError signal ] ] raise: GRPCProtocolError.
	self should: [ lock critical: [ ] when: [ GRPCProtocolError signal ] ] raise: GRPCProtocolError.
	self assertIsInOrder
]

{ #category : 'tests' }
GRPCHTTP2StateLockTest >> testStopsWaitingAfterItsTime [

	| start |
	start := Time millisecondClockValue.
	self
		assert: (lock
				 critical: [ 1 ]
				 when: [ false ]
				 within: 50
				 ifTimedOut: [ 2 ])
		equals: 2.
	self assert: ((Time millisecondsSince: start) between: 45 and: 3000).
	self
		assert: (lock
				 critical: [ 1 ]
				 when: [ true ]
				 within: 0
				 ifTimedOut: [ 2 ])
		equals: 1.
	self assertIsInOrder
]

{ #category : 'tests' }
GRPCHTTP2StateLockTest >> testWaitsForItsCondition [

	| seen done |
	seen := OrderedCollection new.
	done := Semaphore new.
	1 to: 5 do: [ :each |
			[
				lock critical: [ seen add: each ] when: [ state >= each ].
				done signal ] forkAt: Processor activePriority + 1 ].
	1 to: 5 do: [ :each |
			self assert: seen size equals: each - 1.
			lock critical: [ state := each ].
			self deny: (done waitTimeoutSeconds: 5) ].
	self assert: seen asArray equals: #( 1 2 3 4 5 )
]
