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
GRPCServerTest >> callEchoOn: streamInteger of: aGRPCHTTP2RawClient [

	aGRPCHTTP2RawClient
		openStream: streamInteger path: '/demo.Test/Echo' endStream: false;
		sendMessage: #[ 7 ] onStream: streamInteger endStream: true
]

{ #category : 'helpers' }
GRPCServerTest >> clientThatReadsNothing [
	"4 is SETTINGS_INITIAL_WINDOW_SIZE."

	^ self newRawClient
		  greetWith: { (4 -> 0) };
		  yourself
]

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

{ #category : 'tests' }
GRPCServerTest >> testDoesNotHoldSmallWritesBack [
	"The server gets a connection from here, for it does not show the sockets that it accepts. On Windows the virtual machine sets this option, but signals an error when it is asked for it."

	| client listener socket |
	OSPlatform current isWindows ifTrue: [ ^ self skip ].
	self ensureStarted.
	listener := GRPCServerSocket newTCP.
	client := Socket newTCP.
	[
		listener listenOn: 0 backlogSize: 8 interface: NetNameResolver loopBackAddress.
		client connectTo: NetNameResolver loopBackAddress port: listener localPort.
		socket := listener waitForAcceptFor: 5.
		server openConnectionOn: socket.
		self deny: (socket getOption: 'TCP_NODELAY') second equals: 0 ] ensure: [
			client destroy.
			listener destroy ]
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
GRPCServerTest >> testListensAgainOnTheSamePort [
	"The virtual machine closes the listener when the system cannot accept a connection. Here the test closes it."

	| port |
	self serve: 'Echo' unary: [ :message :call | message ].
	port := server port.
	(server instVarNamed: #listener) close.
	self waitUntil: [ errors isNotEmpty and: [ (server instVarNamed: #listener) isWaitingForConnection ] ].
	self assert: server port equals: port.
	self assert: (self call: 'Echo' with: #[ 1 2 ]) payload equals: #[ 1 2 ].
	self assert: errors size equals: 1.
	self assert: errors first class equals: GRPCTransportError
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

{ #category : 'tests - start' }
GRPCServerTest >> testStartWhileStopping [
	"The stop would end the calls of the new clients."

	| started stopped |
	started := self serveSleep.
	self inBackground: [ self should: [ self call: 'Sleep' with: #[  ] ] raise: GRPCTransportError ].
	started wait.
	stopped := self inBackground: [ server stopAfterCallsWithin: 500 milliSeconds ].
	self waitUntil: [ server isRunning not ].
	self
		should: [ server start ]
		raise: Error
		whoseDescriptionIncludes: 'is stopping'
		description: 'A start during the stop'.
	self deny: (stopped waitTimeoutSeconds: 5).
	server start.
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

{ #category : 'tests' }
GRPCServerTest >> testStopAfterCallsThatTakeLongerThanASecond [
	"The server looks at its connections every second. It must not take a server that lets its calls finish for one that was saved with its image."

	| answer called started stopped |
	started := Semaphore new.
	self serve: 'Slow' unary: [ :message :call |
			started signal.
			(Delay forMilliseconds: 2500) wait.
			message ].
	called := self inBackground: [ answer := self call: 'Slow' with: #[ 1 ] ].
	started wait.
	stopped := self inBackground: [ server stopAfterCalls ].
	self deny: (stopped waitTimeoutSeconds: 10).
	self deny: (called waitTimeoutSeconds: 5).
	self assert: answer payload equals: #[ 1 ]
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
GRPCServerTest >> testStopWhileStoppingAfterCalls [
	"The second one does not wait for the calls, and both are over when it returns."

	| before started stopped |
	before := self serverProcesses size.
	started := self serveSleep.
	self inBackground: [ self should: [ self call: 'Sleep' with: #[  ] ] raise: GRPCTransportError ].
	started wait.
	stopped := self inBackground: [ server stopAfterCalls ].
	self waitUntil: [ server isRunning not ].
	self assert: [ server stop ] timeToRun < 5 seconds.
	self assert: cleaned.
	server start.
	self deny: (stopped waitTimeoutSeconds: 5).
	self assert: server isRunning.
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

{ #category : 'tests - start' }
GRPCServerTest >> testStopsWhileItCannotListen [
	"Somebody else has the port meanwhile, so the server tries again and again."

	| other port |
	server start.
	port := server port.
	other := GRPCServer new port: port.
	(server instVarNamed: #listener) close.
	[
		self waitUntil: [
				[
					other start.
					true ]
					on: GRPCTransportError
					do: [ false ] ].
		self waitUntil: [ errors isNotEmpty ].
		(Delay forMilliseconds: 300) wait.
		self assert: errors size equals: 1.
		self assert: server isRunning.
		server stop.
		self deny: server isRunning ] ensure: [ other stop ]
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

{ #category : 'tests - limits' }
GRPCServerTest >> testUnreadAnswersCountAsCalls [
	"The handlers are done, but the answers are in the memory until the clients read them."

	| first second third |
	server limits maximumCalls: 2.
	self serve: 'Echo' unary: [ :message :call | message ].
	first := self clientThatReadsNothing.
	second := self clientThatReadsNothing.
	third := self rawClient.
	{
		first.
		second } do: [ :each | self callEchoOn: 1 of: each ].
	self waitUntil: [ server openCallCount = 2 and: [ server runningCallCount = 0 ] ].
	self callEchoOn: 1 of: third.
	self assert: (third next: GRPCHTTP2RstStreamFrame) errorCode equals: GRPCHTTP2ErrorCode refusedStream.
	"One is read, one is cancelled."
	first send: (GRPCHTTP2WindowUpdateFrame streamId: 1 increment: 100).
	second send: (GRPCHTTP2RstStreamFrame streamId: 1 errorCode: GRPCHTTP2ErrorCode cancel).
	self waitUntil: [ server openCallCount = 0 ].
	"One is cut."
	self callEchoOn: 3 of: first.
	self waitUntil: [ server openCallCount = 1 ].
	first close.
	self waitUntil: [ server openCallCount = 0 ].
	self callEchoOn: 3 of: third.
	self assert: (third next: GRPCHTTP2DataFrame) payload equals: #[ 0 0 0 0 1 7 ]
]
