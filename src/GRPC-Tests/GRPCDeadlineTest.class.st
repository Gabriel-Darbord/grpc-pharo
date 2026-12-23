"
I check how a deadline counts.
"
Class {
	#name : 'GRPCDeadlineTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCDeadlineTest >> deadlineOf: nanosOrNil [

	^ GRPCDeadline startNowFor: ((GRPCRequest service: 'test.Service' method: 'Call')
			   timeoutNanos: nanosOrNil;
			   yourself)
]

{ #category : 'tests' }
GRPCDeadlineTest >> testCountsDownToZero [

	| deadline |
	deadline := self deadlineOf: 30 * 1000000.
	self assert: (deadline remainingMilliseconds between: 1 and: 30).
	(Delay forMilliseconds: 40) wait.
	self assert: deadline remainingMilliseconds equals: 0.
	self assert: deadline isNearlyOver
]

{ #category : 'tests' }
GRPCDeadlineTest >> testIsNotShorterThanTheRequestSays [
	"It counts whole milliseconds."

	self assert: ((self deadlineOf: 1) remainingMilliseconds between: 0 and: 1).
	self
		assert: (self deadlineOf: 1) exceededError messageText
		equals: 'The call /test.Service/Call took longer than its deadline of 1 ms'
]

{ #category : 'tests' }
GRPCDeadlineTest >> testNoDeadlineIsNeverOver [

	self assert: (self deadlineOf: nil) remainingMilliseconds isNil.
	self deny: (self deadlineOf: nil) isNearlyOver
]
