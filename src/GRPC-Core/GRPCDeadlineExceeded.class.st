"
I signal that a call took longer than the timeoutNanos of its request. The connection that ran it is closed.

The server can find out first that the deadline has passed. The call then answers a response with the status DEADLINE_EXCEEDED, and I am not signalled.

	[ channel executeUnaryRequest: request ]
		on: GRPCDeadlineExceeded
		do: [ :error | error messageText ]
"
Class {
	#name : 'GRPCDeadlineExceeded',
	#superclass : 'GRPCTransportError',
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}
