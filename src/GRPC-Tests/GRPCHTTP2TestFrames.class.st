"
I read and write the frames of the other side of a connection in the tests. The frames are those of pharo-http2. I keep the tables that HPACK needs in both directions, so each connection has one of me.

	frames := GRPCHTTP2TestFrames new.
	bytes := frames bytesOf: (GRPCHTTP2TestFrames headers: { ':status' -> '200' } streamId: 1 endStream: false).
	(frames nextFrom: bytes readStream) headers

The headers of a frame that I write are associations.
"
Class {
	#name : 'GRPCHTTP2TestFrames',
	#superclass : 'Object',
	#instVars : [
		'encoder',
		'decoder'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'instance creation' }
GRPCHTTP2TestFrames class >> headers: associations streamId: anInteger endStream: aBoolean [
	"The block is made when the frame is written, for it depends on those before it."

	^ (H2HeadersFrame streamId: anInteger block: #[  ] endStream: aBoolean) headers:
		  (GRPCHTTP2HeaderFields fromAssociations: associations)
]

{ #category : 'instance creation' }
GRPCHTTP2TestFrames class >> ping: anInteger [

	^ H2PingFrame payload: (anInteger asByteArrayOfSize: 8)
]

{ #category : 'instance creation' }
GRPCHTTP2TestFrames class >> settings: associations [

	^ H2SettingsFrame entries: associations
]

{ #category : 'private' }
GRPCHTTP2TestFrames >> add: aContinuationFrame to: aHeadersFrame [

	aHeadersFrame block: aHeadersFrame block , aContinuationFrame fragment.
	aContinuationFrame isEndOfBlock ifTrue: [ aHeadersFrame endBlock: aHeadersFrame block ]
]

{ #category : 'writing' }
GRPCHTTP2TestFrames >> bytesOf: anH2Frame [

	| buffer |
	(self isHeaders: anH2Frame) ifTrue: [ anH2Frame block: (encoder encode: anH2Frame headers) ].
	buffer := H2Buffer new.
	anH2Frame writeOn: buffer.
	^ buffer contents
]

{ #category : 'initialization' }
GRPCHTTP2TestFrames >> initialize [

	super initialize.
	encoder := HPACKEncoder new.
	decoder := HPACKDecoder new
]

{ #category : 'testing' }
GRPCHTTP2TestFrames >> isHeaders: anH2Frame [

	^ anH2Frame typeCode = H2HeadersFrame typeCode
]

{ #category : 'reading' }
GRPCHTTP2TestFrames >> nextFrom: aBinaryStream [
	"Answers nil when nothing more comes. The headers are HPACKHeaders."

	| frame |
	frame := self nextRawFrom: aBinaryStream.
	frame ifNil: [ ^ nil ].
	(self isHeaders: frame) ifFalse: [ ^ frame ].
	[ frame isEndOfBlock ] whileFalse: [ self add: (self nextRawFrom: aBinaryStream) to: frame ].
	frame headers: (decoder decode: frame block).
	^ frame
]

{ #category : 'private' }
GRPCHTTP2TestFrames >> nextRawFrom: aBinaryStream [
	"A socket that is asked for 0 bytes takes the answer for the end of the connection, so an empty payload is not read."

	| header size payload |
	header := aBinaryStream next: H2Frame headerSize.
	header size = H2Frame headerSize ifFalse: [ ^ nil ].
	size := self sizeIn: header.
	payload := size = 0
		           ifTrue: [ #[  ] ]
		           ifFalse: [ aBinaryStream next: size ].
	^ H2Frame
		  type: (header at: 4)
		  flags: (header at: 5)
		  streamId: (header unsignedLongAt: 6 bigEndian: true)
		  payload: payload
]

{ #category : 'reading' }
GRPCHTTP2TestFrames >> sizeIn: aHeader [
	"How many bytes come after these nine"

	^ (aHeader unsignedLongAt: 1 bigEndian: true) bitShift: -8
]

{ #category : 'reading' }
GRPCHTTP2TestFrames >> skipPrefaceFrom: aBinaryStream [

	| preface |
	preface := H2Connection preface.
	(aBinaryStream next: preface size) = preface ifFalse: [
		TestResult failure signal: 'The client does not begin with the preface of HTTP/2' ]
]
