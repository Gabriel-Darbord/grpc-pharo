"
I am the moment at which a call must be over. I start to count when I am made, so one of me covers all that the call waits for.

	deadline := GRPCDeadline startNowFor: aGRPCRequest.
	deadline remainingMilliseconds. ""nil when the request sets no deadline, never less than 0""
	deadline exceededError signal

I only count. The one who waits asks me how long it may, and stops the call.
"
Class {
	#name : 'GRPCDeadline',
	#superclass : 'Object',
	#instVars : [
		'path',
		'milliseconds',
		'start'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'instance creation' }
GRPCDeadline class >> startNowFor: aGRPCRequest [

	^ self new setRequest: aGRPCRequest
]

{ #category : 'accessing' }
GRPCDeadline >> exceededError [
	"A new error each time, which nobody has signalled yet"

	^ GRPCDeadlineExceeded new
		  messageText: ('The call {1} took longer than its deadline of {2} ms' format: {
						   path.
						   milliseconds });
		  yourself
]

{ #category : 'testing' }
GRPCDeadline >> isNearlyOver [
	"Whether a server that counts the same deadline can find that I am over. The clock of the virtual machine moves in steps, and is some milliseconds behind on a busy machine."

	^ milliseconds isNotNil and: [ self remainingMilliseconds <= 20 ]
]

{ #category : 'accessing' }
GRPCDeadline >> remainingMilliseconds [
	"Answers nil when there is no deadline."

	^ milliseconds ifNotNil: [ milliseconds - (Time millisecondsSince: start) max: 0 ]
]

{ #category : 'initialization' }
GRPCDeadline >> setRequest: aGRPCRequest [

	path := aGRPCRequest path.
	milliseconds := aGRPCRequest timeoutMilliseconds.
	start := Time millisecondClockValue
]
