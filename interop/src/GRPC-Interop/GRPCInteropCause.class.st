"
I am a known reason for a call to fail: how to recognize it from the frames that went by, and where in the library it comes from. The explanation is written by hand; whether it applies to a call is decided by the evidence only.
"
Class {
	#name : 'GRPCInteropCause',
	#superclass : 'Object',
	#instVars : [
		'letter',
		'title',
		'explanation',
		'places',
		'matchBlock',
		'stopText',
		'fix',
		'shownBlock'
	],
	#classInstVars : [
		'all'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'accessing' }
GRPCInteropCause class >> all [
	"The last one is for what the others leave."

	^ all ifNil: [
		  all := {
			         self rejectedWindowUpdate.
			         self windowOverrun.
			         self windowNeverExtended.
			         self unknown } ]
]

{ #category : 'accessing' }
GRPCInteropCause class >> of: aCall [
	"What ended a failed call"

	^ self all detect: [ :each | each matches: aCall ]
]

{ #category : 'known causes' }
GRPCInteropCause class >> rejectedWindowUpdate [

	^ self new
		  letter: 'A';
		  fix:
			  'Accept a WINDOW_UPDATE on the stream of the call. Mends uploads from 16,383 to 65,535 bytes. The first to do: the server has often run the method when the client gives up.';
		  title: 'A WINDOW_UPDATE for the call''s own stream ends the call';
		  explanation:
			  'The server reads the request and gives the bytes back with a WINDOW_UPDATE on the stream, as HTTP/2 intends. The connection knows two kinds of frame on a stream: RST_STREAM, and everything else, which it hands to the response accumulator. The accumulator takes HEADERS and DATA and signals on any other. The server did nothing wrong. It has often run the method by then, so a caller that tries again has it run twice.

grpc-go sends this frame once it has read a quarter of the window, 16,383 bytes, so the limit on a request is there and not at the window. Past the window it sends one as soon as it has read the envelope, for the whole message.';
		  when: [ :call |
				  call endedOnWindowUpdate ];
		  place: (GRPCInteropPlace
				   package: 'GRPC-HTTP2'
				   signature: 'GRPCHTTP2ResponseAccumulator >> consume: aGRPCHTTP2Frame'
				   text: 'self consumeUnexpectedFrame: aGRPCHTTP2Frame'
				   comment: 'signals on anything but HEADERS and DATA');
		  place: (GRPCInteropPlace
				   package: 'GRPC-HTTP2'
				   signature: 'GRPCHTTP2Connection >> readUnaryResponseForStreamId: streamId'
				   text: 'accumulator consume: frame'
				   comment: 'hands it every frame of the stream but RST_STREAM');
		  yourself
]

{ #category : 'known causes' }
GRPCInteropCause class >> unknown [

	^ self new
		  letter: '?';
		  title: 'Not known';
		  explanation: 'The frames of this failure fit none of the causes the harness knows. It must be looked at.';
		  stopText: 'The frames do not say which side stopped.';
		  fix: 'Find the cause of the failures marked `?`.';
		  when: [ :call | true ];
		  yourself
]

{ #category : 'known causes' }
GRPCInteropCause class >> windowNeverExtended [

	^ self new
		  letter: 'C';
		  fix:
			  'Extend the receive window: send a WINDOW_UPDATE for the stream and for the connection as DATA is read, within `maxResponseSize`. Mends downloads past 65,535 bytes.';
		  title: 'The client never extends its receive window';
		  explanation:
			  'The server may send 65,535 bytes of DATA, on the stream and on the connection, until the client grants more. The client takes the bytes out of the socket and never grants any: no WINDOW_UPDATE leaves it, and its SETTINGS do not ask for a larger window. The server stops at the last byte it may send; the client waits for the next frame. Neither can move.

The five bytes of the envelope count: a message of 65,530 bytes arrives, one of 65,531 does not.

Without the time limit of this report the wait ends with `ConnectionTimedOut`, after the socket timeout of the transport: the deadline of the request, or 30 seconds.';
		  stopText: 'The server stopped, at the end of the 65,535-byte window; the client waits for its next frame and never extends the window.';
		  when: [ :call |
				  call hung and: [
						  call windowUpdatesSent = 0 and: [ call dataBytesReceived = GRPCInteropCall initialWindowSize ] ] ];
		  place: (GRPCInteropPlace
				   package: 'GRPC-HTTP2'
				   signature: 'GRPCHTTP2Connection >> readUnaryResponseForStreamId: streamId'
				   text: 'frame := self readNextFrame'
				   comment: 'where the client waits; the loop reads DATA and writes nothing back');
		  place: (GRPCInteropPlace
				   package: 'GRPC-HTTP2'
				   signature: 'GRPCHTTP2ResponseAccumulator >> consumeDataFrame: aGRPCHTTP2DataFrame'
				   text: 'payloadChunks add:'
				   comment: 'keeps the bytes, and tells nobody they were consumed');
		  place: (GRPCInteropPlace
				   package: 'GRPC-HTTP2'
				   signature: 'GRPCHTTP2Connection >> writeInitialSettings'
				   text: 'settings at: 2 put: 0'
				   comment: 'the only setting sent; SETTINGS_INITIAL_WINDOW_SIZE (4) is not');
		  place: (GRPCInteropPlace
				   package: 'GRPC-HTTP2'
				   signature: 'GRPCHTTP2FrameWriter >> writeWindowUpdateFrame: aGRPCHTTP2WindowUpdateFrame on: aWriteStream'
				   text: 'writeWindowUpdateFrame:'
				   comment: 'can write the missing frame, but the connection never asks it to');
		  place: (GRPCInteropPlace
				   package: 'GRPC-HTTP2'
				   signature: 'GRPCHTTP2Transport >> initialize'
				   text: 'defaultSocketTimeoutSeconds := 30'
				   comment: 'how long the caller waits when the request has no deadline');
		  yourself
]

{ #category : 'known causes' }
GRPCInteropCause class >> windowOverrun [

	^ self new
		  letter: 'B';
		  fix:
			  'Keep to the send window of the server: count the window of the connection and of the stream, apply SETTINGS_INITIAL_WINDOW_SIZE, and read frames while a request waits for room. Mends uploads past 65,535 bytes, once A is mended.';
		  title: 'The client writes past the server''s window';
		  explanation:
			  'The client writes the whole request before it reads a frame, cut only by the largest frame size. It keeps no count of the window, so past 65,535 bytes it sends what it was not allowed to. The server may answer with RST_STREAM and FLOW_CONTROL_ERROR (3).

Whether it does is a race inside grpc-go. If the server reads the envelope before the bytes past the window arrive, it has widened the window for the whole message, forgives the overrun, and the call ends by cause A instead. Which of the two a call meets changes from call to call, and how often with the load of the computer. As the client writes, most calls end by A; the same bytes in one write are reset in most calls. Every call with bytes past the window has this fault, also where the result says A: mending A alone would leave calls that fail now and then.';
		  when: [ :call |
				  call isBeyondWindow and: [ call endedOnFlowControlReset ] ];
		  shownWhen: [ :call | call isBeyondWindow ];
		  place: (GRPCInteropPlace
				   package: 'GRPC-HTTP2'
				   signature:
					   'GRPCHTTP2Connection >> writeRequest: aGRPCRequest streamId: streamId defaultMetadata: aGRPCMetadata userAgent: aStringOrNil'
				   text: 'frameWriter writeFrame: dataFrame on: stream'
				   comment: 'writes the whole request; the first read comes after');
		  place: (GRPCInteropPlace
				   package: 'GRPC-HTTP2'
				   signature: 'GRPCHTTP2FrameWriter >> writeDataFrame: aGRPCHTTP2DataFrame on: aWriteStream'
				   text: 'chunkSize := self maxFrameSize min: remaining'
				   comment: 'the only limit on a DATA frame; the window is not one');
		  place: (GRPCInteropPlace
				   package: 'GRPC-HTTP2'
				   signature: 'GRPCHTTP2Connection >> handleConnectionFrame: aGRPCHTTP2Frame'
				   text: 'GRPCHTTP2WindowUpdateFrame ifTrue: [ ^ self ]'
				   comment: 'drops the window updates of the connection');
		  place: (GRPCInteropPlace
				   package: 'GRPC-HTTP2'
				   signature: 'GRPCHTTP2Connection >> applyPeerSettings: aGRPCHTTP2Settings'
				   text: 'aGRPCHTTP2Settings at: 5'
				   comment: 'applies settings 1 and 5; SETTINGS_INITIAL_WINDOW_SIZE (4) is dropped');
		  yourself
]

{ #category : 'accessing' }
GRPCInteropCause >> explanation: aString [

	explanation := aString
]

{ #category : 'accessing' }
GRPCInteropCause >> fix [
	"What to do about me, as one piece of work"

	^ fix
]

{ #category : 'accessing' }
GRPCInteropCause >> fix: aString [

	fix := aString
]

{ #category : 'initialization' }
GRPCInteropCause >> initialize [

	super initialize.
	places := OrderedCollection new.
	shownBlock := [ :call | false ]
]

{ #category : 'testing' }
GRPCInteropCause >> isShownBy: aCall [
	"Whether the frames of a call show my fault, though it ended otherwise"

	^ shownBlock value: aCall
]

{ #category : 'accessing' }
GRPCInteropCause >> letter [

	^ letter
]

{ #category : 'accessing' }
GRPCInteropCause >> letter: aString [

	letter := aString
]

{ #category : 'testing' }
GRPCInteropCause >> matches: aCall [

	^ matchBlock value: aCall
]

{ #category : 'accessing' }
GRPCInteropCause >> place: aPlace [

	places add: aPlace
]

{ #category : 'accessing' }
GRPCInteropCause >> shownWhen: aBlock [

	shownBlock := aBlock
]

{ #category : 'accessing' }
GRPCInteropCause >> stopText [
	"Of a call that hung: which side stopped, and on what"

	^ stopText
]

{ #category : 'accessing' }
GRPCInteropCause >> stopText: aString [

	stopText := aString
]

{ #category : 'accessing' }
GRPCInteropCause >> title: aString [

	title := aString
]

{ #category : 'accessing' }
GRPCInteropCause >> when: aBlock [

	matchBlock := aBlock
]

{ #category : 'reporting' }
GRPCInteropCause >> writeOn: aStream from: aFileReference [

	aStream << '### ' << letter << '. ' << title; lf; lf.
	aStream << explanation withUnixLineEndings; lf; lf.
	places do: [ :each | aStream << (each markdownFrom: aFileReference); lf ].
	places ifNotEmpty: [ aStream lf ]
]
