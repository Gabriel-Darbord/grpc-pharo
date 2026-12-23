"
I am a socket that one process can read while another one writes.

The virtual machine keeps one wait for each socket, the last one (aioHandle in its sources). A process that waits to write is then never told that it can, once another process has looked for data. In the same way a write that finds no room takes the place of the wait of a process that reads.

	stream := ZdcSocketStream on: GRPCHTTP2Socket newTCP.
	stream connectTo: NetNameResolver loopBackAddress port: 4317

So the one that waits to write tries again every few milliseconds, and each time wakes the one that reads, so that it asks again too. This only happens while the other side does not read.
"
Class {
	#name : 'GRPCHTTP2Socket',
	#superclass : 'Socket',
	#instVars : [
		'whenClosing'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'constants' }
GRPCHTTP2Socket class >> millisecondsBetweenAttempts [

	^ 5
]

{ #category : 'connection open/close' }
GRPCHTTP2Socket >> close [

	whenClosing ifNotNil: [ :block |
			whenClosing := nil.
			block value ].
	super close
]

{ #category : 'receiving' }
GRPCHTTP2Socket >> receiveNowInto: aByteArray [
	"Does not wait. Answers how many bytes were here, 0 also when the connection has ended."

	self dataAvailable ifFalse: [ ^ 0 ].
	^ self
		  primSocket: self socketHandle
		  receiveDataInto: aByteArray
		  startingAt: 1
		  count: aByteArray size
]

{ #category : 'sending' }
GRPCHTTP2Socket >> sendNow: aByteArray startIndex: startInteger count: countInteger [
	"Does not wait. Answers how many bytes were taken, 0 when there is no room or no connection."

	self isConnected ifFalse: [ ^ 0 ].
	^ self
		  primSocket: self socketHandle
		  sendData: aByteArray
		  startIndex: startInteger
		  count: countInteger
]

{ #category : 'sending' }
GRPCHTTP2Socket >> sendSomeData: aByteArray startIndex: startInteger count: countInteger for: timeoutSeconds [
	"Waits until there is room for at least one byte. Answers how many bytes were taken. Another process can destroy me meanwhile, which also takes the semaphores away."

	| start sent reading writing |
	start := Time millisecondClockValue.
	reading := readSemaphore.
	writing := writeSemaphore.
	[
		self isConnected ifFalse: [ ConnectionClosed signal: 'The other side has closed the connection' ].
		sent := self
			        primSocket: self socketHandle
			        sendData: aByteArray
			        startIndex: startInteger
			        count: countInteger.
		sent > 0 ] whileFalse: [
			reading signal.
			(Time millisecondsSince: start) < (timeoutSeconds * 1000) ifFalse: [
				ConnectionTimedOut signal: ('The other side has read nothing for {1} s' format: { timeoutSeconds }) ].
			writing waitTimeoutMilliseconds: self class millisecondsBetweenAttempts ].
	^ sent
]

{ #category : 'sending' }
GRPCHTTP2Socket >> sendWithoutDelay [
	"Sends small writes at once too. Without this, the system holds a small write back until the other side has confirmed the one before (Nagle's algorithm), and Linux can take 40 ms to confirm."

	self setOption: 'TCP_NODELAY' value: true
]

{ #category : 'accessing' }
GRPCHTTP2Socket >> whenClosing: aBlock [
	"The block runs once, just before I close, and can still send something. TLS says there that it ends."

	whenClosing := aBlock
]
