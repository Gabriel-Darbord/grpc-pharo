"
I am a request to call one method of a service with one message. The message is bytes, which a protobuf library makes.

	request := GRPCRequest service: 'my.package.Greeter' method: 'Hello' payload: #[ ].
	request timeoutNanos: 5 * 1000 * 1000 * 1000.
	request maxResponseSize: 4 * 1024 * 1024.
	request metadata addKey: 'authorization' value: 'Bearer token'

To send a message compressed, give me the bytes already compressed and name the encoding. I do not compress them:

	request
		payload: compressedBytes;
		messageEncoding: 'gzip'

Everything but the service, the method and the payload is optional.
"
Class {
	#name : 'GRPCRequest',
	#superclass : 'Object',
	#instVars : [
		'serviceName',
		'methodName',
		'payload',
		'metadata',
		'timeoutNanos',
		'messageEncoding',
		'acceptedMessageEncodings',
		'contentType',
		'userAgent',
		'maxResponseSize'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'constants' }
GRPCRequest class >> defaultMaxDecompressedSize [

	^ 4 * 1024 * 1024
]

{ #category : 'instance creation' }
GRPCRequest class >> service: aServiceName method: aMethodName [
	"A request that opens a stream. Its messages are sent afterwards, see GRPCStreamingCall."

	^ self service: aServiceName method: aMethodName payload: #[  ]
]

{ #category : 'instance creation' }
GRPCRequest class >> service: aServiceName method: aMethodName payload: aByteArray [

	^ self new
		  serviceName: aServiceName;
		  methodName: aMethodName;
		  payload: aByteArray;
		  yourself
]

{ #category : 'timeouts' }
GRPCRequest class >> timeoutHeaderValueForNanos: aPositiveInteger [
	"The header holds eight digits at most, so a longer timeout takes a larger unit and is rounded down."

	| nanos unit |
	nanos := aPositiveInteger max: 1.
	unit := self timeoutUnits detect: [ :each | nanos // each key < 100000000 ] ifNone: [ self timeoutUnits last ].
	^ (nanos // unit key) printString , unit value
]

{ #category : 'timeouts' }
GRPCRequest class >> timeoutUnits [
	"The nanoseconds in each unit that grpc-timeout knows, the smallest first"

	^ {
		  (1 -> 'n').
		  (1000 -> 'u').
		  (1000000 -> 'm').
		  (1000000000 -> 'S').
		  (60 * 1000000000 -> 'M').
		  (3600 * 1000000000 -> 'H') }
]

{ #category : 'accessing' }
GRPCRequest >> acceptedMessageEncodings [

	^ acceptedMessageEncodings
]

{ #category : 'accessing' }
GRPCRequest >> acceptedMessageEncodings: aCollection [
	"What the server may compress its response with. Only what this library can read makes sense."

	aCollection do: [ :each |
		(GRPCMessageDecoder supportedEncodings includes: each) ifFalse: [
			GRPCProtocolError signal: ('This library cannot read messages compressed with {1}' format: { each }) ] ].
	acceptedMessageEncodings := aCollection asArray
]

{ #category : 'validating' }
GRPCRequest >> checkOpensStream [
	"The messages of a stream are sent one by one, so a payload here would be forgotten."

	payload ifNotEmpty: [ GRPCProtocolError signal: 'The request of a stream has no payload. Send each message with send:' ]
]

{ #category : 'accessing' }
GRPCRequest >> contentType [

	^ contentType
]

{ #category : 'accessing' }
GRPCRequest >> contentType: aString [

	contentType := aString
]

{ #category : 'encoding' }
GRPCRequest >> framedPayload [

	^ GRPCMessageFramer frameMessage: self payload compressed: self usesMessageCompression
]

{ #category : 'headers' }
GRPCRequest >> grpcAcceptEncodingHeaderValue [

	^ ',' join: self acceptedMessageEncodings
]

{ #category : 'headers' }
GRPCRequest >> grpcTimeoutHeaderValue [

	^ timeoutNanos ifNotNil: [ :nanos | self class timeoutHeaderValueForNanos: nanos ]
]

{ #category : 'headers' }
GRPCRequest >> headerFieldsForEndpoint: aGRPCEndpoint [

	^ self headerFieldsForEndpoint: aGRPCEndpoint defaultMetadata: GRPCMetadata new userAgent: nil
]

{ #category : 'headers' }
GRPCRequest >> headerFieldsForEndpoint: aGRPCEndpoint defaultMetadata: defaultMetadata userAgent: aUserAgentStringOrNil [

	| effectiveMetadata effectiveUserAgent headers timeoutHeader |
	effectiveMetadata := defaultMetadata mergedWith: self metadata.
	effectiveUserAgent := self userAgent ifNil: [ aUserAgentStringOrNil ].
	headers := OrderedCollection new.
	headers
		add: ':method' -> 'POST';
		add: ':scheme' -> aGRPCEndpoint scheme;
		add: ':path' -> self path;
		add: ':authority' -> aGRPCEndpoint authority.
	timeoutHeader := self grpcTimeoutHeaderValue.
	timeoutHeader ifNotNil: [ headers add: 'grpc-timeout' -> timeoutHeader ].
	headers
		add: 'te' -> 'trailers';
		add: 'content-type' -> self contentType.
	self usesMessageCompression ifTrue: [ headers add: 'grpc-encoding' -> self messageEncoding ].
	headers add: 'grpc-accept-encoding' -> self grpcAcceptEncodingHeaderValue.
	effectiveUserAgent ifNotNil: [ headers add: 'user-agent' -> effectiveUserAgent ].
	headers addAll: effectiveMetadata httpHeaderAssociations.
	^ headers asArray
]

{ #category : 'initialization' }
GRPCRequest >> initialize [

	super initialize.
	payload := #[  ].
	metadata := GRPCMetadata new.
	acceptedMessageEncodings := GRPCMessageDecoder supportedEncodings.
	contentType := 'application/grpc+proto'
]

{ #category : 'accessing' }
GRPCRequest >> maxDecompressedSize [
	"The size a compressed response may grow to. There is always one, for a small response can hold a very large message."

	^ maxResponseSize ifNil: [ self class defaultMaxDecompressedSize ]
]

{ #category : 'accessing' }
GRPCRequest >> maxResponseSize [
	"The size of the largest message to accept, compressed and not. nil sets no limit on what the server sends."

	^ maxResponseSize
]

{ #category : 'accessing' }
GRPCRequest >> maxResponseSize: anInteger [

	anInteger ifNotNil: [
		(anInteger isInteger and: [ anInteger >= 0 ]) ifFalse: [
			Error signal: 'Maximum gRPC response size must be a non-negative integer or nil' ] ].
	maxResponseSize := anInteger
]

{ #category : 'accessing' }
GRPCRequest >> messageEncoding [

	^ messageEncoding
]

{ #category : 'accessing' }
GRPCRequest >> messageEncoding: aStringOrNil [

	messageEncoding := aStringOrNil
]

{ #category : 'accessing' }
GRPCRequest >> metadata [

	^ metadata
]

{ #category : 'accessing' }
GRPCRequest >> metadata: aGRPCMetadata [

	metadata := aGRPCMetadata
]

{ #category : 'accessing' }
GRPCRequest >> methodName [

	^ methodName
]

{ #category : 'accessing' }
GRPCRequest >> methodName: aString [

	methodName := aString
]

{ #category : 'accessing' }
GRPCRequest >> path [

	^ String streamContents: [ :stream |
		  stream
			  nextPut: $/;
			  nextPutAll: self serviceName;
			  nextPut: $/;
			  nextPutAll: self methodName ]
]

{ #category : 'accessing' }
GRPCRequest >> payload [

	^ payload
]

{ #category : 'accessing' }
GRPCRequest >> payload: aByteArray [

	(aByteArray isKindOf: ByteArray) ifFalse: [ GRPCProtocolError signal: 'gRPC request payloads must be ByteArrays' ].
	payload := aByteArray
]

{ #category : 'accessing' }
GRPCRequest >> serviceName [

	^ serviceName
]

{ #category : 'accessing' }
GRPCRequest >> serviceName: aString [

	serviceName := aString
]

{ #category : 'timeouts' }
GRPCRequest >> timeoutMilliseconds [
	"My deadline, never shorter than it is, or nil"

	^ timeoutNanos ifNotNil: [ (timeoutNanos / 1000000) ceiling max: 1 ]
]

{ #category : 'accessing' }
GRPCRequest >> timeoutNanos [

	^ timeoutNanos
]

{ #category : 'accessing' }
GRPCRequest >> timeoutNanos: anIntegerOrNil [
	"The deadline of the call, counted from its start. nil sets none."

	timeoutNanos := anIntegerOrNil
]

{ #category : 'timeouts' }
GRPCRequest >> timeoutSecondsIfNone: aBlock [
	"My deadline in the unit of socket streams, never shorter than it is"

	timeoutNanos ifNil: [ ^ aBlock value ].
	^ (timeoutNanos / 1000000000) ceiling max: 1
]

{ #category : 'accessing' }
GRPCRequest >> userAgent [

	^ userAgent
]

{ #category : 'accessing' }
GRPCRequest >> userAgent: aStringOrNil [

	userAgent := aStringOrNil
]

{ #category : 'testing' }
GRPCRequest >> usesMessageCompression [

	^ messageEncoding isNotNil and: [ (#( 'identity' 'none' ) includes: messageEncoding) not ]
]

{ #category : 'timeouts' }
GRPCRequest >> valueWithinDeadline: aBlock [
	"Answers the value of the block. Stops it wherever it waits when my deadline passes, then signals GRPCDeadlineExceeded."

	| deadline |
	timeoutNanos ifNil: [ ^ aBlock value ].
	deadline := GRPCDeadline startNowFor: self.
	[ ^ aBlock value ] valueWithin: self timeoutMilliseconds milliSeconds onTimeout: [ "Signals below, once the block is unwound" ].
	deadline exceededError signal
]
