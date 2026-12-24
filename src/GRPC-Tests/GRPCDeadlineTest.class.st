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
GRPCDeadlineTest >> testClockThatStartsAgain [
	"The milliseconds of the virtual machine start at 0 again after about six days. A call that runs at that moment has the rest of its time."

	GRPCTestClock during: [
			| deadline |
			deadline := self deadlineOf: 60000 * 1000000.
			(Delay forMilliseconds: 100) wait.
			self assert: (deadline remainingMilliseconds between: 30000 and: 59950) ]
]

{ #category : 'tests' }
GRPCDeadlineTest >> testCountsDownToZero [

	| deadline |
	deadline := self deadlineOf: 60000 * 1000000.
	self assert: (deadline remainingMilliseconds between: 30000 and: 60000).
	self deny: deadline isNearlyOver.
	deadline := self deadlineOf: 30 * 1000000.
	(Delay forMilliseconds: 200) wait.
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
