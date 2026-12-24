"
I am one server of interop/tls, which has a certificate that a client has to accept or to refuse. I make a small call, and ask the server what it has seen of it.

	aCase := servers handshakeCases first.
	aCase runTimes: 10 within: 3 seconds.
	aCase isPassed

Where the client has to refuse, I pass when it signals a GRPCTransportError, has sent no headers of a call, and the server has read no byte. In both cases I also need the Go client to do the same.
"
Class {
	#name : 'GRPCInteropHandshakeCase',
	#superclass : 'GRPCInteropCase',
	#instVars : [
		'servers',
		'endpoint',
		'passes',
		'goClientText',
		'seen'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropHandshakeCase class >> from: aDictionary servers: aGRPCInteropTLSServers [
	"See clientCase in interop/tls/main.go."

	^ (self named: (aDictionary at: 'name') request: (GRPCRequest service: 'grpc.health.v1.Health' method: 'Check' payload: #[  ]))
		  setServers: aGRPCInteropTLSServers description: aDictionary;
		  yourself
]

{ #category : 'accessing' }
GRPCInteropHandshakeCase >> channel [

	^ GRPCChannel endpoint: endpoint transport: recorder transport
]

{ #category : 'reporting' }
GRPCInteropHandshakeCase >> expectedText [

	^ passes
		  ifTrue: [ super expectedText ]
		  ifFalse: [ 'refused' ]
]

{ #category : 'accessing' }
GRPCInteropHandshakeCase >> goClientText [

	^ goClientText
]

{ #category : 'reporting' }
GRPCInteropHandshakeCase >> happenedTexts [
	"The different ways I failed"

	^ (passes
		   ifTrue: [ super happenedTexts ]
		   ifFalse: [ self textsOfAcceptance ]) , (self textsOfWhatWasSeen: [ :each |
			   (each at: 'open') = 0 and: [
					   passes
						   ifTrue: [ (each at: 'calls') = 1 ]
						   ifFalse: [ (each at: 'bytes') = 0 ] ] ])
]

{ #category : 'testing' }
GRPCInteropHandshakeCase >> isPassed [

	^ super isPassed and: [
			  goClientText = (passes
				   ifTrue: [ 'passes' ]
				   ifFalse: [ 'refuses' ]) ]
]

{ #category : 'private' }
GRPCInteropHandshakeCase >> isRefusal: aGRPCInteropCall [

	^ aGRPCInteropCall failure isNotNil and: [ aGRPCInteropCall failure class = GRPCTransportError ]
]

{ #category : 'executing' }
GRPCInteropHandshakeCase >> noteSeen: aDictionary [
	"What the server tells about the last call"

	seen add: aDictionary
]

{ #category : 'reporting' }
GRPCInteropHandshakeCase >> refusalTexts [
	"The errors of the library, without the port, which is another one in each run"

	^ (calls
		   select: [ :each | each failure isNotNil ]
		   thenCollect: [ :each | each failure messageText copyReplaceAll: endpoint authority with: 'the server' ]) asSet sorted
]

{ #category : 'executing' }
GRPCInteropHandshakeCase >> runTimes: anInteger within: aDuration [

	anInteger timesRepeat: [
			self run: [ self callThrough: self channel ] times: 1 within: aDuration.
			recorder finishWire.
			self noteSeen: (servers seenBy: name) ]
]

{ #category : 'initialization' }
GRPCInteropHandshakeCase >> setServers: aGRPCInteropTLSServers description: aDictionary [

	| settings |
	servers := aGRPCInteropTLSServers.
	seen := OrderedCollection new.
	passes := aDictionary at: 'passes'.
	goClientText := aDictionary at: 'goClient'.
	endpoint := GRPCEndpoint scheme: 'https' host: '127.0.0.1' port: (aDictionary at: 'port').
	settings := GRPCTLSSettings new
		            serverName: (aDictionary at: 'serverName');
		            certificateAuthoritiesFile: (servers fileNamed: (aDictionary at: 'authorities'));
		            yourself.
	(aDictionary at: 'certificate') ifNotEmpty: [ :file | settings clientCertificateFile: (servers fileNamed: file) keyFile: nil ].
	recorder tlsSettings: settings.
	passes ifTrue: [ self observeStatus: 'OK' ]
]

{ #category : 'private' }
GRPCInteropHandshakeCase >> textsOfAcceptance [

	| texts |
	texts := calls
		         reject: [ :each | self isRefusal: each ]
		         thenCollect: [ :each | each response ifNil: [ each textFor: observations ] ifNotNil: [ 'The server is accepted' ] ].
	recorder headersSent > 0 ifTrue: [ texts add: 'The call is sent' ].
	^ texts asSet sorted
]

{ #category : 'private' }
GRPCInteropHandshakeCase >> textsOfWhatWasSeen: aBlock [
	"The block says if it is right."

	^ (seen reject: aBlock thenCollect: [ :each |
			   'The server has seen {1} calls and {2} bytes, and has {3} connections open' format: {
					   (each at: 'calls').
					   (each at: 'bytes').
					   (each at: 'open') } ]) asSet sorted
]
