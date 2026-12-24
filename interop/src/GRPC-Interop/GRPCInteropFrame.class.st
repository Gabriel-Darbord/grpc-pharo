"
I am one HTTP/2 frame seen on the wire, in one direction. The harness reads me itself, from the bytes, so that what the report says does not depend on the frame classes under test.

	stream := #[ 0 0 4 8 0 0 0 0 1 0 0 0 5 ] readStream.
	frame := GRPCInteropFrame readFrom: stream sent: false.
	frame isWindowUpdate.
	frame increment

I know only the frames that flow control needs: DATA, SETTINGS and WINDOW_UPDATE.
"
Class {
	#name : 'GRPCInteropFrame',
	#superclass : 'Object',
	#instVars : [
		'isSent',
		'type',
		'streamId',
		'payload'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'accessing' }
GRPCInteropFrame class >> headerSize [
	"Three bytes for the length, one for the type, one for the flags, four for the stream"

	^ 9
]

{ #category : 'testing' }
GRPCInteropFrame class >> isWholeIn: aReadStream [
	"Tell if the stream holds all bytes of the frame at its position, and stay there."

	| available start length |
	start := aReadStream position.
	available := aReadStream size - start - self headerSize.
	available < 0 ifTrue: [ ^ false ].
	length := aReadStream nextNumber: 3.
	aReadStream position: start.
	^ available >= length
]

{ #category : 'instance creation' }
GRPCInteropFrame class >> readFrom: aReadStream sent: aBoolean [

	| length type streamId |
	length := aReadStream nextNumber: 3.
	type := aReadStream next.
	aReadStream skip: 1.
	streamId := (aReadStream nextNumber: 4) bitAnd: 16r7FFFFFFF.
	^ self new
		  setSent: aBoolean
		  type: type
		  streamId: streamId
		  payload: (aReadStream next: length);
		  yourself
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
GRPCInteropFrame >> isHeaders [

	^ type = 1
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
GRPCInteropFrame >> setSent: aBoolean type: typeInteger streamId: streamInteger payload: aByteArray [

	isSent := aBoolean.
	type := typeInteger.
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
