"
I take the place of the TLS session of a stream, so that a test needs no certificate. I only turn the bits of each byte.

	stream := GRPCHTTP2SecureStream on: aSocket.
	stream instVarNamed: 'sslSession' put: GRPCHTTP2FakeTLSSession new

As a real session does, I give the bytes of a record once the whole record is here. A record is one byte long, unless a test sets recordSize:.
"
Class {
	#name : 'GRPCHTTP2FakeTLSSession',
	#superclass : 'Object',
	#instVars : [
		'recordSize',
		'held'
	],
	#category : 'GRPC-Tests',
	#package : 'GRPC-Tests'
}

{ #category : 'coding' }
GRPCHTTP2FakeTLSSession >> decrypt: aByteArray from: start to: stop into: target [
	"Answers how many bytes I have written, 0 while a record is not complete."

	| record |
	held nextPutAll: (aByteArray copyFrom: start to: stop).
	held size < recordSize ifTrue: [ ^ 0 ].
	record := held next: (held size - (held size \\ recordSize) min: target size).
	^ self
		  encrypt: record
		  from: 1
		  to: record size
		  into: target
]

{ #category : 'initialization' }
GRPCHTTP2FakeTLSSession >> destroy [
	"I hold nothing."

	
]

{ #category : 'coding' }
GRPCHTTP2FakeTLSSession >> encrypt: aByteArray from: start to: stop into: target [
	"Answers how many bytes I have written."

	start to: stop do: [ :index | target at: index - start + 1 put: 255 - (aByteArray at: index) ].
	^ stop - start + 1
]

{ #category : 'initialization' }
GRPCHTTP2FakeTLSSession >> initialize [

	super initialize.
	recordSize := 1.
	held := GRPCByteQueue new
]

{ #category : 'testing' }
GRPCHTTP2FakeTLSSession >> isConnected [

	^ true
]

{ #category : 'accessing' }
GRPCHTTP2FakeTLSSession >> recordSize: anInteger [

	recordSize := anInteger
]
