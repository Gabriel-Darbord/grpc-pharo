"
I send large messages in both directions at once over TLS, through a peer that passes the bytes on in small pieces. Each of my calls uses pieces that are one byte larger than those of the call before.

	aCase := servers piecesCase.
	aCase runTimes: 300 within: 20 seconds.
	aCase isPassed

The server echoes each message, so I know which bytes have to come back.
"
Class {
	#name : 'GRPCInteropPiecesCase',
	#superclass : 'GRPCInteropStreamCase',
	#instVars : [
		'servers',
		'size'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropPiecesCase class >> servers: aGRPCInteropTLSServers [

	^ (self named: 'large messages in pieces' request: (GRPCRequest service: 'grpcpharo.interop.Echo' method: 'Both'))
		  setServers: aGRPCInteropTLSServers;
		  yourself
]

{ #category : 'private' }
GRPCInteropPiecesCase >> callThrough: aGRPCChannel [
	"The handshake comes in pieces of this size too."

	size := size + 1.
	servers cutIntoPiecesOf: size.
	^ super callThrough: aGRPCChannel
]

{ #category : 'private' }
GRPCInteropPiecesCase >> echoThrough: aGRPCStreamingCall [
	"Answers the messages that come back."

	| sender received |
	received := OrderedCollection new.
	sender := [
		          self messages do: [ :each | aGRPCStreamingCall send: each ].
		          aGRPCStreamingCall endSending ] forkAt: Processor activePriority.
	[ aGRPCStreamingCall messagesDo: [ :each | received add: each ] ] ensure: [ sender terminate ].
	^ received asArray
]

{ #category : 'private' }
GRPCInteropPiecesCase >> messages [
	"In protobuf, each has its bytes in field 1. Each is larger than a record of TLS. Together they are larger than the windows of flow control, so both directions have to go on for either to end."

	^ (1 to: 4) collect: [ :number |
		  GRPCInteropMessage field: 1 bytes: ((1 to: 20000) collect: [ :each | each * number \\ 251 ] as: ByteArray) ]
]

{ #category : 'executing' }
GRPCInteropPiecesCase >> runTimes: anInteger within: aDuration [

	| description |
	description := servers cases detect: [ :each | (each at: 'name') = servers piecesName ].
	recorder tlsSettings: (GRPCTLSSettings new
			 serverName: (description at: 'serverName');
			 certificateAuthoritiesFile: (servers fileNamed: (description at: 'authorities'));
			 yourself).
	self
		runAgainst: (GRPCEndpoint scheme: 'https' host: '127.0.0.1' port: (description at: 'port'))
		times: anInteger
		within: aDuration
]

{ #category : 'initialization' }
GRPCInteropPiecesCase >> setServers: aGRPCInteropTLSServers [

	servers := aGRPCInteropTLSServers.
	size := 0.
	self
		script: [ :call :answer |
				answer note: (self echoThrough: call) = self messages as: 'unchanged'.
				#(  ) ];
		observeStatus: 'OK';
		observe: 'every message comes back unchanged' expect: true by: [ :answer | answer noteNamed: 'unchanged' ]
]

{ #category : 'accessing' }
GRPCInteropPiecesCase >> size [
	"Of the pieces, in the last call"

	^ size
]

{ #category : 'reporting' }
GRPCInteropPiecesCase >> title [

	^ '{1}, of 1 to {2} bytes' format: {
			  name.
			  size }
]
