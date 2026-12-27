"
I write what the cases of four runners gave, as Markdown, and what run.sh found out without them. Two runners called the Go server, without TLS and over TLS, and two the Pharo server.

	(GRPCInteropReport on: goRunner secure: secureRunner)
		pharoRunner: pharoRunner secure: pharoSecureRunner;
		variables: OSEnvironment current;
		writeTo: 'REPORT.md' asFileReference

Two runs of the same code against the same servers give the same file, because I leave out times and ports.
"
Class {
	#name : 'GRPCInteropReport',
	#superclass : 'Object',
	#instVars : [
		'runner',
		'stream',
		'variables',
		'secureRunner',
		'pharoRunner',
		'pharoSecureRunner'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropReport class >> on: aGRPCInteropRunner secure: aGRPCInteropSecureRunner [

	^ self new
		  setRunner: aGRPCInteropRunner secure: aGRPCInteropSecureRunner;
		  yourself
]

{ #category : 'private' }
GRPCInteropReport >> callers [
	"What interop/tls found, as dictionaries, see callerCase in its clients.go"

	^ (variables at: 'INTEROP_CALLERS') asFileReference readStreamDo: [ :file | STONJSON fromStream: file ]
]

{ #category : 'private' }
GRPCInteropReport >> casesByGroupOf: aRunner [

	^ {
		  ('Standard cases, unary' -> aRunner standardCases).
		  ('Standard cases, streaming' -> aRunner streamCases).
		  ('Health service' -> { aRunner health watchCase }).
		  ('Upload size' -> aRunner uploadCases).
		  ('Download size' -> aRunner downloadCases).
		  ('Calls that share a connection' -> (aRunner sharedCases , aRunner sharedStreamCases)) }
]

{ #category : 'private' }
GRPCInteropReport >> countIn: aRunner [

	| cases |
	cases := aRunner allCases.
	^ '{1} of {2}' format: {
			  (cases count: [ :each | each isPassed ]).
			  cases size }
]

{ #category : 'constants' }
GRPCInteropReport >> descriptionsCommit [
	"The version of the descriptions that the expected values come from"

	^ '50d122b438922ee55e7a2fc54655a05ba33ef293'
]

{ #category : 'private' }
GRPCInteropReport >> goClientCaseNames [

	^ (variables at: 'INTEROP_GO_CLIENT_CASES') substrings
]

{ #category : 'private' }
GRPCInteropReport >> goClientCountWithServer: aString [

	| names |
	names := self goClientCaseNames.
	^ '{1} of {2}' format: {
			  (names count: [ :each | (self resultOf: each withServer: aString) = 'pass' ]).
			  names size }
]

{ #category : 'private' }
GRPCInteropReport >> handshakeIn: aGRPCInteropHandshakeCase [
	"Why it is refused, when that is right"

	| refusals |
	refusals := aGRPCInteropHandshakeCase refusalTexts.
	^ (aGRPCInteropHandshakeCase isPassed and: [ refusals isNotEmpty ])
		  ifTrue: [ '<br>or: ' join: refusals ]
		  ifFalse: [ self happenedIn: aGRPCInteropHandshakeCase ]
]

{ #category : 'private' }
GRPCInteropReport >> happenedIn: aCase [

	^ aCase isPassed
		  ifTrue: [ 'As expected' ]
		  ifFalse: [ '<br>or: ' join: aCase happenedTexts ]
]

{ #category : 'private' }
GRPCInteropReport >> openSSLVersion [
	"The one that the library found on this computer. Each of its numbers has its own bits, and the last one moved in OpenSSL 3."

	| number major |
	number := H2OpenSSLLibrary critical: [ H2LibCrypto uniqueInstance versionNumber ].
	major := number >> 28.
	^ '{1}.{2}.{3}' format: {
			  major.
			  (number >> 20 bitAnd: 255).
			  (number >> (major < 3
					    ifTrue: [ 12 ]
					    ifFalse: [ 4 ]) bitAnd: 255) }
]

{ #category : 'accessing' }
GRPCInteropReport >> pharoRunner: aGRPCInteropRunner secure: anotherGRPCInteropRunner [
	"The cases against the server of this library, without TLS and over TLS"

	pharoRunner := aGRPCInteropRunner.
	pharoSecureRunner := anotherGRPCInteropRunner
]

{ #category : 'private' }
GRPCInteropReport >> referenceResultOf: aCase in: aRunner [
	"What the Go client of the same version got"

	^ aCase referenceName ifNil: [ 'no such call' ] ifNotNil: [ :name | variables at: (aRunner referenceVariableOf: name) ]
]

{ #category : 'private' }
GRPCInteropReport >> resultOf: aString withServer: serverString [
	"What run.sh noted: the names of its variables end with the case"

	^ variables at: ('INTEROP_{1}_{2}' format: {
				   serverString.
				   aString })
]

{ #category : 'initialization' }
GRPCInteropReport >> setRunner: aGRPCInteropRunner secure: aGRPCInteropSecureRunner [

	runner := aGRPCInteropRunner.
	secureRunner := aGRPCInteropSecureRunner
]

{ #category : 'private' }
GRPCInteropReport >> uploadSizeOf: aCase [

	| size |
	size := aCase envelopedRequestSize asStringWithCommas.
	^ aCase isOverStreams
		  ifTrue: [ size , ', over a stream' ]
		  ifFalse: [ size ]
]

{ #category : 'accessing' }
GRPCInteropReport >> variables: aDictionary [
	"The environment variables of run.sh, which hold what it knows and the image does not"

	variables := aDictionary
]

{ #category : 'private' }
GRPCInteropReport >> verdict: aBoolean [

	^ aBoolean
		  ifTrue: [ 'pass' ]
		  ifFalse: [ '**FAIL**' ]
]

{ #category : 'private' }
GRPCInteropReport >> verdictOf: aCase [

	^ self verdict: aCase isPassed
]

{ #category : 'writing' }
GRPCInteropReport >> writeCounts [

	self
		writeParagraph:
			('**The Pharo client passes {1} cases against the Go server without TLS, and {2} over TLS. It passes {3} against the Pharo server without TLS, and {4} over TLS.**'
				 format: {
						 (self countIn: runner).
						 (self countIn: secureRunner).
						 (self countIn: pharoRunner).
						 (self countIn: pharoSecureRunner) });
		writeParagraph: ('**The Go client passes {1} cases against the Pharo server without TLS, and {2} over TLS.**' format: {
						 (self goClientCountWithServer: 'GO_CLIENT').
						 (self goClientCountWithServer: 'GO_CLIENT_TLS') });
		writeMissingCasesOf: runner titled: 'the Go server without TLS';
		writeMissingCasesOf: secureRunner titled: 'the Go server over TLS';
		writeMissingCasesOf: pharoRunner titled: 'the Pharo server without TLS';
		writeMissingCasesOf: pharoSecureRunner titled: 'the Pharo server over TLS'
]

{ #category : 'writing' }
GRPCInteropReport >> writeDownloadsOf: aRunner [

	self
		writeParagraph: '### Download size';
		writeParagraph: 'A request of a few bytes that asks for a body of the size given.';
		writeTableOf: #( 'Enveloped' 'Message' 'Body' 'Expected' 'Happened' 'Result' ) aligned: '|---:|---:|---:|---|---|---|'.
	aRunner downloadCases do: [ :each |
		| messageSize |
		messageSize := GRPCInteropMessage sizeOfMessageWithBodySize: each responseBodySize.
		self writeRow: {
			(messageSize + GRPCInteropMessage envelopeSize) asStringWithCommas.
			messageSize asStringWithCommas.
			each responseBodySize asStringWithCommas.
			each expectedText.
			(self happenedIn: each).
			(self verdictOf: each) } ].
	stream lf
]

{ #category : 'private' }
GRPCInteropReport >> writeGroupsOf: aRunner titled: aString [

	(self casesByGroupOf: aRunner) do: [ :each |
			| passed |
			passed := each value count: [ :aCase | aCase isPassed ].
			self writeRow: {
					aString.
					each key.
					('{1} of {2}' format: {
							 passed.
							 each value size }).
					(self verdict: passed = each value size) } ]
]

{ #category : 'writing' }
GRPCInteropReport >> writeHandshakes [

	self
		writeParagraph: '### Certificates and handshakes';
		writeParagraph:
			('Servers that `interop/tls` runs with the TLS of Go, each with a certificate made for the run. A server that has to be refused stands beside one that differs in this point only, and passes. "Refused" also means that the client has sent no headers of a call, and that the server has read no byte. Each case is run {1} times.'
				 format: { secureRunner callsPerHandshake });
		writeTableOf: #( 'Case' 'Expected' 'Happened' 'Result' 'Go client' ) aligned: '|---|---|---|---|---|'.
	secureRunner handshakeCases do: [ :each |
			self writeRow: {
					each name.
					each expectedText.
					(self handshakeIn: each).
					(self verdictOf: each).
					each goClientText } ].
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeHeaderCases [

	| cases |
	cases := runner headerCases.
	self
		writeParagraph: '## Header blocks';
		writeParagraph:
			('The [HPACK test cases](https://github.com/http2jp/hpack-test-case) at `{1}`: the same headers, written by several encoders, and decoded by this library. The library also encodes those of `raw-data`, and decodes the result.'
				 format: { (variables at: 'INTEROP_HPACK_COMMIT') });
		writeTableOf: #( 'Encoder' 'Blocks decoded' 'Result' ) aligned: '|---|---:|---|'.
	cases counts keysAndValuesDo: [ :name :count |
		self writeRow: {
			name.
			count asStringWithCommas.
			(self verdict: (cases hasPassedEncoder: name)) } ].
	stream lf.
	cases failures ifNotEmpty: [ :failures |
		self writeList: failures.
		stream lf ]
]

{ #category : 'writing' }
GRPCInteropReport >> writeHealth [

	self
		writeParagraph: '### Health service';
		writeParagraph:
			'The health service of the same version of grpc-go, which `interop/health` runs. Each call watches a name the server does not know yet. The harness changes its status once the client has seen the one before, then the client cancels the watch and the server tells why the watch ended.';
		writeTableOfCases: { runner health watchCase }
]

{ #category : 'writing' }
GRPCInteropReport >> writeIntroduction [

	self
		writeParagraph: '# grpc-pharo and grpc-go';
		writeParagraph: 'Written by `interop/run.sh`. Run it again instead of editing this file.';
		writeList: {
				('Library: the directory `src` with the Git tree `{1}`' format: { (variables at: 'INTEROP_TREE') }).
				('Go: `google.golang.org/grpc/interop/server` and `client` {1}' format: { (variables at: 'INTEROP_GRPC_GO') }).
				('Image: {1}. The Pharo client and the Pharo server each run in one of their own.' format: { (variables at: 'INTEROP_IMAGE') }).
				('OpenSSL: {1}' format: { self openSSLVersion }).
				('Each case of the Pharo client: {1} calls, one after the other, each stopped after {2} seconds, unless its section says otherwise. A case ends at its first call that hangs.'
					 format: {
							 runner callsPerCase.
							 runner timeLimit asSeconds }) }.
	stream lf.
	self
		writeCounts;
		writeParagraph:
			'A case of the Pharo client passes when all its calls give what is expected, and none sends more DATA than the server had allowed by then. The sections before "The Pharo server" are about this client and the Go server.'
]

{ #category : 'private' }
GRPCInteropReport >> writeLine: aString [

	stream
		nextPutAll: aString;
		lf
]

{ #category : 'private' }
GRPCInteropReport >> writeList: items [

	items do: [ :each | self writeLine: ('- {1}' format: { each }) ]
]

{ #category : 'private' }
GRPCInteropReport >> writeMissingCasesOf: aRunner titled: aString [

	aRunner missingCaseNames ifNotEmpty: [ :names |
			self writeParagraph: ('**Not run against {1}: {2}.**' format: {
						 aString.
						 (', ' join: names) }) ]
]

{ #category : 'writing' }
GRPCInteropReport >> writeOn: aStream [

	stream := aStream.
	self
		writeIntroduction;
		writeParagraph: '## Without TLS';
		writeServerCasesOf: runner;
		writeHealth;
		writeParagraph: '## Over TLS';
		writeParagraph:
			'The same server and the same cases, with `-use_tls`. The server has the test certificate of grpc-go for `foo.test.google.fr`, and refuses a client that does not offer `h2`. Both clients check the certificate against the test authority of grpc-go.';
		writeServerCasesOf: secureRunner;
		writeHandshakes;
		writeTransfers;
		writeHeaderCases;
		writePharoServerOn: aStream;
		writeUncovered
]

{ #category : 'private' }
GRPCInteropReport >> writeParagraph: aString [

	self writeLine: aString.
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writePharoServerOn: aStream [

	stream := aStream.
	self
		writeParagraph: '## The Pharo server';
		writeParagraph:
			'It is `GRPCInteropServer`. It has one port without TLS, and three over TLS with a certificate that `interop/tls` makes for the run. The three differ in what they want of a client: one asks for no certificate, one asks for one, and one requires one. Where a table says only "over TLS", it is the first of them.';
		writeServerWithGoClient;
		writeServerWithPharoClient;
		writeServerCallers;
		writeServerProtocol;
		writeServerLoad
]

{ #category : 'private' }
GRPCInteropReport >> writeRow: cells [

	self writeLine: ('| {1} |' format: { (' | ' join: cells) })
]

{ #category : 'writing' }
GRPCInteropReport >> writeServerCallers [

	self
		writeParagraph: '### Certificates and handshakes';
		writeParagraph:
			'Clients that `interop/tls` runs, with certificates made for the run. All are clients of grpc-go, but for the ones whose name starts with "TLS": those speak only the TLS of Go, because grpc-go always offers `h2`. A client that has to be refused stands beside one that differs in this point only, and passes. One that passes also asks the server who called, and compares the subject, the names and the fingerprint with its certificate.';
		writeTableOf: #( 'Certificate of the client' 'Client' 'Expected' 'The client got' 'The server says' 'Result' )
		aligned: '|---|---|---|---|---|---|'.
	self callers do: [ :each |
			self writeRow: {
					(each at: 'server').
					(each at: 'name').
					(each at: 'expected').
					(each at: 'client').
					(each at: 'says').
					(self verdict: (each at: 'passed')) } ].
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeServerCasesOf: aRunner [

	self
		writeStandardCasesOf: aRunner;
		writeStreamCasesOf: aRunner;
		writeUploadsOf: aRunner;
		writeDownloadsOf: aRunner;
		writeSharedCasesOf: aRunner
]

{ #category : 'writing' }
GRPCInteropReport >> writeServerLoad [

	self
		writeParagraph: '### Under load';
		writeParagraph:
			('`interop/load` makes calls one at a time, then {1} at once on 1 connection and on 20, for up to {2} each. Then it opens {3} connections and cuts each at a random moment, while other calls go on. Over TLS, half of them are cut during the handshake. Others then send one byte and wait, or send random bytes instead of a handshake or in the middle of a call. It compares every answer with what it sent, and asks the server what is left at the end. The last line is a run in which the server gets a new certificate every {4}, for {5}: the connections that are open go on calling, and each new certificate has to be seen by new connections.'
				 format: {
						 (variables at: 'INTEROP_LOAD_CALLS').
						 (variables at: 'INTEROP_LOAD_FOR').
						 (variables at: 'INTEROP_LOAD_CUTS').
						 (variables at: 'INTEROP_RENEW_EVERY').
						 (variables at: 'INTEROP_RENEW_FOR') });
		writeList: {
				('Without TLS: {1}' format: { (variables at: 'INTEROP_LOAD') }).
				('Over TLS: {1}' format: { (variables at: 'INTEROP_LOAD_TLS') }).
				('With new certificates: {1}' format: { (variables at: 'INTEROP_RENEWALS') }) }.
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeServerProtocol [

	self
		writeParagraph: '### With h2spec';
		writeParagraph:
			('[h2spec](https://github.com/summerwind/h2spec) {1} sends what RFC 7540 and RFC 7541 allow and forbid, and looks at the answer. It runs with `--strict`, which adds what the RFC only recommends.'
				 format: { (variables at: 'INTEROP_H2SPEC_VERSION') });
		writeTableOf: #( 'Part' 'Without TLS' 'Over TLS' ) aligned: '|---|---|---|'.
	#( 'generic' 'http2' 'hpack' ) do: [ :each |
			self writeRow: {
					each.
					(self resultOf: each withServer: 'H2SPEC').
					(self resultOf: each withServer: 'H2SPEC_TLS') } ].
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeServerWithGoClient [

	self
		writeParagraph: '### With the Go client';
		writeParagraph:
			'The Go client runs each case once, against each of the servers. The soak cases repeat a large call, `channel_soak` with a new connection each time.';
		writeTableOf: #( 'Case' 'Pharo server' 'Pharo server over TLS' 'Go server' 'Go server over TLS' )
		aligned: '|---|---|---|---|---|'.
	self goClientCaseNames do: [ :each |
			self writeRow: { each }
				, (#( 'GO_CLIENT' 'GO_CLIENT_TLS' 'REFERENCE' 'TLS_REFERENCE' ) collect: [ :server | self resultOf: each withServer: server ]) ].
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeServerWithPharoClient [

	self
		writeParagraph: '### With the Pharo client';
		writeParagraph: 'The cases of "Without TLS", against the Pharo server in another image.';
		writeTableOf: #( 'Server' 'Cases' 'Passed' 'Result' ) aligned: '|---|---|---:|---|'.
	self
		writeGroupsOf: pharoRunner titled: 'without TLS';
		writeGroupsOf: pharoSecureRunner titled: 'over TLS'.
	stream lf.
	(pharoRunner allCases , pharoSecureRunner allCases reject: [ :each | each isPassed ]) ifNotEmpty: [ :failed |
		self writeTableOfCases: failed ]
]

{ #category : 'writing' }
GRPCInteropReport >> writeSharedCasesOf: aRunner [

	self
		writeParagraph: '### Calls that share a connection';
		writeParagraph:
			'In the other cases each call has a connection of its own. Here all calls of a case use the same one, so they also share its windows and its header tables. Each stream is followed by a unary call.';
		writeTableOfCases: aRunner sharedCases , aRunner sharedStreamCases
]

{ #category : 'writing' }
GRPCInteropReport >> writeStandardCasesOf: aRunner [

	self
		writeParagraph: '### Standard cases, unary';
		writeParagraph:
			('Those of the [interoperability test descriptions](https://github.com/grpc/grpc/blob/{1}/doc/interop-test-descriptions.md).'
				 format: { self descriptionsCommit });
		writeParagraph:
			'The last column is the Go client of the same version against the same server, run once for each case before the client of this library. In its `custom_metadata` it sends and asks for one byte, instead of the sizes of the description. The second `custom_metadata` here does the same.';
		writeTableOfStandard: aRunner standardCases of: aRunner
]

{ #category : 'writing' }
GRPCInteropReport >> writeStreamCasesOf: aRunner [

	self
		writeParagraph: '### Standard cases, streaming';
		writeParagraph:
			'Of `custom_metadata` and `status_code_and_message`, this is the half that uses `FullDuplexCall`; the Go client runs both halves as one case. The last case is not in the descriptions: it waits for a message when its deadline passes, while the one before it is often still connecting.';
		writeTableOfStandard: aRunner streamCases of: aRunner
]

{ #category : 'private' }
GRPCInteropReport >> writeTableOf: titles aligned: aString [

	self
		writeRow: titles;
		writeLine: aString
]

{ #category : 'private' }
GRPCInteropReport >> writeTableOfCases: cases [

	self writeTableOf: #( 'Case' 'Expected' 'Happened' 'Result' ) aligned: '|---|---|---|---|'.
	cases do: [ :each |
			self writeRow: {
					each name.
					each expectedText.
					(self happenedIn: each).
					(self verdictOf: each) } ].
	stream lf
]

{ #category : 'private' }
GRPCInteropReport >> writeTableOfStandard: cases of: aRunner [

	self writeTableOf: #( 'Case' 'Expected' 'Happened' 'Result' 'Go client' ) aligned: '|---|---|---|---|---|'.
	cases do: [ :each |
			self writeRow: {
					each name.
					each expectedText.
					(self happenedIn: each).
					(self verdictOf: each).
					(self referenceResultOf: each in: aRunner) } ].
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeTo: aFileReference [

	aFileReference ensureDelete.
	aFileReference writeStreamDo: [ :file | self writeOn: file ]
]

{ #category : 'writing' }
GRPCInteropReport >> writeTransfers [

	self
		writeParagraph: '### Pieces and many connections';
		writeList: {
				('{1}: {2} calls through a peer that passes on at most 1 byte at a time in the first call, 2 in the second, and so on. Each sends large messages while the server sends them back. {3}, {4}.'
					 format: {
							 secureRunner piecesCase name.
							 secureRunner pieceSizes.
							 (self happenedIn: secureRunner piecesCase).
							 (self verdictOf: secureRunner piecesCase) }).
				('{1}: {2} connections, one after the other. Afterwards {3}. {4}, {5}.' format: {
							 secureRunner manyConnections name.
							 secureRunner connectionCount asStringWithCommas.
							 secureRunner manyConnections expectedText.
							 (self happenedIn: secureRunner manyConnections).
							 (self verdictOf: secureRunner manyConnections) }) }.
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeUncovered [

	self
		writeParagraph: '## Not covered';
		writeParagraph: 'These cases of the descriptions do not run, neither against the Go server nor against the Pharo server:';
		writeList:
			#( '`client_compressed_unary`, `server_compressed_unary`, `client_compressed_streaming`, `server_compressed_streaming`: the Go client does not have them, and the Go server does not support them. The tests of the library cover compression on both sides.'
			   '`cacheable_unary`: it needs a proxy that caches, and the Go client does not have it.'
			   '`compute_engine_creds`, `jwt_token_creds`, `oauth2_auth_token`, `per_rpc_creds`, `google_default_credentials`, `compute_engine_channel_credentials`: they need TLS and an account.'
			   '`orca_per_rpc`, `orca_oob`: they are about the reports that a load balancer reads.'
			   '`max_concurrent_streams_connection_scaling`: it is about a client that opens more connections, and the Go client does not have it.'
			   'The cases that the descriptions only plan, such as `long_lived_channel` and `concurrent_large_unary`: no client has them.' )
]

{ #category : 'writing' }
GRPCInteropReport >> writeUploadsOf: aRunner [

	self
		writeParagraph: '### Upload size';
		writeParagraph:
			'A request with a body of the size given, whose answer is empty. "Past the window" is the most bytes that were sent beyond what the server had allowed. "Over a stream" opens the connection as a block of `streamFactory:` does.';
		writeTableOf: #( 'Enveloped' 'Message' 'Body' 'Past the window' 'Expected' 'Happened' 'Result' )
		aligned: '|---:|---:|---:|---:|---|---|---|'.
	aRunner uploadCases do: [ :each |
		self writeRow: {
			(self uploadSizeOf: each).
			each requestSize asStringWithCommas.
			(GRPCInteropMessage bodySizeForEnvelopedSize: each envelopedRequestSize) asStringWithCommas.
			each recorder bytesBeyondWindow asStringWithCommas.
			each expectedText.
			(self happenedIn: each).
			(self verdictOf: each) } ].
	stream lf
]
