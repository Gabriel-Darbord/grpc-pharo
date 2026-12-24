"
I am grpc.testing.TestService, the service that the interoperability client of every gRPC library calls. I do what interop-test-descriptions.md asks of a server, as the one of grpc-go does.

	server := GRPCServer new.
	server addService: GRPCInteropService new.
	server start

A response has a body of zeros, as large as the request asks for. UnimplementedCall is left out, for a case calls it to be told so.
"
Class {
	#name : 'GRPCInteropService',
	#superclass : 'GRPCServerService',
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'private' }
GRPCInteropService >> checkStatusIn: aGRPCWireReader [
	"A request can name the status that the call is to end with."

	| status |
	status := aGRPCWireReader messageAt: 7.
	(status integerAt: 1) = 0 ifFalse: [ GRPCStatusError signalCode: (status integerAt: 1) message: (status stringAt: 2) ]
]

{ #category : 'private' }
GRPCInteropService >> echoMetadataOf: aGRPCServerCall [
	"The first value of each of the two keys: one goes back before the messages, the other after them."

	(aGRPCServerCall metadata allValuesAt: 'x-grpc-test-echo-initial') ifNotEmpty: [ :values |
			aGRPCServerCall initialMetadata addKey: 'x-grpc-test-echo-initial' value: values first.
			aGRPCServerCall sendInitialMetadata ].
	(aGRPCServerCall metadata allValuesAt: 'x-grpc-test-echo-trailing-bin') ifNotEmpty: [ :values |
		aGRPCServerCall trailingMetadata addKey: 'x-grpc-test-echo-trailing-bin' value: values first ]
]

{ #category : 'calls' }
GRPCInteropService >> fullDuplexCall: aGRPCServerCall [
	"Answers each request before it takes the next."

	self echoMetadataOf: aGRPCServerCall.
	aGRPCServerCall messagesDo: [ :message |
			| request |
			request := self read: message.
			self checkStatusIn: request.
			self sendResponsesTo: request with: aGRPCServerCall ]
]

{ #category : 'calls' }
GRPCInteropService >> halfDuplexCall: aGRPCServerCall [
	"Answers once all requests are there."

	| requests |
	requests := OrderedCollection new.
	aGRPCServerCall messagesDo: [ :message | requests add: (self read: message) ].
	requests do: [ :each | self sendResponsesTo: each with: aGRPCServerCall ]
]

{ #category : 'private' }
GRPCInteropService >> read: aByteArray [

	^ self reading: [ GRPCWireReader on: aByteArray ]
]

{ #category : 'registering' }
GRPCInteropService >> registerOn: aGRPCServer [

	aGRPCServer
		service: self serviceName method: 'EmptyCall' unary: [ :message | #[  ] ];
		service: self serviceName method: 'UnaryCall' unary: [ :message :call | self unaryCall: message with: call ];
		service: self serviceName method: 'StreamingInputCall' clientStreaming: [ :call | self streamingInputCall: call ];
		service: self serviceName
		method: 'StreamingOutputCall'
		serverStreaming: [ :message :call | self sendResponsesTo: (self read: message) with: call ];
		service: self serviceName method: 'FullDuplexCall' bidirectional: [ :call | self fullDuplexCall: call ];
		service: self serviceName method: 'HalfDuplexCall' bidirectional: [ :call | self halfDuplexCall: call ]
]

{ #category : 'private' }
GRPCInteropService >> responseOfSize: anInteger [
	"A SimpleResponse and a StreamingOutputCallResponse are alike: field 1 is a Payload, whose field 2 is the body."

	^ GRPCWireWriter streamContents: [ :response |
		  response message: [ :payload | payload bytes: (ByteArray new: anInteger) at: 2 ] at: 1 ]
]

{ #category : 'private' }
GRPCInteropService >> sendResponsesTo: aGRPCWireReader with: aGRPCServerCall [
	"Each ResponseParameters asks for one, of a size, after a wait in microseconds."

	(aGRPCWireReader allMessagesAt: 2) do: [ :each |
			(Delay forMilliseconds: ((each integerAt: 2) / 1000) ceiling) wait.
			aGRPCServerCall send: (self responseOfSize: (each integerAt: 1)) ]
]

{ #category : 'accessing' }
GRPCInteropService >> serviceName [

	^ 'grpc.testing.TestService'
]

{ #category : 'calls' }
GRPCInteropService >> streamingInputCall: aGRPCServerCall [

	| size |
	size := 0.
	aGRPCServerCall messagesDo: [ :message | size := size + (((self read: message) messageAt: 1) bytesAt: 2) size ].
	^ GRPCWireWriter streamContents: [ :writer | writer integer: size at: 1 ]
]

{ #category : 'calls' }
GRPCInteropService >> unaryCall: aByteArray with: aGRPCServerCall [

	| request |
	request := self read: aByteArray.
	self echoMetadataOf: aGRPCServerCall.
	self checkStatusIn: request.
	^ self responseOfSize: (request integerAt: 2)
]
