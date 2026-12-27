"
I am a server with TLS on this machine, for one test. I bring an authority of my own, and a certificate for localhost and 127.0.0.1.

	server := GRPCTLSTestServer new.
	stream := server connectWith: server clientSettings host: 'localhost'.
	server stream nextPutAll: #[ 1 2 3 ]; flush.
	stream next: 3.
	server close

The handshake runs in a process of my own, because the client waits for me meanwhile. When it fails, failure has the error, and stream is nil.
"
Class {
	#name : 'GRPCTLSTestServer',
	#superclass : 'Object',
	#instVars : [
		'directory',
		'authority',
		'certificate',
		'context',
		'listener',
		'process',
		'ending',
		'stream',
		'failure'
	],
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'connecting' }
GRPCTLSTestServer >> accept [
	"Runs the handshake with the next client, in the background."

	stream ifNotNil: [ self closeStream ].
	stream := failure := nil.
	ending := Semaphore new.
	process := [
		           [ self runHandshakeOn: (listener waitForAcceptFor: 5) ]
			           on: Error
			           do: [ :error | failure := error freeze ].
		           ending signal ] forkAt: Processor activePriority + 1
]

{ #category : 'configuring' }
GRPCTLSTestServer >> answerProtocol: aSymbol [
	"#none says nothing about the protocol, and #refused ends the handshake."

	self useSettings: self newSettings answering: aSymbol
]

{ #category : 'accessing' }
GRPCTLSTestServer >> authority [

	^ authority
]

{ #category : 'accessing' }
GRPCTLSTestServer >> certificate [

	^ certificate
]

{ #category : 'accessing' }
GRPCTLSTestServer >> clientSettings [
	"For a client that trusts my authority"

	^ GRPCTLSSettings new
		  certificateAuthoritiesFile: authority file;
		  yourself
]

{ #category : 'initialization' }
GRPCTLSTestServer >> close [

	process ifNotNil: [ process terminate ].
	stream ifNotNil: [ self closeStream ].
	listener destroy.
	directory deleteAll
]

{ #category : 'private' }
GRPCTLSTestServer >> closeStream [

	[ stream close ]
		on: NetworkError
		do: [ :error | error return ]
]

{ #category : 'connecting' }
GRPCTLSTestServer >> connectWith: aGRPCTLSSettings host: aString [
	"Answers the stream of a client, when both sides have finished the handshake."

	| client |
	self accept.
	client := GRPCHTTP2SecureStream on: GRPCHTTP2Socket newTCP settings: aGRPCTLSSettings host: aString.
	client timeout: 5.
	client socket connectTo: NetNameResolver loopBackAddress port: self port waitForConnectionFor: 5.
	[ client connect ] ensure: [ self waitForHandshake ].
	^ client
]

{ #category : 'connecting' }
GRPCTLSTestServer >> cut [
	"Leaves without saying so. closeAndDestroy would wait on Windows until the client leaves too."

	stream socket close
]

{ #category : 'accessing' }
GRPCTLSTestServer >> directory [

	^ directory
]

{ #category : 'initialization' }
GRPCTLSTestServer >> initialize [

	super initialize.
	directory := FileLocator temp asFileReference / ('grpc-pharo-' , UUID new asString).
	directory ensureCreateDirectory.
	authority := H2TestCertificate authorityIn: directory.
	certificate := authority issueFor: 'DNS:localhost,IP:127.0.0.1'.
	self useSettings: self newSettings answering: #chosen.
	listener := GRPCHTTP2TestListener newOnLoopback
]

{ #category : 'accessing' }
GRPCTLSTestServer >> listener [

	^ listener
]

{ #category : 'private' }
GRPCTLSTestServer >> newSettings [

	^ H2ServerTLSSettings new
		  certificateFile: certificate file keyFile: certificate keyFile;
		  yourself
]

{ #category : 'connecting' }
GRPCTLSTestServer >> newStreamOn: aSocket [
	"Runs the handshake too."

	| new |
	new := GRPCHTTP2SecureStream on: aSocket session: context newSession.
	new
		timeout: 5;
		connect.
	^ new
]

{ #category : 'accessing' }
GRPCTLSTestServer >> port [

	^ listener localPort
]

{ #category : 'configuring' }
GRPCTLSTestServer >> requireClientCertificate [
	"A client then needs a certificate of my authority."

	self
		useSettings: (self newSettings
				 requireClientCertificatesOf: authority file;
				 yourself)
		answering: #chosen
]

{ #category : 'private' }
GRPCTLSTestServer >> runHandshakeOn: aSocket [

	stream := self newStreamOn: aSocket
]

{ #category : 'accessing' }
GRPCTLSTestServer >> session [

	^ stream session
]

{ #category : 'accessing' }
GRPCTLSTestServer >> stream [
	"To the last client. nil when the handshake failed"

	^ stream
]

{ #category : 'private' }
GRPCTLSTestServer >> useSettings: anH2ServerTLSSettings answering: aSymbol [

	context := H2TestTLSContext settings: anH2ServerTLSSettings answering: aSymbol newestVersion: 16r0304
]

{ #category : 'connecting' }
GRPCTLSTestServer >> waitForHandshake [

	(ending waitTimeoutSeconds: 5) ifTrue: [ TestResult failure signal: 'The handshake of the server does not end' ]
]
