"
I count the bytes of DATA that one side may still send, for a stream or for a whole connection (RFC 9113, 6.9). The sender spends me, and the receiver extends me with WINDOW_UPDATE.

A change of SETTINGS_INITIAL_WINDOW_SIZE can put me below zero: nothing may be sent until enough is given back.

	window := GRPCHTTP2FlowWindow new.
	window spend: 65000.
	window available. ""535""
	window extendBy: 1000.
	window available. ""1535""
"
Class {
	#name : 'GRPCHTTP2FlowWindow',
	#superclass : 'Object',
	#instVars : [
		'size'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'constants' }
GRPCHTTP2FlowWindow class >> defaultSize [
	"What each side may send before it is told otherwise"

	^ 65535
]

{ #category : 'constants' }
GRPCHTTP2FlowWindow class >> maximumSize [

	^ 16r7FFFFFFF
]

{ #category : 'instance creation' }
GRPCHTTP2FlowWindow class >> size: anInteger [

	^ self new
		  size: anInteger;
		  yourself
]

{ #category : 'accessing' }
GRPCHTTP2FlowWindow >> available [

	^ size max: 0
]

{ #category : 'accessing' }
GRPCHTTP2FlowWindow >> extendBy: anInteger [
	"A negative number takes bytes away, when the peer lowers its initial window."

	size + anInteger > self class maximumSize ifTrue: [
		GRPCProtocolError signal: 'The peer extended a flow control window past its largest size (FLOW_CONTROL_ERROR)' ].
	size := size + anInteger
]

{ #category : 'initialization' }
GRPCHTTP2FlowWindow >> initialize [

	super initialize.
	size := self class defaultSize
]

{ #category : 'initialization' }
GRPCHTTP2FlowWindow >> size: anInteger [

	size := anInteger
]

{ #category : 'accessing' }
GRPCHTTP2FlowWindow >> spend: anInteger [

	size := size - anInteger
]
