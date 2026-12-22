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
GRPCMessageDecoderTest >> testReadsGzip [

	{
		#[  ].
		#[ 1 ].
		(ByteArray new: 16384 withAll: 1).
		(ByteArray new: 100000 withAll: 7) } do: [ :each |
		self assert: (self decode: (self gzip: each) encoding: 'gzip' maximumSize: each size) equals: each ]
]

{ #category : 'tests' }
GRPCMessageDecoderTest >> testRefusesDamagedGzip [

	| zipped |
	zipped := self gzip: 'some text to compress, and some text again' asByteArray.
	{
		#[  ].
		#[ 1 2 3 4 ].
		(zipped first: 8).
		(zipped first: zipped size // 2).
		(zipped allButLast: 8).
		(zipped copy
			 at: zipped size - 7 put: (zipped at: zipped size - 7) + 1 \\ 256;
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
