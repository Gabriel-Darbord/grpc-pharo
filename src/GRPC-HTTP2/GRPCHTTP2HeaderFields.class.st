"
I turn the headers of gRPC, associations of Strings, into those of HTTP/2, and back. An HPACKHeader holds bytes, so text goes over the network in UTF-8.

	GRPCHTTP2HeaderFields fromAssociations: { 'grpc-message' -> 'too large' }.
	GRPCHTTP2HeaderFields associationsFrom: aStream answer fields
"
Class {
	#name : 'GRPCHTTP2HeaderFields',
	#superclass : 'Object',
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'converting' }
GRPCHTTP2HeaderFields class >> associationsFrom: headers [

	^ headers collect: [ :each | each name -> (self decode: each value) ] as: Array
]

{ #category : 'converting' }
GRPCHTTP2HeaderFields class >> decode: aString [
	"Bytes that are no UTF-8 stay as they are, one character for each."

	(self isASCII: aString) ifTrue: [ ^ aString ].
	^ [ aString asByteArray utf8Decoded ]
		  on: ZnCharacterEncodingError
		  do: [ aString ]
]

{ #category : 'converting' }
GRPCHTTP2HeaderFields class >> encode: aString [
	"Most values are ASCII, and are their own bytes."

	^ (self isASCII: aString)
		  ifTrue: [ aString ]
		  ifFalse: [ aString utf8Encoded asString ]
]

{ #category : 'converting' }
GRPCHTTP2HeaderFields class >> fromAssociations: associations [

	^ associations collect: [ :each | HPACKHeader name: each key value: (self encode: each value) ] as: Array
]

{ #category : 'converting' }
GRPCHTTP2HeaderFields class >> isASCII: aString [

	^ aString allSatisfy: [ :each | each asInteger < 128 ]
]
