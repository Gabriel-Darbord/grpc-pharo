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
		'maximumMessageSize',
		'deadlineEntry',
		'lastMessage',
		'isOver'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'accessing' }
GRPCServerCall class >> answerWith: aGRPCStatus [
	"The whole answer to a call that nobody has answered yet, as HPACKHeaders"

	^ GRPCHTTP2HeaderFields fromAssociations: self responseHeaders , aGRPCStatus httpTrailerAssociations
]

{ #category : 'accessing' }
GRPCServerCall class >> connectionFieldNames [
	"They belong to HTTP/1.1 (RFC 9113, 8.2.2)."

	^ #( 'connection' 'keep-alive' 'proxy-connection' 'transfer-encoding' 'upgrade' )
]

{ #category : 'testing' }
GRPCServerCall class >> isCall: anH2RequestHeaders [
	"Whether the request calls a method. The type can go on with the encoding of the messages, as in application/grpc+proto."

	| rest type |
	type := (anH2RequestHeaders at: 'content-type' ifAbsent: [ '' ]) asLowercase.
	(anH2RequestHeaders method = 'POST' and: [ type beginsWith: 'application/grpc' ]) ifFalse: [ ^ false ].
	rest := type allButFirst: 'application/grpc' size.
	^ rest isEmpty or: [ '+;' includes: rest first ]
]

{ #category : 'accessing' }
GRPCServerCall class >> protocolFieldNames [
	"What gRPC and HTTP say to each other. The other fields are the metadata of the caller."

	^ #( 'content-type' 'content-length' 'te' 'grpc-timeout' 'grpc-encoding' 'grpc-accept-encoding' )
]

{ #category : 'constants' }
GRPCServerCall class >> responseHeaders [
	"What starts each answer"

	^ {
		  (':status' -> '200').
		  ('content-type' -> 'application/grpc').
		  ('grpc-accept-encoding' -> (',' join: GRPCMessageDecoder supportedEncodings)) }
]

{ #category : 'instance creation' }
GRPCServerCall class >> stream: anH2ServerStream maximumMessageSize: anInteger timer: aGRPCServerTimer [

	^ self new setStream: anH2ServerStream maximumMessageSize: anInteger timer: aGRPCServerTimer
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
GRPCServerCall >> checkMessage: anObject [
	"A string is refused, for only the handler knows how to encode it."

	(anObject isKindOf: ByteArray) ifFalse: [ self error: 'A message must be a ByteArray' ]
]

{ #category : 'private' }
GRPCServerCall >> checkMessageEncoding: aString [

	(self acceptsEncoding: aString) ifFalse: [ self error: 'The caller does not accept messages in the encoding ' , aString ].
	stream isAnswered ifTrue: [ self error: 'The encoding of the messages goes out before the first one' ]
]

{ #category : 'accessing' }
GRPCServerCall >> clientCertificate [
	"Who calls: an H2TLSCertificate, checked in the handshake. nil when the client has shown none, or the server did not ask, or runs without TLS"

	^ stream clientCertificate
]

{ #category : 'private' }
GRPCServerCall >> customAssociationsOf: aGRPCMetadata [
	"gRPC and HTTP have their own headers, which a handler cannot replace."

	| reserved |
	reserved := self class protocolFieldNames , self class connectionFieldNames.
	^ aGRPCMetadata httpHeaderAssociations reject: [ :each | (reserved includes: each key) or: [ each key beginsWith: 'grpc-' ] ]
]

{ #category : 'ending' }
GRPCServerCall >> endHandlerWithCall [
	"Nobody takes the answer of the handler once the call is over. Its process is this one."

	| handler |
	handler := Processor activeProcess.
	stream whenAbandoned: [
			isOver := true.
			handler terminate ]
]

{ #category : 'ending' }
GRPCServerCall >> endWithStatus: aGRPCStatus [
	"The server sends me when the handler is done. Does nothing when the call has ended before. The deadline is of no use any more, and from now on nobody ends the process of the handler."

	isOver := true.
	[ self sendStatus: aGRPCStatus ]
		on: H2StreamEnded
		do: [ :error | error return ].
	stream handlerIsOver.
	deadlineEntry ifNotNil: [ :entry | entry cancel ]
]

{ #category : 'private' }
GRPCServerCall >> expire [
	"The process of the timer sends me."

	| trailers |
	trailers := self trailersFor: (GRPCStatus code: 4 message: 'The deadline of the call has passed' details: nil).
	stream interruptWithHeaders: (self fieldsFrom: self responseHeaders , trailers) trailers: (self fieldsFrom: trailers)
]

{ #category : 'private' }
GRPCServerCall >> fieldsFrom: associations [

	^ GRPCHTTP2HeaderFields fromAssociations: associations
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
	acceptedEncodings := #(  ).
	isOver := false
]

{ #category : 'testing' }
GRPCServerCall >> isEnded [
	"Whether the call is over. A process that the handler started can ask, for it is not ended with the call."

	^ isOver or: [ stream isClosed ]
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

{ #category : 'private' }
GRPCServerCall >> metadataOf: anH2RequestHeaders [
	"Signals an error for a binary value that is not base64."

	| names |
	names := self class protocolFieldNames.
	^ GRPCMetadata fromHttpHeaderAssociations:
		  (GRPCHTTP2HeaderFields associationsFrom: (anH2RequestHeaders fields reject: [ :each | names includes: each name ]))
]

{ #category : 'accessing' }
GRPCServerCall >> methodName [

	^ methodName
]

{ #category : 'initialization' }
GRPCServerCall >> open [
	"Reads the headers of the request. What is wrong with them becomes a status."

	| encoding request timeout |
	request := stream request.
	self readPath: request path.
	timeout := request at: 'grpc-timeout' ifAbsent: [ nil ].
	timeout ifNotNil: [ self startDeadline: timeout ].
	self endHandlerWithCall.
	acceptedEncodings := (request at: 'grpc-accept-encoding' ifAbsent: [ '' ]) substrings: ', '.
	encoding := request at: 'grpc-encoding' ifAbsent: [ 'identity' ].
	(GRPCMessageDecoder supportedEncodings includes: encoding) ifFalse: [
		self signalCode: 12 message: 'This server cannot read messages in the encoding ' , encoding ].
	assembler := GRPCMessageAssembler maximumSize: maximumMessageSize.
	decoder := GRPCMessageDecoder encoding: encoding maximumSize: maximumMessageSize.
	metadata := [ self metadataOf: request ]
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

	| bytes isLast |
	bytes := GRPCServerRequestBytes on: stream.
	[
		isLast := self whileOpen: [ self takeMessageFrom: bytes ].
		assembler isComplete ifTrue: [ ^ (decoder decode: assembler removeFrame) payload ].
		isLast ] whileFalse.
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

	^ deadline ifNotNil: [ deadline - GRPCClock now max: 0 ]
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

	self checkMessage: aByteArray.
	self whileOpen: [
			stream isAnswered
				ifTrue: [ self write: aByteArray ]
				ifFalse: [
						stream sendTogether: [
								self sendHeaders.
								self write: aByteArray ] ] ]
]

{ #category : 'private' }
GRPCServerCall >> sendHeaders [

	stream isAnswered ifFalse: [ stream sendHeaders: (self fieldsFrom: self responseHeaders) endStream: false ]
]

{ #category : 'sending' }
GRPCServerCall >> sendInitialMetadata [
	"Lets the caller have it now, and not with the first message. What is added after me does not go out."

	self whileOpen: [ self sendHeaders ]
]

{ #category : 'sending' }
GRPCServerCall >> sendOnly: aByteArray [
	"The one message of a method that answers one. It goes out together with the status."

	self checkMessage: aByteArray.
	lastMessage := aByteArray
]

{ #category : 'ending' }
GRPCServerCall >> sendStatus: aGRPCStatus [
	"An answer without a message or metadata before it is one block of headers."

	| trailers |
	trailers := self trailersFor: aGRPCStatus.
	(stream isAnswered or: [ lastMessage isNotNil or: [ initialMetadata isEmpty not ] ]) ifFalse: [
		^ stream sendHeaders: (self fieldsFrom: self responseHeaders , trailers) endStream: true ].
	stream sendTogether: [
			self sendHeaders.
			lastMessage ifNotNil: [ self write: lastMessage ].
			stream finishSendingWithTrailers: (self fieldsFrom: trailers) ]
]

{ #category : 'accessing' }
GRPCServerCall >> serviceName [

	^ serviceName
]

{ #category : 'initialization' }
GRPCServerCall >> setStream: anH2ServerStream maximumMessageSize: anInteger timer: aGRPCServerTimer [

	stream := anH2ServerStream.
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
	deadline := GRPCClock now + milliseconds ceiling.
	deadlineEntry := timer after: milliseconds ceiling do: [ self expire ]
]

{ #category : 'private' }
GRPCServerCall >> takeMessageFrom: aGRPCServerRequestBytes [
	"Waits until something is here, and takes no more than one message. Answers whether nothing more comes."

	^ stream whenReceived: [ stream unreadSize > 0 or: [ stream isRemoteEnded ] ] do: [
			  [ assembler isComplete or: [ stream unreadSize = 0 ] ] whileFalse: [ assembler takeFrom: aGRPCServerRequestBytes ].
			  stream isWithoutBody ]
]

{ #category : 'private' }
GRPCServerCall >> trailersFor: aGRPCStatus [

	^ aGRPCStatus httpTrailerAssociations , (self customAssociationsOf: trailingMetadata)
]

{ #category : 'accessing' }
GRPCServerCall >> trailingMetadata [
	"What goes to the caller with the status. Add to it at any time."

	^ trailingMetadata
]

{ #category : 'private' }
GRPCServerCall >> whileOpen: aBlock [
	"The end of the call can come at any moment, and can also make the block fail in another way."

	isOver ifFalse: [
			[ ^ aBlock value ]
				on: Error
				do: [ :error | (self isEnded or: [ H2StreamEnded handles: error ]) ifFalse: [ ^ error pass ] ] ].
	GRPCCallEnded signalCode: 1 message: 'The call has ended'
]

{ #category : 'private' }
GRPCServerCall >> write: aByteArray [

	stream write: (GRPCMessageFramer frameMessage: aByteArray compressed: messageEncoding isNotNil)
]
