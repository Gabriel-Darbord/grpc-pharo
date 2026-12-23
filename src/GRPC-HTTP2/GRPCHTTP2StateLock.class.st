"
I let one process at a time use what a call shares, and let a process wait until it changes.

	lock := GRPCHTTP2StateLock new.
	lock critical: [ queue add: 1 ]. ""wakes those who wait""
	lock critical: [ queue removeFirst ] when: [ queue isNotEmpty ].
	lock critical: [ queue removeFirst ] when: [ queue isNotEmpty ] within: 100 ifTimedOut: [ nil ]

A process that waits holds nothing, so it can be terminated, or stopped by a timeout, at any time. Monitor does not allow that: it leaves its lock a second time, and then lets two processes in.
"
Class {
	#name : 'GRPCHTTP2StateLock',
	#superclass : 'Object',
	#instVars : [
		'mutex',
		'changed',
		'waiting'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'locking' }
GRPCHTTP2StateLock >> critical: aBlock [
	"Runs the block, which can change the state. Answers its value."

	^ mutex critical: [ aBlock ensure: [ self noteChange ] ]
]

{ #category : 'locking' }
GRPCHTTP2StateLock >> critical: aBlock when: conditionBlock [

	^ self
		  critical: aBlock
		  when: conditionBlock
		  within: nil
		  ifTimedOut: [ ]
]

{ #category : 'locking' }
GRPCHTTP2StateLock >> critical: aBlock when: conditionBlock within: millisecondsOrNil ifTimedOut: timeoutBlock [
	"Waits until the condition holds, then runs the block before anything can change it. Runs the other block instead when that takes too long. nil sets no limit."

	| start |
	start := Time millisecondClockValue.
	[
		| change remaining |
		remaining := millisecondsOrNil ifNotNil: [ millisecondsOrNil - (Time millisecondsSince: start) ].
		change := mutex critical: [
				          conditionBlock value ifTrue: [ ^ self critical: aBlock ].
				          (remaining isNotNil and: [ remaining <= 0 ]) ifTrue: [ ^ self critical: timeoutBlock ].
				          waiting := waiting + 1.
				          changed ].
		remaining ifNil: [ change wait ] ifNotNil: [ change waitTimeoutMilliseconds: remaining ] ] repeat
]

{ #category : 'initialization' }
GRPCHTTP2StateLock >> initialize [

	super initialize.
	mutex := Mutex new.
	changed := Semaphore new.
	waiting := 0
]

{ #category : 'locking' }
GRPCHTTP2StateLock >> noteChange [
	"Wakes all who wait, so that they look at the state again. A change that comes just before one of them waits is not lost: it finds its semaphore already signalled. Send me with the lock held."

	| previous |
	waiting = 0 ifTrue: [ ^ self ].
	previous := changed.
	changed := Semaphore new.
	waiting timesRepeat: [ previous signal ].
	waiting := 0
]
