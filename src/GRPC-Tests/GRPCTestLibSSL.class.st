"
I add the functions of libssl that only a test needs.

	GRPCTestLibSSL uniqueInstance versionOf: ssl
"
Class {
	#name : 'GRPCTestLibSSL',
	#superclass : 'GRPCLibSSL',
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'connection' }
GRPCTestLibSSL >> serverNameOf: ssl type: type [
	"What the client told. Can be null."

	^ self ffiCall: #( void * SSL_get_servername #( void * ssl , int type ) )
]

{ #category : 'connection' }
GRPCTestLibSSL >> shakeHands: ssl [
	"Sends a change of the keys that is under way."

	^ self ffiCall: #( int SSL_do_handshake #( void * ssl ) )
]

{ #category : 'connection' }
GRPCTestLibSSL >> updateKeys: ssl type: type [
	"With type 1, the other side must change its keys too."

	^ self ffiCall: #( int SSL_key_update #( void * ssl , int type ) )
]

{ #category : 'connection' }
GRPCTestLibSSL >> versionOf: ssl [

	^ self ffiCall: #( int SSL_version #( void * ssl ) )
]
