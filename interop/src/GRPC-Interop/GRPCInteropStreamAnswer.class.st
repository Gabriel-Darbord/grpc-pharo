"
I am what a call that stays open gave, once it is over. An observation reads me as it reads the response of a unary call.

	answer := GRPCInteropStreamAnswer new.
	answer
		messages: messages;
		readEndingOf: aGRPCStreamingCall;
		note: 'context canceled' as: 'the server saw'.
	answer noteNamed: 'the server saw'

My notes are what the script of a case has seen besides.
"
Class {
	#name : 'GRPCInteropStreamAnswer',
	#superclass : 'GRPCResponse',
	#instVars : [
		'notes'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'accessing' }
GRPCInteropStreamAnswer >> beLate: aGRPCDeadlineExceeded [

	self status: (GRPCStatus code: 4 message: aGRPCDeadlineExceeded messageText details: nil)
]

{ #category : 'accessing' }
GRPCInteropStreamAnswer >> bodySizes [
	"The sizes of the messages, in the order in which they came"

	^ messageFrames collect: [ :each | GRPCInteropMessage bodySizeOfResponse: each payload ]
]

{ #category : 'initialization' }
GRPCInteropStreamAnswer >> initialize [

	super initialize.
	notes := Dictionary new
]

{ #category : 'accessing' }
GRPCInteropStreamAnswer >> messages: aCollection [

	self messageFrames: (aCollection collect: [ :each | GRPCMessageFrame payload: each compressed: false ])
]

{ #category : 'accessing' }
GRPCInteropStreamAnswer >> note: anObject as: aString [

	notes at: aString put: anObject
]

{ #category : 'accessing' }
GRPCInteropStreamAnswer >> noteNamed: aString [

	^ notes at: aString ifAbsent: [ 'nothing' ]
]

{ #category : 'accessing' }
GRPCInteropStreamAnswer >> readEndingOf: aGRPCStreamingCall [
	"The standard cases want DEADLINE_EXCEEDED as a status. The library signals an error when it finds out before the server."

	[
		self
			initialMetadata: aGRPCStreamingCall initialMetadata;
			trailingMetadata: aGRPCStreamingCall trailingMetadata;
			status: aGRPCStreamingCall status ]
		on: GRPCDeadlineExceeded
		do: [ :error | self beLate: error ]
]
