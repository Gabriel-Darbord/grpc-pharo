"
I am one method that a server offers: the name of its service, its own name, and the handler that answers. My subclasses are the four shapes of gRPC, which say how many messages each side sends.

	method := GRPCUnaryMethod service: 'demo.Echo' method: 'Say' handler: [ :message :call | message ].
	aGRPCServer addMethod: method

A handler is a block, or another object that understands cull: and cull:cull:, such as a MessageSend.
"
Class {
	#name : 'GRPCServerMethod',
	#superclass : 'Object',
	#instVars : [
		'serviceName',
		'methodName',
		'handler'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'instance creation' }
GRPCServerMethod class >> service: serviceString method: methodString handler: anObject [

	^ self new setService: serviceString method: methodString handler: anObject
]

{ #category : 'accessing' }
GRPCServerMethod >> methodName [

	^ methodName
]

{ #category : 'accessing' }
GRPCServerMethod >> path [

	^ '/{1}/{2}' format: {
			  serviceName.
			  methodName }
]

{ #category : 'running' }
GRPCServerMethod >> runWith: aGRPCServerCall [
	"Lets the handler answer. An error in it is for the server to handle."

	self subclassResponsibility
]

{ #category : 'accessing' }
GRPCServerMethod >> serviceName [

	^ serviceName
]

{ #category : 'initialization' }
GRPCServerMethod >> setService: serviceString method: methodString handler: anObject [

	serviceName := serviceString asString.
	methodName := methodString asString.
	handler := anObject
]
