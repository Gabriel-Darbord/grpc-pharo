"
I am one call that stays open, in which the client and the server send messages whenever they have one. A channel opens me, and closes me when the block ends in any way:

	request := GRPCRequest service: 'grpc.health.v1.Health' method: 'Watch'.
	channel openStream: request during: [ :call |
		call
			send: watchedServiceBytes;
			endSending.
		call messagesDo: [ :bytes | Transcript show: bytes printString; cr ].
		call status isOk ifFalse: [ Transcript show: call status message; cr ] ]

All four kinds of method go through me. The service says how many messages each side sends.

- send: waits until the message is written, so a server that reads slowly slows the client down. endSending says that no message follows, and the server can go on.
- receive waits for the next message and answers its bytes, or nil when there is none left. What the client does not take, the server cannot send without end.
- One process can receive while another one sends.
- status, initialMetadata and trailingMetadata keep apart what the server says before, after and about its messages.
- cancel ends me at once. A process that waits in receive or send: goes on.

I end once. A status that is not OK is an answer, and not an error. When the call has no answer, because the connection failed or the deadline passed, receive and send: signal the error, after the messages that came before it.

I know nothing about the network. Subclasses do.
"
Class {
	#name : 'GRPCStreamingCall',
	#superclass : 'Object',
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'ending' }
GRPCStreamingCall >> cancel [
	"Ends the call unless it has ended. Returns once nothing of it is left running. What was not received is dropped, and the status is CANCELLED."

	self subclassResponsibility
]

{ #category : 'sending' }
GRPCStreamingCall >> endSending [
	"Says that no message follows. Does not wait. The server can still send."

	self subclassResponsibility
]

{ #category : 'accessing' }
GRPCStreamingCall >> initialMetadata [
	"What the server sent before its first message. Waits for it. A server that only gave a status sent nothing before it."

	self subclassResponsibility
]

{ #category : 'receiving' }
GRPCStreamingCall >> messagesDo: aBlock [
	"Takes each message as soon as it is there, until the server has no more."

	[
		| message |
		message := self receive.
		message ifNil: [ ^ self ].
		aBlock value: message ] repeat
]

{ #category : 'receiving' }
GRPCStreamingCall >> receive [
	"Waits for the next message. Answers its bytes, or nil when the call has ended and all messages are taken."

	self subclassResponsibility
]

{ #category : 'sending' }
GRPCStreamingCall >> send: aByteArray [
	"Waits until the message is written. Answers false when the call ended before that. Receive what is left, and the status then says why."

	self subclassResponsibility
]

{ #category : 'accessing' }
GRPCStreamingCall >> status [
	"How the call ended. Answers nil while it is open, and while a message is still to receive."

	self subclassResponsibility
]

{ #category : 'accessing' }
GRPCStreamingCall >> trailingMetadata [
	"What the server sent after its last message. It is there when the status is, and nil before."

	self subclassResponsibility
]
