"
I am the headers of one request, checked against RFC 9113, 8.2 and 8.3. Headers that break its rules make a GRPCHTTP2StreamError.

	headers := GRPCHTTP2RequestHeaders streamId: 1 headers: {
		           (':method' -> 'POST').
		           (':scheme' -> 'http').
		           (':path' -> '/demo.Echo/Say').
		           ('content-type' -> 'application/grpc') }.
	headers path. ""'/demo.Echo/Say'""
	headers isGRPC ""true""
"
Class {
	#name : 'GRPCHTTP2RequestHeaders',
	#superclass : 'Object',
	#instVars : [
		'streamId',
		'pseudoHeaders',
		'fields',
		'contentLength'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'constants' }
GRPCHTTP2RequestHeaders class >> connectionFieldNames [
	"They belong to HTTP/1.1 (RFC 9113, 8.2.2)."

	^ #( 'connection' 'keep-alive' 'proxy-connection' 'transfer-encoding' 'upgrade' )
]

{ #category : 'constants' }
GRPCHTTP2RequestHeaders class >> protocolFieldNames [
	"What gRPC and HTTP say to each other. The other fields are the metadata of the caller."

	^ #( 'content-type' 'content-length' 'te' 'grpc-timeout' 'grpc-encoding' 'grpc-accept-encoding' )
]

{ #category : 'constants' }
GRPCHTTP2RequestHeaders class >> pseudoHeaderNames [

	^ #( ':method' ':scheme' ':path' ':authority' )
]

{ #category : 'instance creation' }
GRPCHTTP2RequestHeaders class >> streamId: anInteger headers: associations [
	"The headers that start a request"

	^ self new
		  setStreamId: anInteger headers: associations;
		  checkPseudoHeaders;
		  yourself
]

{ #category : 'instance creation' }
GRPCHTTP2RequestHeaders class >> streamId: anInteger trailers: associations [
	"The headers that end a request. gRPC gives them no meaning, but they must be well formed."

	^ self new
		  setStreamId: anInteger headers: associations;
		  checkHasNoPseudoHeader;
		  yourself
]

{ #category : 'initialization' }
GRPCHTTP2RequestHeaders >> addFieldNamed: nameString value: valueString [

	self
		checkName: nameString;
		checkValue: valueString.
	(self class connectionFieldNames includes: nameString) ifTrue: [ self signalMalformed: nameString , ' does not belong in HTTP/2' ].
	(nameString = 'te' and: [ valueString ~= 'trailers' ]) ifTrue: [ self signalMalformed: 'te can only be trailers' ].
	nameString = 'content-length' ifTrue: [ self contentLengthString: valueString ].
	fields add: nameString -> valueString
]

{ #category : 'initialization' }
GRPCHTTP2RequestHeaders >> addPseudoHeaderNamed: nameString value: valueString [

	(self class pseudoHeaderNames includes: nameString) ifFalse: [ self signalMalformed: 'an unknown pseudo-header' ].
	(pseudoHeaders includesKey: nameString) ifTrue: [ self signalMalformed: nameString , ' comes twice' ].
	fields ifNotEmpty: [ self signalMalformed: nameString , ' comes after a field' ].
	self checkValue: valueString.
	pseudoHeaders at: nameString put: valueString
]

{ #category : 'accessing' }
GRPCHTTP2RequestHeaders >> at: aString ifAbsent: aBlock [
	"The value of a field, by its name in lowercase"

	^ fields detect: [ :each | each key = aString ] ifFound: [ :field | field value ] ifNone: aBlock
]

{ #category : 'accessing' }
GRPCHTTP2RequestHeaders >> at: aString ifPresent: aBlock [
	"Answers what the block makes of the field, or nil when the request does not have it."

	^ aBlock value: (self at: aString ifAbsent: [ ^ nil ])
]

{ #category : 'initialization' }
GRPCHTTP2RequestHeaders >> checkHasNoPseudoHeader [

	pseudoHeaders ifNotEmpty: [ self signalMalformed: 'a pseudo-header in the trailers' ]
]

{ #category : 'private' }
GRPCHTTP2RequestHeaders >> checkName: aString [

	(aString isEmpty or: [ aString anySatisfy: [ :each | self isForbiddenInNames: each ] ]) ifTrue: [
		self signalMalformed: 'a field name with a character that is not allowed' ]
]

{ #category : 'initialization' }
GRPCHTTP2RequestHeaders >> checkPseudoHeaders [
	"CONNECT names no resource, and has only an authority (RFC 9113, 8.5)."

	| required |
	required := self method = 'CONNECT'
		            ifTrue: [ #( ':authority' ) ]
		            ifFalse: [ #( ':method' ':scheme' ':path' ) ].
	required
		detect: [ :each | (pseudoHeaders at: each ifAbsent: [ '' ]) isEmpty ]
		ifFound: [ :missing | self signalMalformed: 'the request has no ' , missing ]
]

{ #category : 'private' }
GRPCHTTP2RequestHeaders >> checkValue: aString [

	| hasForbidden |
	aString ifEmpty: [ ^ self ].
	hasForbidden := aString anySatisfy: [ :each | #( 0 10 13 ) includes: each asciiValue ].
	(hasForbidden or: [ (self isBlank: aString first) or: [ self isBlank: aString last ] ]) ifTrue: [
		self signalMalformed: 'a field value with a character that is not allowed' ]
]

{ #category : 'accessing' }
GRPCHTTP2RequestHeaders >> contentLength [
	"How many bytes the client says it sends, or nil"

	^ contentLength
]

{ #category : 'initialization' }
GRPCHTTP2RequestHeaders >> contentLengthString: aString [

	(aString isNotEmpty and: [ aString allSatisfy: [ :each | each between: $0 and: $9 ] ]) ifFalse: [
		self signalMalformed: 'content-length is not a number' ].
	(contentLength isNotNil and: [ contentLength ~= aString asInteger ]) ifTrue: [
		self signalMalformed: 'content-length comes with two values' ].
	contentLength := aString asInteger
]

{ #category : 'testing' }
GRPCHTTP2RequestHeaders >> isBlank: aCharacter [

	^ aCharacter = Character space or: [ aCharacter = Character tab ]
]

{ #category : 'testing' }
GRPCHTTP2RequestHeaders >> isForbiddenInNames: aCharacter [
	"RFC 9113, 8.2.1"

	| code |
	code := aCharacter asciiValue.
	^ code <= 16r20 or: [ code >= 16r7F or: [ aCharacter = $: or: [ code between: 16r41 and: 16r5A ] ] ]
]

{ #category : 'testing' }
GRPCHTTP2RequestHeaders >> isGRPC [
	"Whether the request calls a method. The type can go on with the encoding of the messages, as in application/grpc+proto."

	| rest type |
	type := (self at: 'content-type' ifAbsent: [ '' ]) asLowercase.
	(self method = 'POST' and: [ type beginsWith: 'application/grpc' ]) ifFalse: [ ^ false ].
	rest := type allButFirst: 'application/grpc' size.
	^ rest isEmpty or: [ '+;' includes: rest first ]
]

{ #category : 'accessing' }
GRPCHTTP2RequestHeaders >> metadata [
	"What the caller adds to its request. Signals an error for a binary value that is not base64."

	^ GRPCMetadata fromHttpHeaderAssociations: (fields reject: [ :each | self class protocolFieldNames includes: each key ])
]

{ #category : 'accessing' }
GRPCHTTP2RequestHeaders >> method [
	"The method of HTTP. A call of gRPC has POST."

	^ pseudoHeaders at: ':method' ifAbsent: [ '' ]
]

{ #category : 'accessing' }
GRPCHTTP2RequestHeaders >> path [
	"A slash, the name of the service, a slash, and the name of the method"

	^ pseudoHeaders at: ':path' ifAbsent: [ '' ]
]

{ #category : 'initialization' }
GRPCHTTP2RequestHeaders >> setStreamId: anInteger headers: associations [

	streamId := anInteger.
	pseudoHeaders := Dictionary new.
	fields := OrderedCollection new.
	associations do: [ :each |
			(each key beginsWith: ':')
				ifTrue: [ self addPseudoHeaderNamed: each key value: each value ]
				ifFalse: [ self addFieldNamed: each key value: each value ] ]
]

{ #category : 'private' }
GRPCHTTP2RequestHeaders >> signalMalformed: aString [

	GRPCHTTP2StreamError
		signalCode: GRPCHTTP2ErrorCode protocolError
		onStream: streamId
		message: 'The headers are malformed: ' , aString
]
