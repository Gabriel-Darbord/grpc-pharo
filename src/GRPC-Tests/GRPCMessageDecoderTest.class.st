"
I check that compressed messages are read, up to the limit of the request, and that damaged ones are refused.
"
Class {
	#name : 'GRPCMessageDecoderTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'helpers' }
GRPCMessageDecoderTest >> decode: aByteArray encoding: aString maximumSize: anInteger [

	^ ((GRPCMessageDecoder encoding: aString maximumSize: anInteger) decode: (GRPCMessageFrame payload: aByteArray compressed: true))
		  payload
]

{ #category : 'helpers' }
GRPCMessageDecoderTest >> gzip: aByteArray [

	^ ByteArray streamContents: [ :stream |
		  (GZipWriteStream on: stream)
			  nextPutAll: aByteArray;
			  close ]
]

{ #category : 'tests' }
GRPCMessageDecoderTest >> testKeepsAMessageThatIsNotCompressed [
	"The server says it can send gzip, but did not compress this message."

	| frame |
	frame := GRPCMessageFrame payload: #[ 1 2 3 ] compressed: false.
	self assert: ((GRPCMessageDecoder encoding: 'gzip' maximumSize: 0) decode: frame) identicalTo: frame
]

{ #category : 'tests' }
GRPCMessageDecoderTest >> testReadsEveryMemberOfGzip [
	"A gzip message can have several parts, one after the other. The limit is for all of them together."

	| parts whole zipped |
	parts := {
		         (ByteArray new: 1000 withAll: 1).
		         #[  ].
		         (ByteArray new: 70000 withAll: 2).
		         #[ 3 ] }.
	whole := ByteArray streamContents: [ :stream | parts do: [ :each | stream nextPutAll: each ] ].
	zipped := ByteArray streamContents: [ :stream | parts do: [ :each | stream nextPutAll: (self gzip: each) ] ].
	self assert: (self decode: zipped encoding: 'gzip' maximumSize: whole size) equals: whole.
	self should: [ self decode: zipped encoding: 'gzip' maximumSize: whole size - 1 ] raise: GRPCMessageTooLarge
]

{ #category : 'tests' }
GRPCMessageDecoderTest >> testReadsGzip [

	{
		#[  ].
		#[ 1 ].
		(ByteArray new: 16384 withAll: 1).
		(ByteArray new: 100000 withAll: 7) } do: [ :each |
		self assert: (self decode: (self gzip: each) encoding: 'gzip' maximumSize: each size) equals: each ]
]

{ #category : 'tests' }
GRPCMessageDecoderTest >> testReadsGzipThatIsNotReallyCompressed [
	"Bytes that no compression makes smaller are stored as they are, here in two blocks of three and one bytes."

	| zipped |
	zipped := self gzip: #[ 7 8 9 7 ].
	self
		assert: (self
				 decode: (zipped first: 10) , #[ 0 3 0 252 255 7 8 9 ] , #[ 1 1 0 254 255 7 ] , (zipped last: 8)
				 encoding: 'gzip'
				 maximumSize: 4)
		equals: #[ 7 8 9 7 ]
]

{ #category : 'tests' }
GRPCMessageDecoderTest >> testReadsGzipWithEveryFieldOfItsHeader [
	"Two extra bytes, a name, a comment, and the checksum of the header"

	| fields zipped |
	zipped := self gzip: #[ 1 2 3 ].
	fields := #[ 2 0 65 66 ] , 'name' asByteArray , #[ 0 ] , 'comment' asByteArray , #[ 0 ] , #[ 1 2 ].
	self
		assert: (self
				 decode: (zipped first: 3) , #[ 2r11110 ] , (zipped copyFrom: 5 to: 10) , fields , (zipped allButFirst: 10)
				 encoding: 'gzip'
				 maximumSize: 3)
		equals: #[ 1 2 3 ]
]

{ #category : 'tests' }
GRPCMessageDecoderTest >> testRefusesDamagedGzip [
	"The last eight bytes are the checksum and the size. Nothing but another part may follow them."

	| zipped |
	zipped := self gzip: 'some text to compress, and some text again' asByteArray.
	{
		#[  ].
		#[ 1 2 3 4 ].
		(zipped first: 8).
		(zipped first: zipped size // 2).
		(zipped allButLast: 8).
		(zipped allButLast: 4).
		(zipped allButLast: 1).
		(zipped , #[ 0 ]).
		(zipped , #[ 1 2 3 4 5 6 7 8 9 10 11 12 ]).
		(zipped , (zipped allButLast: 8)).
		(zipped copy
			 at: zipped size - 7 put: (zipped at: zipped size - 7) + 1 \\ 256;
			 yourself).
		(zipped copy
			 at: zipped size put: 1;
			 yourself) } do: [ :each | self should: [ self decode: each encoding: 'gzip' maximumSize: 1000 ] raise: GRPCProtocolError ]
]

{ #category : 'tests' }
GRPCMessageDecoderTest >> testRefusesEncodingItCannotRead [

	#( 'identity' 'deflate' ) do: [ :each |
		self
			should: [ self decode: #[ 1 2 3 ] encoding: each maximumSize: 1000 ]
			raise: GRPCProtocolError
			whoseDescriptionIncludes: each
			description: 'The error names the encoding' ]
]

{ #category : 'tests' }
GRPCMessageDecoderTest >> testStopsAMessageThatGrowsPastTheLimit [
	"Thousands of bytes that make millions"

	| bomb |
	bomb := self gzip: (ByteArray new: 5 * 1024 * 1024).
	self assert: bomb size < 100000.
	self should: [ self decode: bomb encoding: 'gzip' maximumSize: 1024 * 1024 ] raise: GRPCMessageTooLarge
]
