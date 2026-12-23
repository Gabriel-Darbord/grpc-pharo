"
I record what the connections of one case send and read, one connection after the other. A GRPCInteropWire holds the bytes of the current one. When it ends I keep only #bytesBeyondWindow, because the bytes of a hundred calls can be many.

	recorder := GRPCInteropRecorder new.
	(GRPCChannel endpoint: endpoint transport: recorder transport) executeUnaryRequest: request.
	recorder finishWire.
	recorder bytesBeyondWindow
"
Class {
	#name : 'GRPCInteropRecorder',
	#superclass : 'Object',
	#instVars : [
		'wire',
		'holdsWrites',
		'bytesBeyondWindow',
		'tlsSettings',
		'headersSent'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'accessing' }
GRPCInteropRecorder >> bytesBeyondWindow [
	"The most that was sent past the window of the server, on any of the connections that have ended"

	^ bytesBeyondWindow
]

{ #category : 'recording' }
GRPCInteropRecorder >> finishWire [

	wire ifNil: [ ^ self ].
	bytesBeyondWindow := bytesBeyondWindow max: wire bytesBeyondWindow.
	headersSent := headersSent + wire headersSent.
	wire := nil
]

{ #category : 'accessing' }
GRPCInteropRecorder >> headersSent [
	"How many HEADERS frames were sent, on all the connections that have ended. Each call starts with one."

	^ headersSent
]

{ #category : 'recording' }
GRPCInteropRecorder >> holdWrites [
	"Give the bytes of each request to TCP in one piece, see GRPCInteropWire>>#holdWrites."

	holdsWrites := true
]

{ #category : 'testing' }
GRPCInteropRecorder >> holdsWrites [

	^ holdsWrites
]

{ #category : 'initialization' }
GRPCInteropRecorder >> initialize [

	super initialize.
	holdsWrites := false.
	bytesBeyondWindow := 0.
	headersSent := 0
]

{ #category : 'reporting' }
GRPCInteropRecorder >> progressText [
	"How far the current connection has come, to tell where a call that hangs has stopped"

	wire ifNil: [ ^ 'The client did not connect.' ].
	^ 'Until then the client sent {1} bytes of DATA and read {2}.' format: {
		  wire dataBytesSent asStringWithCommas.
		  wire dataBytesRead asStringWithCommas }
]

{ #category : 'recording' }
GRPCInteropRecorder >> record: aSocketStream [
	"Answer the stream to use in its place."

	self finishWire.
	wire := GRPCInteropWire on: aSocketStream.
	holdsWrites ifTrue: [ wire holdWrites ].
	^ wire
]

{ #category : 'recording' }
GRPCInteropRecorder >> tlsSettings: aGRPCTLSSettings [
	"For an https endpoint"

	tlsSettings := aGRPCTLSSettings
]

{ #category : 'recording' }
GRPCInteropRecorder >> transport [

	| transport |
	transport := GRPCHTTP2Transport new.
	tlsSettings ifNotNil: [ transport tlsSettings: tlsSettings ].
	^ transport
		  streamFactory: [ :endpoint |
			  self record: (transport openDefaultStreamTo: endpoint timeoutSeconds: transport defaultSocketTimeoutSeconds) ];
		  yourself
]
