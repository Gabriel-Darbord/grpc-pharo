"
I write what the cases of a runner gave, as Markdown.

	(GRPCInteropReport on: runner)
		variables: OSPlatform current environment;
		writeTo: 'REPORT.md' asFileReference

Two runs of the same code against the same server give the same file, because I leave out times and ports.
"
Class {
	#name : 'GRPCInteropReport',
	#superclass : 'Object',
	#instVars : [
		'runner',
		'stream',
		'variables'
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
GRPCInteropReport >> happenedIn: aCase [

	^ aCase isPassed
		  ifTrue: [ 'As expected' ]
		  ifFalse: [ '<br>or: ' join: aCase happenedTexts ]
]

{ #category : 'private' }
GRPCInteropReport >> referenceResultOf: aCase [
	"What the Go client of the same version got"

	^ aCase referenceName ifNil: [ 'no such call' ] ifNotNil: [ :name | variables at: 'INTEROP_REFERENCE_' , name ]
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

	| cases missing |
	cases := runner allCases.
	self
		writeParagraph: '# grpc-pharo against the Go interoperability server';
		writeParagraph: 'Written by `interop/run.sh`. Run it again instead of editing this file.';
		writeList: {
				('Library: the directory `src` with the Git tree `{1}`' format: { (variables at: 'INTEROP_TREE') }).
				('Server: `google.golang.org/grpc/interop/server` {1}, without TLS' format: { (variables at: 'INTEROP_GRPC_GO') }).
				('Image: {1}' format: { (variables at: 'INTEROP_PHARO') }).
				('Each case: {1} calls, one after the other, each stopped after {2} seconds. A case ends at its first call that hangs.'
					 format: {
							 runner callsPerCase.
							 runner timeLimit asSeconds }) }.
	stream lf.
	self writeParagraph:
		('**{1} of {2} cases pass.** A case passes when all its calls give what is expected, and none sends more DATA than the server had allowed by then.'
			 format: {
					 (cases count: [ :each | each isPassed ]).
					 cases size }).
	missing := runner missingCaseNames.
	missing ifNotEmpty: [ self writeParagraph: ('**Not run: {1}.**' format: { (', ' join: missing) }) ]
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

	stream := aStream.
	self
		writeIntroduction;
		writeStandardCases;
		writeStreamCases;
		writeHealth;
		writeUploads;
		writeDownloads;
		writeSharedCases;
		writeHeaderCases;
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
		writeList:
			#( 'The cases with compression, such as `server_compressed_streaming`: this server does not support it. The tests of the library cover it.'
			   'The cases for credentials and load balancers, and TLS.' )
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
