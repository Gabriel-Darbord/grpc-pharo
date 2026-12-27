"
I open many connections with TLS, one after the other. The certificate of every second one is refused. Then I look at what is left of them, in the image and on the server.

	many := GRPCInteropManyConnections on: servers.
	many run: 1000.
	many isPassed
"
Class {
	#name : 'GRPCInteropManyConnections',
	#superclass : 'Object',
	#instVars : [
		'servers',
		'happenedTexts',
		'count'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropManyConnections class >> on: aGRPCInteropTLSServers [

	^ self new
		  setServers: aGRPCInteropTLSServers;
		  yourself
]

{ #category : 'accessing' }
GRPCInteropManyConnections >> badName [

	^ 'unknown authority'
]

{ #category : 'private' }
GRPCInteropManyConnections >> checkServers [

	{
		self goodName.
		self badName } do: [ :each |
			| open |
			open := (servers seenBy: each) at: 'open'.
			open = 0 ifFalse: [ self note: ('The server still has {1} connections open' format: { open }) ] ]
]

{ #category : 'private' }
GRPCInteropManyConnections >> connect [

	| channels outcomes |
	channels := {
		            (servers caseNamed: self badName) channel.
		            (servers caseNamed: self goodName) channel }.
	outcomes := (1 to: count) collect: [ :each | self outcomeOf: (channels atWrap: each) ].
	(outcomes occurrencesOf: #refused) = (count + 1 // 2) ifFalse: [ self note: 'Some bad connections are not refused' ].
	(outcomes occurrencesOf: #answered) = (count // 2) ifFalse: [ self note: 'Some good connections fail' ]
]

{ #category : 'accessing' }
GRPCInteropManyConnections >> count [

	^ count
]

{ #category : 'reporting' }
GRPCInteropManyConnections >> expectedText [

	^ 'no SSL, socket or process is left'
]

{ #category : 'accessing' }
GRPCInteropManyConnections >> goodName [

	^ 'all is right'
]

{ #category : 'reporting' }
GRPCInteropManyConnections >> happenedTexts [

	^ happenedTexts
]

{ #category : 'private' }
GRPCInteropManyConnections >> inUse [
	"Nothing is collected first, so I see what the library frees by itself."

	^ {
		  ('SSL of OpenSSL' -> (H2ClientTLSSession allInstances count: [ :each | each isFree not ])).
		  ('sockets' -> (Socket withAllSubclasses sumNumbers: [ :each | each allInstances count: [ :socket | socket isValid ] ])).
		  ('processes' -> (Process allInstances count: [ :each | each isTerminated not ])) } asDictionary
]

{ #category : 'testing' }
GRPCInteropManyConnections >> isPassed [

	^ count > 0 and: [ happenedTexts isEmpty ]
]

{ #category : 'accessing' }
GRPCInteropManyConnections >> name [

	^ 'many connections, half of them refused'
]

{ #category : 'private' }
GRPCInteropManyConnections >> note: aString [

	happenedTexts add: aString
]

{ #category : 'private' }
GRPCInteropManyConnections >> outcomeOf: aGRPCChannel [

	^ [
		  aGRPCChannel executeUnaryRequest: (GRPCRequest service: 'grpc.health.v1.Health' method: 'Check' payload: #[  ]).
		  #answered ]
		  on: GRPCTransportError
		  do: [ :error | error return: #refused ]
]

{ #category : 'executing' }
GRPCInteropManyConnections >> run: anInteger [

	| before |
	before := self inUse.
	count := anInteger.
	self connect.
	self inUse keysAndValuesDo: [ :name :number |
			number > (before at: name) ifTrue: [
					self note: ('{1} {2} are left' format: {
								 (number - (before at: name)).
								 name }) ] ].
	self checkServers
]

{ #category : 'initialization' }
GRPCInteropManyConnections >> setServers: aGRPCInteropTLSServers [

	servers := aGRPCInteropTLSServers.
	count := 0.
	happenedTexts := OrderedCollection new
]

{ #category : 'reporting' }
GRPCInteropManyConnections >> title [

	^ '{1}, {2} in all' format: {
			  self name.
			  count }
]
