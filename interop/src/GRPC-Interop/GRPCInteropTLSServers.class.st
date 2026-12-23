"
I know the servers that interop/tls runs, in Go, and drive them: which certificates they have, and what they have seen of a client.

	servers := GRPCInteropTLSServers in: directory asFileReference driverUrl: 'http://127.0.0.1:8080'.
	servers handshakeCases. ""one for each server, some of which a client has to refuse""
	servers seenBy: 'expired'. ""calls, bytes and open connections""

The program has written its certificates into the directory, with a list of its cases.
"
Class {
	#name : 'GRPCInteropTLSServers',
	#superclass : 'Object',
	#instVars : [
		'directory',
		'driverUrl'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropTLSServers class >> in: aFileReference driverUrl: aString [

	^ self new
		  setDirectory: aFileReference driverUrl: aString;
		  yourself
]

{ #category : 'private' }
GRPCInteropTLSServers >> ask: pathString with: aString value: anotherString [

	| client |
	client := ZnClient new.
	client
		url: driverUrl , pathString;
		queryAt: aString put: anotherString;
		timeout: 5;
		numberOfRetries: 0;
		enforceHttpSuccess: true.
	^ [ client get ] ensure: [ client close ]
]

{ #category : 'accessing' }
GRPCInteropTLSServers >> caseNamed: aString [

	^ GRPCInteropHandshakeCase from: (self cases detect: [ :each | (each at: 'name') = aString ]) servers: self
]

{ #category : 'accessing' }
GRPCInteropTLSServers >> cases [
	"What the program knows of each server, as dictionaries"

	^ directory / 'cases.json' readStreamDo: [ :stream | STONJSON fromStream: stream ]
]

{ #category : 'driving' }
GRPCInteropTLSServers >> cutIntoPiecesOf: anInteger [

	self ask: '/pieces' with: 'size' value: anInteger printString
]

{ #category : 'accessing' }
GRPCInteropTLSServers >> fileNamed: aString [

	^ directory / aString
]

{ #category : 'accessing' }
GRPCInteropTLSServers >> handshakeCases [

	^ self cases
		  reject: [ :each | (each at: 'name') = self piecesName ]
		  thenCollect: [ :each | GRPCInteropHandshakeCase from: each servers: self ]
]

{ #category : 'accessing' }
GRPCInteropTLSServers >> piecesCase [

	^ GRPCInteropPiecesCase servers: self
]

{ #category : 'accessing' }
GRPCInteropTLSServers >> piecesName [

	^ 'pieces'
]

{ #category : 'driving' }
GRPCInteropTLSServers >> seenBy: aString [
	"What the server of that case has seen since the last time: calls, bytes, and open, which is how many connections it still has. Waits a moment for the clients to leave."

	^ STONJSON fromString: (self ask: '/seen' with: 'case' value: aString)
]

{ #category : 'initialization' }
GRPCInteropTLSServers >> setDirectory: aFileReference driverUrl: aString [

	directory := aFileReference.
	driverUrl := aString
]
