"
I know where the system keeps the certificate authorities that it trusts.

	GRPCTLSSystemRoots file. ""'/etc/ssl/cert.pem' on macOS""

The environment variables SSL_CERT_FILE and SSL_CERT_DIR come first, as they do for OpenSSL and for Go. Without them, I take the first file that exists of those where the systems keep it. Windows has no such file, and GRPCWindowsCertificateStore reads its store.

I do not use the paths that are compiled into OpenSSL, for those in the library of the virtual machine exist only on the computer that built it.
"
Class {
	#name : 'GRPCTLSSystemRoots',
	#superclass : 'Object',
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'accessing' }
GRPCTLSSystemRoots class >> directory [
	"The path of a directory with a file for each authority, named as OpenSSL wants it. Answers nil when there is none."

	^ self environmentAt: 'SSL_CERT_DIR' ifAbsent: [ nil ]
]

{ #category : 'private' }
GRPCTLSSystemRoots class >> environmentAt: aString ifAbsent: aBlock [
	"An empty variable counts as absent."

	^ (OSEnvironment current at: aString ifAbsent: [ '' ]) ifEmpty: aBlock
]

{ #category : 'accessing' }
GRPCTLSSystemRoots class >> file [
	"The path of a PEM file with all the authorities. Answers nil when there is none."

	^ self
		  environmentAt: 'SSL_CERT_FILE'
		  ifAbsent: [ self knownFiles detect: [ :each | each asFileReference exists ] ifNone: [ nil ] ]
]

{ #category : 'private' }
GRPCTLSSystemRoots class >> knownFiles [
	"Of macOS, the BSDs and Alpine; Debian, Ubuntu and Arch; Fedora and Red Hat; openSUSE. Go looks at the same ones."

	^ #( '/etc/ssl/certs/ca-certificates.crt' '/etc/pki/tls/certs/ca-bundle.crt' '/etc/ssl/ca-bundle.pem' '/etc/pki/tls/cacert.pem'
	     '/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem' '/etc/ssl/cert.pem' )
]
