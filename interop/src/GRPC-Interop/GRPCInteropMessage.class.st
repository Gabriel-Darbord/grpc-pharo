"
I hold the few messages of grpc.testing the cases need, encoded by hand so that the harness has no dependency.
I know only the two wire types they use: varint (0) and length-delimited (2).

Field numbers come from messages.proto of grpc-go:
SimpleRequest { response_size = 2; payload = 3; response_status = 7 }, SimpleResponse { payload = 1 },
Payload { type = 1; body = 2 }, EchoStatus { code = 1; message = 2 }.
"
Class {
	#name : 'GRPCInteropMessage',
	#superclass : 'Object',
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'sizes' }
GRPCInteropMessage class >> bodySizeForEnvelopedSize: anInteger [
	"The size of the payload body whose message, serialized and put in its envelope, fills exactly the given number of bytes. A SimpleRequest and a SimpleResponse that hold only a payload have the same layout."

	(anInteger to: anInteger - 20 by: -1) do: [ :bodySize |
		(self envelopeSize + (self sizeOfMessageWithBodySize: bodySize)) = anInteger ifTrue: [ ^ bodySize ] ].
	^ self error: 'No payload body fills ' , anInteger printString , ' bytes'
]

{ #category : 'decoding' }
GRPCInteropMessage class >> bodySizeOfResponse: aByteArray [
	"The size of payload.body in a SimpleResponse. An absent field counts as empty, as in proto3."

	| payload |
	payload := (self decode: aByteArray) at: 1 ifAbsent: [ ^ 0 ].
	^ ((self decode: payload) at: 2 ifAbsent: [ ^ 0 ]) size
]

{ #category : 'decoding' }
GRPCInteropMessage class >> decode: aByteArray [
	"A dictionary of the message's fields by number. Bytes that are not a whole message are an error, never a shorter message."

	| fields stream |
	fields := Dictionary new.
	stream := aByteArray readStream.
	[ stream atEnd ] whileFalse: [
		| tag value |
		tag := self readVarintFrom: stream.
		(#( 0 2 ) includes: (tag bitAnd: 7)) ifFalse: [ self error: 'Unexpected wire type in a protobuf message' ].
		value := self readVarintFrom: stream.
		(tag bitAnd: 7) = 2 ifTrue: [
			stream size - stream position < value ifTrue: [ self error: 'Truncated protobuf field' ].
			value := stream next: value ].
		fields at: tag >> 3 put: value ].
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
