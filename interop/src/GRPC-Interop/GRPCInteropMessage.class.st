"
I encode and decode the few messages of grpc.testing and grpc.health.v1 that the cases need. I do it by hand, so that the harness needs no other library.

	request := GRPCInteropMessage requestWithResponseSize: 10.
	GRPCInteropMessage bodySizeOfResponse: response payload

I know only the two wire types that they use: varint (0) and length-delimited (2). The field numbers come from messages.proto and health.proto of grpc-go:

- SimpleRequest { response_size = 2; payload = 3; response_status = 7 }
- SimpleResponse { payload = 1 }
- StreamingInputCallRequest { payload = 1 }
- StreamingInputCallResponse { aggregated_payload_size = 1 }
- StreamingOutputCallRequest { response_parameters = 2; payload = 3; response_status = 7 }
- StreamingOutputCallResponse { payload = 1 }
- ResponseParameters { size = 1 }
- Payload { type = 1; body = 2 }
- EchoStatus { code = 1; message = 2 }
- HealthCheckRequest { service = 1 }
- HealthCheckResponse { status = 1 }
"
Class {
	#name : 'GRPCInteropMessage',
	#superclass : 'Object',
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'decoding' }
GRPCInteropMessage class >> aggregatedSizeOfResponse: aByteArray [
	"The bytes that the server counted in a StreamingInputCall. An absent field counts as 0, as in proto3."

	^ (self decode: aByteArray) at: 1 ifAbsent: [ 0 ]
]

{ #category : 'sizes' }
GRPCInteropMessage class >> bodySizeForEnvelopedSize: anInteger [
	"The size of the payload body whose message, serialized and put in its envelope, fills exactly the given number of bytes. A SimpleRequest and a SimpleResponse that hold only a payload have the same layout."

	^ (anInteger to: anInteger - 20 by: -1)
		  detect: [ :size | self envelopeSize + (self sizeOfMessageWithBodySize: size) = anInteger ]
		  ifNone: [ self error: ('No payload body fills {1} bytes' format: { anInteger }) ]
]

{ #category : 'decoding' }
GRPCInteropMessage class >> bodySizeOfResponse: aByteArray [
	"The size of payload.body in a SimpleResponse. An absent field counts as empty, as in proto3."

	| payload |
	payload := (self decode: aByteArray) at: 1 ifAbsent: [ #[  ] ].
	^ ((self decode: payload) at: 2 ifAbsent: [ #[  ] ]) size
]

{ #category : 'decoding' }
GRPCInteropMessage class >> decode: aByteArray [
	"A dictionary of the message's fields by number. Bytes that are not a whole message are an error, never a shorter message."

	| fields stream |
	fields := Dictionary new.
	stream := aByteArray readStream.
	[ stream atEnd ] whileFalse: [
		| tag |
		tag := self readVarintFrom: stream.
		fields at: tag >> 3 put: (self readValueOfWireType: (tag bitAnd: 7) from: stream) ].
	^ fields
]

{ #category : 'sizes' }
GRPCInteropMessage class >> envelopeSize [
	"One byte for the compression flag, four for the length"

	^ 5
]

{ #category : 'private' }
GRPCInteropMessage class >> field: anInteger bytes: aByteArray [

	^ (self varint: anInteger << 3 + 2) , (self varint: aByteArray size) , aByteArray
]

{ #category : 'private' }
GRPCInteropMessage class >> field: anInteger varint: anotherInteger [

	^ (self varint: anInteger << 3) , (self varint: anotherInteger)
]

{ #category : 'encoding' }
GRPCInteropMessage class >> healthRequestFor: aString [

	^ self field: 1 bytes: aString utf8Encoded
]

{ #category : 'decoding' }
GRPCInteropMessage class >> healthStatusOfResponse: aByteArray [

	^ #( 'UNKNOWN' 'SERVING' 'NOT_SERVING' 'SERVICE_UNKNOWN' ) at: ((self decode: aByteArray) at: 1 ifAbsent: [ 0 ]) + 1
]

{ #category : 'private' }
GRPCInteropMessage class >> readBytesFrom: aStream [

	| size |
	size := self readVarintFrom: aStream.
	size > (aStream size - aStream position) ifTrue: [ self error: 'Truncated protobuf field' ].
	^ aStream next: size
]

{ #category : 'private' }
GRPCInteropMessage class >> readValueOfWireType: anInteger from: aStream [

	anInteger = 0 ifTrue: [ ^ self readVarintFrom: aStream ].
	anInteger = 2 ifTrue: [ ^ self readBytesFrom: aStream ].
	^ self error: ('Unexpected wire type {1} in a protobuf message' format: { anInteger })
]

{ #category : 'private' }
GRPCInteropMessage class >> readVarintFrom: aStream [

	| result shift byte |
	result := shift := 0.
	[
		byte := aStream next ifNil: [ self error: 'Truncated protobuf varint' ].
		result := result + ((byte bitAnd: 127) << shift).
		shift := shift + 7.
		byte >= 128 ] whileTrue.
	^ result
]

{ #category : 'encoding' }
GRPCInteropMessage class >> requestWithBodySize: anInteger [

	^ self field: 3 bytes: (self field: 2 bytes: (ByteArray new: anInteger))
]

{ #category : 'encoding' }
GRPCInteropMessage class >> requestWithResponseSize: anInteger [

	^ self field: 2 varint: anInteger
]

{ #category : 'encoding' }
GRPCInteropMessage class >> requestWithStatusCode: anInteger message: aString [

	^ self field: 7 bytes: (self field: 1 varint: anInteger) , (self field: 2 bytes: aString utf8Encoded)
]

{ #category : 'sizes' }
GRPCInteropMessage class >> sizeOfMessageWithBodySize: anInteger [

	| payloadSize |
	payloadSize := 1 + (self varint: anInteger) size + anInteger.
	^ 1 + (self varint: payloadSize) size + payloadSize
]

{ #category : 'encoding' }
GRPCInteropMessage class >> streamingInputWithBodySize: anInteger [

	^ self field: 1 bytes: (self field: 2 bytes: (ByteArray new: anInteger))
]

{ #category : 'encoding' }
GRPCInteropMessage class >> streamingRequestWithResponseSize: anInteger [
	"Asks for one response. The field can come again, to ask for several."

	^ self field: 2 bytes: (self field: 1 varint: anInteger)
]

{ #category : 'private' }
GRPCInteropMessage class >> varint: anInteger [

	^ ByteArray streamContents: [ :stream |
		  | value |
		  value := anInteger.
		  [ value >= 128 ] whileTrue: [
			  stream nextPut: (value bitAnd: 127) + 128.
			  value := value >> 7 ].
		  stream nextPut: value ]
]
