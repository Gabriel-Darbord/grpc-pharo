"
I am signalled when a response holds more than the maxResponseSize of its request, or than the limit that a compressed message always has. The same request would fail again, so do not send it a second time.

	request maxResponseSize: 4 * 1024 * 1024.
	[ channel executeUnaryRequest: request ]
		on: GRPCMessageTooLarge
		do: [ :error | error messageText ]
"
Class {
	#name : 'GRPCMessageTooLarge',
	#superclass : 'GRPCProtocolError',
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}
