"
I write what the cases of a runner gave, as Markdown. Two runs of the same code against the same server give the same file: times and ports are left out.
"
Class {
	#name : 'GRPCInteropReport',
	#superclass : 'Object',
	#instVars : [
		'runner',
		'environment',
		'stream'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'formatting' }
GRPCInteropReport class >> integer: anInteger [
	"With a comma between thousands"

	^ anInteger asStringWithCommas
]

{ #category : 'instance creation' }
GRPCInteropReport class >> on: aGRPCInteropRunner [

	^ self new setRunner: aGRPCInteropRunner
]

{ #category : 'accessing' }
GRPCInteropReport >> environment: aDictionary [
	"What run.sh knows and the image does not"

	environment := aDictionary
]

{ #category : 'writing' }
GRPCInteropReport >> happenedIn: aCase [

	^ aCase isPassed
		  ifTrue: [ 'As expected' ]
		  ifFalse: [ '<br>or: ' join: aCase happenedTexts ]
]

{ #category : 'private' }
GRPCInteropReport >> integer: anInteger [

	^ self class integer: anInteger
]

{ #category : 'private' }
GRPCInteropReport >> referenceResultOf: aCase [
	"What the Go client of the same version got"

	^ aCase referenceName
		  ifNil: [ 'no such call' ]
		  ifNotNil: [ :name | environment at: 'INTEROP_REFERENCE_' , name ]
]

{ #category : 'initialization' }
GRPCInteropReport >> setRunner: aGRPCInteropRunner [

	runner := aGRPCInteropRunner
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

	stream << '## Download size'; lf; lf.
	stream << 'A request of a few bytes that asks for a body of the size given.'; lf; lf.
	stream << '| Enveloped | Message | Body | Expected | Happened | Result |'; lf.
	stream << '|---:|---:|---:|---|---|---|'; lf.
	runner downloadCases do: [ :each |
		| messageSize |
		messageSize := GRPCInteropMessage sizeOfMessageWithBodySize: each responseBodySize.
		self writeRow: {
				(self integer: messageSize + GRPCInteropMessage envelopeSize).
				(self integer: messageSize).
				(self integer: each responseBodySize).
				each expectedText.
				(self happenedIn: each).
				(self verdictOf: each) } ].
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeHeaderCases [

	| cases |
	cases := runner headerCases.
	stream << '## Header blocks'; lf; lf.
	stream << 'The [HPACK test cases](https://github.com/http2jp/hpack-test-case) at `' << (environment at: 'INTEROP_HPACK_COMMIT')
	<< '`: the same headers, written by several encoders, and decoded by this library. The library also encodes those of `raw-data`, and decodes the result.'; lf; lf.
	stream << '| Encoder | Blocks decoded | Result |'; lf.
	stream << '|---|---:|---|'; lf.
	cases counts keysAndValuesDo: [ :name :count |
		self writeRow: {
				name.
				(self integer: count).
				(self verdict: (cases failures noneSatisfy: [ :each | each beginsWith: name , '/' ])) } ].
	stream lf.
	cases failures ifEmpty: [ ^ self ].
	cases failures do: [ :each | stream << '- ' << each; lf ].
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeIntroduction [

	| cases passed |
	cases := runner allCases.
	passed := cases count: [ :each | each isPassed ].
	stream << '# grpc-pharo against the Go interoperability server'; lf; lf.
	stream << 'Written by `interop/run.sh`. Run it again instead of editing this file.'; lf; lf.
	stream << '- Library: the directory `src` with the Git tree `' << (environment at: 'INTEROP_TREE') << '`'; lf.
	stream << '- Server: `google.golang.org/grpc/interop/server` ' << (environment at: 'INTEROP_GRPC_GO') << ', without TLS'; lf.
	stream << '- Image: ' << (environment at: 'INTEROP_PHARO'); lf.
	stream << '- Each case: ' << runner callsPerCase printString << ' calls, one after the other, each stopped after '
	<< runner timeLimit seconds printString << ' seconds. A case ends at its first call that hangs.'; lf; lf.
	stream << '**' << passed printString << ' of ' << cases size printString
	<< ' cases pass.** A case passes when all its calls give what is expected, and none sends more DATA than the server had allowed by then.'; lf; lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeOn: aStream [

	stream := aStream.
	self
		writeIntroduction;
		writeStandardCases;
		writeUploads;
		writeDownloads;
		writeSharedCases;
		writeHeaderCases;
		writeUncovered
]

{ #category : 'writing' }
GRPCInteropReport >> writeRow: aCollection [

	stream << '| ' << (' | ' join: aCollection) << ' |'; lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeSharedCases [

	stream << '## Calls that share a connection'; lf; lf.
	stream << 'In the other cases each call has a connection of its own. Here all calls of a case use the same one, so they also share its windows and its header tables.'; lf; lf.
	stream << '| Case | Expected | Happened | Result |'; lf.
	stream << '|---|---|---|---|'; lf.
	runner sharedCases do: [ :each |
		self writeRow: {
				each name.
				each expectedText.
				(self happenedIn: each).
				(self verdictOf: each) } ].
	stream lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeStandardCases [

	stream << '## Standard cases'; lf; lf.
	stream << 'The unary ones of the [interoperability test descriptions](https://github.com/grpc/grpc/blob/master/doc/interop-test-descriptions.md).'; lf; lf.
	stream << 'The last column is the Go client of the same version against the same server, run once for each case. In its `custom_metadata` it sends and asks for one byte, instead of the sizes of the description. The second `custom_metadata` here does the same.'; lf; lf.
	stream << '| Case | Expected | Happened | Result | Go client |'; lf.
	stream << '|---|---|---|---|---|'; lf.
	runner standardCases do: [ :each |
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

	stream << '## Not covered'; lf; lf.
	stream << '- The streaming cases, and the streaming half of `custom_metadata` and `status_code_and_message`: the client is unary only.'; lf.
	stream << '- `client_compressed_unary` and `server_compressed_unary`: this server does not support compression. The tests of the library cover it.'; lf.
	stream << '- The cases for credentials and load balancers, and TLS.'; lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeUploads [

	stream << '## Upload size'; lf; lf.
	stream << 'A request with a body of the size given, whose answer is empty. "Past the window" is the most bytes that were sent beyond what the server had allowed. "In one write" gives TCP the same bytes in fewer pieces.'; lf; lf.
	stream << '| Enveloped | Message | Body | Past the window | Expected | Happened | Result |'; lf.
	stream << '|---:|---:|---:|---:|---|---|---|'; lf.
	runner uploadCases do: [ :each |
		self writeRow: {
				((self integer: each envelopedRequestSize) , (each isInOneWrite
					  ifTrue: [ ', in one write' ]
					  ifFalse: [ '' ])).
				(self integer: each message size).
				(self integer: (GRPCInteropMessage bodySizeForEnvelopedSize: each envelopedRequestSize)).
				(self integer: each bytesBeyondWindow).
				each expectedText.
				(self happenedIn: each).
				(self verdictOf: each) } ].
	stream lf
]
