"
I am one call as its handler sees it.

	server
		service: 'demo.Counter'
		method: 'Count'
		serverStreaming: [ :message :call |
			call initialMetadata addKey: 'x-region' value: 'north'.
			message do: [ :byte | call send: (ByteArray with: byte) ].
			call trailingMetadata addKey: 'x-total' value: message size printString ]

- metadata is what the caller sent. initialMetadata goes out before the first message, and trailingMetadata after the last one.
- receive waits for the next message, and answers nil when the caller has no more. send: waits while the caller does not read.
- One process can receive while another one sends.
- To end with an error, signal a GRPCStatusError.

When the caller cancels, or its deadline passes, the process of the handler is terminated: its ensure: blocks run, and nothing after them. So a handler cleans up in an ensure: block.
"
Class {
	#name : 'GRPCServerCall',
	#superclass : 'Object',
	#instVars : [
		'stream',
		'serviceName',
		'methodName',
		'metadata',
		'initialMetadata',
		'trailingMetadata',
		'assembler',
		'decoder',
		'messageEncoding',
		'acceptedEncodings',
		'deadline',
		'timer',
		'maximumMessageSize'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'constants' }
GRPCServerCall class >> responseHeaders [
	"What starts each answer"

	^ {
		  (':status' -> '200').
		  ('content-type' -> 'application/grpc').
		  ('grpc-accept-encoding' -> (',' join: GRPCMessageDecoder supportedEncodings)) }
]

{ #category : 'instance creation' }
GRPCServerCall class >> stream: aGRPCHTTP2ServerStream maximumMessageSize: anInteger timer: aGRPCServerTimer [

	^ self new setStream: aGRPCHTTP2ServerStream maximumMessageSize: anInteger timer: aGRPCServerTimer
]

{ #category : 'constants' }
GRPCServerCall class >> timeoutUnits [
	"How many milliseconds each unit of grpc-timeout is"

	^ {
		  ($H -> 3600000).
		  ($M -> 60000).
		  ($S -> 1000).
		  ($m -> 1).
		  ($u -> (1 / 1000)).
		  ($n -> (1 / 1000000)) } asDictionary
]

{ #category : 'testing' }
GRPCServerCall >> acceptsEncoding: aString [
	"Whether the caller can read messages that are compressed in this way"

	^ aString = 'identity' or: [ acceptedEncodings includes: aString ]
]

{ #category : 'private' }
GRPCServerCall >> checkMessageEncoding: aString [

	(self acceptsEncoding: aString) ifFalse: [ self error: 'The caller does not accept messages in the encoding ' , aString ].
	stream areHeadersSent ifTrue: [ self error: 'The encoding of the messages goes out before the first one' ]
]

{ #category : 'accessing' }
GRPCServerCall >> clientCertificate [
	"Who calls: a GRPCTLSCertificate, checked in the handshake. nil when the client has shown none, or the server did not ask, or runs without TLS"

	^ stream clientCertificate
]

{ #category : 'private' }
GRPCServerCall >> customAssociationsOf: aGRPCMetadata [
	"gRPC and HTTP have their own headers, which a handler cannot replace."

	| reserved |
	reserved := GRPCHTTP2RequestHeaders protocolFieldNames , GRPCHTTP2RequestHeaders connectionFieldNames.
	^ aGRPCMetadata httpHeaderAssociations reject: [ :each | (reserved includes: each key) or: [ each key beginsWith: 'grpc-' ] ]
]

{ #category : 'ending' }
GRPCServerCall >> endWithStatus: aGRPCStatus [
	"The server sends me when the handler is done. Does nothing when the call has ended before."

	stream endWithHeaders: (self trailersFor: aGRPCStatus)
]

{ #category : 'private' }
GRPCServerCall >> expire [
	"The process of the timer sends me."

	stream interruptWith: [ self trailersFor: (GRPCStatus code: 4 message: 'The deadline of the call has passed' details: nil) ]
]

{ #category : 'accessing' }
GRPCServerCall >> initialMetadata [
	"What goes to the caller before the first message. Add to it before that message is sent."

	^ initialMetadata
]

{ #category : 'initialization' }
GRPCServerCall >> initialize [

	super initialize.
	initialMetadata := GRPCMetadata new.
	trailingMetadata := GRPCMetadata new.
	acceptedEncodings := #(  )
]

{ #category : 'testing' }
GRPCServerCall >> isEnded [
	"Whether the call is over. A process that the handler started can ask, for it is not ended with the call."

	^ stream isEnded
]

{ #category : 'accessing' }
GRPCServerCall >> messageEncoding: aString [
	"Says that the messages I send are compressed. As on the side of the client, you give me the bytes already compressed. Ask acceptsEncoding: first."

	self checkMessageEncoding: aString.
	messageEncoding := aString = 'identity' ifFalse: [ aString ]
]

{ #category : 'receiving' }
GRPCServerCall >> messagesDo: aBlock [
	"Takes each message as soon as it is there, until the caller has no more."

	[ aBlock value: (self receive ifNil: [ ^ self ]) ] repeat
]

{ #category : 'accessing' }
GRPCServerCall >> metadata [
	"What the caller sent with its request"

	^ metadata
]

{ #category : 'accessing' }
GRPCServerCall >> methodName [

	^ methodName
]

{ #category : 'initialization' }
GRPCServerCall >> open [
	"Reads the headers of the request. What is wrong with them becomes a status."

	| encoding request |
	request := stream request.
	self readPath: request path.
	request at: 'grpc-timeout' ifPresent: [ :timeout | self startDeadline: timeout ].
	acceptedEncodings := (request at: 'grpc-accept-encoding' ifAbsent: [ '' ]) substrings: ', '.
	encoding := request at: 'grpc-encoding' ifAbsent: [ 'identity' ].
	(GRPCMessageDecoder supportedEncodings includes: encoding) ifFalse: [
		self signalCode: 12 message: 'This server cannot read messages in the encoding ' , encoding ].
	assembler := GRPCMessageAssembler maximumSize: maximumMessageSize.
	decoder := GRPCMessageDecoder encoding: encoding maximumSize: maximumMessageSize.
	metadata := [ request metadata ]
		            on: Error
		            do: [ self signalCode: 13 message: 'A binary value of the metadata is not base64' ]
]

{ #category : 'accessing' }
GRPCServerCall >> path [
	"A slash, the name of the service, a slash, and the name of the method"

	^ stream request path
]

{ #category : 'printing' }
GRPCServerCall >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: self path;
		nextPut: $)
]

{ #category : 'initialization' }
GRPCServerCall >> readPath: aString [
	"The name of the service can hold a slash. The one before the method is the last."

	| lastSlash |
	lastSlash := aString lastIndexOf: $/.
	(aString first = $/ and: [ lastSlash > 1 ]) ifFalse: [
		self signalCode: 12 message: 'The path of a call is a slash, a service, a slash and a method' ].
	serviceName := aString copyFrom: 2 to: lastSlash - 1.
	methodName := aString allButFirst: lastSlash
]

{ #category : 'receiving' }
GRPCServerCall >> receive [
	"Waits for the next message. Answers its bytes, or nil when the caller has no more."

	| code |
	[ ^ self receiveMessage ]
		on: GRPCProtocolError
		do: [ :error |
				code := (GRPCMessageTooLarge handles: error)
					        ifTrue: [ 8 ]
					        ifFalse: [ 13 ] ].
	code = 8 ifTrue: [
		self signalCode: 8 message: ('A message is larger than the {1} bytes that this server accepts' format: { maximumMessageSize }) ].
	self signalCode: 13 message: 'A message of the request is damaged'
]

{ #category : 'private' }
GRPCServerCall >> receiveMessage [

	| frame |
	frame := stream receiveFrameWith: assembler.
	frame ifNotNil: [ ^ (decoder decode: frame) payload ].
	assembler isEmpty ifFalse: [ GRPCProtocolError signal: 'The request ends in the middle of a message' ].
	^ nil
]

{ #category : 'receiving' }
GRPCServerCall >> receiveOnly [
	"The one message of a method that takes one. Any other number is an error of the caller."

	| message |
	message := self receive.
	(message isNotNil and: [ self receive isNil ]) ifFalse: [
		self signalCode: 12 message: 'The method takes one message, and the request does not have exactly one' ].
	^ message
]

{ #category : 'accessing' }
GRPCServerCall >> remainingMilliseconds [
	"How long the caller still waits, or nil when it gave no deadline"

	^ deadline ifNotNil: [ deadline - GRPCServerTimer now max: 0 ]
]

{ #category : 'private' }
GRPCServerCall >> responseHeaders [

	| headers |
	headers := self class responseHeaders.
	messageEncoding ifNotNil: [ headers := headers , { ('grpc-encoding' -> messageEncoding) } ].
	^ headers , (self customAssociationsOf: initialMetadata)
]

{ #category : 'sending' }
GRPCServerCall >> send: aByteArray [
	"Waits while the caller leaves too much unread. Signals GRPCCallEnded when the call is over."

	self send: aByteArray waking: true
]

{ #category : 'private' }
GRPCServerCall >> send: aByteArray waking: aBoolean [
	"A string is refused, for only the handler knows how to encode it."

	(aByteArray isKindOf: ByteArray) ifFalse: [ self error: 'A message must be a ByteArray' ].
	self sendInitialMetadataWaking: false.
	stream send: (GRPCMessageFramer frameMessage: aByteArray compressed: messageEncoding isNotNil) waking: aBoolean
]

{ #category : 'sending' }
GRPCServerCall >> sendInitialMetadata [
	"Lets the caller have it now, and not with the first message. What is added after me does not go out."

	self sendInitialMetadataWaking: true
]

{ #category : 'private' }
GRPCServerCall >> sendInitialMetadataWaking: aBoolean [

	stream areHeadersSent ifFalse: [ stream sendHeaders: self responseHeaders waking: aBoolean ]
]

{ #category : 'sending' }
GRPCServerCall >> sendOnly: aByteArray [
	"The one message of a method that answers one. It goes out together with the status."

	self send: aByteArray waking: false
]

{ #category : 'accessing' }
GRPCServerCall >> serviceName [

	^ serviceName
]

{ #category : 'initialization' }
GRPCServerCall >> setStream: aGRPCHTTP2ServerStream maximumMessageSize: anInteger timer: aGRPCServerTimer [

	stream := aGRPCHTTP2ServerStream.
	maximumMessageSize := anInteger.
	timer := aGRPCServerTimer
]

{ #category : 'private' }
GRPCServerCall >> signalCode: anInteger message: aString [

	GRPCStatusError signalCode: anInteger message: aString
]

{ #category : 'initialization' }
GRPCServerCall >> signalMalformedTimeout [

	self signalCode: 13 message: 'grpc-timeout is malformed'
]

{ #category : 'initialization' }
GRPCServerCall >> startDeadline: aString [
	"At most eight digits and a unit, as in 100m for 100 milliseconds"

	| digits milliseconds |
	(aString size between: 2 and: 9) ifFalse: [ self signalMalformedTimeout ].
	digits := aString allButLast.
	(digits allSatisfy: [ :each | each between: $0 and: $9 ]) ifFalse: [ self signalMalformedTimeout ].
	milliseconds := digits asInteger * (self class timeoutUnits at: aString last ifAbsent: [ self signalMalformedTimeout ]).
	deadline := GRPCServerTimer now + milliseconds ceiling.
	stream deadlineEntry: (timer after: milliseconds ceiling do: [ self expire ])
]

{ #category : 'private' }
GRPCServerCall >> trailersFor: aGRPCStatus [
	"An answer without a message or metadata before it is one block of headers."

	| trailers |
	trailers := aGRPCStatus httpTrailerAssociations , (self customAssociationsOf: trailingMetadata).
	(stream areHeadersSent not and: [ initialMetadata isEmpty ]) ifTrue: [ ^ self responseHeaders , trailers ].
	self sendInitialMetadataWaking: false.
	^ trailers
]

{ #category : 'accessing' }
GRPCServerCall >> trailingMetadata [
	"What goes to the caller with the status. Add to it at any time."

	^ trailingMetadata
]
