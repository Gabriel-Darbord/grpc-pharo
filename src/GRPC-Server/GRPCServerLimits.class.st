"
I hold what a server allows its clients: every size, count and wait has a limit here, with a default. The page docs/server.md lists them.

	server := GRPCServer new.
	server limits
		maximumMessageSize: 16 * 1024 * 1024;
		maximumCallsPerConnection: 10;
		clientWaitSeconds: nil. ""no limit""
	server start

Change me before the server starts. Sizes are in bytes. A number of seconds can be a fraction.
"
Class {
	#name : 'GRPCServerLimits',
	#superclass : 'Object',
	#instVars : [
		'maximumConnections',
		'maximumCalls',
		'maximumCallsPerConnection',
		'maximumMessageSize',
		'maximumHeaderListSize',
		'sendBufferSize',
		'maximumWaitingFrames',
		'resetAllowance',
		'resetsPerSecond',
		'handshakeSeconds',
		'transferSeconds',
		'idleSeconds',
		'keepAliveSeconds',
		'keepAliveAnswerSeconds',
		'clientWaitSeconds',
		'cleanupSeconds'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'accessing' }
GRPCServerLimits >> cleanupSeconds [
	"How long stop waits for the ensure: blocks of the handlers it ended"

	^ cleanupSeconds
]

{ #category : 'accessing' }
GRPCServerLimits >> cleanupSeconds: aNumber [

	cleanupSeconds := aNumber
]

{ #category : 'accessing' }
GRPCServerLimits >> clientWaitSeconds [
	"How long a call waits for its client, to send a message or to read one. nil sets no limit."

	^ clientWaitSeconds
]

{ #category : 'accessing' }
GRPCServerLimits >> clientWaitSeconds: aNumberOrNil [

	clientWaitSeconds := aNumberOrNil
]

{ #category : 'converting' }
GRPCServerLimits >> connectionLimits [
	"What one connection may ask, as its H2Limits. The server itself counts the calls of all, and the time that a call waits for its client."

	^ H2Limits new
		  maximumStreams: maximumCallsPerConnection;
		  maximumHeaderListSize: maximumHeaderListSize;
		  sendBufferSize: sendBufferSize;
		  nuisances: resetAllowance;
		  nuisancesPerSecond: resetsPerSecond;
		  handshakeSeconds: handshakeSeconds;
		  transferSeconds: transferSeconds;
		  stallSeconds: transferSeconds;
		  idleSeconds: idleSeconds;
		  keepAliveSeconds: keepAliveSeconds;
		  keepAliveAnswerSeconds: keepAliveAnswerSeconds;
		  yourself
]

{ #category : 'accessing' }
GRPCServerLimits >> handshakeSeconds [
	"How long a client has to finish the handshake of TLS, if there is one, and to send its preface and its SETTINGS"

	^ handshakeSeconds
]

{ #category : 'accessing' }
GRPCServerLimits >> handshakeSeconds: aNumber [

	handshakeSeconds := aNumber
]

{ #category : 'accessing' }
GRPCServerLimits >> idleSeconds [
	"How long a connection stays open without a call"

	^ idleSeconds
]

{ #category : 'accessing' }
GRPCServerLimits >> idleSeconds: aNumber [

	idleSeconds := aNumber
]

{ #category : 'initialization' }
GRPCServerLimits >> initialize [

	super initialize.
	maximumConnections := 1000.
	maximumCalls := 1000.
	maximumCallsPerConnection := 100.
	maximumMessageSize := 4 * 1024 * 1024.
	maximumHeaderListSize := 64 * 1024.
	sendBufferSize := 64 * 1024.
	maximumWaitingFrames := 1000.
	resetAllowance := 1000.
	resetsPerSecond := 100.
	handshakeSeconds := 10.
	transferSeconds := 20.
	idleSeconds := 300.
	keepAliveSeconds := 60.
	keepAliveAnswerSeconds := 20.
	clientWaitSeconds := 600.
	cleanupSeconds := 10
]

{ #category : 'accessing' }
GRPCServerLimits >> keepAliveAnswerSeconds [
	"How long a client has to send anything after a PING, before its connection counts as dead"

	^ keepAliveAnswerSeconds
]

{ #category : 'accessing' }
GRPCServerLimits >> keepAliveAnswerSeconds: aNumber [

	keepAliveAnswerSeconds := aNumber
]

{ #category : 'accessing' }
GRPCServerLimits >> keepAliveSeconds [
	"How long a client can say nothing during a call, before a PING asks whether it is still there"

	^ keepAliveSeconds
]

{ #category : 'accessing' }
GRPCServerLimits >> keepAliveSeconds: aNumber [

	keepAliveSeconds := aNumber
]

{ #category : 'accessing' }
GRPCServerLimits >> maximumCalls [
	"How many calls the server has at the same time, for all clients together. A call counts until its handler has ended and the client has taken the answer."

	^ maximumCalls
]

{ #category : 'accessing' }
GRPCServerLimits >> maximumCalls: anInteger [

	maximumCalls := anInteger
]

{ #category : 'accessing' }
GRPCServerLimits >> maximumCallsPerConnection [
	"How many calls one connection has at the same time. The client learns it from SETTINGS."

	^ maximumCallsPerConnection
]

{ #category : 'accessing' }
GRPCServerLimits >> maximumCallsPerConnection: anInteger [

	maximumCallsPerConnection := anInteger
]

{ #category : 'accessing' }
GRPCServerLimits >> maximumConnections [
	"How many connections are open at the same time. One more is closed at once."

	^ maximumConnections
]

{ #category : 'accessing' }
GRPCServerLimits >> maximumConnections: anInteger [

	maximumConnections := anInteger
]

{ #category : 'accessing' }
GRPCServerLimits >> maximumHeaderListSize [
	"How large the headers of one request are, as HTTP/2 counts them: 32 bytes for each, with its name and its value"

	^ maximumHeaderListSize
]

{ #category : 'accessing' }
GRPCServerLimits >> maximumHeaderListSize: anInteger [

	maximumHeaderListSize := anInteger
]

{ #category : 'accessing' }
GRPCServerLimits >> maximumMessageSize [
	"How large a message of a client is, as it comes and also once it is decompressed"

	^ maximumMessageSize
]

{ #category : 'accessing' }
GRPCServerLimits >> maximumMessageSize: anInteger [

	maximumMessageSize := anInteger
]

{ #category : 'deprecated' }
GRPCServerLimits >> maximumWaitingFrames [

	self deprecated: 'It has no effect any more. A client that asks for answers and does not read them counts for resetAllowance.'.
	^ maximumWaitingFrames
]

{ #category : 'deprecated' }
GRPCServerLimits >> maximumWaitingFrames: anInteger [

	self deprecated: 'It has no effect any more. A client that asks for answers and does not read them counts for resetAllowance.'.
	maximumWaitingFrames := anInteger
]

{ #category : 'accessing' }
GRPCServerLimits >> resetAllowance [
	"How many frames that lead to nothing a client can send in a row, such as a stream that it resets at once, before its connection ends"

	^ resetAllowance
]

{ #category : 'accessing' }
GRPCServerLimits >> resetAllowance: anInteger [

	resetAllowance := anInteger
]

{ #category : 'accessing' }
GRPCServerLimits >> resetsPerSecond [
	"How fast the allowance for such frames comes back"

	^ resetsPerSecond
]

{ #category : 'accessing' }
GRPCServerLimits >> resetsPerSecond: aNumber [

	resetsPerSecond := aNumber
]

{ #category : 'accessing' }
GRPCServerLimits >> sendBufferSize [
	"How many bytes of a call wait for its client. A handler that sends more waits too."

	^ sendBufferSize
]

{ #category : 'accessing' }
GRPCServerLimits >> sendBufferSize: anInteger [

	sendBufferSize := anInteger
]

{ #category : 'accessing' }
GRPCServerLimits >> transferSeconds [
	"How long one frame takes to come, and how long the client can read nothing while the server writes"

	^ transferSeconds
]

{ #category : 'accessing' }
GRPCServerLimits >> transferSeconds: aNumber [

	transferSeconds := aNumber
]
