"
I add what a test needs to make keys and certificates. See GRPCTLSTestCertificate, which is easier to use.

	key := GRPCTestLibCrypto uniqueInstance newKey
"
Class {
	#name : 'GRPCTestLibCrypto',
	#superclass : 'GRPCLibCrypto',
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'certificates' }
GRPCTestLibCrypto >> addCommonName: bytes size: size to: name [
	"0x1001 is MBSTRING_ASC."

	^ self
		  addField: 'CN'
		  type: 16r1001
		  bytes: bytes
		  size: size
		  to: name
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> addExtension: extension to: certificate [

	^ self ffiCall: #( int X509_add_ext #( void * certificate , void * extension , int -1 ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> addField: field type: type bytes: bytes size: size to: name [

	^ self ffiCall: #( int X509_NAME_add_entry_by_txt #( void * name , String field , int type , void * bytes , int size , int -1 , int 0 ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> endOf: certificate [

	^ self ffiCall: #( void * X509_getm_notAfter #( void * certificate ) )
]

{ #category : 'input and output' }
GRPCTestLibCrypto >> freeBIO: bio [

	^ self ffiCall: #( int BIO_free #( void * bio ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> freeExtension: extension [

	^ self ffiCall: #( void X509_EXTENSION_free #( void * extension ) )
]

{ #category : 'keys' }
GRPCTestLibCrypto >> freeKey: key [

	^ self ffiCall: #( void EVP_PKEY_free #( void * key ) )
]

{ #category : 'keys' }
GRPCTestLibCrypto >> freeKeyContext: context [

	^ self ffiCall: #( void EVP_PKEY_CTX_free #( void * context ) )
]

{ #category : 'keys' }
GRPCTestLibCrypto >> generateKey: context into: holder [

	^ self ffiCall: #( int EVP_PKEY_keygen #( void * context , void * holder ) )
]

{ #category : 'keys' }
GRPCTestLibCrypto >> keyCipher [

	^ self ffiCall: #( void * EVP_aes_256_cbc #( ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> newCertificate [

	^ self ffiCall: #( void * X509_new #( ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> newExtension: type value: value [

	^ self ffiCall: #( void * X509V3_EXT_conf_nid #( NULL , NULL , int type , String value ) )
]

{ #category : 'keys' }
GRPCTestLibCrypto >> newKey [
	"Ed25519, for it needs no parameters and takes no time."

	| context holder |
	context := self newKeyContext: 1087 engine: ExternalAddress null.
	self startKeyGeneration: context.
	holder := ByteArray new: 8.
	self generateKey: context into: holder.
	self freeKeyContext: context.
	^ holder pointerAt: 1
]

{ #category : 'keys' }
GRPCTestLibCrypto >> newKeyContext: type engine: engine [

	^ self ffiCall: #( void * EVP_PKEY_CTX_new_id #( int type , void * engine ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> serialNumberOf: certificate [

	^ self ffiCall: #( void * X509_get_serialNumber #( void * certificate ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> setIssuer: name certificate: certificate [

	^ self ffiCall: #( int X509_set_issuer_name #( void * certificate , void * name ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> setKey: key certificate: certificate [

	^ self ffiCall: #( int X509_set_pubkey #( void * certificate , void * key ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> setNumber: number to: value [

	^ self ffiCall: #( int ASN1_INTEGER_set #( void * number , long value ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> setTime: time secondsFromNow: seconds [

	^ self ffiCall: #( void * X509_gmtime_adj #( void * time , long seconds ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> setVersion: version certificate: certificate [

	^ self ffiCall: #( int X509_set_version #( void * certificate , long version ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> sign: certificate with: key [
	"This kind of key brings its own digest."

	^ self ffiCall: #( int X509_sign #( void * certificate , void * key , NULL ) )
]

{ #category : 'keys' }
GRPCTestLibCrypto >> startKeyGeneration: context [

	^ self ffiCall: #( int EVP_PKEY_keygen_init #( void * context ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> startOf: certificate [

	^ self ffiCall: #( void * X509_getm_notBefore #( void * certificate ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> subjectOf: certificate [

	^ self ffiCall: #( void * X509_get_subject_name #( void * certificate ) )
]

{ #category : 'certificates' }
GRPCTestLibCrypto >> writeCertificate: certificate to: bio [

	^ self ffiCall: #( int PEM_write_bio_X509 #( void * bio , void * certificate ) )
]

{ #category : 'keys' }
GRPCTestLibCrypto >> writeKey: key to: bio cipher: cipher password: password size: size [

	^ self ffiCall:
		  #( int PEM_write_bio_PrivateKey #( void * bio , void * key , void * cipher , void * password , int size , NULL , NULL ) )
]
