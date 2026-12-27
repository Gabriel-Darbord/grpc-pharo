"
I am a call that stays open on an HTTP/2 connection.

	call := aGRPCHTTP2Connection openStream: aGRPCRequest defaultMetadata: GRPCMetadata new userAgent: nil.
	call send: #[ 1 2 3 ].
	call receive.
	call cancel.
	aGRPCHTTP2Connection isUsable ""true""

The connection has a process that reads and one that writes, so the server gets its answers also while the client does something else. With a deadline there is one process more, which waits for my end or for the deadline, whichever comes first.

The client and these processes share the stream, and hold the lock of the connection while they use it. Nobody waits for the network with the lock held.

The first of these that comes says how I end: the answer of the server, a cancel of the client, or a failure. The answer of the server only counts once its messages are taken. Until then the client can still cancel, and a message can still turn out to be damaged.
"
Class {
	#name : 'GRPCHTTP2StreamingCall',
	#superclass : 'GRPCStreamingCall',
	#instVars : [
		'connection',
		'stream',
		'request',
		'assembler',
		'response',
		'failure',
		'isCancelled'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2StreamingCall class >> on: aGRPCHTTP2ClientStream request: aGRPCRequest deadline: aGRPCDeadline [
	"The headers of the request are sent already."

	^ self new
		  setStream: aGRPCHTTP2ClientStream request: aGRPCRequest;
		  startKeeperFor: aGRPCDeadline;
		  yourself
]

{ #category : 'ending' }
GRPCHTTP2StreamingCall >> cancel [
	"After the call has failed, or has told its status, there is nothing left to cancel."

	connection lock critical: [
			self isOver ifTrue: [ ^ self ].
			isCancelled := true.
			stream
				dropMessages;
				cancel ].
	connection finishFrames
]

{ #category : 'receiving' }
GRPCHTTP2StreamingCall >> decompress: aGRPCMessageFrame [
	"Without the lock, for it can take a while. Answers nil when the client has cancelled the call meanwhile."

	[ ^ (self messageDecoder decode: aGRPCMessageFrame) payload ]
		on: GRPCProtocolError
		do: [ :error | connection lock critical: [ self refuseMessagesWith: error ] ].
	self signalFailure.
	^ nil
]

{ #category : 'sending' }
GRPCHTTP2StreamingCall >> endSending [

	stream endSending
]

{ #category : 'testing' }
GRPCHTTP2StreamingCall >> hasEnded [
	"Whether nothing more comes. Ask me when there is no message. A message that was cut does not go with OK. The lock is held."

	(isCancelled or: [ failure isNotNil or: [ stream hasFailed ] ]) ifTrue: [ ^ true ].
	stream isRemoteEnded ifFalse: [ ^ false ].
	(assembler isEmpty not and: [ self response status isOk ]) ifTrue: [
			failure := GRPCProtocolError new
				           messageText: 'The server ended the call with OK in the middle of a message';
				           yourself ].
	^ true
]

{ #category : 'testing' }
GRPCHTTP2StreamingCall >> hasMessage [
	"Whether a whole message is here to take. Can find out that a message is wrong. The lock is held."

	(isCancelled or: [ failure isNotNil or: [ stream isExpired ] ]) ifTrue: [ ^ false ].
	[ stream fill: assembler ]
		on: GRPCProtocolError
		do: [ :error |
				self refuseMessagesWith: error.
				^ false ].
	^ assembler isComplete
]

{ #category : 'accessing' }
GRPCHTTP2StreamingCall >> initialMetadata [

	| metadata |
	metadata := stream
		            waitUntil: [ stream hasAnswer or: [ isCancelled or: [ stream isClosed ] ] ]
		            do: [ stream hasAnswer ifTrue: [ self initialMetadataOfAnswer ] ].
	metadata ifNotNil: [ ^ metadata ].
	self signalFailure.
	^ GRPCMetadata new
]

{ #category : 'accessing' }
GRPCHTTP2StreamingCall >> initialMetadataOfAnswer [
	"The headers of an answer that has nothing else are its trailers."

	^ stream isHeadersOnly
		  ifTrue: [ GRPCMetadata new ]
		  ifFalse: [ self response initialMetadata ]
]

{ #category : 'initialization' }
GRPCHTTP2StreamingCall >> initialize [

	super initialize.
	isCancelled := false
]

{ #category : 'testing' }
GRPCHTTP2StreamingCall >> isOver [
	"Whether nothing is left to receive. The lock is held."

	^ self hasMessage not and: [ self hasEnded ]
]

{ #category : 'receiving' }
GRPCHTTP2StreamingCall >> messageDecoder [

	^ GRPCMessageDecoder
		  encoding: (self response initialMetadata valueAt: 'grpc-encoding' ifAbsent: [ 'identity' ])
		  maximumSize: request maxDecompressedSize
]

{ #category : 'receiving' }
GRPCHTTP2StreamingCall >> receive [

	| frame |
	frame := stream waitUntil: [ self hasMessage or: [ self hasEnded ] ] do: [ self hasMessage ifTrue: [ assembler removeFrame ] ].
	frame ifNil: [
			self signalFailure.
			^ nil ].
	^ frame isCompressed
		  ifTrue: [ self decompress: frame ]
		  ifFalse: [ frame payload ]
]

{ #category : 'ending' }
GRPCHTTP2StreamingCall >> refuseMessagesWith: anError [
	"A message of the server is wrong, so those behind it have no use either. That also counts when the server has answered, for the client does not know the status yet. A failure that came before stays the one the client learns. The lock is held."

	stream dropMessages.
	assembler reset.
	(isCancelled or: [ failure isNotNil or: [ stream hasFailed ] ]) ifTrue: [ ^ self ].
	failure := anError.
	stream cancel
]

{ #category : 'accessing' }
GRPCHTTP2StreamingCall >> response [
	"What the server has said about the call until now. That does not change any more once it has ended its side."

	response ifNotNil: [ ^ response ].
	stream isRemoteEnded ifFalse: [ ^ stream newResponse ].
	^ response := stream newResponse
]

{ #category : 'sending' }
GRPCHTTP2StreamingCall >> send: aByteArray [

	(aByteArray isKindOf: ByteArray) ifFalse: [ GRPCProtocolError signal: 'gRPC messages must be ByteArrays' ].
	(stream sendMessage: (GRPCMessageFramer frameMessage: aByteArray compressed: request usesMessageCompression)) ifTrue: [ ^ true ].
	(connection lock critical: [ stream isClosed ]) ifFalse: [
		GRPCProtocolError signal: 'The client sends a message after it said that none follows' ].
	self signalFailure.
	^ false
]

{ #category : 'initialization' }
GRPCHTTP2StreamingCall >> setStream: aGRPCHTTP2ClientStream request: aGRPCRequest [

	stream := aGRPCHTTP2ClientStream.
	connection := stream connection.
	request := aGRPCRequest.
	assembler := GRPCMessageAssembler maximumSize: request maxResponseSize
]

{ #category : 'ending' }
GRPCHTTP2StreamingCall >> signalFailure [
	"A new error each time, so that each process that asks can handle its own."

	| error |
	isCancelled ifTrue: [ ^ self ].
	failure ifNotNil: [
			^ failure class new
				  messageText: failure messageText;
				  signal ].
	error := connection lock critical: [ stream hasFailed ifTrue: [ stream error ] ].
	error ifNotNil: [ error signal ]
]

{ #category : 'initialization' }
GRPCHTTP2StreamingCall >> startKeeperFor: aGRPCDeadline [
	"One process waits for the deadline, for the client may be busy with something else when it passes."

	aGRPCDeadline remainingMilliseconds ifNil: [ ^ self ].
	[ stream expireAtDeadline ] newProcess
		name: 'gRPC deadline of ' , request path;
		priority: (Processor activePriority + 1 min: Processor highIOPriority);
		resume
]

{ #category : 'accessing' }
GRPCHTTP2StreamingCall >> status [

	^ self whenOver: [
			  isCancelled
				  ifTrue: [ GRPCStatus code: 1 message: 'The client cancelled the call' details: nil ]
				  ifFalse: [ self response status ] ]
]

{ #category : 'accessing' }
GRPCHTTP2StreamingCall >> trailingMetadata [

	^ self whenOver: [
			  isCancelled
				  ifTrue: [ GRPCMetadata new ]
				  ifFalse: [ self response trailingMetadata ] ]
]

{ #category : 'accessing' }
GRPCHTTP2StreamingCall >> whenOver: aBlock [
	"Answers nil while the call goes on, and signals the error when it has no answer. Does not wait."

	(connection lock critical: [ self isOver ]) ifFalse: [ ^ nil ].
	self signalFailure.
	^ aBlock value
]
