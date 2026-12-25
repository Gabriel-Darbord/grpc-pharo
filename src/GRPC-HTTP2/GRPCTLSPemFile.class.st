"
I am a PEM file, which can be replaced by a new one at any time.

	(GRPCTLSPem file: 'server.pem') stamp
"
Class {
	#name : 'GRPCTLSPemFile',
	#superclass : 'GRPCTLSPem',
	#instVars : [
		'file'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'reading' }
GRPCTLSPemFile >> newBIO [

	^ self crypto newFile: file fullName utf8Encoded , #[ 0 ] mode: 'rb' asByteArray , #[ 0 ]
]

{ #category : 'testing' }
GRPCTLSPemFile >> obstacle [
	"OpenSSL 3 gives no text when a file is missing."

	^ file exists ifFalse: [ 'the file does not exist' ]
]

{ #category : 'accessing' }
GRPCTLSPemFile >> origin [

	^ file fullName
]

{ #category : 'initialization' }
GRPCTLSPemFile >> setFile: aFileReference [

	file := aFileReference
]

{ #category : 'accessing' }
GRPCTLSPemFile >> stamp [

	^ file exists ifTrue: [
			  {
				  file fullName.
				  file size.
				  file modificationTime.
				  file inode } ]
]
