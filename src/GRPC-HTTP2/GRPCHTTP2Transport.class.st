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

	^ aGRPCEndpoint port
		ifNil: [ aGRPCEndpoint isSecure ifTrue: [ 443 ] ifFalse: [ 80 ] ]
]

{ #category : 'private' }
GRPCHTTP2Transport >> effectiveTimeoutSecondsForRequest: aGRPCRequest [

	aGRPCRequest timeoutNanos ifNil: [ ^ defaultSocketTimeoutSeconds ].
	^ ((aGRPCRequest timeoutNanos + 999999999) // 1000000000) max: 1
]

{ #category : 'executing' }
GRPCHTTP2Transport >> executeUnaryRequest: aGRPCRequest endpoint: aGRPCEndpoint defaultMetadata: aGRPCMetadata userAgent: aStringOrNil [

	| connection |
	aGRPCRequest usesMessageCompression ifTrue: [
		GRPCTransportError
			signal: 'Compressed gRPC requests are not supported yet' ].
	connection := self
		newConnectionTo: aGRPCEndpoint
		timeoutSeconds: (self effectiveTimeoutSecondsForRequest: aGRPCRequest).
	^ [ connection
			executeUnaryRequest: aGRPCRequest
			defaultMetadata: aGRPCMetadata
			userAgent: aStringOrNil ]
		ensure: [ connection close ]
]

{ #category : 'initialization' }
GRPCHTTP2Transport >> initialize [

	super initialize.
	defaultSocketTimeoutSeconds := 30
]

{ #category : 'private' }
GRPCHTTP2Transport >> newConnectionTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [

	^ GRPCHTTP2Connection
		endpoint: aGRPCEndpoint
		stream: (self openStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds)
]

{ #category : 'private' }
GRPCHTTP2Transport >> openDefaultStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [

	| port socketStream |
	port := self effectivePortFor: aGRPCEndpoint.
	aGRPCEndpoint isSecure
		ifTrue: [
			socketStream := ZdcSecureSocketStream
				openConnectionToHostNamed: aGRPCEndpoint host
				port: port.
			socketStream timeout: timeoutSeconds.
			socketStream sslSession serverName: aGRPCEndpoint host.
			socketStream connect.
			^ socketStream ].
	socketStream := ZdcSocketStream
		openConnectionToHostNamed: aGRPCEndpoint host
		port: port.
	socketStream timeout: timeoutSeconds.
	^ socketStream
]

{ #category : 'private' }
GRPCHTTP2Transport >> openStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [

	| socketStream |
	socketStream := streamFactory
		ifNil: [ self openDefaultStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds ]
		ifNotNil: [ streamFactory value: aGRPCEndpoint ].
	socketStream timeout: timeoutSeconds.
	^ socketStream
]

{ #category : 'accessing' }
GRPCHTTP2Transport >> streamFactory [

	^ streamFactory
]

{ #category : 'accessing' }
GRPCHTTP2Transport >> streamFactory: aBlockClosure [

	streamFactory := aBlockClosure
]
