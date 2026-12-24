"
I remember the last streams that ended on a connection, and what to do with a frame that still comes for one of them (RFC 9113, 5.1).

	closed := GRPCHTTP2ClosedStreams new.
	closed remember: 1 ignoring: true.
	closed isIgnored: 1. ""true: the server reset it, and the client may not know yet""
	closed includes: 3 ""false""

I forget the oldest ones, so that a long connection does not fill the memory.
"
Class {
	#name : 'GRPCHTTP2ClosedStreams',
	#superclass : 'Object',
	#instVars : [
		'ignored',
		'identifiers'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'constants' }
GRPCHTTP2ClosedStreams >> capacity [

	^ 1000
]

{ #category : 'testing' }
GRPCHTTP2ClosedStreams >> includes: anInteger [

	^ ignored includesKey: anInteger
]

{ #category : 'initialization' }
GRPCHTTP2ClosedStreams >> initialize [

	super initialize.
	ignored := Dictionary new.
	identifiers := OrderedCollection new
]

{ #category : 'testing' }
GRPCHTTP2ClosedStreams >> isIgnored: anInteger [
	"Whether a frame for this stream may come late, and means nothing"

	^ ignored at: anInteger ifAbsent: [ false ]
]

{ #category : 'accessing' }
GRPCHTTP2ClosedStreams >> remember: anInteger ignoring: aBoolean [

	(ignored includesKey: anInteger) ifFalse: [ identifiers addLast: anInteger ].
	ignored at: anInteger put: aBoolean.
	identifiers size > self capacity ifTrue: [ ignored removeKey: identifiers removeFirst ]
]
