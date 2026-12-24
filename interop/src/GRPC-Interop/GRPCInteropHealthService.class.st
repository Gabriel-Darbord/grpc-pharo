"
I am the health service, and I remember how each watch ended, for a case that asks what the server saw. I do for the Pharo server what interop/health does for the one of grpc-go.

	health endOfWatch: 'demo'. ""'context canceled', once the client has left a watch of demo""

The words are those of Go, so that one report fits both servers.
"
Class {
	#name : 'GRPCInteropHealthService',
	#superclass : 'GRPCHealthService',
	#instVars : [
		'ended',
		'endedMutex'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'accessing' }
GRPCInteropHealthService >> endOfWatch: aString [
	"Waits for one watch of the service to end. Answers why it did, or nil when none does within two seconds."

	^ ((self endsOf: aString) waitTimeoutSeconds: 2)
		  ifTrue: [ nil ]
		  ifFalse: [ 'context canceled' ]
]

{ #category : 'private' }
GRPCInteropHealthService >> endsOf: aString [

	^ endedMutex critical: [ ended at: aString ifAbsentPut: [ Semaphore new ] ]
]

{ #category : 'initialization' }
GRPCInteropHealthService >> initialize [

	super initialize.
	ended := Dictionary new.
	endedMutex := Mutex new
]

{ #category : 'calls' }
GRPCInteropHealthService >> watch: aByteArray with: aGRPCServerCall [
	"A watch has no end of its own. The server does not stop in these cases, so it ends because the client leaves."

	^ [ super watch: aByteArray with: aGRPCServerCall ] ensure: [ (self endsOf: (self nameIn: aByteArray)) signal ]
]
