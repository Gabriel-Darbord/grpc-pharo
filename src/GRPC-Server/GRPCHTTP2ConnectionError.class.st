"
I end the connection: the two sides no longer agree on what was said (RFC 9113, 5.4.1). The server sends GOAWAY with my code, and closes.

	GRPCHTTP2ConnectionError signalCode: GRPCHTTP2ErrorCode frameSizeError message: 'A PING has eight bytes'
"
Class {
	#name : 'GRPCHTTP2ConnectionError',
	#superclass : 'GRPCHTTP2Error',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'signalling' }
GRPCHTTP2ConnectionError class >> signalCode: anInteger message: aString [

	^ self new
		  code: anInteger;
		  signal: aString
]
