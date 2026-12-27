"
I carry the bytes of a client's connection over TCP.

	GRPCHTTP2SocketTransport on: aConnectedSocket

A GRPCChannel opens a connection for each call. If the socket of a finished call stayed open for a moment, the sockets of many calls would pile up. Each socket has three semaphores in a table of the virtual machine, and when that table is full, the image collects all its garbage to find free places. So once a call is over, I destroy the socket at once: nobody needs what the server still sends.

When the server has to hear about an error, I still read for a short time, for otherwise the system can throw away the last bytes that were sent.
"
Class {
	#name : 'GRPCHTTP2SocketTransport',
	#superclass : 'H2SocketTransport',
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'closing' }
GRPCHTTP2SocketTransport >> close [
	"After an error, which the server has to hear"

	self closeWithin: self class shortLingerMilliseconds
]

{ #category : 'closing' }
GRPCHTTP2SocketTransport >> closeSoon [
	"After the last call"

	self destroy
]
