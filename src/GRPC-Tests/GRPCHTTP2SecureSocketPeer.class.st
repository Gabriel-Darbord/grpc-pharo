"
I am the other end of a connection with TLS. My server brings my certificate, and the settings of a client that trusts me.

	peer := GRPCHTTP2SecureSocketPeer new.
	connection := peer connect.
	peer waitForClient; close

With useStreamFactory, my clients open their connections with a block of their own.
"
Class {
	#name : 'GRPCHTTP2SecureSocketPeer',
	#superclass : 'GRPCHTTP2SocketPeer',
	#instVars : [
		'server',
		'streamFactory'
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

	^ server newStreamOn: socket
]

{ #category : 'accessing' }
GRPCHTTP2SecureSocketPeer >> transport [

	^ super transport
		  tlsSettings: server clientSettings;
		  streamFactory: streamFactory;
		  yourself
]

{ #category : 'initialization' }
GRPCHTTP2SecureSocketPeer >> useStreamFactory [

	streamFactory := [ :endpoint |
		                 (GRPCHTTP2SecureStream on: GRPCHTTP2Socket newTCP settings: server clientSettings host: endpoint host)
			                 timeout: 5;
			                 connectTo: NetNameResolver loopBackAddress port: endpoint port;
			                 connect;
			                 yourself ]
]
