"
I check what a connection remembers of the streams that have ended.
"
Class {
	#name : 'GRPCHTTP2ClosedStreamsTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'tests' }
GRPCHTTP2ClosedStreamsTest >> testForgetsTheOldest [

	| closed |
	closed := GRPCHTTP2ClosedStreams new.
	1 to: closed capacity + 1 do: [ :each | closed remember: each ignoring: true ].
	self deny: (closed includes: 1).
	self assert: (closed includes: 2)
]

{ #category : 'tests' }
GRPCHTTP2ClosedStreamsTest >> testRemember [

	| closed |
	closed := GRPCHTTP2ClosedStreams new.
	closed
		remember: 1 ignoring: true;
		remember: 3 ignoring: false.
	self assert: (closed isIgnored: 1).
	self deny: (closed isIgnored: 3).
	self assert: (closed includes: 3).
	self deny: (closed includes: 5)
]
