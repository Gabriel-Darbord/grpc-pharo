"
I am the Pharo server that the interoperability cases call. interop/run.sh starts me in an image of my own:

	GRPCInteropServer runFromEnvironment

I offer the test service, the health service and reflection on one port. When I am given the directory of interop/tls, I offer the same over TLS on three more, with the certificate that is there. They differ in what they want of a client: one asks for no certificate, one asks for one, and one requires one.

On another port I take the plain HTTP requests of a test. The first two are those of interop/health:

	/set?service=NAME&status=SERVING   sets a status
	/ended?service=NAME                waits for one watch of the service to end, and answers why
	/refusal?wait=1                    waits for a handshake to fail, and answers why; wait=0 forgets those of before
	/left                              answers how many connections, calls and sessions of OpenSSL the servers have
	/stop                              stops the servers and answers what is left of them
"
Class {
	#name : 'GRPCInteropServer',
	#superclass : 'Object',
	#instVars : [
		'server',
		'health',
		'driver',
		'secureServers',
		'refusals'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'running' }
GRPCInteropServer class >> runFromEnvironment [
	"Runs until the process of the image is killed."

	| server variables |
	variables := OSEnvironment current.
	server := self new.
	server port: (variables at: 'INTEROP_PORT' ifAbsent: [ '0' ]) asInteger.
	variables at: 'INTEROP_TLS_CASES' ifPresent: [ :directory | server certificatesIn: directory asFileReference ].
	server
		start;
		showPorts.
	Semaphore new wait
]

{ #category : 'private' }
GRPCInteropServer >> addServerFor: aString in: aFileReference with: aBlock [

	| settings |
	settings := GRPCTLSServerSettings certificateFile: aFileReference / 'server.pem' keyFile: aFileReference / 'server.key'.
	aBlock value: settings.
	secureServers at: aString put: (self newServer
			 tlsSettings: settings;
			 onHandshakeError: [ :error | refusals nextPut: error description ];
			 yourself)
]

{ #category : 'private' }
GRPCInteropServer >> answer: aZnRequest [

	| path |
	path := aZnRequest uri firstPathSegment.
	path = 'set' ifTrue: [ ^ self setStatusFrom: aZnRequest uri ].
	path = 'ended' ifTrue: [ ^ self endOfWatchFrom: aZnRequest uri ].
	path = 'refusal' ifTrue: [ ^ self refusalFrom: aZnRequest uri ].
	path = 'left' ifTrue: [ ^ ZnResponse ok: (ZnEntity text: self whatIsLeft) ].
	path = 'stop' ifTrue: [ ^ ZnResponse ok: (ZnEntity text: self whatIsLeftAfterStop) ].
	^ ZnResponse notFound: aZnRequest uri
]

{ #category : 'accessing' }
GRPCInteropServer >> certificatesIn: aFileReference [
	"The directory where interop/tls has written the certificate of the servers and the authority of their clients. Without it, there are no servers over TLS."

	| authorities |
	authorities := aFileReference / 'authority.pem'.
	self
		addServerFor: 'not asked' in: aFileReference with: [ :settings | settings askForNoClientCertificate ];
		addServerFor: 'asked' in: aFileReference with: [ :settings | settings askForClientCertificatesOf: authorities ];
		addServerFor: 'required' in: aFileReference with: [ :settings | settings requireClientCertificatesOf: authorities ]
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
	refusals := SharedQueue new.
	server := self newServer.
	secureServers := OrderedDictionary new
]

{ #category : 'initialization' }
GRPCInteropServer >> newServer [

	^ GRPCServer new
		  addService: GRPCInteropService new;
		  addService: GRPCInteropEchoService new;
		  addService: health;
		  addService: GRPCReflectionService new;
		  yourself
]

{ #category : 'accessing' }
GRPCInteropServer >> port: anInteger [
	"0 takes a free port."

	server port: anInteger
]

{ #category : 'private' }
GRPCInteropServer >> processes [
	"Those of the servers and of their connections"

	^ Process allInstances select: [ :each |
		  each isTerminated not and: [ #( 'gRPC server' 'HTTP/2 ' ) anySatisfy: [ :start | each name beginsWith: start ] ] ]
]

{ #category : 'private' }
GRPCInteropServer >> refusalFrom: aZnUrl [
	"Why a handshake failed. The client can know it before the server does."

	(aZnUrl queryAt: 'wait') = '0' ifTrue: [
			refusals removeAll.
			^ ZnResponse ok: (ZnEntity text: 'forgotten') ].
	^ ZnResponse ok: (ZnEntity text: ([ refusals next ] valueWithin: 5 seconds onTimeout: [ 'no handshake failed' ]))
]

{ #category : 'accessing' }
GRPCInteropServer >> secureServerFor: aString [
	"What it wants of a client: 'not asked', 'asked' or 'required'"

	^ secureServers at: aString
]

{ #category : 'accessing' }
GRPCInteropServer >> server [

	^ server
]

{ #category : 'private' }
GRPCInteropServer >> servers [

	^ { server } , secureServers values
]

{ #category : 'private' }
GRPCInteropServer >> setStatusFrom: aZnUrl [

	(aZnUrl queryAt: 'status') = 'SERVING'
		ifTrue: [ health beServing: (aZnUrl queryAt: 'service') ]
		ifFalse: [ health beNotServing: (aZnUrl queryAt: 'service') ].
	^ ZnResponse ok: (ZnEntity text: 'set')
]

{ #category : 'private' }
GRPCInteropServer >> showLine: aString [

	Stdio stdout
		nextPutAll: aString;
		lf;
		flush
]

{ #category : 'starting' }
GRPCInteropServer >> showPorts [
	"For run.sh, as interop/health says it"

	secureServers ifNotEmpty: [ self showLine: 'over TLS on ' , (' ' join: (secureServers values collect: [ :each | each port ])) ].
	self showLine: ('listening on {1}, driven on {2}' format: {
				 server port.
				 driver port })
]

{ #category : 'starting' }
GRPCInteropServer >> start [

	self servers do: [ :each | each start ].
	driver := ZnServer on: self freePort.
	driver bindingAddress: NetNameResolver loopBackAddress.
	driver delegate: (ZnValueDelegate with: [ :request | self answer: request ]).
	driver start
]

{ #category : 'starting' }
GRPCInteropServer >> stop [

	driver stop.
	self servers do: [ :each | each stop ]
]

{ #category : 'accessing' }
GRPCInteropServer >> urlOfDriver [

	^ 'http://127.0.0.1:' , driver port printString
]

{ #category : 'private' }
GRPCInteropServer >> whatIsLeft [
	"For a test that has just closed its connections. A call counts until nothing of its answer is left either, and a session until its memory in OpenSSL is free."

	| sessions |
	sessions := H2ServerTLSSession allInstances reject: [ :each | each isFree ].
	^ '{1} connections, {2} calls, {3} processes, {4} sessions' format: {
			  (self servers sumNumbers: [ :each | each connectionCount ]).
			  (self servers sumNumbers: [ :each | each openCallCount ]).
			  self processes size.
			  sessions size }
]

{ #category : 'private' }
GRPCInteropServer >> whatIsLeftAfterStop [
	"The process that reads a connection can need a moment more than the connection, to end."

	| start |
	self servers do: [ :each | each stop ].
	start := Time millisecondClockValue.
	[ self processes isEmpty or: [ (Time millisecondsSince: start) > 2000 ] ] whileFalse: [ (Delay forMilliseconds: 10) wait ].
	^ self whatIsLeft
]
