"
I am the functions of libssl that the TLS stream needs: a context, a connection with its two buffers, the handshake of a client and of a server, and reading and writing.

	GRPCLibSSL uniqueInstance clientMethod

Each of my methods is one function of C, and answers what the function answers. My callers hold OpenSSL with critical:. My names are those that OpenSSL 1.1 and 3 both have.
"
Class {
	#name : 'GRPCLibSSL',
	#superclass : 'GRPCOpenSSLLibrary',
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'connection' }
GRPCLibSSL >> accept: ssl [
	"The server side of connect:. It can call the callback of the context, so read the comment of GRPCTLSServerSession first."

	^ self ffiCall: #( int SSL_accept #( void * ssl ) )
]

{ #category : 'context - verifying' }
GRPCLibSSL >> addClientAuthority: certificate context: context [
	"Only its name, which the server tells its clients, so that they know which certificate to show"

	^ self ffiCall: #( int SSL_CTX_add_client_CA #( void * context , void * certificate ) )
]

{ #category : 'private' }
GRPCLibSSL >> baseName [

	^ 'libssl'
]

{ #category : 'connection' }
GRPCLibSSL >> certificateOfSession: session [
	"The one of the other side, or null. It belongs to the session."

	^ self ffiCall: #( void * SSL_SESSION_get0_peer #( void * session ) )
]

{ #category : 'context - verifying' }
GRPCLibSSL >> certificateStoreOfContext: context [

	^ self ffiCall: #( void * SSL_CTX_get_cert_store #( void * context ) )
]

{ #category : 'context - certificate' }
GRPCLibSSL >> checkPrivateKeyOfContext: context [

	^ self ffiCall: #( int SSL_CTX_check_private_key #( void * context ) )
]

{ #category : 'context' }
GRPCLibSSL >> clientMethod [

	^ self ffiCall: #( void * TLS_client_method #( ) )
]

{ #category : 'connection' }
GRPCLibSSL >> connect: ssl [

	^ self ffiCall: #( int SSL_connect #( void * ssl ) )
]

{ #category : 'connection' }
GRPCLibSSL >> controlConnection: ssl command: command number: number pointer: pointer [

	^ self ffiCall: #( long SSL_ctrl #( void * ssl , int command , long number , void * pointer ) )
]

{ #category : 'context' }
GRPCLibSSL >> controlContext: context command: command number: number pointer: pointer [

	^ self ffiCall: #( long SSL_CTX_ctrl #( void * context , int command , long number , void * pointer ) )
]

{ #category : 'connection' }
GRPCLibSSL >> errorOfConnection: ssl result: result [

	^ self ffiCall: #( int SSL_get_error #( void * ssl , int result ) )
]

{ #category : 'connection' }
GRPCLibSSL >> freeConnection: ssl [
	"Also frees its two BIO."

	^ self ffiCall: #( void SSL_free #( void * ssl ) )
]

{ #category : 'context' }
GRPCLibSSL >> freeContext: context [

	^ self ffiCall: #( void SSL_CTX_free #( void * context ) )
]

{ #category : 'context - verifying' }
GRPCLibSSL >> loadAuthoritiesFile: file directory: directory context: context [

	^ self ffiCall: #( int SSL_CTX_load_verify_locations #( void * context , void * file , void * directory ) )
]

{ #category : 'connection' }
GRPCLibSSL >> newConnection: context [

	^ self ffiCall: #( void * SSL_new #( void * context ) )
]

{ #category : 'context' }
GRPCLibSSL >> newContext: method [

	^ self ffiCall: #( void * SSL_CTX_new #( void * method ) )
]

{ #category : 'connection' }
GRPCLibSSL >> read: ssl into: buffer count: count [

	^ self ffiCall: #( int SSL_read #( void * ssl , void * buffer , int count ) )
]

{ #category : 'connection' }
GRPCLibSSL >> selectedProtocolInto: pointerHolder size: sizeHolder connection: ssl [

	^ self ffiCall: #( void SSL_get0_alpn_selected #( void * ssl , void * pointerHolder , void * sizeHolder ) )
]

{ #category : 'context' }
GRPCLibSSL >> serverMethod [

	^ self ffiCall: #( void * TLS_server_method #( ) )
]

{ #category : 'connection' }
GRPCLibSSL >> sessionOf: ssl [

	^ self ffiCall: #( void * SSL_get_session #( void * ssl ) )
]

{ #category : 'context' }
GRPCLibSSL >> setCipherList: ciphers context: context [

	^ self ffiCall: #( int SSL_CTX_set_cipher_list #( void * context , void * ciphers ) )
]

{ #category : 'context - verifying' }
GRPCLibSSL >> setDefaultVerifyPathsOfContext: context [

	^ self ffiCall: #( int SSL_CTX_set_default_verify_paths #( void * context ) )
]

{ #category : 'connection' }
GRPCLibSSL >> setInput: input output: output connection: ssl [

	^ self ffiCall: #( void SSL_set_bio #( void * ssl , void * input , void * output ) )
]

{ #category : 'context' }
GRPCLibSSL >> setOptions: options context: context [

	^ self ffiCall: #( uint64 SSL_CTX_set_options #( void * context , uint64 options ) )
]

{ #category : 'context' }
GRPCLibSSL >> setProtocolCallback: callback argument: argument context: context [
	"The callback chooses one of the protocols that the client offers (ALPN)."

	^ self ffiCall: #( void SSL_CTX_set_alpn_select_cb #( void * context , FFICallback callback , void * argument ) )
]

{ #category : 'connection' }
GRPCLibSSL >> setProtocols: protocols size: size connection: ssl [
	"Answers 0 when it succeeds, as no other function here does."

	^ self ffiCall: #( int SSL_set_alpn_protos #( void * ssl , void * protocols , uint size ) )
]

{ #category : 'context' }
GRPCLibSSL >> setSecurityLevel: level context: context [

	^ self ffiCall: #( void SSL_CTX_set_security_level #( void * context , int level ) )
]

{ #category : 'context' }
GRPCLibSSL >> setTicketCount: count context: context [
	"How many tickets a server sends after a handshake of TLS 1.3"

	^ self ffiCall: #( int SSL_CTX_set_num_tickets #( void * context , size_t count ) )
]

{ #category : 'context - verifying' }
GRPCLibSSL >> setVerifyMode: mode callback: callback context: context [

	^ self ffiCall: #( void SSL_CTX_set_verify #( void * context , int mode , void * callback ) )
]

{ #category : 'connection' }
GRPCLibSSL >> shutdown: ssl [

	^ self ffiCall: #( int SSL_shutdown #( void * ssl ) )
]

{ #category : 'context - certificate' }
GRPCLibSSL >> useCertificate: certificate context: context [

	^ self ffiCall: #( int SSL_CTX_use_certificate #( void * context , void * certificate ) )
]

{ #category : 'context - certificate' }
GRPCLibSSL >> useKey: key context: context [

	^ self ffiCall: #( int SSL_CTX_use_PrivateKey #( void * context , void * key ) )
]

{ #category : 'connection' }
GRPCLibSSL >> verifyParametersOfConnection: ssl [

	^ self ffiCall: #( void * SSL_get0_param #( void * ssl ) )
]

{ #category : 'context - verifying' }
GRPCLibSSL >> verifyParametersOfContext: context [

	^ self ffiCall: #( void * SSL_CTX_get0_param #( void * context ) )
]

{ #category : 'connection' }
GRPCLibSSL >> verifyResultOfConnection: ssl [

	^ self ffiCall: #( long SSL_get_verify_result #( void * ssl ) )
]

{ #category : 'connection' }
GRPCLibSSL >> write: ssl from: buffer count: count [

	^ self ffiCall: #( int SSL_write #( void * ssl , void * buffer , int count ) )
]
