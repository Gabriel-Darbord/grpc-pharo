"
I run the cases of my superclass over TLS, and those that only TLS has: which servers are refused, bytes that come in small pieces, and what many connections leave behind.

	runner := GRPCInteropSecureRunner endpoint: (GRPCEndpoint fromString: 'https://127.0.0.1:10000').
	runner
		tlsSettings: settings;
		servers: aGRPCInteropTLSServers;
		run
"
Class {
	#name : 'GRPCInteropSecureRunner',
	#superclass : 'GRPCInteropRunner',
	#instVars : [
		'handshakeCases',
		'piecesCase',
		'manyConnections'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'accessing' }
GRPCInteropSecureRunner >> allCases [

	^ self serverCases , handshakeCases , {
		  piecesCase.
		  manyConnections }
]

{ #category : 'accessing' }
GRPCInteropSecureRunner >> callsPerHandshake [

	^ 10
]

{ #category : 'accessing' }
GRPCInteropSecureRunner >> connectionCount [

	^ 1000
]

{ #category : 'accessing' }
GRPCInteropSecureRunner >> handshakeCases [

	^ handshakeCases
]

{ #category : 'testing' }
GRPCInteropSecureRunner >> hasPassed [

	^ self missingCaseNames isEmpty and: [ self allCases allSatisfy: [ :each | each isPassed ] ]
]

{ #category : 'accessing' }
GRPCInteropSecureRunner >> manyConnections [

	^ manyConnections
]

{ #category : 'accessing' }
GRPCInteropSecureRunner >> pieceSizes [
	"The pieces are of 1 byte to that many."

	^ 300
]

{ #category : 'accessing' }
GRPCInteropSecureRunner >> piecesCase [

	^ piecesCase
]

{ #category : 'reporting' }
GRPCInteropSecureRunner >> referenceVariableOf: aString [

	^ 'INTEROP_TLS_REFERENCE_' , aString
]

{ #category : 'running' }
GRPCInteropSecureRunner >> run [

	self runServerCases.
	handshakeCases do: [ :each |
			each runTimes: self callsPerHandshake within: self timeLimit.
			self showCase: each ].
	piecesCase runTimes: self pieceSizes within: self timeLimitOfPieces.
	self showCase: piecesCase.
	manyConnections run: self connectionCount.
	self showCase: manyConnections.
	self showMissingCases
]

{ #category : 'accessing' }
GRPCInteropSecureRunner >> servers: aGRPCInteropTLSServers [

	handshakeCases := aGRPCInteropTLSServers handshakeCases.
	piecesCase := aGRPCInteropTLSServers piecesCase.
	manyConnections := GRPCInteropManyConnections on: aGRPCInteropTLSServers
]

{ #category : 'accessing' }
GRPCInteropSecureRunner >> timeLimitOfPieces [
	"Of one call. Each byte takes a write of the peer when the pieces are smallest."

	^ 30 seconds
]

{ #category : 'accessing' }
GRPCInteropSecureRunner >> tlsSettings: aGRPCTLSSettings [
	"For the interoperability server"

	self serverCases do: [ :each | each recorder tlsSettings: aGRPCTLSSettings ]
]
