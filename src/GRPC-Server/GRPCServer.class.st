"
I offer services that clients in any language can call with gRPC. A message is bytes, which a protobuf library reads and writes.

	server := GRPCServer new.
	server
		service: 'demo.Echo' method: 'Say' unary: [ :message :call | message ];
		port: 50051;
		start.
	server stop

- Without port:, or with port 0, I take a free port, and port tells which one.
- I listen on this computer only. listenOnAllInterfaces opens me to the network.
- tlsSettings: gives me a certificate. Then I speak TLS only, and can ask my clients for a certificate too. Without it, nothing is encrypted.
- stop ends all calls at once. stopAfterCalls lets them finish first.
- limits holds what I allow my clients.
- onError: takes a block for the errors of my handlers. The caller never sees them.

An image that is saved while I run, and started again, holds me stopped. Its calls are gone and nothing listens until I get start.
"
Class {
	#name : 'GRPCServer',
	#superclass : 'Object',
	#instVars : [
		'methods',
		'services',
		'limits',
		'interface',
		'port',
		'listeningPort',
		'listener',
		'acceptor',
		'connections',
		'runningCallCount',
		'mutex',
		'timer',
		'session',
		'handlerPriority',
		'errorHandler',
		'isRunning',
		'allDone',
		'fileDescriptors',
		'openCallCount',
		'stopCount',
		'tlsSettings',
		'certificates',
		'handshakeErrorHandler'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'private' }
GRPCServer >> acceptConnection [
	"Answers nil when none came for a while, or after an error."

	^ [ listener waitForAcceptFor: 1 ifClosed: [ self signalListenerClosed ] ifTimedOut: nil ]
		  on: Error
		  do: [ :error |
				  self handleError: error of: self.
				  self ensureListener.
				  nil ]
]

{ #category : 'private' }
GRPCServer >> acceptConnections [

	[ self isRunning ] whileTrue: [
			self acceptConnection ifNotNil: [ :socket |
					self openConnectionOn: socket.
					self lookForConnections ] ]
]

{ #category : 'services' }
GRPCServer >> addFileDescriptorSet: aByteArray [
	"What protoc writes with --include_imports --descriptor_set_out. GRPCReflectionService shows it to clients."

	mutex critical: [ fileDescriptors := fileDescriptors withAll: aByteArray ]
]

{ #category : 'services' }
GRPCServer >> addMethod: aGRPCServerMethod [
	"Replaces the method of the same name."

	mutex critical: [
			| changed |
			"Calls look for their method at the same time, in the dictionary that was there before."
			changed := methods copy.
			changed at: aGRPCServerMethod path put: aGRPCServerMethod.
			methods := changed ]
]

{ #category : 'services' }
GRPCServer >> addService: aGRPCServerService [

	self addFileDescriptorSet: aGRPCServerService fileDescriptorSet.
	services add: aGRPCServerService.
	aGRPCServerService registerOn: self
]

{ #category : 'private' }
GRPCServer >> checkConnections [
	"Looks for clients that take too long, also while I stop and wait for calls. After the image was saved and started again, ends what is left of the calls, unless I was started meanwhile."

	self isOfThisSession ifFalse: [
		^ [ self isOfThisSession ifFalse: [ self stop ] ] forkAt: handlerPriority named: 'gRPC server end' ].
	self currentConnections do: [ :each | each checkTimeAt: GRPCClock now ].
	self lookAtCertificatesSoon.
	timer after: 1000 do: [ self checkConnections ]
]

{ #category : 'private' }
GRPCServer >> checkIsStopped [
	"A stop that began in the session before is no obstacle: start ends it."

	self isRunning ifTrue: [ self error: 'The server is running' ].
	(self isStopping and: [ session == Smalltalk session ]) ifTrue: [ self error: 'The server is stopping' ]
]

{ #category : 'accessing' }
GRPCServer >> connectionCount [
	"How many clients are connected"

	^ mutex critical: [ connections size ]
]

{ #category : 'private' }
GRPCServer >> countStopDuring: aBlock [

	mutex critical: [ stopCount := stopCount + 1 ].
	aBlock ensure: [
			mutex critical: [ stopCount := stopCount - 1 ].
			self noteProgress ]
]

{ #category : 'private' }
GRPCServer >> currentConnections [

	^ mutex critical: [ connections asArray ]
]

{ #category : 'private' }
GRPCServer >> ensureListener [
	"After an error. The virtual machine closes the socket I listen on when the system could not accept a connection, for example because it has no file left for one. Without a new socket, I would refuse everybody from then on. To try again at once would take all the time of the image."

	(Delay forMilliseconds: 100) wait.
	[ listener isWaitingForConnection or: [ listener isConnected ] ] whileFalse: [
			listener destroy.
			listener := [ self openListenerOn: listeningPort ]
				            on: GRPCTransportError
				            do: [
						            (Delay forMilliseconds: 100) wait.
						            listener ] ]
]

{ #category : 'private' }
GRPCServer >> ensureSemaphores [
	"Each socket needs three places in a table of the virtual machine. It can lose signals while it grows, so it grows before I have a client."

	| needed |
	needed := 256 + (limits maximumConnections * 3) min: 65535.
	Smalltalk vm maxExternalSemaphores ifNotNil: [ :size |
		size < needed ifTrue: [ Smalltalk vm maxExternalSemaphoresSilently: needed ] ]
]

{ #category : 'services' }
GRPCServer >> fileDescriptors [

	^ fileDescriptors
]

{ #category : 'errors' }
GRPCServer >> handleError: anError of: aCallOrConnection [
	"An error in the block of the user must not add to the first one."

	self
		try: [ errorHandler cull: anError cull: aCallOrConnection ]
		onFailure: [ :error | self traceError: error of: aCallOrConnection ]
]

{ #category : 'errors' }
GRPCServer >> handleHandshakeError: anError of: aGRPCHTTP2SecureServerConnection [

	handshakeErrorHandler ifNil: [ ^ self ].
	self
		try: [ handshakeErrorHandler cull: anError cull: aGRPCHTTP2SecureServerConnection ]
		onFailure: [ :error | self traceError: error of: aGRPCHTTP2SecureServerConnection ]
]

{ #category : 'accessing' }
GRPCServer >> handlerPriority [

	^ handlerPriority
]

{ #category : 'settings' }
GRPCServer >> handlerPriority: anInteger [
	"The priority of the processes that run the handlers. The connections have the next one, and the timer the one after it."

	self checkIsStopped.
	handlerPriority := anInteger
]

{ #category : 'calls' }
GRPCServer >> hasRoomForCall [
	"A call whose answer the client does not read still holds that answer in the memory."

	^ openCallCount < limits maximumCalls
]

{ #category : 'initialization' }
GRPCServer >> initialize [

	super initialize.
	mutex := GRPCHTTP2Mutex new.
	methods := Dictionary new.
	services := OrderedCollection new.
	fileDescriptors := GRPCFileDescriptors new.
	connections := IdentitySet new.
	limits := GRPCServerLimits new.
	port := 0.
	interface := NetNameResolver loopBackAddress.
	timer := GRPCServerTimer new.
	handlerPriority := Processor userSchedulingPriority.
	errorHandler := [ :error :call | self traceError: error of: call ].
	allDone := Semaphore new.
	runningCallCount := openCallCount := stopCount := 0.
	isRunning := false
]

{ #category : 'settings' }
GRPCServer >> interface: aSocketAddress [
	"The address of this computer to listen on, four bytes of IPv4"

	self checkIsStopped.
	interface := aSocketAddress
]

{ #category : 'testing' }
GRPCServer >> isOfThisSession [
	"Whether the image was not started again since I was"

	^ session == Smalltalk session
]

{ #category : 'testing' }
GRPCServer >> isRunning [
	"A server that was saved with its image is not running when the image starts again: its sockets belong to the session before."

	^ isRunning and: [ self isOfThisSession ]
]

{ #category : 'private' }
GRPCServer >> isStopping [
	"Whether a stop still waits for calls, or closes connections"

	^ stopCount > 0
]

{ #category : 'accessing' }
GRPCServer >> limits [

	^ limits
]

{ #category : 'settings' }
GRPCServer >> listenOnAllInterfaces [
	"Other computers can then connect. Without tlsSettings: nothing is encrypted, and I do not know who calls."

	self interface: #[ 0 0 0 0 ]
]

{ #category : 'private' }
GRPCServer >> lookAtCertificates [
	"The block of the user runs when the certificates are free again, for it can take long."

	| failure |
	[ certificates look ]
		on: Error
		do: [ :error | failure := error freeze ].
	failure ifNotNil: [ self handleError: failure of: self ]
]

{ #category : 'private' }
GRPCServer >> lookAtCertificatesSoon [
	"The process of the timer must not wait for a file, nor for the block of the user."

	certificates ifNotNil: [ [ self lookAtCertificates ] forkAt: handlerPriority + 1 named: 'gRPC server certificate' ]
]

{ #category : 'private' }
GRPCServer >> lookForConnections [
	"The virtual machine hands over one connection each time it looks at its sockets, and while the image has work it looks only some fifty times a second. The next ones wait in a queue of the system, which turns away what comes when it is full: on macOS there are 128 places, whatever I ask for. Clients that connect and leave at once fill it between two looks.

	So I make the virtual machine look now, and again each millisecond until no connection has come for a while. To give up the processor for no time does that."

	| end |
	end := GRPCClock now + 20.
	[
		ProcessorScheduler relinquishProcessorForMicroseconds: 0.
		listener isConnected or: [ GRPCClock now >= end ] ] whileFalse: [
		listener waitForConnectionFor: 0.001 ifClosed: [ ^ self ] ifTimedOut: [ ] ]
]

{ #category : 'calls' }
GRPCServer >> methodFor: aGRPCServerCall [

	^ methods at: aGRPCServerCall path ifAbsent: [
			  | template |
			  template := (self offersService: aGRPCServerCall serviceName)
				              ifTrue: [ 'unknown method {2} for service {1}' ]
				              ifFalse: [ 'unknown service {1}' ].
			  GRPCStatusError signalCode: 12 message: (template format: {
						   aGRPCServerCall serviceName.
						   aGRPCServerCall methodName }) ]
]

{ #category : 'accessing' }
GRPCServer >> methods [
	"All that I offer"

	^ methods values
]

{ #category : 'private' }
GRPCServer >> newConnectionOn: aSocket [

	^ certificates
		  ifNil: [ GRPCHTTP2ServerConnection server: self stream: (ZdcSocketStream on: aSocket) ]
		  ifNotNil: [
		  GRPCHTTP2SecureServerConnection
			  server: self
			  stream: (GRPCHTTP2SecureStream on: aSocket context: certificates context host: '') ]
]

{ #category : 'calls' }
GRPCServer >> noteCallOver [
	"The handler has ended, and nothing of the answer is left to write."

	mutex critical: [ openCallCount := openCallCount - 1 ]
]

{ #category : 'calls' }
GRPCServer >> noteCallStarted [

	mutex critical: [
			runningCallCount := runningCallCount + 1.
			openCallCount := openCallCount + 1 ]
]

{ #category : 'private' }
GRPCServer >> noteClosed: aGRPCHTTP2ServerConnection [

	mutex critical: [ connections remove: aGRPCHTTP2ServerConnection ifAbsent: [ ] ].
	self noteProgress
]

{ #category : 'calls' }
GRPCServer >> noteHandlerDone [

	mutex critical: [ runningCallCount := runningCallCount - 1 ].
	self noteProgress
]

{ #category : 'private' }
GRPCServer >> noteProgress [

	isRunning ifFalse: [ allDone signal ]
]

{ #category : 'testing' }
GRPCServer >> offersService: aString [

	^ methods anySatisfy: [ :each | each serviceName = aString ]
]

{ #category : 'errors' }
GRPCServer >> onError: aBlock [
	"The block gets an error that a handler did not handle, before the stack unwinds, and the call. Without it, the error goes to the Transcript."

	errorHandler := aBlock
]

{ #category : 'errors' }
GRPCServer >> onHandshakeError: aBlock [
	"The block gets the error that ended a TLS handshake, and the GRPCHTTP2SecureServerConnection, which knows its remoteAddress. Without it nobody is told, for anybody can cause such errors, and as many as they like."

	handshakeErrorHandler := aBlock
]

{ #category : 'accessing' }
GRPCServer >> openCallCount [
	"How many calls have a handler that runs, or an answer that the client has not taken yet"

	^ openCallCount
]

{ #category : 'private' }
GRPCServer >> openConnectionOn: aSocket [
	"Setting the option fails when the client is already gone."

	| connection |
	self connectionCount >= limits maximumConnections ifTrue: [ ^ aSocket destroy ].
	[
		aSocket sendWithoutDelay.
		connection := self newConnectionOn: aSocket ]
		on: Error
		do: [ ^ aSocket destroy ].
	mutex critical: [ connections add: connection ].
	connection start
]

{ #category : 'private' }
GRPCServer >> openListenerOn: aPortNumber [

	| socket |
	socket := GRPCServerSocket newTCP.
	[
		socket
			setOption: 'SO_REUSEADDR' value: 1;
			listenOn: aPortNumber backlogSize: 1024 interface: interface ]
		on: Error
		do: [ :error |
				socket destroy.
				GRPCTransportError signal: ('The server cannot listen on port {1}: {2}' format: {
							 aPortNumber.
							 error messageText }) ].
	^ socket
]

{ #category : 'accessing' }
GRPCServer >> port [
	"The port I listen on. Before I start, the one I was given."

	^ self isRunning
		  ifTrue: [ listeningPort ]
		  ifFalse: [ port ]
]

{ #category : 'settings' }
GRPCServer >> port: anInteger [
	"0 takes a free port each time I start."

	self checkIsStopped.
	port := anInteger
]

{ #category : 'settings' }
GRPCServer >> reloadCertificate [
	"Takes the files and the settings of now for the next connections. Without me, I notice a change within a few seconds. Send me to know at once whether it can be used: if not, I signal a GRPCTLSError and keep the certificate that I have."

	(certificates isNotNil and: [ self isRunning ]) ifFalse: [ self error: 'The server does not run with TLS' ].
	certificates reload
]

{ #category : 'calls' }
GRPCServer >> runCall: aGRPCServerCall [
	"A handler that ends its own process gives no answer. Neither does one that is ended because its call is over, and then the status goes nowhere."

	| status |
	status := GRPCStatus code: 2 message: 'The handler ended without an answer' details: nil.
	[ status := self statusAfter: aGRPCServerCall ] ensure: [ aGRPCServerCall endWithStatus: status ]
]

{ #category : 'calls' }
GRPCServer >> runStream: aGRPCHTTP2ServerStream [
	"A process of its own runs this for each request."

	aGRPCHTTP2ServerStream request isGRPC ifFalse: [ ^ self turnAway: aGRPCHTTP2ServerStream ].
	self runCall: (GRPCServerCall stream: aGRPCHTTP2ServerStream maximumMessageSize: limits maximumMessageSize timer: timer)
]

{ #category : 'accessing' }
GRPCServer >> runningCallCount [
	"How many handlers run now"

	^ runningCallCount
]

{ #category : 'services' }
GRPCServer >> service: serviceString method: methodString bidirectional: aBlock [
	"The block takes the call, with which it receives and sends."

	self addMethod: (GRPCBidirectionalMethod service: serviceString method: methodString handler: aBlock)
]

{ #category : 'services' }
GRPCServer >> service: serviceString method: methodString clientStreaming: aBlock [
	"The block takes the call, from which it receives, and answers one message."

	self addMethod: (GRPCClientStreamingMethod service: serviceString method: methodString handler: aBlock)
]

{ #category : 'services' }
GRPCServer >> service: serviceString method: methodString serverStreaming: aBlock [
	"The block takes a message and the call, with which it sends."

	self addMethod: (GRPCServerStreamingMethod service: serviceString method: methodString handler: aBlock)
]

{ #category : 'services' }
GRPCServer >> service: serviceString method: methodString unary: aBlock [
	"The block takes a message and, if it wants, the call. It answers one message."

	self addMethod: (GRPCUnaryMethod service: serviceString method: methodString handler: aBlock)
]

{ #category : 'accessing' }
GRPCServer >> services [

	^ services
]

{ #category : 'private' }
GRPCServer >> signalListenerClosed [
	"The virtual machine no longer knows the reason."

	GRPCTransportError signal:
		('The system could not accept a connection, maybe because too many files are open. The server listens on port {1} again as soon as it can'
			 format: { listeningPort })
]

{ #category : 'starting' }
GRPCServer >> start [
	"Returns once I listen. Signals GRPCTransportError when the port is taken, GRPCTLSError when the certificate or its key cannot be used, and an Error while I run or stop."

	self checkIsStopped.
	"What is left when the image was saved while I ran"
	(isRunning or: [ self isStopping ]) ifTrue: [ self stop ].
	self ensureSemaphores.
	certificates := tlsSettings ifNotNil: [ GRPCServerCertificates settings: tlsSettings ].
	listener := self openListenerOn: port.
	listeningPort := listener localPort.
	session := Smalltalk session.
	isRunning := true.
	timer startAt: handlerPriority + 2.
	timer after: 1000 do: [ self checkConnections ].
	acceptor := [ self acceptConnections ] forkAt: handlerPriority + 2 named: 'gRPC server, accepting connections'.
	services do: [ :each | each serverStarted ]
]

{ #category : 'calls' }
GRPCServer >> statusAfter: aGRPCServerCall [
	"Runs the handler. The caller learns what the handler says on purpose, and nothing about another error."

	^ self
		  try: [
				  [
					  aGRPCServerCall open.
					  (self methodFor: aGRPCServerCall) runWith: aGRPCServerCall.
					  GRPCStatus ok ]
					  on: GRPCStatusError
					  do: [ :error | error status ] ]
		  onFailure: [ :error |
				  self handleError: error of: aGRPCServerCall.
				  GRPCStatus code: 2 message: 'The handler of the call failed' details: nil ]
]

{ #category : 'stopping' }
GRPCServer >> stop [
	"Ends all calls at once, and closes everything. Returns when the handlers have run their ensure: blocks, or after cleanupSeconds of my limits. A handler can send me: its own call ends too."

	self stopAfter: [ ]
]

{ #category : 'stopping' }
GRPCServer >> stopAfter: aBlock [
	"The block waits for the calls, as long as it wants. A process of its own does the work, because the one that asks may belong to a call that ends. Its priority is not under the one that asks, so that it is gone when I return.

	I return when no other stop is under way either, so that I can be started again."

	| done |
	done := Semaphore new.
	[
		[
			self countStopDuring: [
					self stopListening.
					aBlock value.
					self stopConnections ].
			self waitUntil: [ self isStopping not ] within: limits cleanupSeconds seconds ] ensure: [ done signal ] ]
		forkAt: (handlerPriority + 1 max: Processor activePriority)
		named: 'gRPC server stopping'.
	done wait
]

{ #category : 'stopping' }
GRPCServer >> stopAfterCalls [
	"Takes no new call, and lets those that run finish, for 30 seconds at most."

	self stopAfterCallsWithin: 30 seconds
]

{ #category : 'stopping' }
GRPCServer >> stopAfterCallsWithin: aDuration [
	"Takes no new call, and lets those that run finish. Ends what still runs after that time."

	self stopAfter: [
			services do: [ :each | each serverStopping ].
			self currentConnections do: [ :each | each drain ].
			self waitUntil: [ connections isEmpty ] within: aDuration ]
]

{ #category : 'private' }
GRPCServer >> stopConnections [

	timer stop.
	self currentConnections do: [ :each | each stop ].
	self waitUntil: [ connections isEmpty and: [ runningCallCount = 0 ] ] within: limits cleanupSeconds seconds
]

{ #category : 'private' }
GRPCServer >> stopListening [

	isRunning := false.
	acceptor ifNotNil: [ acceptor terminate ].
	listener ifNotNil: [ listener destroy ].
	acceptor := listener := nil
]

{ #category : 'settings' }
GRPCServer >> tlsSettings [
	"nil when I do not encrypt"

	^ tlsSettings
]

{ #category : 'settings' }
GRPCServer >> tlsSettings: aGRPCTLSServerSettingsOrNil [
	"With settings, I only speak TLS, and a client in the clear gets no answer. The settings themselves can change while I run."

	self checkIsStopped.
	tlsSettings := aGRPCTLSServerSettingsOrNil
]

{ #category : 'errors' }
GRPCServer >> traceError: anError of: aCallOrConnection [

	self traceCr: ('gRPC server, {1}: {2}' format: {
				 aCallOrConnection.
				 anError description })
]

{ #category : 'errors' }
GRPCServer >> try: aBlock onFailure: failureBlock [
	"For the code of the user. A Halt, or an Exception that is no Error, ends a virtual machine without a window when nobody handles it, and the calls of all clients with it. In an image with a window it opens the debugger, as a breakpoint is meant to. A Warning only leaves a trace, and its process goes on."

	^ [
		  aBlock
			  on: Halt , UnhandledError
			  do: [ :unhandled |
					  ((Warning handles: unhandled exception) or: [ Smalltalk isInteractive ])
						  ifTrue: [ unhandled pass ]
						  ifFalse: [ failureBlock value: unhandled exception ] ] ]
		  on: Error
		  do: failureBlock
]

{ #category : 'calls' }
GRPCServer >> turnAway: aGRPCHTTP2ServerStream [
	"What is not gRPC gets the status that gRPC over HTTP/2 names, 415, and a text for a person who tries it with a browser. The request comes first, for it could be malformed."

	| text |
	text := 'This server answers gRPC only: POST with the content-type application/grpc.' , String lf.
	aGRPCHTTP2ServerStream
		skipRequestUpTo: 65536;
		sendHeaders: {
				(':status' -> '415').
				('content-type' -> 'text/plain').
				('content-length' -> text size printString) }
		waking: false;
		send: text asByteArray waking: false;
		endWithoutHeaders
]

{ #category : 'private' }
GRPCServer >> waitUntil: aBlock within: aDuration [

	| start |
	start := GRPCClock now.
	[ aBlock value or: [ GRPCClock now - start >= aDuration asMilliSeconds ] ] whileFalse: [
		allDone waitTimeoutMilliseconds: 50 ]
]
