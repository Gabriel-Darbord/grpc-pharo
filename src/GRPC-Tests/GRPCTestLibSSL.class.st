"
I make OpenSSL play the server where my superclass plays the client. So the classes that use OpenSSL can serve as the other side in a test.

	context := GRPCTestLibSSL uniqueInstance newContext
"
Class {
	#name : 'GRPCTestLibSSL',
	#superclass : 'GRPCLibSSL',
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'context' }
GRPCTestLibSSL >> clientMethod [
	"I play the server."

	^ self ffiCall: #( void * TLS_server_method #( ) )
]

{ #category : 'connection' }
GRPCTestLibSSL >> connect: ssl [

	^ self ffiCall: #( int SSL_accept #( void * ssl ) )
]

{ #category : 'connection' }
GRPCTestLibSSL >> serverNameOf: ssl type: type [
	"What the client told. Can be null."

	^ self ffiCall: #( void * SSL_get_servername #( void * ssl , int type ) )
]

{ #category : 'context' }
GRPCTestLibSSL >> setProtocolCallback: callback argument: argument context: context [
	"The callback chooses one of the protocols that the client offers (ALPN)."

	^ self ffiCall: #( void SSL_CTX_set_alpn_select_cb #( void * context , FFICallback callback , void * argument ) )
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
