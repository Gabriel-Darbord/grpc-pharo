"
I count what a client may do now and then, but not all the time, such as opening a call and dropping it at once. Each time takes one from me, and I fill up again with the time.

	allowance := GRPCServerAllowance size: 1000 perSecond: 100.
	allowance spend ""true, or false when it is used up""
"
Class {
	#name : 'GRPCServerAllowance',
	#superclass : 'Object',
	#instVars : [
		'size',
		'perSecond',
		'available',
		'countedAt'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'instance creation' }
GRPCServerAllowance class >> size: anInteger perSecond: aNumber [

	^ self new setSize: anInteger perSecond: aNumber
]

{ #category : 'private' }
GRPCServerAllowance >> fillUp [
	"The clock of the computer can be set back. That takes nothing away."

	| elapsed now |
	now := GRPCServerTimer now.
	elapsed := now - countedAt max: 0.
	available := size min: elapsed * perSecond / 1000.0 + available.
	countedAt := now
]

{ #category : 'initialization' }
GRPCServerAllowance >> setSize: anInteger perSecond: aNumber [

	size := anInteger.
	perSecond := aNumber.
	available := anInteger.
	countedAt := GRPCServerTimer now
]

{ #category : 'accessing' }
GRPCServerAllowance >> spend [
	"Takes one. Answers false when there is none."

	self fillUp.
	available < 1 ifTrue: [ ^ false ].
	available := available - 1.
	^ true
]
