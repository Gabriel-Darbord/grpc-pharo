"
I check how a server starts and stops, and what it leaves.
"
Class {
	#name : 'GRPCServerTest',
	#superclass : 'GRPCServerTestCase',
	#instVars : [
		'cleaned'
	],
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'helpers' }
GRPCServerTest >> inBackground: aBlock [
	"Answers a semaphore, signalled when the block is over."

	| done |
	done := Semaphore new.
	[ aBlock ensure: [ done signal ] ] forkAt: Processor activePriority + 1.
	^ done
]

{ #category : 'helpers' }
GRPCServerTest >> serveSleep [
	"Answers a semaphore, signalled each time a call starts. The handler says in cleaned that it has ended."

	| started |
	started := Semaphore new.
	self serve: 'Sleep' unary: [ :message :call |
			started signal.
			[ (Delay forSeconds: 60) wait ] ensure: [ cleaned := true ].
			message ].
	^ started
]

{ #category : 'running' }
GRPCServerTest >> setUp [

	super setUp.
	cleaned := false
]

{ #category : 'tests - start' }
GRPCServerTest >> testFreePort [

	self assert: server port equals: 0.
	server start.
	self assert: server port > 0.
	server stop.
	self assert: server port equals: 0
]

{ #category : 'tests - limits' }
GRPCServerTest >> testHandlerThatComputesDoesNotStopTheConnection [

	| client |
	self serve: 'Loop' bidirectional: [ :call | [ true ] whileTrue ].
	client := self rawClient.
	client
		openStream: 1 path: '/demo.Test/Loop' endStream: false;
		ping;
		send: (GRPCHTTP2RstStreamFrame streamId: 1 errorCode: 8).
	self waitUntil: [ server runningCallCount = 0 ]
]

{ #category : 'tests - start' }
GRPCServerTest >> testListensOnThisComputerOnly [

	server start.
	self assert: (server instVarNamed: #listener) localAddress asByteArray equals: #[ 127 0 0 1 ].
	server
		stop;
		listenOnAllInterfaces;
		start.
	self assert: (server instVarNamed: #listener) localAddress asByteArray equals: #[ 0 0 0 0 ]
]

{ #category : 'tests - start' }
GRPCServerTest >> testMethods [

	self serve: 'Echo' unary: [ :message :call | message ].
	self serve: 'Echo' unary: [ :message :call | message reversed ].
	self assert: (server methods collect: [ :each | each path ] as: Array) equals: #( '/demo.Test/Echo' ).
	self assert: (self call: 'Echo' with: #[ 1 2 ]) payload equals: #[ 2 1 ]
]

{ #category : 'tests - start' }
GRPCServerTest >> testPortThatIsTaken [

	| other |
	server start.
	other := GRPCServer new port: server port.
	self should: [ other start ] raise: GRPCTransportError.
	self deny: other isRunning
]

{ #category : 'tests - start' }
GRPCServerTest >> testSamePortAgain [
	"Also when a client was connected"

	| port |
	self serve: 'Echo' unary: [ :message :call | message ].
	port := server port.
	self rawClient ping.
	server
		stop;
		port: port;
		start.
	self assert: server port equals: port.
	self assert: (self call: 'Echo' with: #[ 1 ]) payload equals: #[ 1 ]
]

{ #category : 'tests - start' }
GRPCServerTest >> testStartInAnotherSession [
	"As after the image was saved while the server ran, and started again"

	| port |
	self serve: 'Echo' unary: [ :message :call | message ].
	self rawClient ping.
	port := server port.
	server instVarNamed: #session put: nil.
	self deny: server isRunning.
	self assert: server port equals: 0.
	server
		port: port;
		start.
	self assert: server isRunning.
	self assert: (self call: 'Echo' with: #[ 1 ]) payload equals: #[ 1 ]
]

{ #category : 'tests - start' }
GRPCServerTest >> testStartTwice [

	server start.
	self
		should: [ server start ]
		raise: Error
		whoseDescriptionIncludes: 'is running'
		description: 'A second start';
		should: [ server port: 1 ]
		raise: Error
		whoseDescriptionIncludes: 'is running'
		description: 'Another port'.
	self assert: server isRunning
]

{ #category : 'tests - stop' }
GRPCServerTest >> testStopAfterCalls [

	| answer called go started stopped |
	go := Semaphore new.
	started := Semaphore new.
	self serve: 'Wait' unary: [ :message :call |
			started signal.
			go wait.
			message ].
	called := self inBackground: [ answer := self call: 'Wait' with: #[ 1 ] ].
	started wait.
	stopped := self inBackground: [ server stopAfterCalls ].
	self deny: server isRunning.
	self assert: (stopped waitTimeoutMilliseconds: 100).
	self assert: server runningCallCount equals: 1.
	go signal.
	self deny: (stopped waitTimeoutSeconds: 5).
	self deny: (called waitTimeoutSeconds: 5).
	self assert: answer payload equals: #[ 1 ]
]

{ #category : 'tests - stop' }
GRPCServerTest >> testStopAfterCallsRefusesNewOnes [

	| client port started |
	started := self serveSleep.
	client := self rawClient.
	client
		openStream: 1 path: '/demo.Test/Sleep' endStream: false;
		sendMessage: #[  ] onStream: 1 endStream: true.
	started wait.
	port := server port.
	self inBackground: [ server stopAfterCallsWithin: 1 second ].
	self should: [ GRPCHTTP2RawClient connectTo: port ] raise: NetworkError.
	self assert: (client next: GRPCHTTP2GoAwayFrame) lastStreamId equals: 16r7FFFFFFF.
	client answerNextPing.
	self assert: (client next: GRPCHTTP2GoAwayFrame) lastStreamId equals: 1.
	self waitUntil: [ cleaned ]
]

{ #category : 'tests - stop' }
GRPCServerTest >> testStopAfterCallsThatTakeTooLong [

	| started |
	started := self serveSleep.
	self inBackground: [ self should: [ self call: 'Sleep' with: #[  ] ] raise: GRPCTransportError ].
	started wait.
	self assert: [ server stopAfterCallsWithin: 200 milliSeconds ] timeToRun < 5 seconds.
	self assert: cleaned
]

{ #category : 'tests - stop' }
GRPCServerTest >> testStopAgain [

	server stop.
	server start.
	server stop.
	server stop.
	self deny: server isRunning
]

{ #category : 'tests - stop' }
GRPCServerTest >> testStopEndsCalls [

	| done started |
	started := self serveSleep.
	done := self inBackground: [ self should: [ self call: 'Sleep' with: #[  ] ] raise: GRPCTransportError ].
	started wait.
	server stop.
	self assert: cleaned.
	self deny: server isRunning.
	self deny: (done waitTimeoutSeconds: 5)
]

{ #category : 'tests - stop' }
GRPCServerTest >> testStopFromHandler [

	| after |
	after := false.
	self serve: 'Stop' unary: [ :message :call |
			server stop.
			after := true.
			message ].
	self should: [ self call: 'Stop' with: #[  ] ] raise: GRPCTransportError.
	self waitUntil: [ server connectionCount = 0 ].
	self deny: server isRunning.
	self deny: after
]

{ #category : 'tests - stop' }
GRPCServerTest >> testStopLeavesNoProcess [

	| before |
	before := self serverProcesses size.
	self serveSleep.
	5 timesRepeat: [
			| client |
			client := self rawClient.
			client
				openStream: 1 path: '/demo.Test/Sleep' endStream: false;
				sendMessage: #[  ] onStream: 1 endStream: true;
				openStream: 3 path: '/demo.Test/Sleep' endStream: false;
				ping ].
	self assert: server connectionCount equals: 5.
	self assert: server runningCallCount equals: 10.
	self assert: self serverProcesses size > before.
	server stop.
	self waitUntil: [ self serverProcesses size <= before ]
]

{ #category : 'tests - stop' }
GRPCServerTest >> testStopWithHandlerThatDoesNotEnd [
	"Its ensure: block takes longer than the server waits. The port is free all the same."

	| go port started |
	go := Semaphore new.
	started := Semaphore new.
	server limits cleanupSeconds: 0.1.
	self serve: 'Hold' bidirectional: [ :call |
			[
				started signal.
				call receive ] ensure: [ go wait ] ].
	self rawClient openStream: 1 path: '/demo.Test/Hold' endStream: false.
	started wait.
	port := server port.
	server stop.
	self assert: server runningCallCount equals: 1.
	server
		port: port;
		start;
		stop.
	go signal.
	self waitUntil: [ server runningCallCount = 0 and: [ server connectionCount = 0 ] ]
]

{ #category : 'tests - limits' }
GRPCServerTest >> testTooManyConnections [

	| second |
	server limits maximumConnections: 1.
	self serve: 'Echo' unary: [ :message :call | message ].
	self rawClient ping.
	second := self newRawClient.
	self assert: second nextFrame isNil.
	clients removeFirst close.
	self waitUntil: [ server connectionCount = 0 ].
	self assert: (self call: 'Echo' with: #[ 1 ]) payload equals: #[ 1 ]
]
