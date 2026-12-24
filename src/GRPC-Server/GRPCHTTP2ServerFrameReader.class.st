"
I read the frames that a client sends, and trust none of them. For what breaks a rule I signal the error that RFC 9113 names: a GRPCHTTP2ConnectionError or a GRPCHTTP2StreamError.

	reader := GRPCHTTP2ServerFrameReader new.
	reader maximumHeaderListSize: 64 * 1024.
	reader readClientConnectionPrefaceFrom: socketStream.
	frame := reader readNextFrameFrom: socketStream

After a stream error the connection goes on, since I have read the whole frame.
"
Class {
	#name : 'GRPCHTTP2ServerFrameReader',
	#superclass : 'GRPCHTTP2FrameReader',
	#instVars : [
		'maximumHeaderListSize'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> checkIsForConnection: aGRPCHTTP2FrameHeader named: aString [

	aGRPCHTTP2FrameHeader streamId = 0 ifFalse: [ self signalProtocolError: aString , ' frames belong to stream 0' ]
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> checkIsForStream: aGRPCHTTP2FrameHeader named: aString [

	aGRPCHTTP2FrameHeader streamId = 0 ifTrue: [ self signalProtocolError: aString , ' frames do not belong to stream 0' ]
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> checkLengthOf: aGRPCHTTP2FrameHeader is: anInteger named: aString [

	aGRPCHTTP2FrameHeader length = anInteger ifFalse: [ self signalLengthOf: aString ]
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> decodeHeaderBlock: aByteArray [
	"A block that cannot be decoded leaves the table of headers unknown, so the connection cannot go on."

	^ [ hpackDecoder decodeHeaderBlock: aByteArray ]
		  on: Error
		  do: [ GRPCHTTP2ConnectionError signalCode: GRPCHTTP2ErrorCode compressionError message: 'The headers cannot be decompressed' ]
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> dependencyIn: aByteArray of: aGRPCHTTP2FrameHeader [
	"The stream that this one depends on, or nil. RFC 9113 no longer uses it, and it comes after the length of the padding."

	| index |
	aGRPCHTTP2FrameHeader hasPriority ifFalse: [ ^ nil ].
	index := aGRPCHTTP2FrameHeader isPadded
		         ifTrue: [ 2 ]
		         ifFalse: [ 1 ].
	^ (aByteArray unsignedLongAt: index bigEndian: true) bitAnd: 16r7FFFFFFF
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> headerIn: aByteArray [

	| header |
	header := GRPCHTTP2FrameHeader fromBytes: aByteArray.
	header length > maxFrameSize ifTrue: [ self signalLengthOf: 'too large' ].
	^ header
]

{ #category : 'accessing' }
GRPCHTTP2ServerFrameReader >> maximumHeaderListSize: anInteger [

	maximumHeaderListSize := anInteger.
	hpackDecoder := GRPCHPACKRequestDecoder maximumListSize: anInteger
]

{ #category : 'reading' }
GRPCHTTP2ServerFrameReader >> readClientConnectionPrefaceFrom: aReadStream [

	| expected |
	expected := GRPCHTTP2FrameWriter connectionPreface asByteArray.
	(aReadStream next: expected size) = expected ifFalse: [ self signalProtocolError: 'The client does not speak HTTP/2' ]
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> readContinuationHeaderOf: aGRPCHTTP2FrameHeader from: aReadStream [

	| header |
	header := self headerIn: (self readBytes: GRPCHTTP2FrameHeader byteCount from: aReadStream).
	(header type = GRPCHTTP2HeadersFrame continuationType and: [ header streamId = aGRPCHTTP2FrameHeader streamId ]) ifFalse: [
		self signalProtocolError: 'Only CONTINUATION may follow HEADERS that have not ended' ].
	^ header
]

{ #category : 'reading - frames' }
GRPCHTTP2ServerFrameReader >> readGoAwayFrame: aGRPCHTTP2FrameHeader from: aReadStream [

	self checkIsForConnection: aGRPCHTTP2FrameHeader named: 'GOAWAY'.
	aGRPCHTTP2FrameHeader length < 8 ifTrue: [ self signalLengthOf: 'GOAWAY' ].
	^ super readGoAwayFrame: aGRPCHTTP2FrameHeader from: aReadStream
]

{ #category : 'reading - frames' }
GRPCHTTP2ServerFrameReader >> readHeadersFrame: aGRPCHTTP2FrameHeader from: aReadStream [
	"An error of the request alone comes last, for the headers must be decoded in any case."

	| dependency fragment headers payload |
	self checkIsForStream: aGRPCHTTP2FrameHeader named: 'HEADERS'.
	payload := self readPayloadOf: aGRPCHTTP2FrameHeader from: aReadStream.
	fragment := self headerFragmentIn: payload of: aGRPCHTTP2FrameHeader.
	dependency := self dependencyIn: payload of: aGRPCHTTP2FrameHeader.
	headers := self decodeHeaderBlock: (self readRestOfBlock: fragment of: aGRPCHTTP2FrameHeader from: aReadStream).
	dependency = aGRPCHTTP2FrameHeader streamId ifTrue: [ self signalSelfDependencyOf: dependency ].
	^ (hpackDecoder isTooLarge
		   ifTrue: [ GRPCHTTP2OversizedHeadersFrame ]
		   ifFalse: [ GRPCHTTP2HeadersFrame ])
		  streamId: aGRPCHTTP2FrameHeader streamId
		  headers: headers
		  endStream: aGRPCHTTP2FrameHeader isEndStream
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> readPriorityFrame: aGRPCHTTP2FrameHeader from: aReadStream [

	| payload |
	self checkIsForStream: aGRPCHTTP2FrameHeader named: 'PRIORITY'.
	payload := self readPayloadOf: aGRPCHTTP2FrameHeader from: aReadStream.
	payload size = 5 ifFalse: [
			GRPCHTTP2StreamError
				signalCode: GRPCHTTP2ErrorCode frameSizeError
				onStream: aGRPCHTTP2FrameHeader streamId
				message: 'A PRIORITY frame has five bytes' ].
	((payload unsignedLongAt: 1 bigEndian: true) bitAnd: 16r7FFFFFFF) = aGRPCHTTP2FrameHeader streamId ifTrue: [
		self signalSelfDependencyOf: aGRPCHTTP2FrameHeader streamId ].
	^ GRPCHTTP2SkippedFrame streamId: aGRPCHTTP2FrameHeader streamId
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> readRestOfBlock: aByteArray of: aGRPCHTTP2FrameHeader from: aReadStream [
	"Every frame counts with its header, so that a client cannot send small or empty ones without end."

	| cost |
	aGRPCHTTP2FrameHeader isEndHeaders ifTrue: [ ^ aByteArray ].
	cost := aByteArray size.
	^ ByteArray streamContents: [ :output |
			  | header |
			  output nextPutAll: aByteArray.
			  [
				  header := self readContinuationHeaderOf: aGRPCHTTP2FrameHeader from: aReadStream.
				  cost := cost + GRPCHTTP2FrameHeader byteCount + header length.
				  cost > (maximumHeaderListSize * 2) ifTrue: [ self signalEndlessHeaders ].
				  output nextPutAll: (self readPayloadOf: header from: aReadStream).
				  header isEndHeaders ] whileFalse ]
]

{ #category : 'reading - frames' }
GRPCHTTP2ServerFrameReader >> readSettingsFrame: aGRPCHTTP2FrameHeader from: aReadStream [

	| isLengthRight |
	self checkIsForConnection: aGRPCHTTP2FrameHeader named: 'SETTINGS'.
	isLengthRight := aGRPCHTTP2FrameHeader isAcknowledgment
		                 ifTrue: [ aGRPCHTTP2FrameHeader length = 0 ]
		                 ifFalse: [ aGRPCHTTP2FrameHeader length \\ 6 = 0 ].
	isLengthRight ifFalse: [ self signalLengthOf: 'SETTINGS' ].
	^ super readSettingsFrame: aGRPCHTTP2FrameHeader from: aReadStream
]

{ #category : 'reading - frames' }
GRPCHTTP2ServerFrameReader >> readSkippedFrame: aGRPCHTTP2FrameHeader from: aReadStream [
	"PRIORITY has the number 2, and PUSH_PROMISE 5."

	aGRPCHTTP2FrameHeader type = 2 ifTrue: [ ^ self readPriorityFrame: aGRPCHTTP2FrameHeader from: aReadStream ].
	aGRPCHTTP2FrameHeader type = 5 ifTrue: [ self signalProtocolError: 'A client cannot send PUSH_PROMISE' ].
	aGRPCHTTP2FrameHeader type = GRPCHTTP2HeadersFrame continuationType ifTrue: [
		self signalProtocolError: 'CONTINUATION without HEADERS before it' ].
	self readPayloadOf: aGRPCHTTP2FrameHeader from: aReadStream.
	^ GRPCHTTP2SkippedFrame streamId: aGRPCHTTP2FrameHeader streamId
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> signalEndlessHeaders [

	GRPCHTTP2ConnectionError
		signalCode: GRPCHTTP2ErrorCode enhanceYourCalm
		message: 'A block of headers is far larger than this server accepts'
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> signalInvalidPadding [

	self signalProtocolError: 'The padding is larger than its frame'
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> signalLengthOf: aString [

	GRPCHTTP2ConnectionError
		signalCode: GRPCHTTP2ErrorCode frameSizeError
		message: ('The length of a frame is wrong ({1})' format: { aString })
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> signalProtocolError: aString [

	GRPCHTTP2ConnectionError signalCode: GRPCHTTP2ErrorCode protocolError message: aString
]

{ #category : 'private' }
GRPCHTTP2ServerFrameReader >> signalSelfDependencyOf: streamId [

	GRPCHTTP2StreamError signalCode: GRPCHTTP2ErrorCode protocolError onStream: streamId message: 'A stream cannot depend on itself'
]
