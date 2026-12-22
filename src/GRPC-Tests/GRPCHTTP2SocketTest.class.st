"
I run calls against a real socket on this machine, whose other end does not do what the client waits for.
"
Class {
	#name : 'GRPCHTTP2SocketTest',
	#superclass : 'TestCase',
	#instVars : [
		'listener',
		'serverProcess',
		'serverEnding',
		'transport'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCHTTP2SocketTest >> assertDeadlineStops: aGRPCRequest scheme: aString [
	"The default timeout of the sockets is much longer, so only the deadline can end the call this early."

	| start |
	start := Time millisecondClockValue.
	self
		should: [
			(GRPCChannel
				 endpoint: (GRPCEndpoint scheme: aString host: '127.0.0.1' port: listener localPort)
				 transport: transport) executeUnaryRequest: aGRPCRequest ]
		raise: GRPCDeadlineExceeded
		whoseDescriptionIncludes: '/test.Service/Call'
		description: 'The error names the call'.
	self assert: (Time millisecondsSince: start) < 5000.
	self assertServerDidItsPart
]

{ #category : 'helpers' }
GRPCHTTP2SocketTest >> assertServerDidItsPart [

	self assert: serverEnding equals: nil
]

{ #category : 'helpers' }
GRPCHTTP2SocketTest >> request: aByteArray [

	^ (GRPCRequest service: 'test.Service' method: 'Call' payload: aByteArray)
		  timeoutNanos: 300 * 1000000;
		  yourself
]

{ #category : 'helpers' }
GRPCHTTP2SocketTest >> serve: aBlock [
	"The block takes the socket of the server, once the client has connected. A test asserts afterwards that it did not fail: a client also waits for a server that is broken."

	serverEnding := 'nobody connected'.
	serverProcess := [
	                 (listener waitForAcceptFor: 10) ifNotNil: [ :socket |
		                 serverEnding := nil.
		                 [ [ aBlock value: socket ] on: Error do: [ :error | serverEnding := error description ] ] ensure: [ socket destroy ] ] ] newProcess.
	serverProcess
		priority: Processor activePriority + 1;
		resume
]

{ #category : 'initialization' }
GRPCHTTP2SocketTest >> setUp [

	super setUp.
	listener := Socket newTCP.
	listener listenOn: 0 backlogSize: 8 interface: NetNameResolver loopBackAddress.
	transport := GRPCHTTP2Transport new
]

{ #category : 'initialization' }
GRPCHTTP2SocketTest >> tearDown [

	serverProcess ifNotNil: [ serverProcess terminate ].
	listener destroy.
	super tearDown
]

{ #category : 'tests' }
GRPCHTTP2SocketTest >> testReadsAnEmptyFrameThatComesAlone [
	"The acknowledgment of SETTINGS has no payload, and nothing follows it for a while."

	| response |
	self serve: [ :socket |
		{
			(GRPCHTTP2SettingsFrame settings: GRPCHTTP2Settings new).
			GRPCHTTP2SettingsFrame acknowledgment.
			(GRPCHTTP2HeadersFrame
				 streamId: 1
				 headers: {
						 (':status' -> '200').
						 ('content-type' -> 'application/grpc').
						 ('grpc-status' -> '5') }
				 endStream: true) } do: [ :each |
			socket sendData: (ByteArray streamContents: [ :stream | GRPCHTTP2FrameWriter new writeFrame: each on: stream ]).
			(Delay forMilliseconds: 100) wait ].
		(Delay forSeconds: 10) wait ].
	response := (GRPCChannel
		             endpoint: (GRPCEndpoint scheme: 'http' host: '127.0.0.1' port: listener localPort)
		             transport: transport) executeUnaryRequest: (GRPCRequest service: 'test.Service' method: 'Call' payload: #[ 1 ]).
	self assert: response status code equals: 5.
	self assertServerDidItsPart
]

{ #category : 'tests' }
GRPCHTTP2SocketTest >> testStopsACallThatWaitsToRead [
	"The server never says anything."

	self serve: [ :socket | (Delay forSeconds: 10) wait ].
	self assertDeadlineStops: (self request: #[ 1 ]) scheme: 'http'
]

{ #category : 'tests' }
GRPCHTTP2SocketTest >> testStopsACallThatWaitsToWrite [
	"The server gives all the credit there is, then does not read. The request is too large for the buffers of the system."

	| bytes |
	bytes := ByteArray streamContents: [ :stream |
		         GRPCHTTP2FrameWriter new
			         writeFrame: (GRPCHTTP2SettingsFrame settings: (GRPCHTTP2Settings withAssociation: 4 -> 16r7FFFFFFF)) on: stream;
			         writeFrame: (GRPCHTTP2WindowUpdateFrame streamId: 0 increment: 16r7FFF0000) on: stream ].
	self serve: [ :socket |
		socket sendData: bytes.
		(Delay forSeconds: 10) wait ].
	self assertDeadlineStops: (self request: (ByteArray new: 32 * 1024 * 1024)) scheme: 'http'
]

{ #category : 'tests' }
GRPCHTTP2SocketTest >> testStopsACallWhoseServerKeepsTalking [
	"Each wait for the server is short, but the call as a whole is not."

	| ping settings |
	settings := ByteArray streamContents: [ :stream |
		            GRPCHTTP2FrameWriter new writeFrame: (GRPCHTTP2SettingsFrame settings: GRPCHTTP2Settings new) on: stream ].
	ping := ByteArray streamContents: [ :stream |
		        GRPCHTTP2FrameWriter new writeFrame: (GRPCHTTP2PingFrame ack: true payload1: 0 payload2: 0) on: stream ].
	self serve: [ :socket |
		socket sendData: settings.
		[ 200 timesRepeat: [
			socket sendData: ping.
			(Delay forMilliseconds: 50) wait ] ] on: NetworkError do: [ :error | "the client left" ] ].
	self assertDeadlineStops: (self request: #[ 1 ]) scheme: 'http'
]

{ #category : 'tests' }
GRPCHTTP2SocketTest >> testStopsTheHandshakeOfTls [

	self serve: [ :socket | (Delay forSeconds: 10) wait ].
	self assertDeadlineStops: (self request: #[ 1 ]) scheme: 'https'
]

{ #category : 'tests' }
GRPCHTTP2SocketTest >> testClosesTheSocketOfTheCallItStops [
	"A frame may be cut in the middle, so nobody may use the connection again."

	| connection stream |
	self serve: [ :socket | (Delay forSeconds: 10) wait ].
	stream := ZdcSocketStream openConnectionToHost: NetNameResolver loopBackAddress port: listener localPort.
	connection := GRPCHTTP2Connection endpoint: (GRPCEndpoint scheme: 'http' host: '127.0.0.1' port: listener localPort) stream: stream.
	self
		should: [ connection executeUnaryRequest: (self request: #[ 1 ]) defaultMetadata: GRPCMetadata new userAgent: nil ]
		raise: GRPCDeadlineExceeded.
	self assertServerDidItsPart.
	self deny: connection isUsable.
	self assert: stream socket isNil.
	self
		should: [ connection executeUnaryRequest: (self request: #[ 1 ]) defaultMetadata: GRPCMetadata new userAgent: nil ]
		raise: GRPCTransportError
		whoseDescriptionIncludes: 'is closed'
		description: 'A closed connection says so'
]

{ #category : 'tests' }
GRPCHTTP2SocketTest >> testRefusedConnectionIsATransportError [

	| port |
	port := listener localPort.
	listener destroy.
	self
		should: [
			(GRPCChannel endpoint: (GRPCEndpoint scheme: 'http' host: '127.0.0.1' port: port) transport: transport)
				executeUnaryRequest: (GRPCRequest service: 'test.Service' method: 'Call' payload: #[  ]) ]
		raise: GRPCTransportError
		whoseDescriptionIncludes: 'Cannot connect to 127.0.0.1:' , port printString
		description: 'The error names the server'
]
