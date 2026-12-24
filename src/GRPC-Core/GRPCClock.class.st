"
I measure time for deadlines and limits.

	start := GRPCClock now.
	self work.
	GRPCClock now - start ""milliseconds""

Time millisecondClockValue is not good for that. It starts at 0 again with each virtual machine, and after about six days, so a wait over that moment would end at once or never.
"
Class {
	#name : 'GRPCClock',
	#superclass : 'Object',
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'accessing' }
GRPCClock class >> now [
	"In milliseconds, since a fixed moment in the past"

	^ Time microsecondClockValue // 1000
]
