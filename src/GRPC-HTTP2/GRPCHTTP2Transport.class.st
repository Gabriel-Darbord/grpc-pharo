"
I run each call of a GRPCChannel on a new HTTP/2 connection, and close it afterwards. A call with one message each way and a call that streams are the same for me.

	transport := GRPCHTTP2Transport new.
	channel := GRPCChannel endpoint: (GRPCEndpoint fromString: 'http://127.0.0.1:4317') transport: transport.
	response := channel executeUnaryRequest: aGRPCRequest.
	channel openStream: anotherGRPCRequest during: [ :call | call receive ]

An https endpoint is reached with TLS, and the certificate of its server is checked. tlsSettings says how, and can give the client a certificate of its own:

	transport tlsSettings certificateAuthoritiesFile: 'ca.pem'

For anything else, give me a block that opens the stream. Then it is the block that decides about TLS, and tlsSettings is not used:

	transport streamFactory: [ :endpoint |
		(ZdcSocketStream on: GRPCHTTP2Socket newTCP)
			connectTo: (NetNameResolver addressForName: 'proxy') port: 8080;
			yourself ]

The stream it answers is binary. It understands next:, nextPut:, nextPutAll:, flush, close, timeout:, isDataAvailable, and socket, which can answer nil.

A call that streams reads and writes at the same time, from two processes. GRPCHTTP2Socket allows that where a Socket does not, and with TLS so does GRPCHTTP2SecureStream.

The deadline of a request covers the whole call, from the search of the address on. Without a deadline, each wait for the server is limited by defaultSocketTimeoutSeconds, except that a stream waits for its next message as long as the server likes.
"
Class {
	#name : 'GRPCHTTP2Transport',
	#superclass : 'GRPCTransport',
	#instVars : [
		'streamFactory',
		'defaultSocketTimeoutSeconds',
		'tlsSettings'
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
	defaultSocketTimeoutSeconds := 30.
	tlsSettings := GRPCTLSSettings new
]

{ #category : 'private' }
GRPCHTTP2Transport >> newConnectionTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [
	"Only the connection to the server has this time. Each call says its own."

	^ [
		  (streamFactory isNil and: [ aGRPCEndpoint isSecure not ])
			  ifTrue: [
					  GRPCHTTP2Connection
						  endpoint: aGRPCEndpoint
						  transport: (self openTransportTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds)
						  timeoutSeconds: defaultSocketTimeoutSeconds ]
			  ifFalse: [
					  GRPCHTTP2Connection
						  endpoint: aGRPCEndpoint
						  stream: (self openStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds)
						  timeoutSeconds: defaultSocketTimeoutSeconds ] ]
		  on: NetworkError , SocketError
		  do: [ :error |
				  GRPCTransportError signal: ('Cannot connect to {1}: {2}' format: {
							   aGRPCEndpoint authority.
							   error messageText }) ]
]

{ #category : 'private' }
GRPCHTTP2Transport >> openSecureStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [
	"Destroys the socket when the connection fails, or when a deadline stops it."

	| address socket |
	address := self addressOf: aGRPCEndpoint timeoutSeconds: timeoutSeconds.
	socket := GRPCHTTP2Socket newTCP.
	^ [
		  (GRPCHTTP2SecureStream on: socket settings: tlsSettings host: aGRPCEndpoint host)
			  timeout: timeoutSeconds;
			  connectTo: address port: (self effectivePortFor: aGRPCEndpoint);
			  connect;
			  yourself ] ifCurtailed: [ socket destroy ]
]

{ #category : 'executing' }
GRPCHTTP2Transport >> openStream: aGRPCRequest endpoint: aGRPCEndpoint defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [
	"The call closes its connection when it ends."

	| deadline |
	aGRPCRequest checkOpensStream.
	deadline := GRPCDeadline startNowFor: aGRPCRequest.
	^ aGRPCRequest valueWithinDeadline: [
			  | connection |
			  connection := self
				                newConnectionTo: aGRPCEndpoint
				                timeoutSeconds: (aGRPCRequest timeoutSecondsIfNone: [ defaultSocketTimeoutSeconds ]).
			  [
				  connection
					  openStream: aGRPCRequest
					  deadline: deadline
					  defaultMetadata: aGRPCMetadata
					  userAgent: aStringOrNil
					  closeAtEnd: true ] ifCurtailed: [ connection close ] ]
]

{ #category : 'private' }
GRPCHTTP2Transport >> openStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [

	^ (streamFactory
		   ifNil: [ self openSecureStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds ]
		   ifNotNil: [ streamFactory value: aGRPCEndpoint ])
		  timeout: timeoutSeconds;
		  yourself
]

{ #category : 'private' }
GRPCHTTP2Transport >> openTransportTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [
	"Destroys the socket when the connection fails, or when a deadline stops it."

	| address socket |
	address := self addressOf: aGRPCEndpoint timeoutSeconds: timeoutSeconds.
	socket := Socket newTCP.
	^ [
		  socket connectTo: address port: (self effectivePortFor: aGRPCEndpoint) waitForConnectionFor: timeoutSeconds.
		  H2SocketTransport on: socket ] ifCurtailed: [ socket destroy ]
]

{ #category : 'accessing' }
GRPCHTTP2Transport >> streamFactory [

	^ streamFactory
]

{ #category : 'accessing' }
GRPCHTTP2Transport >> streamFactory: aBlockClosure [

	streamFactory := aBlockClosure
]

{ #category : 'accessing' }
GRPCHTTP2Transport >> tlsSettings [
	"Which servers an https endpoint accepts, and the certificate of the client. A stream factory does not use them."

	^ tlsSettings
]

{ #category : 'accessing' }
GRPCHTTP2Transport >> tlsSettings: aGRPCTLSSettings [

	tlsSettings := aGRPCTLSSettings
]
