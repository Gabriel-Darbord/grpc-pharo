"
I let one process in at a time, as a Mutex does. The process that is in can enter again.

	mutex := GRPCHTTP2Mutex new.
	mutex critical: [ session decryptInto: buffer startingAt: 1 count: 100 ]

A process that waits for me holds nothing, so a deadline can stop it at any time. A Mutex does not allow that: a wait that valueWithin:onTimeout: stops gives back a turn that it never had, and from then on two processes can be in.

The owner says who is in, and only the owner takes it away. The semaphore only wakes those who wait, and each of them looks again. So a signal too many does no harm.
"
Class {
	#name : 'GRPCHTTP2Mutex',
	#superclass : 'Object',
	#instVars : [
		'owner',
		'released'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'locking' }
GRPCHTTP2Mutex >> critical: aBlock [
	"Answers the value of the block. Processes change only at a message that is really sent or at the end of a loop, and ifNil: and == are none. So nobody comes between finding no owner and becoming it, nor between finding another owner and the wait.
	One that is stopped can have used up the signal that was to wake somebody, so it wakes the next one too."

	| process |
	process := Processor activeProcess.
	owner == process ifTrue: [ ^ aBlock value ].
	^ [
		  [
			  owner ifNil: [ owner := process ].
			  owner == process ] whileFalse: [ released wait ].
		  aBlock value ] ensure: [
			  owner == process ifTrue: [ owner := nil ].
			  released isEmpty ifFalse: [ released signal ] ]
]

{ #category : 'initialization' }
GRPCHTTP2Mutex >> initialize [

	super initialize.
	released := Semaphore new
]
