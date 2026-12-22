"
I am signalled when a call has no response because the connection failed: it was refused, closed, reset, or too slow. My message says what happened.

	[ channel executeUnaryRequest: request ]
		on: GRPCTransportError
		do: [ :error | Transcript show: error messageText; cr ]

An error status that the server answers is not an error here, see GRPCResponse>>#status. The server may have done its work even so.
"
Class {
	#name : 'GRPCTransportError',
	#superclass : 'Error',
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}
