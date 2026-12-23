"
I am the functions of libcrypto that the TLS stream needs: buffers in memory, what a certificate has to fulfil, and the text of an error.

	GRPCLibCrypto uniqueInstance verifyErrorText: 10. ""'certificate has expired'""

Each of my methods is one function of C, unless its comment says more. My callers hold OpenSSL with critical:. My names are those that OpenSSL 1.1 and 3 both have.
"
Class {
	#name : 'GRPCLibCrypto',
	#superclass : 'GRPCOpenSSLLibrary',
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'verifying' }
GRPCLibCrypto >> addCertificate: certificate toStore: store [

	^ self ffiCall: #( int X509_STORE_add_cert #( void * store , void * certificate ) )
]

{ #category : 'private' }
GRPCLibCrypto >> baseName [

	^ 'libcrypto'
]

{ #category : 'verifying' }
GRPCLibCrypto >> certificateFrom: pointerHolder size: size [
	"DER"

	^ self ffiCall: #( void * d2i_X509 #( NULL , void * pointerHolder , long size ) )
]

{ #category : 'errors' }
GRPCLibCrypto >> clearErrors [

	^ self ffiCall: #( void ERR_clear_error #( ) )
]

{ #category : 'errors' }
GRPCLibCrypto >> firstErrorText [
	"The oldest error is the cause of the others. Empties the list."

	| error reason |
	error := self nextError.
	error = 0 ifTrue: [ ^ 'OpenSSL gives no reason' ].
	self clearErrors.
	reason := self reasonOfError: error.
	^ reason isNull
		  ifTrue: [ self textOfUnnamedError: error ]
		  ifFalse: [ reason bytesFromCString utf8Decoded ]
]

{ #category : 'verifying' }
GRPCLibCrypto >> freeCertificate: certificate [

	^ self ffiCall: #( void X509_free #( void * certificate ) )
]

{ #category : 'input and output' }
GRPCLibCrypto >> memoryMethod [

	^ self ffiCall: #( void * BIO_s_mem #( ) )
]

{ #category : 'input and output' }
GRPCLibCrypto >> newBIO: method [

	^ self ffiCall: #( void * BIO_new #( void * method ) )
]

{ #category : 'input and output' }
GRPCLibCrypto >> newMemory [

	^ self newBIO: self memoryMethod
]

{ #category : 'errors' }
GRPCLibCrypto >> nextError [
	"The oldest. 0 when there is none"

	^ self ffiCall: #( ulong ERR_get_error #( ) )
]

{ #category : 'input and output' }
GRPCLibCrypto >> pendingCountOf: bio [

	^ self ffiCall: #( size_t BIO_ctrl_pending #( void * bio ) )
]

{ #category : 'input and output' }
GRPCLibCrypto >> read: bio into: buffer count: count [

	^ self ffiCall: #( int BIO_read #( void * bio , void * buffer , int count ) )
]

{ #category : 'errors' }
GRPCLibCrypto >> reasonOfError: error [
	"Can be null."

	^ self ffiCall: #( void * ERR_reason_error_string #( ulong error ) )
]

{ #category : 'verifying' }
GRPCLibCrypto >> setAddress: address verifyParameters: parameters [

	^ self ffiCall: #( int X509_VERIFY_PARAM_set1_ip_asc #( void * parameters , void * address ) )
]

{ #category : 'verifying' }
GRPCLibCrypto >> setFlags: flags verifyParameters: parameters [

	^ self ffiCall: #( int X509_VERIFY_PARAM_set_flags #( void * parameters , ulong flags ) )
]

{ #category : 'verifying' }
GRPCLibCrypto >> setHost: host size: size verifyParameters: parameters [

	^ self ffiCall: #( int X509_VERIFY_PARAM_set1_host #( void * parameters , void * host , size_t size ) )
]

{ #category : 'verifying' }
GRPCLibCrypto >> setHostFlags: flags verifyParameters: parameters [

	^ self ffiCall: #( void X509_VERIFY_PARAM_set_hostflags #( void * parameters , uint flags ) )
]

{ #category : 'errors' }
GRPCLibCrypto >> textOfUnnamedError: error [
	"OpenSSL 1.1 has no text for the alert with which a server refuses HTTP/2. OpenSSL 3 has this one. The reason is in the last bits, and an alert of the server counts from 1000."

	^ (error bitAnd: 16rFFF) = 1120
		  ifTrue: [ 'tlsv1 alert no application protocol' ]
		  ifFalse: [ 'error 0x{1} of OpenSSL' format: { error printStringHex } ]
]

{ #category : 'verifying' }
GRPCLibCrypto >> verifyErrorString: code [

	^ self ffiCall: #( void * X509_verify_cert_error_string #( long code ) )
]

{ #category : 'verifying' }
GRPCLibCrypto >> verifyErrorText: code [

	^ (self verifyErrorString: code) bytesFromCString utf8Decoded
]

{ #category : 'accessing' }
GRPCLibCrypto >> versionNumber [
	"0x30000000 for 3.0.0, 0x1010100F for 1.1.1"

	^ self ffiCall: #( ulong OpenSSL_version_num #( ) )
]

{ #category : 'input and output' }
GRPCLibCrypto >> write: bio from: buffer count: count [

	^ self ffiCall: #( int BIO_write #( void * bio , void * buffer , int count ) )
]
