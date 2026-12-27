"
I open connections as my superclass does, and let a GRPCInteropRecorder see what goes over them.

	transport := GRPCInteropTransport recorder: GRPCInteropRecorder new.
	(GRPCChannel endpoint: endpoint transport: transport) executeUnaryRequest: request

After #useStreams a connection goes over a stream, as those of a user do who gives a block to streamFactory:.
"
Class {
	#name : 'GRPCInteropTransport',
	#superclass : 'GRPCHTTP2Transport',
	#instVars : [
		'recorder',
		'usesStreams'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropTransport class >> recorder: aGRPCInteropRecorder [

	^ self new
		  setRecorder: aGRPCInteropRecorder;
		  yourself
]

{ #category : 'initialization' }
GRPCInteropTransport >> initialize [

	super initialize.
	usesStreams := false
]

{ #category : 'private' }
GRPCInteropTransport >> openStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [

	| stream |
	aGRPCEndpoint isSecure ifFalse: [
			^ (ZdcSocketStream openConnectionToHostNamed: aGRPCEndpoint host port: (self effectivePortFor: aGRPCEndpoint))
				  timeout: timeoutSeconds;
				  yourself ].
	stream := GRPCHTTP2SecureStream on: GRPCHTTP2Socket newTCP settings: self tlsSettings host: aGRPCEndpoint host.
	^ stream
		  timeout: timeoutSeconds;
		  connectTo: (self addressOf: aGRPCEndpoint timeoutSeconds: timeoutSeconds) port: (self effectivePortFor: aGRPCEndpoint);
		  connect;
		  yourself
]

{ #category : 'private' }
GRPCInteropTransport >> openTransportTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds [

	^ recorder record: (usesStreams
			   ifTrue: [ GRPCHTTP2StreamTransport on: (self openStreamTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds) ]
			   ifFalse: [ super openTransportTo: aGRPCEndpoint timeoutSeconds: timeoutSeconds ])
]

{ #category : 'initialization' }
GRPCInteropTransport >> setRecorder: aGRPCInteropRecorder [

	recorder := aGRPCInteropRecorder
]

{ #category : 'configuration' }
GRPCInteropTransport >> useStreams [

	usesStreams := true
]
