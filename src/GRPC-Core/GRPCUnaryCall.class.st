"
I am a request together with the channel it goes to, for code that makes a call in one place and runs it in another.

	call := GRPCUnaryCall channel: aGRPCChannel request: aGRPCRequest.
	response := call execute
"
Class {
	#name : 'GRPCUnaryCall',
	#superclass : 'Object',
	#instVars : [
		'channel',
		'request'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'instance creation' }
GRPCUnaryCall class >> channel: aGRPCChannel request: aGRPCRequest [

	^ self new
		  channel: aGRPCChannel;
		  request: aGRPCRequest;
		  yourself
]

{ #category : 'accessing' }
GRPCUnaryCall >> channel: aGRPCChannel [

	channel := aGRPCChannel
]

{ #category : 'executing' }
GRPCUnaryCall >> execute [

	^ channel executeUnaryRequest: request
]

{ #category : 'accessing' }
GRPCUnaryCall >> request: aGRPCRequest [

	request := aGRPCRequest
]
