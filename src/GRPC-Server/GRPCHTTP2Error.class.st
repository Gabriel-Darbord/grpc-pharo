"
I am signalled when a client breaks a rule of HTTP/2. My code is the one that RFC 9113 names for it, and goes to the client. My two subclasses say what the error ends: one stream, or the whole connection.

	[ GRPCHTTP2ConnectionError signalCode: GRPCHTTP2ErrorCode protocolError message: 'The first frame is not SETTINGS' ]
		on: GRPCHTTP2ConnectionError
		do: [ :error | error code ]
"
Class {
	#name : 'GRPCHTTP2Error',
	#superclass : 'GRPCProtocolError',
	#instVars : [
		'code'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'accessing' }
GRPCHTTP2Error >> code [

	^ code
]

{ #category : 'accessing' }
GRPCHTTP2Error >> code: anInteger [

	code := anInteger
]
