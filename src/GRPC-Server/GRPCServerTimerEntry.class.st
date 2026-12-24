"
I am one block that a GRPCServerTimer will run, unless I am cancelled before.

	entry := timer after: 5000 do: [ call cancel ].
	entry cancel
"
Class {
	#name : 'GRPCServerTimerEntry',
	#superclass : 'Object',
	#instVars : [
		'timer',
		'time',
		'block'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'instance creation' }
GRPCServerTimerEntry class >> timer: aGRPCServerTimer time: anInteger block: aBlock [

	^ self new setTimer: aGRPCServerTimer time: anInteger block: aBlock
]

{ #category : 'accessing' }
GRPCServerTimerEntry >> cancel [
	"Does nothing when I have run, or when I am cancelled already."

	self isCancelled ifTrue: [ ^ self ].
	block := nil.
	timer noteCancelled
]

{ #category : 'testing' }
GRPCServerTimerEntry >> isCancelled [

	^ block isNil
]

{ #category : 'running' }
GRPCServerTimerEntry >> run [
	"An error of one block must not stop the timer."

	| current |
	current := block ifNil: [ ^ self ].
	block := nil.
	current
		on: Error
		do: [ :error | error traceCr ]
]

{ #category : 'initialization' }
GRPCServerTimerEntry >> setTimer: aGRPCServerTimer time: anInteger block: aBlock [

	timer := aGRPCServerTimer.
	time := anInteger.
	block := aBlock
]

{ #category : 'accessing' }
GRPCServerTimerEntry >> time [
	"When to run, on the millisecond clock"

	^ time
]
