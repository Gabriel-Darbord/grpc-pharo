"
I am what a server answered to a request. Look at my status first: a call that the server refused also gives a response.

	response status isOk
		ifTrue: [ response payload ]
		ifFalse: [ response status message ]

My payload is the bytes of the message, or nil when the call failed. The metadata the server sent is in initialMetadata and trailingMetadata.
"
Class {
	#name : 'GRPCResponse',
	#superclass : 'Object',
	#instVars : [
		'httpStatus',
		'contentType',
		'initialMetadata',
		'trailingMetadata',
		'messageFrames',
		'status'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'validating' }
GRPCResponse >> checkIsUnary [
	"A unary call has one message. Only a call that failed may have none."

	messageFrames size > 1 ifTrue: [
		GRPCProtocolError signal: ('The server sent {1} messages, and a unary call has one' format: { messageFrames size }) ].
	(messageFrames isEmpty and: [ self status isOk ]) ifTrue: [
		GRPCProtocolError signal: 'The server sent the status OK and no message' ]
]

{ #category : 'accessing' }
GRPCResponse >> contentType [

	^ contentType
]

{ #category : 'accessing' }
GRPCResponse >> contentType: aStringOrNil [

	contentType := aStringOrNil
]

{ #category : 'decoding' }
GRPCResponse >> decompressMessagesUpTo: anInteger [
	"Replaces the messages the server compressed. None may grow past the size given."

	| decoder |
	decoder := GRPCMessageDecoder
		           encoding: (initialMetadata valueAt: 'grpc-encoding' ifAbsent: [ 'identity' ])
		           maximumSize: anInteger.
	messageFrames := messageFrames collect: [ :each | decoder decode: each ]
]

{ #category : 'accessing' }
GRPCResponse >> httpStatus [

	^ httpStatus
]

{ #category : 'accessing' }
GRPCResponse >> httpStatus: anIntegerOrNil [

	httpStatus := anIntegerOrNil
]

{ #category : 'accessing' }
GRPCResponse >> initialMetadata [

	^ initialMetadata
]

{ #category : 'accessing' }
GRPCResponse >> initialMetadata: aGRPCMetadata [

	initialMetadata := aGRPCMetadata
]

{ #category : 'initialization' }
GRPCResponse >> initialize [

	super initialize.
	initialMetadata := GRPCMetadata new.
	trailingMetadata := GRPCMetadata new.
	messageFrames := #(  )
]

{ #category : 'accessing' }
GRPCResponse >> messageFrames [

	^ messageFrames
]

{ #category : 'accessing' }
GRPCResponse >> messageFrames: aCollection [

	messageFrames := aCollection asArray
]

{ #category : 'accessing' }
GRPCResponse >> payload [

	messageFrames isEmpty ifTrue: [ ^ nil ].
	^ messageFrames first payload
]

{ #category : 'private' }
GRPCResponse >> resolvedStatus [
	"A response without a gRPC status can come from something else, such as a proxy. Its HTTP status then says what happened, unless that is 200."

	(trailingMetadata allValuesAt: 'grpc-status') ifEmpty: [
		(trailingMetadata isEmpty or: [ httpStatus ~= 200 ]) ifTrue: [
			^ GRPCStatus synthesizedFromHttpStatus: httpStatus contentType: contentType ] ].
	^ GRPCStatus fromTrailers: trailingMetadata
]

{ #category : 'accessing' }
GRPCResponse >> status [

	^ status ifNil: [ self resolvedStatus ]
]

{ #category : 'accessing' }
GRPCResponse >> status: aGRPCStatus [

	status := aGRPCStatus
]

{ #category : 'accessing' }
GRPCResponse >> trailingMetadata [

	^ trailingMetadata
]

{ #category : 'accessing' }
GRPCResponse >> trailingMetadata: aGRPCMetadata [

	trailingMetadata := aGRPCMetadata
]
