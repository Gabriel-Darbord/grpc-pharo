"
I give back the bytes that were compressed with gzip (RFC 1952).

	(GRPCGzipReader on: gzippedBytes maximumSize: 4 * 1024 * 1024) decompress

Gzip has one part or several, one after the other. Each has a header, the compressed bytes, a checksum and a size. I read all of them, and signal a GRPCProtocolError when something is wrong, missing or left over. I stop as soon as the result grows past the size I am given.

GZipReadStream does not do this in every Pharo. Up to 14 it stops after the first part, and in 15 it leaves out what follows the last one without an error. So I take from Pharo only what decompresses the bytes, and read the rest myself.
"
Class {
	#name : 'GRPCGzipReader',
	#superclass : 'Object',
	#instVars : [
		'input',
		'output',
		'maximumSize',
		'bytes'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'instance creation' }
GRPCGzipReader class >> on: aByteArray maximumSize: anInteger [

	^ self new setBytes: aByteArray maximumSize: anInteger
]

{ #category : 'decompressing' }
GRPCGzipReader >> decompress [
	"Answers all the bytes. Ask me once. Pharo signals errors of several kinds for bytes it cannot decompress."

	[
		[
			self readPart.
			input atEnd ] whileFalse ]
		on: Error - GRPCMessageTooLarge
		do: [ :error | self signalDamaged ].
	^ output contents
]

{ #category : 'private' }
GRPCGzipReader >> inflate [
	"Answers the checksum of the bytes that this part became."

	| checksum stream |
	checksum := 16rFFFFFFFF.
	stream := FastInflateStream on: bytes from: input position + 1 to: bytes size.
	[ stream atEnd ] whileFalse: [
		| chunk |
		chunk := stream next: 16384.
		output position + chunk size > maximumSize ifTrue: [ self signalTooLarge ].
		checksum := ZipWriteStream updateCrc: checksum from: 1 to: chunk size in: chunk.
		output nextPutAll: chunk ].
	input position: stream bitPosition // 8.
	^ checksum bitXor: 16rFFFFFFFF
]

{ #category : 'private' }
GRPCGzipReader >> next: anInteger [

	| part |
	part := input next: anInteger.
	part size = anInteger ifFalse: [ self signalDamaged ].
	^ part
]

{ #category : 'private' }
GRPCGzipReader >> nextNumber [

	^ (self next: 4) unsignedLongAt: 1 bigEndian: false
]

{ #category : 'private' }
GRPCGzipReader >> readPart [

	| checksum start |
	self skipHeader.
	start := output position.
	checksum := self inflate.
	(self nextNumber = checksum and: [ self nextNumber = (output position - start bitAnd: 16rFFFFFFFF) ]) ifFalse: [
		self signalDamaged ]
]

{ #category : 'initialization' }
GRPCGzipReader >> setBytes: aByteArray maximumSize: anInteger [

	bytes := aByteArray.
	input := aByteArray readStream.
	output := WriteStream on: #[  ].
	maximumSize := anInteger
]

{ #category : 'private' }
GRPCGzipReader >> signalDamaged [

	GRPCProtocolError signal: 'The server sent a message that is not valid gzip'
]

{ #category : 'private' }
GRPCGzipReader >> signalTooLarge [

	GRPCMessageTooLarge signal:
		('A compressed gRPC response grows past {1} bytes. The request sets the limit with maxResponseSize:' format: { maximumSize })
]

{ #category : 'private' }
GRPCGzipReader >> skipHeader [
	"The flags say which fields come after the ten bytes that are always there."

	| flags |
	(self next: 3) = #[ 16r1F 16r8B 8 ] ifFalse: [ self signalDamaged ].
	flags := (self next: 1) first.
	(flags anyMask: 2r11100000) ifTrue: [ self signalDamaged ].
	self next: 6.
	(flags anyMask: 2r100) ifTrue: [ self next: ((self next: 2) unsignedShortAt: 1 bigEndian: false) ].
	(flags anyMask: 2r1000) ifTrue: [ self skipText ].
	(flags anyMask: 2r10000) ifTrue: [ self skipText ].
	(flags anyMask: 2r10) ifTrue: [ self next: 2 ]
]

{ #category : 'private' }
GRPCGzipReader >> skipText [
	"A name or a comment, up to a zero"

	[ (self next: 1) first = 0 ] whileFalse
]
