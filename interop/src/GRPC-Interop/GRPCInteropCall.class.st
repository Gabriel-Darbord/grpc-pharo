"
I am one call of a case, stopped when its time is up. I keep how it ended:

- response: what the library answered, when it answered;
- error: what the library signalled, when it signalled;
- neither: the call hung until I stopped it.
"
Class {
	#name : 'GRPCInteropCall',
	#superclass : 'Object',
	#instVars : [
		'response',
		'error'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'accessing' }
GRPCInteropCall >> error [

	^ error
]

{ #category : 'testing' }
GRPCInteropCall >> hung [

	^ response isNil and: [ error isNil ]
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
	"The block makes the call and answers its response. It runs in a process of its own, for a call that hangs is stopped from outside."

	| done process |
	done := Semaphore new.
	process := [
	           [ response := aBlock value ] on: Error do: [ :signalled | error := signalled ].
	           done signal ] newProcess.
	process
		priority: Processor userBackgroundPriority;
		resume.
	(done waitTimeoutMilliseconds: aDuration asMilliSeconds) ifTrue: [ process terminate ]
]
