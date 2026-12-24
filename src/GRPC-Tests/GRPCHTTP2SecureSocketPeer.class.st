"
I am the other end of a connection with TLS. My server brings my certificate, and the settings of a client that trusts me.

	peer := GRPCHTTP2SecureSocketPeer new.
	connection := peer connect.
	peer waitForClient; close
"
Class {
	#name : 'GRPCHTTP2SecureSocketPeer',
	#superclass : 'GRPCHTTP2SocketPeer',
	#instVars : [
		'server'
	],
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'connecting' }
GRPCHTTP2SecureSocketPeer >> close [

	[ super close ] ensure: [ server close ]
]

{ #category : 'connecting' }
GRPCHTTP2SecureSocketPeer >> endpoint [

	^ GRPCEndpoint scheme: 'https' host: '127.0.0.1' port: listener localPort
]

{ #category : 'private' }
GRPCHTTP2SecureSocketPeer >> newListener [

	server := GRPCTLSTestServer new.
	^ server listener
]

{ #category : 'private' }
GRPCHTTP2SecureSocketPeer >> newStream [
	"Runs the handshake too."

	| new |
	new := GRPCHTTP2SecureStream on: socket context: server context host: ''.
	new
		timeout: 5;
		connect.
	^ new
]

{ #category : 'accessing' }
GRPCHTTP2SecureSocketPeer >> transport [

	^ super transport
		  tlsSettings: server clientSettings;
		  yourself
]
