Extension { #name : 'GRPCStatus' }

{ #category : '*GRPC-Server' }
GRPCStatus >> httpTrailerAssociations [
	"How I end a response, as headers of HTTP"

	^ Array streamContents: [ :stream |
			  stream nextPut: 'grpc-status' -> code printString.
			  message isEmptyOrNil ifFalse: [ stream nextPut: 'grpc-message' -> self percentEncodedMessage ].
			  details ifNotNil: [
					  (GRPCMetadataEntry key: 'grpc-status-details-bin' value: details) httpHeaderValues do: [ :each |
						  stream nextPut: 'grpc-status-details-bin' -> each ] ] ]
]

{ #category : '*GRPC-Server' }
GRPCStatus >> percentEncodedMessage [
	"A header holds only printable ASCII, so the other bytes of UTF-8 become a % and two digits."

	^ String streamContents: [ :stream |
			  message utf8Encoded do: [ :byte |
					  ((byte between: 16r20 and: 16r7E) and: [ byte ~= $% asciiValue ])
						  ifTrue: [ stream nextPut: byte asCharacter ]
						  ifFalse: [
								  stream nextPut: $%.
								  byte
									  printOn: stream
									  base: 16
									  length: 2
									  padded: true ] ] ]
]
