"
I am a case whose calls stay open. A script says what the client does. It takes the call and a GRPCInteropStreamAnswer, and answers the messages it received:

	case := GRPCInteropStreamCase
		        named: 'empty_stream'
		        request: (GRPCRequest service: 'grpc.testing.TestService' method: 'FullDuplexCall').
	case
		script: [ :call | call endSending. call receive. #(  ) ];
		observeStatus: 'OK';
		observeMessages: 0

When I make all my calls on one connection, I can make a unary call after each of them, to know that the stream left the connection in order.
"
Class {
	#name : 'GRPCInteropStreamCase',
	#superclass : 'GRPCInteropCase',
	#instVars : [
		'script',
		'followingRequest'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'private' }
GRPCInteropStreamCase >> answerOf: aBlock [
	"The block opens the stream."

	| answer |
	answer := GRPCInteropStreamAnswer new.
	[
		| call |
		call := aBlock value.
		[
			answer
				messages: (script cull: call cull: answer);
				readEndingOf: call ] ensure: [ call cancel ] ]
		on: GRPCDeadlineExceeded
		do: [ :error | answer beLate: error ].
	^ answer
]

{ #category : 'configuration' }
GRPCInteropStreamCase >> beFollowedBy: aGRPCInteropCase [
	"Make the unary call of the case after each stream, on the same connection."

	self beOnOneConnection.
	followingRequest := aGRPCInteropCase request.
	self observe: 'then ' , aGRPCInteropCase name expect: 'OK' by: [ :answer | answer noteNamed: 'following status' ]
]

{ #category : 'private' }
GRPCInteropStreamCase >> callOn: aGRPCHTTP2Connection [

	| answer |
	answer := self answerOf: [ aGRPCHTTP2Connection openStream: request defaultMetadata: GRPCMetadata new userAgent: nil ].
	followingRequest ifNotNil: [
			answer
				note:
				(aGRPCHTTP2Connection executeUnaryRequest: followingRequest defaultMetadata: GRPCMetadata new userAgent: nil) status codeName
				as: 'following status' ].
	^ answer
]

{ #category : 'private' }
GRPCInteropStreamCase >> callThrough: aGRPCChannel [

	^ self answerOf: [ aGRPCChannel openStream: request ]
]

{ #category : 'expectations' }
GRPCInteropStreamCase >> observeBodySizes: sizes [

	self observe: 'payload body bytes' expect: sizes by: [ :answer | answer bodySizes ]
]

{ #category : 'expectations' }
GRPCInteropStreamCase >> observeEchoOf: trailerBytes [
	"Asks the server to send two keys back, one in the headers and the other in the trailers."

	| headerKey trailerKey header |
	headerKey := 'x-grpc-test-echo-initial'.
	header := 'test_initial_metadata_value'.
	trailerKey := 'x-grpc-test-echo-trailing-bin'.
	request metadata
		addKey: headerKey value: header;
		addKey: trailerKey value: trailerBytes.
	self
		observe: 'initial metadata' expect: { header } by: [ :answer | (answer initialMetadata allValuesAt: headerKey) asArray ];
		observe: 'trailing metadata'
		expect: { trailerBytes }
		by: [ :answer | (answer trailingMetadata allValuesAt: trailerKey) asArray ]
]

{ #category : 'configuration' }
GRPCInteropStreamCase >> script: aBlock [

	script := aBlock
]

{ #category : 'reporting' }
GRPCInteropStreamCase >> title [

	^ name
]
