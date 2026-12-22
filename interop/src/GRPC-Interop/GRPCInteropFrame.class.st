"
I am one HTTP/2 frame seen on the wire, in one direction. I am read by the harness itself, from the bytes, so that what the report says does not lean on the frame classes under test.
"
Class {
	#name : 'GRPCInteropFrame',
	#superclass : 'Object',
	#instVars : [
		'isSent',
		'type',
		'flags',
		'streamId',
		'payload'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropFrame class >> sent: aBoolean type: typeInteger flags: flagsInteger streamId: streamInteger payload: aByteArray [

	^ self new
		  setSent: aBoolean
		  type: typeInteger
		  flags: flagsInteger
		  streamId: streamInteger
		  payload: aByteArray
]

{ #category : 'accessing' }
GRPCInteropFrame >> increment [
	"Of a WINDOW_UPDATE"

	^ (payload unsignedLongAt: 1 bigEndian: true) bitAnd: 16r7FFFFFFF
]

{ #category : 'accessing' }
GRPCInteropFrame >> initialWindowSizeIfPresent: aBlock [
	"Of a SETTINGS frame"

	1 to: payload size by: 6 do: [ :index |
		(payload unsignedShortAt: index bigEndian: true) = 4 ifTrue: [
			^ aBlock value: (payload unsignedLongAt: index + 2 bigEndian: true) ] ]
]

{ #category : 'testing' }
GRPCInteropFrame >> isData [

	^ type = 0
]

{ #category : 'testing' }
GRPCInteropFrame >> isSent [

	^ isSent
]

{ #category : 'testing' }
GRPCInteropFrame >> isSettings [

	^ type = 4
]

{ #category : 'testing' }
GRPCInteropFrame >> isWindowUpdate [

	^ type = 8
]

{ #category : 'initialization' }
GRPCInteropFrame >> setSent: aBoolean type: typeInteger flags: flagsInteger streamId: streamInteger payload: aByteArray [

	isSent := aBoolean.
	type := typeInteger.
	flags := flagsInteger.
	streamId := streamInteger.
	payload := aByteArray
]

{ #category : 'accessing' }
GRPCInteropFrame >> size [
	"The bytes flow control counts, when I am a DATA frame"

	^ payload size
]

{ #category : 'accessing' }
GRPCInteropFrame >> streamId [

	^ streamId
]
