"
I give a test a server on a free port of this computer, and clients for it: the client of this library, and one that is driven frame by frame.

	testEcho
		self serve: 'Say' unary: [ :message :call | message ].
		self assert: (self call: 'Say' with: #[ 1 ]) payload equals: #[ 1 ]

After each test I stop the server, and check that it leaves nothing. The errors of the handlers are in errors.
"
Class {
	#name : 'GRPCServerTestCase',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'clients',
		'errors'
	],
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'testing' }
GRPCServerTestCase class >> isAbstract [

	^ self == GRPCServerTestCase
]

{ #category : 'helpers' }
GRPCServerTestCase >> assertNothingIsLeft [

	self assert: server connectionCount equals: 0.
	self assert: server runningCallCount equals: 0.
	self assert: server openCallCount equals: 0
]

{ #category : 'helpers' }
GRPCServerTestCase >> call: aString with: aByteArray [

	^ self channel executeUnaryRequest: (self request: aString with: aByteArray)
]

{ #category : 'helpers' }
GRPCServerTestCase >> channel [

	^ GRPCChannel endpoint: (GRPCEndpoint scheme: 'http' host: '127.0.0.1' port: server port) transport: GRPCHTTP2Transport new
]

{ #category : 'helpers' }
GRPCServerTestCase >> connectRawClient [

	^ GRPCHTTP2RawClient connectTo: server port
]

{ #category : 'helpers' }
GRPCServerTestCase >> ensureStarted [

	server isRunning ifFalse: [ server start ]
]

{ #category : 'helpers' }
GRPCServerTestCase >> newRawClient [
	"One that has sent nothing yet"

	| client |
	self ensureStarted.
	client := self connectRawClient.
	clients add: client.
	^ client
]

{ #category : 'running' }
GRPCServerTestCase >> newServer [

	^ GRPCServer new
]

{ #category : 'helpers' }
GRPCServerTestCase >> rawClient [

	^ self newRawClient
		  greet;
		  yourself
]

{ #category : 'helpers' }
GRPCServerTestCase >> request: aString with: aByteArray [
	"The deadline is for a test that would wait without end."

	^ (GRPCRequest service: 'demo.Test' method: aString payload: aByteArray)
		  timeoutNanos: 5 * 1000 * 1000 * 1000;
		  yourself
]

{ #category : 'helpers' }
GRPCServerTestCase >> serve: aString bidirectional: aBlock [

	server service: 'demo.Test' method: aString bidirectional: aBlock.
	self ensureStarted
]

{ #category : 'helpers' }
GRPCServerTestCase >> serve: aString clientStreaming: aBlock [

	server service: 'demo.Test' method: aString clientStreaming: aBlock.
	self ensureStarted
]

{ #category : 'helpers' }
GRPCServerTestCase >> serve: aString serverStreaming: aBlock [

	server service: 'demo.Test' method: aString serverStreaming: aBlock.
	self ensureStarted
]

{ #category : 'helpers' }
GRPCServerTestCase >> serve: aString unary: aBlock [

	server service: 'demo.Test' method: aString unary: aBlock.
	self ensureStarted
]

{ #category : 'accessing' }
GRPCServerTestCase >> server [

	^ server
]

{ #category : 'helpers' }
GRPCServerTestCase >> serverProcesses [

	^ Process allSubInstances select: [ :each | (#( 'gRPC server' 'HTTP/2 ' ) anySatisfy: [ :prefix | each name beginsWith: prefix ]) and: [ each isTerminated not ] ]
]

{ #category : 'running' }
GRPCServerTestCase >> setUp [

	super setUp.
	clients := OrderedCollection new.
	errors := OrderedCollection new.
	server := self newServer.
	server onError: [ :error :call | errors add: error freeze ]
]

{ #category : 'helpers' }
GRPCServerTestCase >> stream: aString during: aBlock [

	^ self channel
		  openStream: ((GRPCRequest service: 'demo.Test' method: aString)
				   timeoutNanos: 5 * 1000 * 1000 * 1000;
				   yourself)
		  during: aBlock
]

{ #category : 'running' }
GRPCServerTestCase >> tearDown [
	"What is left of the server fails the test."

	clients do: [ :each | each close ].
	server stop.
	self assertNothingIsLeft.
	super tearDown
]

{ #category : 'helpers' }
GRPCServerTestCase >> waitUntil: aBlock [
	"For what the server does on its own time"

	| start |
	start := Time millisecondClockValue.
	[ aBlock value ] whileFalse: [
			(Time millisecondsSince: start) > 5000 ifTrue: [ self fail: 'It did not happen in five seconds' ].
			(Delay forMilliseconds: 5) wait ]
]
