"
I check that an allowance runs out, and fills up again with time.
"
Class {
	#name : 'GRPCServerAllowanceTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'tests' }
GRPCServerAllowanceTest >> testFillsUp [
	"Never above its size"

	| allowance |
	allowance := GRPCServerAllowance size: 1 perSecond: 100.
	self assert: allowance spend.
	(Delay forMilliseconds: 50) wait.
	self assert: allowance spend.
	self deny: allowance spend
]

{ #category : 'tests' }
GRPCServerAllowanceTest >> testSpend [

	| allowance |
	allowance := GRPCServerAllowance size: 2 perSecond: 0.
	self assert: allowance spend.
	self assert: allowance spend.
	self deny: allowance spend
]
