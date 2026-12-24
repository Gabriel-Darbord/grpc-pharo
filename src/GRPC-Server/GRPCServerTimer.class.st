"
I run blocks after some time, all in one process. A server has one of me for the deadlines of its calls and for the limits of its connections.

	timer := GRPCServerTimer new.
	timer startAt: Processor userSchedulingPriority + 1.
	entry := timer after: 5000 do: [ Transcript show: 'late'; cr ].
	entry cancel.
	timer stop

A block has to be short and must not wait, because the others wait for it.
"
Class {
	#name : 'GRPCServerTimer',
	#superclass : 'Object',
	#instVars : [
		'entries',
		'cancelledCount',
		'mutex',
		'wakeUp',
		'process'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'accessing' }
GRPCServerTimer class >> now [
	"In milliseconds. Not Time millisecondClockValue: that one starts at 0 again with each virtual machine, and after some six days, so a server would wait for a time that does not come."

	^ Time microsecondClockValue // 1000
]

{ #category : 'scheduling' }
GRPCServerTimer >> after: milliseconds do: aBlock [
	"Answers an entry that can be cancelled."

	| entry |
	entry := GRPCServerTimerEntry timer: self time: self class now + milliseconds block: aBlock.
	mutex critical: [
			entries add: entry.
			entries first == entry ifTrue: [ wakeUp signal ] ].
	^ entry
]

{ #category : 'private' }
GRPCServerTimer >> endProcess [

	process ifNotNil: [ process terminate ].
	process := nil
]

{ #category : 'initialization' }
GRPCServerTimer >> initialize [

	super initialize.
	mutex := Mutex new.
	self reset
]

{ #category : 'private' }
GRPCServerTimer >> millisecondsToNext [
	"nil when there is nothing to run"

	^ mutex critical: [ entries ifNotEmpty: [ entries first time - self class now max: 0 ] ifEmpty: [ nil ] ]
]

{ #category : 'private' }
GRPCServerTimer >> newHeap [

	^ Heap sortBlock: [ :one :other | one time <= other time ]
]

{ #category : 'scheduling' }
GRPCServerTimer >> noteCancelled [
	"Most calls end long before their deadline. Their entries go once they are the larger part."

	mutex critical: [
			cancelledCount := cancelledCount + 1.
			(cancelledCount > 100 and: [ cancelledCount * 2 > entries size ]) ifTrue: [ self removeCancelledEntries ] ]
]

{ #category : 'private' }
GRPCServerTimer >> removeCancelledEntries [

	| kept |
	kept := entries reject: [ :each | each isCancelled ].
	entries := self newHeap.
	entries addAll: kept.
	cancelledCount := 0
]

{ #category : 'private' }
GRPCServerTimer >> removeNextDue [
	"Answers the first entry whose time has come, or nil."

	mutex critical: [
			(entries isEmpty or: [ entries first time > self class now ]) ifTrue: [ ^ nil ].
			^ entries removeFirst ]
]

{ #category : 'private' }
GRPCServerTimer >> reset [

	entries := self newHeap.
	cancelledCount := 0.
	wakeUp := Semaphore new
]

{ #category : 'private' }
GRPCServerTimer >> runEntries [

	[ self runNextOrWait ] repeat
]

{ #category : 'private' }
GRPCServerTimer >> runNextOrWait [

	self removeNextDue ifNotNil: [ :entry | ^ entry run ].
	self millisecondsToNext ifNil: [ wakeUp wait ] ifNotNil: [ :milliseconds | wakeUp waitTimeoutMilliseconds: milliseconds ]
]

{ #category : 'starting' }
GRPCServerTimer >> startAt: priorityInteger [
	"Started again, I still have one process."

	self endProcess.
	process := [ self runEntries ] forkAt: priorityInteger named: 'gRPC server timer'
]

{ #category : 'starting' }
GRPCServerTimer >> stop [
	"What has not run never runs."

	self
		endProcess;
		reset
]
