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
		'bytesBeyondWindow',
		'tlsSettings',
		'headersSent',
		'usesStreams'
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

{ #category : 'initialization' }
GRPCInteropRecorder >> initialize [

	super initialize.
	usesStreams := false.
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
GRPCInteropRecorder >> record: anH2Transport [
	"Answer the transport to use in its place."

	self finishWire.
	^ wire := GRPCInteropWire on: anH2Transport
]

{ #category : 'recording' }
GRPCInteropRecorder >> tlsSettings: aGRPCTLSSettings [
	"For an https endpoint"

	tlsSettings := aGRPCTLSSettings
]

{ #category : 'recording' }
GRPCInteropRecorder >> transport [

	| transport |
	transport := GRPCInteropTransport recorder: self.
	tlsSettings ifNotNil: [ transport tlsSettings: tlsSettings ].
	usesStreams ifTrue: [ transport useStreams ].
	^ transport
]

{ #category : 'recording' }
GRPCInteropRecorder >> useStreams [
	"Open the connections over streams, see GRPCInteropTransport>>#useStreams."

	usesStreams := true
]

{ #category : 'testing' }
GRPCInteropRecorder >> usesStreams [

	^ usesStreams
]
