"
I am the functions of libssl that the TLS stream needs: a context, a connection with its two buffers, the handshake, and reading and writing.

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

{ #category : 'private' }
GRPCLibSSL >> baseName [

	^ 'libssl'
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
GRPCLibSSL >> newContext [

	^ self newContext: self clientMethod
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

{ #category : 'context - certificate' }
GRPCLibSSL >> setPasswordData: data context: context [
	"What the default callback of OpenSSL answers when a key asks for its password. Without it, OpenSSL asks on the terminal."

	^ self ffiCall: #( void SSL_CTX_set_default_passwd_cb_userdata #( void * context , void * data ) )
]

{ #category : 'connection' }
GRPCLibSSL >> setProtocols: protocols size: size connection: ssl [
	"Answers 0 when it succeeds, as no other function here does."

	^ self ffiCall: #( int SSL_set_alpn_protos #( void * ssl , void * protocols , uint size ) )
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
GRPCLibSSL >> useCertificateChainFile: file context: context [

	^ self ffiCall: #( int SSL_CTX_use_certificate_chain_file #( void * context , void * file ) )
]

{ #category : 'context - certificate' }
GRPCLibSSL >> usePrivateKeyFile: file type: type context: context [

	^ self ffiCall: #( int SSL_CTX_use_PrivateKey_file #( void * context , void * file , int type ) )
]

{ #category : 'connection' }
GRPCLibSSL >> verifyParametersOfConnection: ssl [

	^ self ffiCall: #( void * SSL_get0_param #( void * ssl ) )
]

{ #category : 'connection' }
GRPCLibSSL >> verifyResultOfConnection: ssl [

	^ self ffiCall: #( long SSL_get_verify_result #( void * ssl ) )
]

{ #category : 'connection' }
GRPCLibSSL >> write: ssl from: buffer count: count [

	^ self ffiCall: #( int SSL_write #( void * ssl , void * buffer , int count ) )
]
