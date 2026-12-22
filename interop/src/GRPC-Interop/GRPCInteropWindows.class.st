"
I follow the flow-control windows of the server, to tell if the client respects them. I am given the frames in the order in which the client wrote and read them.

	windows := GRPCInteropWindows new.
	wire frames do: [ :each | windows follow: each ].
	windows bytesBeyond

The window of the connection and the one of each stream are followed separately, and the narrower one counts. For each of them I keep only its balance: the bytes granted by WINDOW_UPDATE frames, less the bytes sent. The balance of the connection is at the stream 0. So a new initial size in a SETTINGS frame also changes the streams that are open, as RFC 9113 asks (6.9.2).
"
Class {
	#name : 'GRPCInteropWindows',
	#superclass : 'Object',
	#instVars : [
		'initialStreamWindow',
		'balances',
		'bytesBeyond'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'accessing' }
GRPCInteropWindows class >> defaultInitialWindow [
	"What HTTP/2 grants each side, on the connection and on each stream, until it says otherwise (RFC 9113, 6.9.2)"

	^ 65535
]

{ #category : 'accessing' }
GRPCInteropWindows >> bytesBeyond [
	"The most DATA bytes the client had sent beyond what the server had allowed by then, going by the frames the client had read"

	^ bytesBeyond
]

{ #category : 'private' }
GRPCInteropWindows >> changeBalanceOf: aStreamId by: anInteger [

	balances at: aStreamId update: [ :balance | balance + anInteger ] initial: [ anInteger ]
]

{ #category : 'private' }
GRPCInteropWindows >> connectionWindow [

	^ self class defaultInitialWindow + (balances at: 0 ifAbsent: [ 0 ])
]

{ #category : 'following' }
GRPCInteropWindows >> follow: aGRPCInteropFrame [

	aGRPCInteropFrame isSent
		ifTrue: [ self followSent: aGRPCInteropFrame ]
		ifFalse: [ self followReceived: aGRPCInteropFrame ]
]

{ #category : 'private' }
GRPCInteropWindows >> followReceived: aGRPCInteropFrame [

	aGRPCInteropFrame isWindowUpdate ifTrue: [ self changeBalanceOf: aGRPCInteropFrame streamId by: aGRPCInteropFrame increment ].
	aGRPCInteropFrame isSettings ifTrue: [ aGRPCInteropFrame initialWindowSizeIfPresent: [ :size | initialStreamWindow := size ] ]
]

{ #category : 'private' }
GRPCInteropWindows >> followSent: aGRPCInteropFrame [

	| streamId |
	aGRPCInteropFrame isData ifFalse: [ ^ self ].
	streamId := aGRPCInteropFrame streamId.
	self
		changeBalanceOf: 0 by: aGRPCInteropFrame size negated;
		changeBalanceOf: streamId by: aGRPCInteropFrame size negated.
	bytesBeyond := bytesBeyond max: (self connectionWindow min: (self windowOfStream: streamId)) negated
]

{ #category : 'initialization' }
GRPCInteropWindows >> initialize [

	super initialize.
	initialStreamWindow := self class defaultInitialWindow.
	balances := Dictionary new.
	bytesBeyond := 0
]

{ #category : 'private' }
GRPCInteropWindows >> windowOfStream: anInteger [

	^ initialStreamWindow + (balances at: anInteger ifAbsent: [ 0 ])
]
