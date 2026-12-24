"
I am the clock of the image while a block runs. The milliseconds of my virtual machine start at 0 again 50 ms after I was made, as they really do after about six days. The other clocks are right.

	GRPCTestClock during: [ aDeadline remainingMilliseconds ]
"
Class {
	#name : 'GRPCTestClock',
	#superclass : 'Object',
	#instVars : [
		'restart'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'instance creation' }
GRPCTestClock class >> during: aBlock [
	"Before Pharo 14, Time takes no other clock, so the test is skipped there."

	| before |
	(Time class includesSelector: #clock:) ifFalse: [ TestSkipped signal: 'Time takes no other clock in this version of Pharo' ].
	before := Time clock.
	Time clock: self new.
	^ aBlock ensure: [ Time clock: before ]
]

{ #category : 'initialization' }
GRPCTestClock >> initialize [

	super initialize.
	restart := Time primUTCMicrosecondsClock + 50000
]

{ #category : 'accessing' }
GRPCTestClock >> microsecondClockValue [

	^ Time primUTCMicrosecondsClock
]

{ #category : 'accessing' }
GRPCTestClock >> millisecondClockValue [
	"29 bits, as in the virtual machine"

	^ Time primUTCMicrosecondsClock - restart // 1000 \\ (1 << 29)
]
