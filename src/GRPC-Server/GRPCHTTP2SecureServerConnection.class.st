"
I am a connection with TLS. The handshake runs first, in my process that reads, so it holds up nobody else. Until the client is checked it has no HTTP/2 of me, and no process that writes.

	connection := GRPCHTTP2SecureServerConnection server: aGRPCServer stream: (GRPCHTTP2SecureStream on: acceptedSocket context: aGRPCTLSServerContext host: '').
	connection start.
	connection clientCertificate ""a GRPCTLSCertificate, or nil""

The handshake and the first frames of the client have handshakeSeconds together.
"
Class {
	#name : 'GRPCHTTP2SecureServerConnection',
	#superclass : 'GRPCHTTP2ServerConnection',
	#instVars : [
		'secureStream',
		'clientCertificate',
		'remoteAddress'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'accessing' }
GRPCHTTP2SecureServerConnection >> clientCertificate [

	^ clientCertificate
]

{ #category : 'stopping' }
GRPCHTTP2SecureServerConnection >> drain [
	"During the handshake there is no call that could finish."

	secureStream isEstablished
		ifTrue: [ super drain ]
		ifFalse: [ self stopSoon ]
]

{ #category : 'private' }
GRPCHTTP2SecureServerConnection >> prepare [
	"A client that is refused has its alert already, and a second to read it. A socket that is closed with bytes still to read would take it away."

	[
		secureStream handshake.
		clientCertificate := secureStream session clientCertificate ]
		on: Error
		do: [ :error |
				secureStream sayEnd.
				server handleHandshakeError: error of: self.
				frames discardInputFor: 1000.
				^ false ].
	^ true
]

{ #category : 'printing' }
GRPCHTTP2SecureServerConnection >> printOn: aStream [

	super printOn: aStream.
	clientCertificate ifNotNil: [
			aStream
				space;
				print: clientCertificate ]
]

{ #category : 'accessing' }
GRPCHTTP2SecureServerConnection >> remoteAddress [
	"Of the client, as it was when I was accepted. nil when the client had gone by then"

	^ remoteAddress
]

{ #category : 'initialization' }
GRPCHTTP2SecureServerConnection >> setServer: aGRPCServer stream: aGRPCHTTP2SecureStream [

	super setServer: aGRPCServer stream: aGRPCHTTP2SecureStream.
	secureStream := aGRPCHTTP2SecureStream.
	remoteAddress := secureStream socket remoteAddress
]
