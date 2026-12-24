"
I write what the cases of two runners gave, as Markdown, and what run.sh found out without them. The first runner called the Go server, the second one the Pharo server.

	(GRPCInteropReport on: goRunner)
		pharoRunner: pharoRunner;
		variables: OSPlatform current environment;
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
		'pharoRunner'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropReport class >> on: aGRPCInteropRunner [

	^ self new
		  setRunner: aGRPCInteropRunner;
		  yourself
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
GRPCInteropReport >> happenedIn: aCase [

	^ aCase isPassed
		  ifTrue: [ 'As expected' ]
		  ifFalse: [ '<br>or: ' join: aCase happenedTexts ]
]

{ #category : 'accessing' }
GRPCInteropReport >> pharoRunner: aGRPCInteropRunner [
	"The cases against the server of this library"

	pharoRunner := aGRPCInteropRunner
]

{ #category : 'private' }
GRPCInteropReport >> referenceResultOf: aCase [
	"What the Go client of the same version got"

	^ aCase referenceName ifNil: [ 'no such call' ] ifNotNil: [ :name | self resultOf: name withServer: 'REFERENCE' ]
]

{ #category : 'private' }
GRPCInteropReport >> resultOf: aString withServer: serverString [
	"What run.sh noted: the names of its variables end with the case"

	^ variables at: ('INTEROP_{1}_{2}' format: {
				   serverString.
				   aString })
]

{ #category : 'initialization' }
GRPCInteropReport >> setRunner: aGRPCInteropRunner [

	runner := aGRPCInteropRunner
]

{ #category : 'private' }
GRPCInteropReport >> uploadSizeOf: aCase [

	| size |
	size := aCase envelopedRequestSize asStringWithCommas.
	^ aCase isInOneWrite
		  ifTrue: [ size , ', in one write' ]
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
GRPCInteropReport >> writeClientPartOn: aStream [

	stream := aStream.
	self
		writeIntroduction;
		writeStandardCases;
		writeStreamCases;
		writeHealth;
		writeUploads;
		writeDownloads;
		writeSharedCases;
		writeHeaderCases
]

{ #category : 'private' }
GRPCInteropReport >> writeCountOf: aRunner titled: aString [

	| cases |
	cases := aRunner allCases.
	self writeParagraph: ('**{1}**' format: { (aString format: {
					  (cases count: [ :each | each isPassed ]).
					  cases size }) }).
	aRunner missingCaseNames ifNotEmpty: [ :names | self writeParagraph: ('**Not run: {1}.**' format: { (', ' join: names) }) ]
]

{ #category : 'writing' }
GRPCInteropReport >> writeDownloads [

	self
		writeParagraph: '## Download size';
		writeParagraph: 'A request of a few bytes that asks for a body of the size given.';
		writeTableOf: #( 'Enveloped' 'Message' 'Body' 'Expected' 'Happened' 'Result' ) aligned: '|---:|---:|---:|---|---|---|'.
	runner downloadCases do: [ :each |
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
GRPCInteropReport >> writeGoClientCount [

	| names |
	names := self goClientCaseNames.
	self writeParagraph: ('**The Go client passes {1} of {2} cases against the Pharo server.**' format: {
				 (names count: [ :each | (self resultOf: each withServer: 'GO_CLIENT') = 'pass' ]).
				 names size })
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
		writeParagraph: '## Health service';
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
				('Go: `google.golang.org/grpc/interop/server` and `client` {1}, without TLS' format: { (variables at: 'INTEROP_GRPC_GO') }).
				('Image: {1}. The Pharo client and the Pharo server each run in one of their own.' format: { (variables at: 'INTEROP_IMAGE') }).
				('Each case of the Pharo client: {1} calls, one after the other, each stopped after {2} seconds. A case ends at its first call that hangs.'
					 format: {
							 runner callsPerCase.
							 runner timeLimit asSeconds }) }.
	stream lf.
	self
		writeCountOf: runner titled: 'The Pharo client passes {1} of {2} cases against the Go server.';
		writeCountOf: pharoRunner titled: 'It passes {1} of {2} cases against the Pharo server.';
		writeGoClientCount;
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

{ #category : 'writing' }
GRPCInteropReport >> writeOn: aStream [

	self
		writeClientPartOn: aStream;
		writeServerPartOn: aStream;
		writeUncovered
]

{ #category : 'private' }
GRPCInteropReport >> writeParagraph: aString [

	self writeLine: aString.
	stream lf
]

{ #category : 'private' }
GRPCInteropReport >> writeRow: cells [

	self writeLine: ('| {1} |' format: { (' | ' join: cells) })
]

{ #category : 'writing' }
GRPCInteropReport >> writeServerLoad [

	self
		writeParagraph: '## The Pharo server under load';
		writeParagraph:
			('`interop/health/load` makes calls one at a time, then {1} at once on 1 connection and on 20, for up to {2} each. Then it opens {3} connections and cuts each at a random moment, while other calls go on. It compares every answer with what it sent, and asks the server what is left at the end.'
				 format: {
						 (variables at: 'INTEROP_LOAD_CALLS').
						 (variables at: 'INTEROP_LOAD_FOR').
						 (variables at: 'INTEROP_LOAD_CUTS') });
		writeParagraph: ('Result: {1}' format: { (variables at: 'INTEROP_LOAD') })
]

{ #category : 'writing' }
GRPCInteropReport >> writeServerPartOn: aStream [

	stream := aStream.
	self
		writeServerWithGoClient;
		writeServerWithPharoClient;
		writeServerProtocol;
		writeServerLoad
]

{ #category : 'writing' }
GRPCInteropReport >> writeServerProtocol [

	self
		writeParagraph: '## The Pharo server and h2spec';
		writeParagraph:
			('[h2spec](https://github.com/summerwind/h2spec) {1} sends what RFC 7540 and RFC 7541 allow and forbid, and looks at the answer. It runs with `--strict`, which adds what the RFC only recommends.'
				 format: { (variables at: 'INTEROP_H2SPEC_VERSION') });
		writeTableOf: #( 'Part' 'Result' ) aligned: '|---|---|'.
	#( 'generic' 'http2' 'hpack' ) do: [ :each |
			self writeRow: {
					each.
					(self resultOf: each withServer: 'H2SPEC') } ].
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeServerWithGoClient [

	self
		writeParagraph: '## The Pharo server and the Go client';
		writeParagraph:
			'The Go client runs each case once, against each of the two servers. The Pharo server is `GRPCInteropServer`. The soak cases repeat a large call, `channel_soak` with a new connection each time.';
		writeTableOf: #( 'Case' 'Pharo server' 'Go server' ) aligned: '|---|---|---|'.
	self goClientCaseNames do: [ :each |
			self writeRow: {
					each.
					(self resultOf: each withServer: 'GO_CLIENT').
					(self resultOf: each withServer: 'REFERENCE') } ].
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeServerWithPharoClient [

	| groups |
	self
		writeParagraph: '## The Pharo server and the Pharo client';
		writeParagraph: 'The cases of the sections above, against the Pharo server in another image.';
		writeTableOf: #( 'Cases' 'Passed' 'Result' ) aligned: '|---|---:|---|'.
	groups := {
		          ('Standard cases, unary' -> pharoRunner standardCases).
		          ('Standard cases, streaming' -> pharoRunner streamCases).
		          ('Health service' -> { pharoRunner health watchCase }).
		          ('Upload size' -> pharoRunner uploadCases).
		          ('Download size' -> pharoRunner downloadCases).
		          ('Calls that share a connection' -> (pharoRunner sharedCases , pharoRunner sharedStreamCases)) }.
	groups do: [ :each |
			| passed |
			passed := each value count: [ :aCase | aCase isPassed ].
			self writeRow: {
					each key.
					('{1} of {2}' format: {
							 passed.
							 each value size }).
					(self verdict: passed = each value size) } ].
	stream lf.
	(pharoRunner allCases reject: [ :each | each isPassed ]) ifNotEmpty: [ :failed | self writeTableOfCases: failed ]
]

{ #category : 'writing' }
GRPCInteropReport >> writeSharedCases [

	self
		writeParagraph: '## Calls that share a connection';
		writeParagraph:
			'In the other cases each call has a connection of its own. Here all calls of a case use the same one, so they also share its windows and its header tables. Each stream is followed by a unary call.';
		writeTableOfCases: runner sharedCases , runner sharedStreamCases
]

{ #category : 'writing' }
GRPCInteropReport >> writeStandardCases [

	self
		writeParagraph: '## Standard cases, unary';
		writeParagraph:
			('Those of the [interoperability test descriptions](https://github.com/grpc/grpc/blob/{1}/doc/interop-test-descriptions.md).'
				 format: { self descriptionsCommit });
		writeParagraph:
			'The last column is the Go client of the same version against the same server, run once for each case before the client of this library. In its `custom_metadata` it sends and asks for one byte, instead of the sizes of the description. The second `custom_metadata` here does the same.';
		writeTableOfStandard: runner standardCases
]

{ #category : 'writing' }
GRPCInteropReport >> writeStreamCases [

	self
		writeParagraph: '## Standard cases, streaming';
		writeParagraph:
			'Of `custom_metadata` and `status_code_and_message`, this is the half that uses `FullDuplexCall`; the Go client runs both halves as one case. The last case is not in the descriptions: it waits for a message when its deadline passes, while the one before it is often still connecting.';
		writeTableOfStandard: runner streamCases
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
GRPCInteropReport >> writeTableOfStandard: cases [

	self writeTableOf: #( 'Case' 'Expected' 'Happened' 'Result' 'Go client' ) aligned: '|---|---|---|---|---|'.
	cases do: [ :each |
			self writeRow: {
					each name.
					each expectedText.
					(self happenedIn: each).
					(self verdictOf: each).
					(self referenceResultOf: each) } ].
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeTo: aFileReference [

	aFileReference ensureDelete.
	aFileReference writeStreamDo: [ :file | self writeOn: file ]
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
			   '`max_concurrent_streams_connection_scaling`: it is about a client that opens more connections, and the Go client does not have it.' );
		writeLine:
			'- The cases that the descriptions only plan, such as `long_lived_channel` and `concurrent_large_unary`: no client has them.'
]

{ #category : 'writing' }
GRPCInteropReport >> writeUploads [

	self
		writeParagraph: '## Upload size';
		writeParagraph:
			'A request with a body of the size given, whose answer is empty. "Past the window" is the most bytes that were sent beyond what the server had allowed. "In one write" gives TCP the same bytes in fewer pieces.';
		writeTableOf: #( 'Enveloped' 'Message' 'Body' 'Past the window' 'Expected' 'Happened' 'Result' )
		aligned: '|---:|---:|---:|---:|---|---|---|'.
	runner uploadCases do: [ :each |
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
