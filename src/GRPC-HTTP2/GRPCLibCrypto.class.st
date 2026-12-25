"
I am the functions of libcrypto that the TLS stream needs: buffers in memory, certificates and keys as PEM, what a certificate has to fulfil and what it says, and the text of an error.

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

{ #category : 'input and output' }
GRPCLibCrypto >> bytesWrittenBy: aBlock [
	"The block writes on the BIO that it is given. Answers no bytes when OpenSSL has no memory left."

	| bio bytes |
	bio := self newMemory.
	bio isNull ifTrue: [ ^ #[  ] ].
	^ [
		  aBlock value: bio.
		  bytes := ByteArray new: (self pendingCountOf: bio).
		  bytes ifNotEmpty: [ self read: bio into: bytes count: bytes size ].
		  bytes ] ensure: [ self freeBIO: bio ]
]

{ #category : 'verifying' }
GRPCLibCrypto >> certificateFrom: pointerHolder size: size [
	"DER"

	^ self ffiCall: #( void * d2i_X509 #( NULL , void * pointerHolder , long size ) )
]

{ #category : 'reading PEM' }
GRPCLibCrypto >> certificatesFrom: aGRPCTLSPem do: aBlock [
	"The block gets the address of each certificate, and answers 1 when it could use it. I do the same when there is at least one, and all could be read and used. Otherwise the reason is in the list of errors."

	| bio count certificate |
	bio := aGRPCTLSPem newBIO.
	bio isNull ifTrue: [ ^ 0 ].
	count := 0.
	[
		[ (certificate := self readCertificateFrom: bio) isNull ] whileFalse: [
				| isUsed |
				isUsed := [ aBlock value: certificate ] ensure: [ self freeCertificate: certificate ].
				isUsed = 1 ifFalse: [ ^ 0 ].
				count := count + 1 ] ] ensure: [ self freeBIO: bio ].
	(count > 0 and: [ self hasReachedEndOfPem ]) ifFalse: [ ^ 0 ].
	self clearErrors.
	^ 1
]

{ #category : 'errors' }
GRPCLibCrypto >> clearErrors [

	^ self ffiCall: #( void ERR_clear_error #( ) )
]

{ #category : 'input and output' }
GRPCLibCrypto >> controlBIO: bio command: command number: number pointer: pointer [

	^ self ffiCall: #( long BIO_ctrl #( void * bio , int command , long number , void * pointer ) )
]

{ #category : 'input and output' }
GRPCLibCrypto >> dataOf: bio [
	"The address of what is in a memory, which stays in it. 3 is BIO_CTRL_INFO."

	| holder |
	holder := ByteArray new: 8.
	self
		controlBIO: bio
		command: 3
		number: 0
		pointer: holder.
	^ holder pointerAt: 1
]

{ #category : 'certificates' }
GRPCLibCrypto >> dataOfString: string [

	^ self ffiCall: #( void * ASN1_STRING_get0_data #( void * string ) )
]

{ #category : 'certificates' }
GRPCLibCrypto >> digestOf: certificate method: method into: buffer [
	"The buffer has room for the whole digest."

	^ self ffiCall: #( int X509_digest #( void * certificate , void * method , void * buffer , NULL ) )
]

{ #category : 'certificates' }
GRPCLibCrypto >> extension: type of: certificate [
	"The decoded value, or null when there is none, or not exactly one"

	^ self ffiCall: #( void * X509_get_ext_d2i #( void * certificate , int type , NULL , NULL ) )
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

{ #category : 'input and output' }
GRPCLibCrypto >> freeBIO: bio [

	^ self ffiCall: #( int BIO_free #( void * bio ) )
]

{ #category : 'verifying' }
GRPCLibCrypto >> freeCertificate: certificate [

	^ self ffiCall: #( void X509_free #( void * certificate ) )
]

{ #category : 'reading PEM' }
GRPCLibCrypto >> freeKey: key [

	^ self ffiCall: #( void EVP_PKEY_free #( void * key ) )
]

{ #category : 'certificates' }
GRPCLibCrypto >> freeNames: names [

	^ self ffiCall: #( void GENERAL_NAMES_free #( void * names ) )
]

{ #category : 'reading PEM' }
GRPCLibCrypto >> hasReachedEndOfPem [
	"Whether the last reading failed only because nothing more came. The reason is in the last bits, and 108 is PEM_R_NO_START_LINE."

	^ (self lastError bitAnd: 16rFFF) = 108
]

{ #category : 'errors' }
GRPCLibCrypto >> lastError [
	"The newest, which stays in the list"

	^ self ffiCall: #( ulong ERR_peek_last_error #( ) )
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
GRPCLibCrypto >> newFile: path mode: mode [
	"Null when the file cannot be opened"

	^ self ffiCall: #( void * BIO_new_file #( void * path , void * mode ) )
]

{ #category : 'input and output' }
GRPCLibCrypto >> newMemory [

	^ self newBIO: self memoryMethod
]

{ #category : 'input and output' }
GRPCLibCrypto >> newMemoryWith: aByteArray [
	"Holds a copy of the bytes. BIO_free overwrites it."

	| bio |
	bio := self newMemory.
	bio isNull ifFalse: [ self write: bio from: aByteArray count: aByteArray size ].
	^ bio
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

{ #category : 'reading PEM' }
GRPCLibCrypto >> readCertificateFrom: bio [
	"Null at the end, and when it is damaged"

	^ self ffiCall: #( void * PEM_read_bio_X509 #( void * bio , NULL , NULL , NULL ) )
]

{ #category : 'reading PEM' }
GRPCLibCrypto >> readKeyFrom: aGRPCTLSPem password: password [
	"Null when there is none. The password ends with a zero."

	| bio |
	bio := aGRPCTLSPem newBIO.
	bio isNull ifTrue: [ ^ bio ].
	^ [ self readKeyOf: bio password: password ] ensure: [ self freeBIO: bio ]
]

{ #category : 'reading PEM' }
GRPCLibCrypto >> readKeyOf: bio password: password [
	"Without a callback, OpenSSL takes the last argument for the password. When it is null too, it would ask on the terminal."

	^ self ffiCall: #( void * PEM_read_bio_PrivateKey #( void * bio , NULL , NULL , void * password ) )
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

{ #category : 'certificates' }
GRPCLibCrypto >> sha256 [

	^ self ffiCall: #( void * EVP_sha256 #( ) )
]

{ #category : 'certificates' }
GRPCLibCrypto >> sizeOfStack: stack [

	^ self ffiCall: #( int OPENSSL_sk_num #( void * stack ) )
]

{ #category : 'certificates' }
GRPCLibCrypto >> sizeOfString: string [

	^ self ffiCall: #( int ASN1_STRING_length #( void * string ) )
]

{ #category : 'certificates' }
GRPCLibCrypto >> stack: stack at: index [
	"The first index is 0."

	^ self ffiCall: #( void * OPENSSL_sk_value #( void * stack , int index ) )
]

{ #category : 'certificates' }
GRPCLibCrypto >> subjectOf: certificate [

	^ self ffiCall: #( void * X509_get_subject_name #( void * certificate ) )
]

{ #category : 'errors' }
GRPCLibCrypto >> textOfUnnamedError: error [
	"OpenSSL 1.1 has no text for the alert with which a server refuses HTTP/2. OpenSSL 3 has this one. The reason is in the last bits, and an alert of the server counts from 1000."

	^ (error bitAnd: 16rFFF) = 1120
		  ifTrue: [ 'tlsv1 alert no application protocol' ]
		  ifFalse: [ 'error 0x{1} of OpenSSL' format: { error printStringHex } ]
]

{ #category : 'verifying' }
GRPCLibCrypto >> trustEachGivenCertificate: parameters [
	"X509_V_FLAG_PARTIAL_CHAIN. A certificate that the user trusts is trusted, also when it is not an authority. Go does the same."

	^ self setFlags: 16r80000 verifyParameters: parameters
]

{ #category : 'certificates' }
GRPCLibCrypto >> valueOfName: name typeInto: typeHolder [

	^ self ffiCall: #( void * GENERAL_NAME_get0_value #( void * name , void * typeHolder ) )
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

{ #category : 'certificates' }
GRPCLibCrypto >> writeDerOf: certificate to: bio [

	^ self ffiCall: #( int i2d_X509_bio #( void * bio , void * certificate ) )
]

{ #category : 'certificates' }
GRPCLibCrypto >> writeName: name to: bio flags: flags [

	^ self ffiCall: #( int X509_NAME_print_ex #( void * bio , void * name , int 0 , ulong flags ) )
]
