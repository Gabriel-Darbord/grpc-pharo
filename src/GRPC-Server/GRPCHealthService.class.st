"
I tell a client whether the services of the server are ready, by the protocol that tools and load balancers know: grpc.health.v1.Health, with its methods Check, List and Watch.

	health := GRPCHealthService new.
	server addService: health.
	health beNotServing: 'demo.Echo'.
	""later"" health beServing: 'demo.Echo'

The name '' stands for the whole server, and is ready from the start. I know no other name before I am told, not even one of a service that the server has.

While the server stops after its calls, every service I know is not serving, and a watch ends with UNAVAILABLE.
"
Class {
	#name : 'GRPCHealthService',
	#superclass : 'GRPCServerService',
	#instVars : [
		'statuses',
		'watchers',
		'mutex',
		'isStopping'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'accessing' }
GRPCHealthService >> beNotServing: aString [

	self setStatus: 2 of: aString
]

{ #category : 'accessing' }
GRPCHealthService >> beServing: aString [
	"The name of a service, or '' for the whole server"

	self setStatus: 1 of: aString
]

{ #category : 'private' }
GRPCHealthService >> changing: aBlock [
	"Each watch then looks at its status again."

	mutex critical: [
			aBlock value.
			watchers do: [ :each | each signal ] ]
]

{ #category : 'calls' }
GRPCHealthService >> check: aByteArray [

	| name |
	name := self nameIn: aByteArray.
	^ self messageFor:
		  (mutex critical: [ self statusOf: name ifAbsent: [ GRPCStatusError signalCode: 5 message: 'unknown service' ] ])
]

{ #category : 'accessing' }
GRPCHealthService >> fileDescriptorSet [
	"Of grpc/health/v1/health.proto in https://github.com/grpc/grpc-proto, Copyright The gRPC Authors, under the Apache License 2.0, as google.golang.org/grpc v1.86.0 has it"

	^ 'CucGChtncnBjL2hlYWx0aC92MS9oZWFsdGgucHJvdG8SDmdycGMuaGVhbHRoLnYxIi4KEkhlYWx0aENoZWNrUmVxdWVzdBIYCgdzZXJ2aWNlGAEgASgJUgdzZXJ2aWNlIrEBChNIZWFsdGhDaGVja1Jlc3BvbnNlEkkKBnN0YXR1cxgBIAEoDjIxLmdycGMuaGVhbHRoLnYxLkhlYWx0aENoZWNrUmVzcG9uc2UuU2VydmluZ1N0YXR1c1IGc3RhdHVzIk8KDVNlcnZpbmdTdGF0dXMSCwoHVU5LTk9XThAAEgsKB1NFUlZJTkcQARIPCgtOT1RfU0VSVklORxACEhMKD1NFUlZJQ0VfVU5LTk9XThADIhMKEUhlYWx0aExpc3RSZXF1ZXN0IsQBChJIZWFsdGhMaXN0UmVzcG9uc2USTAoIc3RhdHVzZXMYASADKAsyMC5ncnBjLmhlYWx0aC52MS5IZWFsdGhMaXN0UmVzcG9uc2UuU3RhdHVzZXNFbnRyeVIIc3RhdHVzZXMaYAoNU3RhdHVzZXNFbnRyeRIQCgNrZXkYASABKAlSA2tleRI5CgV2YWx1ZRgCIAEoCzIjLmdycGMuaGVhbHRoLnYxLkhlYWx0aENoZWNrUmVzcG9uc2VSBXZhbHVlOgI4ATL9AQoGSGVhbHRoElAKBUNoZWNrEiIuZ3JwYy5oZWFsdGgudjEuSGVhbHRoQ2hlY2tSZXF1ZXN0GiMuZ3JwYy5oZWFsdGgudjEuSGVhbHRoQ2hlY2tSZXNwb25zZRJNCgRMaXN0EiEuZ3JwYy5oZWFsdGgudjEuSGVhbHRoTGlzdFJlcXVlc3QaIi5ncnBjLmhlYWx0aC52MS5IZWFsdGhMaXN0UmVzcG9uc2USUgoFV2F0Y2gSIi5ncnBjLmhlYWx0aC52MS5IZWFsdGhDaGVja1JlcXVlc3QaIy5ncnBjLmhlYWx0aC52MS5IZWFsdGhDaGVja1Jlc3BvbnNlMAFCcAoRaW8uZ3JwYy5oZWFsdGgudjFCC0hlYWx0aFByb3RvUAFaLGdvb2dsZS5nb2xhbmcub3JnL2dycGMvaGVhbHRoL2dycGNfaGVhbHRoX3YxogIMR3JwY0hlYWx0aFYxqgIOR3JwYy5IZWFsdGguVjFiBnByb3RvMw==' base64Decoded
]

{ #category : 'accessing' }
GRPCHealthService >> forget: aString [
	"A client that checks the service gets NOT_FOUND, and one that watches it SERVICE_UNKNOWN."

	self changing: [ statuses removeKey: aString ifAbsent: [ ] ]
]

{ #category : 'initialization' }
GRPCHealthService >> initialize [

	super initialize.
	mutex := GRPCHTTP2Mutex new.
	watchers := IdentitySet new.
	statuses := Dictionary new.
	isStopping := false.
	self beServing: ''
]

{ #category : 'calls' }
GRPCHealthService >> list [

	^ GRPCWireWriter streamContents: [ :writer |
			  mutex critical: [
					  statuses keysDo: [ :name |
							  writer
								  message: [ :entry |
										  entry
											  string: name at: 1;
											  bytes: (self messageFor: (self statusOf: name ifAbsent: [ 0 ])) at: 2 ]
								  at: 1 ] ] ]
]

{ #category : 'private' }
GRPCHealthService >> messageFor: anInteger [

	^ GRPCWireWriter streamContents: [ :writer | writer integer: anInteger at: 1 ]
]

{ #category : 'private' }
GRPCHealthService >> nameIn: aByteArray [

	^ self reading: [ (GRPCWireReader on: aByteArray) stringAt: 1 ]
]

{ #category : 'registering' }
GRPCHealthService >> registerOn: aGRPCServer [

	aGRPCServer
		service: self serviceName method: 'Check' unary: [ :message | self check: message ];
		service: self serviceName method: 'List' unary: [ :message | self list ];
		service: self serviceName method: 'Watch' serverStreaming: [ :message :call | self watch: message with: call ]
]

{ #category : 'notifications' }
GRPCHealthService >> serverStarted [

	self changing: [ isStopping := false ]
]

{ #category : 'notifications' }
GRPCHealthService >> serverStopping [

	self changing: [ isStopping := true ]
]

{ #category : 'accessing' }
GRPCHealthService >> serviceName [

	^ 'grpc.health.v1.Health'
]

{ #category : 'private' }
GRPCHealthService >> setStatus: anInteger of: aString [

	self changing: [ statuses at: aString put: anInteger ]
]

{ #category : 'private' }
GRPCHealthService >> statusOf: aString ifAbsent: aBlock [
	"The numbers are those of ServingStatus in health.proto. Its 2 is NOT_SERVING."

	| status |
	status := statuses at: aString ifAbsent: [ ^ aBlock value ].
	^ isStopping
		  ifTrue: [ 2 ]
		  ifFalse: [ status ]
]

{ #category : 'calls' }
GRPCHealthService >> watch: aByteArray with: aGRPCServerCall [

	| changed name |
	name := self nameIn: aByteArray.
	changed := Semaphore new.
	[
		mutex critical: [ watchers add: changed ].
		self watchServiceNamed: name with: aGRPCServerCall waitingFor: changed ] ensure: [
		mutex critical: [ watchers remove: changed ifAbsent: [ ] ] ]
]

{ #category : 'private' }
GRPCHealthService >> watchServiceNamed: aString with: aGRPCServerCall waitingFor: aSemaphore [
	"The end of the call ends me. A status that changes twice before the caller has read it may be sent once. The 3 is SERVICE_UNKNOWN."

	| last |
	last := nil.
	[
		| status |
		status := mutex critical: [ self statusOf: aString ifAbsent: [ 3 ] ].
		status = last ifFalse: [ aGRPCServerCall send: (self messageFor: status) ].
		last := status.
		isStopping ifTrue: [ GRPCStatusError signalCode: 14 message: 'The server is stopping' ].
		aSemaphore wait ] repeat
]
