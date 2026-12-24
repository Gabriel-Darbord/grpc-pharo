"
I am a service that brings its own handlers, so that a server takes it as a whole. A subclass gives its name, and registers its methods.

	MyEchoService >> serviceName

		^ 'demo.Echo'

	MyEchoService >> registerOn: aGRPCServer

		aGRPCServer service: self serviceName method: 'Say' unary: [ :message :call | message ]

	server addService: MyEchoService new

I also hear when the server starts and stops. A method that never ends by itself, like one that watches something, has to end then.
"
Class {
	#name : 'GRPCServerService',
	#superclass : 'Object',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'accessing' }
GRPCServerService >> fileDescriptorSet [
	"The description of my methods, for GRPCReflectionService: what protoc writes with --include_imports --descriptor_set_out. Empty when there is none."

	^ #[  ]
]

{ #category : 'private' }
GRPCServerService >> reading: aBlock [
	"What the block cannot read in a request becomes the status that other servers give for it."

	^ aBlock
		  on: GRPCProtocolError
		  do: [ GRPCStatusError signalCode: 13 message: 'The request is not the message that the method takes' ]
]

{ #category : 'registering' }
GRPCServerService >> registerOn: aGRPCServer [
	"Gives the server one handler for each method."

	self subclassResponsibility
]

{ #category : 'notifications' }
GRPCServerService >> serverStarted [
	"The server takes calls from now on."

	
]

{ #category : 'notifications' }
GRPCServerService >> serverStopping [
	"The server takes no new connection, and waits for the calls that run."

	
]

{ #category : 'accessing' }
GRPCServerService >> serviceName [
	"With its package, as in demo.Echo"

	self subclassResponsibility
]
