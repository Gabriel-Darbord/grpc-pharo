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

	^ #(
		'OK'
		'CANCELLED'
		'UNKNOWN'
		'INVALID_ARGUMENT'
		'DEADLINE_EXCEEDED'
		'NOT_FOUND'
		'ALREADY_EXISTS'
		'PERMISSION_DENIED'
		'RESOURCE_EXHAUSTED'
		'FAILED_PRECONDITION'
		'ABORTED'
		'OUT_OF_RANGE'
		'UNIMPLEMENTED'
		'INTERNAL'
		'UNAVAILABLE'
		'DATA_LOSS'
		'UNAUTHENTICATED' )
]

{ #category : 'decoding' }
GRPCStatus class >> decodePercentEncoded: aString [

	| decodedBytes index |
	decodedBytes := ByteArray streamContents: [ :stream |
		index := 1.
		[ index <= aString size ] whileTrue: [
			| character |
			character := aString at: index.
			(character = $% and: [ index + 2 <= aString size and: [
				self isHexDigit: (aString at: index + 1)
					and: (aString at: index + 2) ] ])
				ifTrue: [
					stream
						nextPut:
						((self hexDigitValue: (aString at: index + 1)) * 16
							+ (self hexDigitValue: (aString at: index + 2))).
					index := index + 3 ]
				ifFalse: [
					stream nextPut: character asciiValue.
					index := index + 1 ] ] ].
	^ [ decodedBytes utf8Decoded ] on: Error do: [ aString ]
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

{ #category : 'private' }
GRPCStatus class >> hexDigitValue: aCharacter [

	(aCharacter between: $0 and: $9) ifTrue: [ ^ aCharacter asciiValue - $0 asciiValue ].
	(aCharacter between: $A and: $F) ifTrue: [ ^ 10 + aCharacter asciiValue - $A asciiValue ].
	^ 10 + aCharacter asciiValue - $a asciiValue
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

{ #category : 'testing' }
GRPCStatus class >> isHexDigit: aCharacter [

	^ (aCharacter between: $0 and: $9)
		or: [ (aCharacter between: $A and: $F)
			or: [ aCharacter between: $a and: $f ] ]
]

{ #category : 'testing' }
GRPCStatus class >> isHexDigit: firstCharacter and: secondCharacter [

	^ (self isHexDigit: firstCharacter) and: [ self isHexDigit: secondCharacter ]
]

{ #category : 'instance creation' }
GRPCStatus class >> ok [

	^ self code: 0 message: nil details: nil
]

{ #category : 'private' }
GRPCStatus class >> parseCodeString: aString [

	((aString isEmpty or: [ aString size > 2 ]) or: [
		 aString anySatisfy: [ :eachCharacter |
			 eachCharacter isDigit not ] ])
		ifTrue: [ ^ 2 ].
	^ aString asInteger
]

{ #category : 'instance creation' }
GRPCStatus class >> synthesizedFromHttpStatus: anInteger contentType: aStringOrNil [

	| description |
	description := String streamContents: [ :stream |
		stream
			nextPutAll: 'HTTP status code ';
			print: (anInteger ifNil: [ 0 ] ifNotNil: [ anInteger ]).
		aStringOrNil ifNotNil: [
			stream
				nextPutAll: ' with content-type ';
				nextPutAll: aStringOrNil ] ].
	^ self
		code: (self httpStatusToGRPCCode: anInteger)
		message: description
		details: nil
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

	((self code between: 0 and: self class codeNames size - 1) not)
		ifTrue: [ ^ 'UNKNOWN' ].
	^ self class codeNames at: self code + 1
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
