"
I check that blocks run in their time, and that one that fails or is cancelled does no harm to the others.
"
Class {
	#name : 'GRPCServerTimerTest',
	#superclass : 'TestCase',
	#instVars : [
		'timer'
	],
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'running' }
GRPCServerTimerTest >> setUp [

	super setUp.
	timer := GRPCServerTimer new.
	timer startAt: Processor activePriority + 1
]

{ #category : 'running' }
GRPCServerTimerTest >> tearDown [

	timer stop.
	super tearDown
]

{ #category : 'tests' }
GRPCServerTimerTest >> testCancel [

	| done entry hasRun |
	done := Semaphore new.
	hasRun := false.
	entry := timer after: 10 do: [ hasRun := true ].
	timer after: 40 do: [ done signal ].
	entry
		cancel;
		cancel.
	self deny: (done waitTimeoutSeconds: 5).
	self deny: hasRun
]

{ #category : 'tests' }
GRPCServerTimerTest >> testCancelledEntriesAreForgotten [

	1000 timesRepeat: [ (timer after: 60000 do: [ ]) cancel ].
	self assert: (timer instVarNamed: #entries) size < 200
]

{ #category : 'tests' }
GRPCServerTimerTest >> testErrorInOneBlock [

	| done |
	done := Semaphore new.
	timer
		after: 0 do: [ Error signal: 'An error on purpose, of a test' ];
		after: 20 do: [ done signal ].
	self deny: (done waitTimeoutSeconds: 5)
]

{ #category : 'tests' }
GRPCServerTimerTest >> testNowCountsFromAnEpoch [
	"And not from the start of the virtual machine, whose clock also starts again after some six days"

	self assert: (GRPCServerTimer now - (Time microsecondClockValue // 1000)) abs < 1000.
	self assert: GRPCServerTimer now > (2 raisedTo: 40)
]

{ #category : 'tests' }
GRPCServerTimerTest >> testOrder [

	| done order |
	done := Semaphore new.
	order := OrderedCollection new.
	timer
		after: 60 do: [
				order add: 2.
				done signal ];
		after: 20 do: [ order add: 1 ].
	self deny: (done waitTimeoutSeconds: 5).
	self assert: order asArray equals: #( 1 2 )
]

{ #category : 'tests' }
GRPCServerTimerTest >> testStartAgainLeavesOneProcess [

	| first |
	timer startAt: Processor userSchedulingPriority + 1.
	first := timer instVarNamed: #process.
	timer startAt: Processor userSchedulingPriority + 1.
	self assert: first isTerminated
]

{ #category : 'tests' }
GRPCServerTimerTest >> testStop [

	| hasRun |
	hasRun := false.
	timer
		after: 10 do: [ hasRun := true ];
		stop.
	(Delay forMilliseconds: 40) wait.
	self deny: hasRun
]
