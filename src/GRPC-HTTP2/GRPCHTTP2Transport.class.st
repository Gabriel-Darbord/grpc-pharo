"
I run each call of a GRPCChannel on a new HTTP/2 connection, and close it afterwards.

	transport := GRPCHTTP2Transport new.
	channel := GRPCChannel endpoint: (GRPCEndpoint fromString: 'http://127.0.0.1:4317') transport: transport.
	response := channel executeUnaryRequest: aGRPCRequest

An https endpoint is reached with TLS. I do not check the certificate of the server. For anything else, give me a block that opens the stream:

	transport streamFactory: [ :endpoint | ZdcSocketStream openConnectionToHostNamed: 'proxy' port: 8080 ]

The stream it answers is binary. It understands next:, nextPut:, nextPutAll:, flush, close, timeout:, isDataAvailable, and socket, which can answer nil.

The deadline of a request covers the whole call, from the search of the address on. Without a deadline, each wait for the server is limited by defaultSocketTimeoutSeconds.
"
Class {
	#name : 'GRPCHTTP2Transport',
	#superclass : 'GRPCTransport',
	#instVars : [
		'streamFactory',
		'defaultSocketTimeoutSeconds'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'private' }
GRPCHTTP2Transport >> addressOf: aGRPCEndpoint timeoutSeconds: timeoutSeconds [
	"The resolver answers nil or 0.0.0.0 for a name it does not know."

	| address |
	address := NetNameResolver addressForName: aGRPCEndpoint host timeout: timeoutSeconds.
	(address isNil or: [ address asByteArray allSatisfy: [ :each | each = 0 ] ]) ifTrue: [
		NameLookupFailure signalFor: aGRPCEndpoint host ].
	^ address
]

{ #category : 'connecting' }
GRPCHTTP2Transport >> connectTo: aGRPCEndpoint [
	"Answers a connection that can run several calls, one after the other. The caller closes it."

	^ self newConnectionTo: aGRPCEndpoint timeoutSeconds: defaultSocketTimeoutSeconds
]

{ #category : 'accessing' }
GRPCHTTP2Transport >> defaultSocketTimeoutSeconds [

	^ defaultSocketTimeoutSeconds
]

{ #category : 'accessing' }
GRPCHTTP2Transport >> defaultSocketTimeoutSeconds: anInteger [

	defaultSocketTimeoutSeconds := anInteger
]

{ #category : 'private' }
GRPCHTTP2Transport >> effectivePortFor: aGRPCEndpoint [

	^ aGRPCEndpoint port ifNil: [
		  aGRPCEndpoint isSecure
			  ifTrue: [ 443 ]
			  ifFalse: [ 80 ] ]
]

{ #category : 'executing' }
GRPCHTTP2Transport >> executeUnaryRequest: aGRPCRequest endpoint: aGRPCEndpoint defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [

	^ aGRPCRequest valueWithinDeadline: [
		  | connection |
		  connection := self
			                newConnectionTo: aGRPCEndpoint
			                timeoutSeconds: (aGRPCRequest timeoutSecondsIfNone: [ defaultSocketTimeoutSeconds ]).
		  [ connection executeUnaryRequest: aGRPCRequest defaultMetadata: aGRPCMetadata userAgent: aStringOrNil ] ensure: [
			  connection close ] ]
]

{ #category : 'initialization' }
GRPCHTTP2Transport >> initialize [

	super initialize.
	defaultSocketTimeoutSeconds := 30
]

{ #category : 'private' }
GRPCHTTP2Transport >> newConnectionTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [

	^ (GRPCHTTP2Connection endpoint: aGRPCEndpoint stream: (self openStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds))
		  defaultTimeoutSeconds: defaultSocketTimeoutSeconds;
		  yourself
]

{ #category : 'private' }
GRPCHTTP2Transport >> openDefaultStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [
	"Destroys the socket when the connection fails, or when a deadline stops it."

	| address socket socketStream |
	address := self addressOf: aGRPCEndpoint timeoutSeconds: timeoutSeconds.
	socket := Socket newTCP.
	^ [
		  socketStream := (aGRPCEndpoint isSecure
			                   ifTrue: [ ZdcSecureSocketStream ]
			                   ifFalse: [ ZdcSocketStream ]) on: socket.
		  socketStream
			  timeout: timeoutSeconds;
			  connectTo: address port: (self effectivePortFor: aGRPCEndpoint).
		  aGRPCEndpoint isSecure ifTrue: [
			  socketStream sslSession serverName: aGRPCEndpoint host.
			  socketStream connect ].
		  socketStream ] ifCurtailed: [ socket destroy ]
]

{ #category : 'private' }
GRPCHTTP2Transport >> openStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [

	^ [
		  (streamFactory
			   ifNil: [ self openDefaultStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds ]
			   ifNotNil: [ streamFactory value: aGRPCEndpoint ])
			  timeout: timeoutSeconds;
			  yourself ]
		  on: NetworkError , SocketError
		  do: [ :error |
			  GRPCTransportError signal: ('Cannot connect to {1}: {2}' format: {
				   aGRPCEndpoint authority.
				   error messageText }) ]
]

{ #category : 'accessing' }
GRPCHTTP2Transport >> streamFactory [

	^ streamFactory
]

{ #category : 'accessing' }
GRPCHTTP2Transport >> streamFactory: aBlockClosure [

	streamFactory := aBlockClosure
]
