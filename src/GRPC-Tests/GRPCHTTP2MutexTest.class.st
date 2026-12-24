"
I check that one process at a time is in, whatever happens to the others.
"
Class {
	#name : 'GRPCHTTP2MutexTest',
	#superclass : 'TestCase',
	#instVars : [
		'mutex'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCHTTP2MutexTest >> assertIsInOrder [

	| inside most done |
	inside := most := 0.
	done := Semaphore new.
	10 timesRepeat: [
			[
				mutex critical: [
						inside := inside + 1.
						most := most max: inside.
						1 milliSecond wait.
						inside := inside - 1 ].
				done signal ] forkAt: Processor activePriority + 1 ].
	10 timesRepeat: [ self deny: (done waitTimeoutSeconds: 5) ].
	self assert: most equals: 1
]

{ #category : 'running' }
GRPCHTTP2MutexTest >> setUp [

	super setUp.
	mutex := GRPCHTTP2Mutex new
]

{ #category : 'tests' }
GRPCHTTP2MutexTest >> testAnswersTheValueOfItsBlock [

	self assert: (mutex critical: [ 3 ]) equals: 3
]

{ #category : 'tests' }
GRPCHTTP2MutexTest >> testIsFreeWhenTheOnlyOneItWokeIsStopped [
	"The first one is awake, but has not run yet, and nobody waits behind it."

	| leave first |
	leave := Semaphore new.
	[ mutex critical: [ leave wait ] ] forkAt: Processor activePriority + 1.
	first := [ mutex critical: [ ] ] forkAt: Processor activePriority - 1.
	5 milliSeconds wait.
	leave signal.
	first terminate.
	self assertIsInOrder
]

{ #category : 'tests' }
GRPCHTTP2MutexTest >> testLetsItsOwnerInAgain [

	self assert: (mutex critical: [ mutex critical: [ 3 ] ]) equals: 3.
	self assertIsInOrder
]

{ #category : 'tests' }
GRPCHTTP2MutexTest >> testLetsNobodyInBeforeTheOneItWoke [
	"The first one is awake, but has not run yet when this process asks too."

	| leave order |
	leave := Semaphore new.
	order := OrderedCollection new.
	[ mutex critical: [ leave wait ] ] forkAt: Processor activePriority + 1.
	[ mutex critical: [ order add: #first ] ] forkAt: Processor activePriority - 1.
	5 milliSeconds wait.
	leave signal.
	mutex critical: [ order add: #second ].
	self assert: order asArray equals: #( first second )
]

{ #category : 'tests' }
GRPCHTTP2MutexTest >> testStaysInOrderWhenAWaitingProcessIsStopped [
	"By a deadline or for good, just when its turn comes too"

	| holder |
	20 timesRepeat: [
			| process |
			holder := [ mutex critical: [ 2 milliSeconds wait ] ] forkAt: Processor activePriority + 1.
			process := [ mutex critical: [ ] ] forkAt: Processor activePriority + 1.
			process terminate.
			[ mutex critical: [ ] ] valueWithin: 1 milliSecond onTimeout: [ ].
			process := [ mutex critical: [ ] ] forkAt: Processor activePriority - 1.
			2 milliSeconds wait.
			process terminate ].
	self assertIsInOrder
]

{ #category : 'tests' }
GRPCHTTP2MutexTest >> testStaysInOrderWhenItsBlockFails [

	self should: [ mutex critical: [ GRPCProtocolError signal ] ] raise: GRPCProtocolError.
	self assertIsInOrder
]

{ #category : 'tests' }
GRPCHTTP2MutexTest >> testWakesTheNextWhenTheOneItWokeIsStopped [
	"The first one is awake, but has not run yet."

	| leave first done |
	leave := Semaphore new.
	done := Semaphore new.
	[ mutex critical: [ leave wait ] ] forkAt: Processor activePriority + 1.
	first := [ mutex critical: [ ] ] forkAt: Processor activePriority - 1.
	[
		mutex critical: [ ].
		done signal ] forkAt: Processor activePriority - 1.
	5 milliSeconds wait.
	leave signal.
	first terminate.
	self deny: (done waitTimeoutSeconds: 5)
]
