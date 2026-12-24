"
I am the Pharo server that the interoperability cases call. interop/run.sh starts me in an image of my own:

	GRPCInteropServer runFromEnvironment

I offer the test service, the health service and reflection on one port. On another I take the plain HTTP requests of a test that drives the health service, the same two as interop/health:

	/set?service=NAME&status=SERVING   sets a status
	/ended?service=NAME                waits for one watch of the service to end, and answers why
	/left                              answers how many connections and calls the server has
	/stop                              stops the server and answers what is left of it
"
Class {
	#name : 'GRPCInteropServer',
	#superclass : 'Object',
	#instVars : [
		'server',
		'health',
		'driver'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'running' }
GRPCInteropServer class >> runFromEnvironment [
	"Runs until the process of the image is killed."

	self new
		port: (OSEnvironment current at: 'INTEROP_PORT' ifAbsent: [ '0' ]) asInteger;
		start;
		showPorts.
	Semaphore new wait
]

{ #category : 'private' }
GRPCInteropServer >> answer: aZnRequest [

	| path |
	path := aZnRequest uri firstPathSegment.
	path = 'set' ifTrue: [ ^ self setStatusFrom: aZnRequest uri ].
	path = 'ended' ifTrue: [ ^ self endOfWatchFrom: aZnRequest uri ].
	path = 'left' ifTrue: [ ^ ZnResponse ok: (ZnEntity text: self whatIsLeft) ].
	path = 'stop' ifTrue: [
			server stop.
			^ ZnResponse ok: (ZnEntity text: self whatIsLeft) ].
	^ ZnResponse notFound: aZnRequest uri
]

{ #category : 'private' }
GRPCInteropServer >> endOfWatchFrom: aZnUrl [
	"504 is what interop/health answers too when the watch goes on."

	| reason |
	reason := health endOfWatch: (aZnUrl queryAt: 'service').
	^ ZnResponse new
		  statusLine: (ZnStatusLine code: (reason ifNil: [ 504 ] ifNotNil: [ 200 ]));
		  entity: (ZnEntity text: (reason ifNil: [ 'the watch goes on' ]));
		  yourself
]

{ #category : 'private' }
GRPCInteropServer >> freePort [
	"One that was free a moment ago. Zinc does not take 0 for any."

	| socket |
	socket := Socket newTCP.
	^ [
		  socket listenOn: 0 backlogSize: 1 interface: NetNameResolver loopBackAddress.
		  socket localPort ] ensure: [ socket destroy ]
]

{ #category : 'initialization' }
GRPCInteropServer >> initialize [

	super initialize.
	health := GRPCInteropHealthService new.
	server := GRPCServer new.
	server
		addService: GRPCInteropService new;
		addService: GRPCInteropEchoService new;
		addService: health;
		addService: GRPCReflectionService new
]

{ #category : 'accessing' }
GRPCInteropServer >> port: anInteger [
	"0 takes a free port."

	server port: anInteger
]

{ #category : 'accessing' }
GRPCInteropServer >> server [

	^ server
]

{ #category : 'private' }
GRPCInteropServer >> setStatusFrom: aZnUrl [

	(aZnUrl queryAt: 'status') = 'SERVING'
		ifTrue: [ health beServing: (aZnUrl queryAt: 'service') ]
		ifFalse: [ health beNotServing: (aZnUrl queryAt: 'service') ].
	^ ZnResponse ok: (ZnEntity text: 'set')
]

{ #category : 'starting' }
GRPCInteropServer >> showPorts [
	"For run.sh, as interop/health says it"

	Stdio stdout
		nextPutAll: ('listening on {1}, driven on {2}' format: {
						 server port.
						 driver port });
		lf;
		flush
]

{ #category : 'starting' }
GRPCInteropServer >> start [

	server start.
	driver := ZnServer on: self freePort.
	driver bindingAddress: NetNameResolver loopBackAddress.
	driver delegate: (ZnValueDelegate with: [ :request | self answer: request ]).
	driver start
]

{ #category : 'starting' }
GRPCInteropServer >> stop [

	driver stop.
	server stop
]

{ #category : 'accessing' }
GRPCInteropServer >> urlOfDriver [

	^ 'http://127.0.0.1:' , driver port printString
]

{ #category : 'private' }
GRPCInteropServer >> whatIsLeft [
	"For a test that has just closed its connections. A call counts until nothing of its answer is left either."

	| processes |
	processes := Process allInstances select: [ :each | each isTerminated not and: [ each name beginsWith: 'gRPC server' ] ].
	^ '{1} connections, {2} calls, {3} processes' format: {
			  server connectionCount.
			  server openCallCount.
			  processes size }
]
