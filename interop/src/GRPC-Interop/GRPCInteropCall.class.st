"
I am one call of a case. I am stopped when my time is up. I keep how I ended:

- response: what the library answered, when it answered;
- failure: the error that the library signalled, when it signalled;
- neither of them: I hung until I was stopped, and hangText says where.

	call := GRPCInteropCall new.
	call run: [ channel executeUnaryRequest: request ] within: 3 seconds.
	call hasHung
"
Class {
	#name : 'GRPCInteropCall',
	#superclass : 'Object',
	#instVars : [
		'response',
		'hangText',
		'failure'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'accessing' }
GRPCInteropCall >> failure [

	^ failure
]

{ #category : 'accessing' }
GRPCInteropCall >> hangText [

	^ hangText
]

{ #category : 'accessing' }
GRPCInteropCall >> hangText: aString [

	hangText := aString
]

{ #category : 'testing' }
GRPCInteropCall >> hasHung [

	^ response isNil and: [ failure isNil ]
]

{ #category : 'testing' }
GRPCInteropCall >> meets: observations [

	^ response isNotNil and: [ observations allSatisfy: [ :each | each isMetBy: response ] ]
]

{ #category : 'accessing' }
GRPCInteropCall >> response [

	^ response
]

{ #category : 'accessing' }
GRPCInteropCall >> response: aGRPCResponse [

	response := aGRPCResponse
]

{ #category : 'executing' }
GRPCInteropCall >> run: aBlock within: aDuration [
	"The block makes the call and answers its response. It runs in a process of its own, because a call that hangs is stopped from outside."

	| done process |
	done := Semaphore new.
	process := [
		           [ response := aBlock value ]
			           on: Error
			           do: [ :error | failure := error ].
		           done signal ] forkAt: Processor userBackgroundPriority.
	(done waitTimeoutMilliseconds: aDuration asMilliSeconds) ifTrue: [ process terminate ]
]

{ #category : 'reporting' }
GRPCInteropCall >> textFor: observations [
	"How I ended, by what the observations read when I have an answer"

	response ifNotNil: [ ^ ', ' join: (observations collect: [ :each | each textIn: response ]) ].
	failure ifNotNil: [ ^ 'Signals {1}' format: { failure description } ].
	^ hangText
]
