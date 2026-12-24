"
I check the health service as a client sees it. In its answers, 8 is the only field, and then comes the status: 1 for serving, 2 for not serving, 3 for unknown.
"
Class {
	#name : 'GRPCHealthServiceTest',
	#superclass : 'GRPCServerTestCase',
	#instVars : [
		'health'
	],
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'helpers' }
GRPCHealthServiceTest >> check: aString [

	^ self channel executeUnaryRequest:
		  (GRPCRequest service: 'grpc.health.v1.Health' method: 'Check' payload: (self messageFor: aString))
]

{ #category : 'helpers' }
GRPCHealthServiceTest >> messageFor: aString [

	^ GRPCWireWriter streamContents: [ :writer | writer string: aString at: 1 ]
]

{ #category : 'running' }
GRPCHealthServiceTest >> setUp [

	super setUp.
	health := GRPCHealthService new.
	server
		addService: health;
		start
]

{ #category : 'tests' }
GRPCHealthServiceTest >> testCheck [

	health
		beServing: 'demo.Ready';
		beNotServing: 'demo.Late'.
	self assert: (self check: '') payload equals: #[ 8 1 ].
	self assert: (self check: 'demo.Ready') payload equals: #[ 8 1 ].
	self assert: (self check: 'demo.Late') payload equals: #[ 8 2 ].
	health forget: 'demo.Late'.
	self assert: (self check: 'demo.Late') status code equals: 5
]

{ #category : 'tests' }
GRPCHealthServiceTest >> testDamagedMessage [

	self
		assert:
			(self channel executeUnaryRequest: (GRPCRequest service: 'grpc.health.v1.Health' method: 'Check' payload: #[ 10 5 1 ])) status
				code
		equals: 13.
	self assertEmpty: errors
]

{ #category : 'tests' }
GRPCHealthServiceTest >> testEmptyMessageAsksForTheServer [

	self
		assert:
		(self channel executeUnaryRequest: (GRPCRequest service: 'grpc.health.v1.Health' method: 'Check' payload: #[  ])) payload
		equals: #[ 8 1 ]
]

{ #category : 'tests' }
GRPCHealthServiceTest >> testList [

	| answer entries |
	health beNotServing: 'demo.Late'.
	answer := self channel executeUnaryRequest: (GRPCRequest service: 'grpc.health.v1.Health' method: 'List' payload: #[  ]).
	entries := ((GRPCWireReader on: answer payload) allMessagesAt: 1) collect: [ :each |
		           (each stringAt: 1) -> ((each messageAt: 2) integerAt: 1) ].
	self assertCollection: entries hasSameElements: {
			('' -> 1).
			('demo.Late' -> 2) }
]

{ #category : 'tests' }
GRPCHealthServiceTest >> testWatch [

	self watch: 'demo.Ready' during: [ :watch |
			self assert: watch receive equals: #[ 8 3 ].
			health beServing: 'demo.Ready'.
			self assert: watch receive equals: #[ 8 1 ].
			"Neither of these is a change of what is watched."
			health
				beServing: 'demo.Ready';
				beServing: 'demo.Other';
				beNotServing: 'demo.Ready'.
			self assert: watch receive equals: #[ 8 2 ].
			health forget: 'demo.Ready'.
			self assert: watch receive equals: #[ 8 3 ] ].
	self waitUntil: [ server runningCallCount = 0 ].
	self assertEmpty: (health instVarNamed: #watchers)
]

{ #category : 'tests' }
GRPCHealthServiceTest >> testWatchWhileTheServerStops [

	self watch: '' during: [ :watch |
			self assert: watch receive equals: #[ 8 1 ].
			[ server stopAfterCalls ] fork.
			self assert: watch receive equals: #[ 8 2 ].
			self assert: watch receive isNil.
			self assert: watch status code equals: 14 ].
	self waitUntil: [ server connectionCount = 0 ].
	server start.
	self assert: (self check: '') payload equals: #[ 8 1 ]
]

{ #category : 'helpers' }
GRPCHealthServiceTest >> watch: aString during: aBlock [

	self channel
		openStream: ((GRPCRequest service: 'grpc.health.v1.Health' method: 'Watch')
				 timeoutNanos: 5 * 1000 * 1000 * 1000;
				 yourself)
		during: [ :call |
				call
					send: (self messageFor: aString);
					endSending.
				aBlock value: call ]
]
