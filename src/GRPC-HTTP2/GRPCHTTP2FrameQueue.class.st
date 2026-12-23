"
I keep the control frames of a connection while a stream runs on it. One process answers what the server asks, and another one writes the answers.

I take frames as GRPCHTTP2FrameStream does, but I do not wait for the network. flush only wakes the process that writes.

	queue := GRPCHTTP2FrameQueue lock: aGRPCHTTP2StateLock.
	queue
		writeFrame: GRPCHTTP2SettingsFrame acknowledgment;
		flush.
	queue removeAll

Send me anything with the lock held.
"
Class {
	#name : 'GRPCHTTP2FrameQueue',
	#superclass : 'Object',
	#instVars : [
		'frames',
		'lock'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2FrameQueue class >> lock: aGRPCHTTP2StateLock [

	^ self new setLock: aGRPCHTTP2StateLock
]

{ #category : 'writing' }
GRPCHTTP2FrameQueue >> flush [

	lock noteChange
]

{ #category : 'initialization' }
GRPCHTTP2FrameQueue >> initialize [

	super initialize.
	frames := OrderedCollection new
]

{ #category : 'testing' }
GRPCHTTP2FrameQueue >> isFull [
	"A server that asks without end, and does not read the answers, must not fill the memory."

	^ frames size >= 100
]

{ #category : 'testing' }
GRPCHTTP2FrameQueue >> isNotEmpty [

	^ frames isNotEmpty
]

{ #category : 'accessing' }
GRPCHTTP2FrameQueue >> removeAll [
	"Answers the frames, in the order in which they came."

	| removed |
	removed := frames.
	frames := OrderedCollection new.
	^ removed
]

{ #category : 'initialization' }
GRPCHTTP2FrameQueue >> setLock: aGRPCHTTP2StateLock [

	lock := aGRPCHTTP2StateLock
]

{ #category : 'writing' }
GRPCHTTP2FrameQueue >> writeFrame: aGRPCHTTP2Frame [

	frames add: aGRPCHTTP2Frame
]
