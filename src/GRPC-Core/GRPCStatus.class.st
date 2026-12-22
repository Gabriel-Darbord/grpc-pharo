"
I say how the server ended a call. My code is a number of gRPC, 0 for a success.

	status := GRPCStatus code: 5 message: 'No such user' details: nil.
	status isOk. ""false""
	status codeName ""'NOT_FOUND'""

When the server gives no gRPC status, as a proxy does, I am made from the HTTP status.
"
Class {
	#name : 'GRPCStatus',
	#superclass : 'Object',
	#instVars : [
		'code',
		'message',
		'details'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'instance creation' }
GRPCStatus class >> code: anInteger message: aStringOrNil details: aByteArrayOrNil [

	^ self new
		  code: anInteger;
		  message: aStringOrNil;
		  details: aByteArrayOrNil;
		  yourself
]

{ #category : 'accessing' }
GRPCStatus class >> codeNames [

	^ #( 'OK' 'CANCELLED' 'UNKNOWN' 'INVALID_ARGUMENT' 'DEADLINE_EXCEEDED' 'NOT_FOUND' 'ALREADY_EXISTS' 'PERMISSION_DENIED'
	     'RESOURCE_EXHAUSTED' 'FAILED_PRECONDITION' 'ABORTED' 'OUT_OF_RANGE' 'UNIMPLEMENTED' 'INTERNAL' 'UNAVAILABLE' 'DATA_LOSS'
	     'UNAUTHENTICATED' )
]

{ #category : 'decoding' }
GRPCStatus class >> decodePercentEncoded: aString [
	"A message that is not UTF-8 once decoded is answered as it came."

	| bytes input |
	input := aString readStream.
	bytes := ByteArray streamContents: [ :output |
		         [ input atEnd ] whileFalse: [
			         | character |
			         character := input next.
			         character = $%
				         ifTrue: [ output nextPut: (self readEncodedByteFrom: input) ]
				         ifFalse: [ output nextPutAll: character asString utf8Encoded ] ] ].
	^ [ bytes utf8Decoded ]
		  on: ZnCharacterEncodingError
		  do: [ aString ]
]

{ #category : 'instance creation' }
GRPCStatus class >> fromTrailers: aGRPCMetadata [

	| codeString details messageText parsedCode |
	codeString := aGRPCMetadata
		              valueAt: 'grpc-status'
		              ifAbsent: [ ^ self code: 2 message: 'Missing grpc-status trailer' details: nil ].
	messageText := aGRPCMetadata valueAt: 'grpc-message' ifAbsent: [ nil ].
	details := aGRPCMetadata valueAt: 'grpc-status-details-bin' ifAbsent: [ nil ].
	parsedCode := self parseCodeString: codeString.
	^ self code: parsedCode message: (messageText ifNotNil: [ self decodePercentEncoded: messageText ]) details: details
]

{ #category : 'mapping' }
GRPCStatus class >> httpStatusToGRPCCode: anInteger [

	anInteger ifNil: [ ^ 2 ].
	(anInteger between: 100 and: 199) ifTrue: [ ^ 13 ].
	anInteger = 400 ifTrue: [ ^ 13 ].
	anInteger = 401 ifTrue: [ ^ 16 ].
	anInteger = 403 ifTrue: [ ^ 7 ].
	anInteger = 404 ifTrue: [ ^ 12 ].
	anInteger = 429 ifTrue: [ ^ 14 ].
	anInteger = 431 ifTrue: [ ^ 13 ].
	(#( 502 503 504 ) includes: anInteger) ifTrue: [ ^ 14 ].
	^ 2
]

{ #category : 'instance creation' }
GRPCStatus class >> ok [

	^ self code: 0 message: nil details: nil
]

{ #category : 'private' }
GRPCStatus class >> parseCodeString: aString [
	"A code that is not one or two digits stands for UNKNOWN."

	^ ((aString size between: 1 and: 2) and: [ aString allSatisfy: [ :each | each isDigit ] ])
		  ifTrue: [ aString asInteger ]
		  ifFalse: [ 2 ]
]

{ #category : 'decoding' }
GRPCStatus class >> readEncodedByteFrom: aReadStream [
	"Answers the byte that the two digits after a % give. A % without them stands for itself."

	| digits position |
	position := aReadStream position.
	digits := (aReadStream next: 2) asUppercase.
	(digits size = 2 and: [ digits allSatisfy: [ :each | '0123456789ABCDEF' includes: each ] ]) ifTrue: [
		^ digits first digitValue * 16 + digits second digitValue ].
	aReadStream position: position.
	^ $% asciiValue
]

{ #category : 'instance creation' }
GRPCStatus class >> synthesizedFromHttpStatus: anInteger contentType: aStringOrNil [

	| description |
	description := String streamContents: [ :stream |
		               stream
			               nextPutAll: 'HTTP status code ';
			               print: (anInteger ifNil: [ 0 ]).
		               aStringOrNil ifNotNil: [
			               stream
				               nextPutAll: ' with content-type ';
				               nextPutAll: aStringOrNil ] ].
	^ self code: (self httpStatusToGRPCCode: anInteger) message: description details: nil
]

{ #category : 'accessing' }
GRPCStatus >> code [

	^ code
]

{ #category : 'accessing' }
GRPCStatus >> code: anInteger [

	code := anInteger
]

{ #category : 'accessing' }
GRPCStatus >> codeName [

	^ self class codeNames at: self code + 1 ifAbsent: [ 'UNKNOWN' ]
]

{ #category : 'accessing' }
GRPCStatus >> details [

	^ details
]

{ #category : 'accessing' }
GRPCStatus >> details: aByteArrayOrNil [

	details := aByteArrayOrNil
]

{ #category : 'testing' }
GRPCStatus >> isOk [

	^ self code = 0
]

{ #category : 'accessing' }
GRPCStatus >> message [

	^ message
]

{ #category : 'accessing' }
GRPCStatus >> message: aStringOrNil [

	message := aStringOrNil
]
