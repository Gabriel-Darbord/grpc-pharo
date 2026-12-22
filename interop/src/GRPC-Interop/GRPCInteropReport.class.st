"
I write what the cases of a runner gave, as Markdown. Two runs of the same code against the same server give the same file: times, ports, and how often each ending of a race came are left out.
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

{ #category : 'private' }
GRPCInteropReport >> calls [

	^ runner allCases flatCollect: [ :each | each calls ]
]

{ #category : 'private' }
GRPCInteropReport >> causes [
	"All that was seen, for the causes, the verdicts and the next steps to tell the same story"

	| found |
	found := (runner allCases flatCollect: [ :each | each causesSeen ]) asSet.
	^ GRPCInteropCause all select: [ :each | found includes: each ]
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
GRPCInteropReport >> someOrNone: aBlock [

	^ (self calls anySatisfy: aBlock)
		  ifTrue: [ 'some' ]
		  ifFalse: [ 'none' ]
]

{ #category : 'private' }
GRPCInteropReport >> verdictOf: aCase [

	^ aCase isPassed
		  ifTrue: [ 'pass' ]
		  ifFalse: [ '**FAIL** ' , (', ' join: (aCase causes collect: [ :each | each letter ])) ]
]

{ #category : 'writing' }
GRPCInteropReport >> writeCauses [

	| causes |
	causes := self causes.
	causes ifEmpty: [ ^ self ].
	stream << '## Causes'; lf; lf.
	stream << 'A failure is given its cause by the frames that went by, not by its size.'; lf; lf.
	causes do: [ :each | each writeOn: stream from: (environment at: 'INTEROP_CHECKOUT') asFileReference ]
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
GRPCInteropReport >> writeIntroduction [

	| cases passed |
	cases := runner allCases.
	passed := cases count: [ :each | each isPassed ].
	stream << '# grpc-pharo against the Go interoperability server'; lf; lf.
	stream << 'Written by `interop/run.sh`; run it again instead of editing this file.'; lf; lf.
	stream << '- Library: grpc-pharo at `' << (environment at: 'INTEROP_COMMIT') << '`'; lf.
	stream << '- Server: `google.golang.org/grpc/interop/server` ' << (environment at: 'INTEROP_GRPC_GO') << ', without TLS'; lf.
	stream << '- Image: ' << (environment at: 'INTEROP_PHARO'); lf.
	stream << '- Each case: ' << runner callsPerCase printString << ' calls, one after the other, each on a connection of its own, stopped after '
	<< runner timeLimit seconds printString << ' seconds. A case ends at its first call that hangs.'; lf; lf.
	stream << '**' << passed printString << ' of ' << cases size printString << ' cases pass.** A case passes when all its calls do.'; lf; lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeNext [
	"One item for each fix worth a card of its own"

	| causes |
	causes := self causes.
	stream lf; << '## Next'; lf; lf.
	causes ifEmpty: [ stream << 'Nothing: every case passes.'; lf ].
	causes do: [ :each | stream << '- ' << each letter << '. ' << each fix; lf ]
]

{ #category : 'writing' }
GRPCInteropReport >> writeOn: aStream [

	stream := aStream.
	self
		writeIntroduction;
		writeStandardCases;
		writeUploads;
		writeDownloads;
		writeCauses;
		writeSuspicion;
		writeUncovered;
		writeNext
]

{ #category : 'writing' }
GRPCInteropReport >> writeRow: aCollection [

	stream << '| ' << (' | ' join: aCollection) << ' |'; lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeStandardCases [

	stream << '## Standard cases'; lf; lf.
	stream << 'The last column is the Go client of the same version against the same server, run once for each case. In its `custom_metadata` it sends and asks for one byte, with a binary value of its own, instead of the sizes and the value of the description: so it says nothing of the first of the two cases here, and stands beside the second, which copies it. Its `custom_metadata` and `status_code_and_message` also cover the streaming half.'; lf; lf.
	stream << '`large_unary` and `custom_metadata` send too much to get an answer; the size of their answer is the last line of the downloads. They write past the window, so their error is one of two: see the upload sizes.'; lf; lf.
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
GRPCInteropReport >> writeSuspicion [
	"Counted over all calls, passed and failed. A count that differs from run to run is only told apart from none."

	| calls readWhileWriting letters sent |
	calls := self calls.
	readWhileWriting := calls sumNumbers: [ :each | each framesReadWhileWritingData ].
	letters := self causes collect: [ :each | each letter ].
	sent := calls sumNumbers: [ :each | each windowUpdatesSent ].
	stream << '## The suspicion'; lf; lf.
	stream << '| Suspected of `GRPCHTTP2Connection` | Seen in all calls | Verdict |'; lf.
	stream << '|---|---|---|'; lf.
	self writeRow: {
			'It writes before it reads'.
			('Frames read between the first and the last DATA frame of a request: ' , (self integer: readWhileWriting) , '. Calls that wrote past the window: '
			 , (self someOrNone: [ :each | each isBeyondWindow ]) , '. Of these, reset by the server for it: '
			 , (self someOrNone: [ :each | each isBeyondWindow and: [ each endedOnFlowControlReset ] ])).
			((letters includes: 'B')
				 ifTrue: [ 'Confirmed: cause B' ]
				 ifFalse: [ 'It keeps to the window' ]) }.
	self writeRow: {
			'It ignores the window updates of the connection'.
			('Calls that read one for the connection: ' , (self someOrNone: [ :each | (each windowUpdatesReceivedOnStream: false) > 0 ])
			 , ', and went on: ' , (self someOrNone: [ :each | each response isNotNil and: [ (each windowUpdatesReceivedOnStream: false) > 0 ] ])
			 , '. Calls that ended on one for their stream: ' , (self someOrNone: [ :each | each endedOnWindowUpdate ])).
			((letters includes: 'A')
				 ifTrue: [
				 'Confirmed, but it is not what stops a call: with one call to a connection they only matter to a client that counts. Those of the call''s stream are the trouble, for they are refused: cause A' ]
				 ifFalse: [ 'Those of the call''s stream are accepted; for the others, read the code' ]) }.
	self writeRow: {
			'It never extends its receive window'.
			('Window updates sent: ' , (self integer: sent) , '. Calls that hung after 65,535 bytes: '
			 , (self someOrNone: [ :each | each hung and: [ each dataBytesReceived = GRPCInteropCall initialWindowSize ] ])).
			((letters includes: 'C')
				 ifTrue: [ 'Confirmed: cause C' ]
				 ifFalse: [
					 sent = 0
						 ifTrue: [ 'It does not, but no call hung for it' ]
						 ifFalse: [ 'It does extend it' ] ]) }.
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
	stream << '- The streaming half of `custom_metadata` and `status_code_and_message`: the client is unary only.'; lf.
	stream << '- The other standard cases: they need streaming, compression, credentials, or a load balancer.'; lf.
	stream << '- Two calls on one connection: the transport opens one for each call.'; lf.
	stream << '- TLS.'; lf
]

{ #category : 'writing' }
GRPCInteropReport >> writeUploads [

	stream << '## Upload size'; lf; lf.
	stream << 'A request with a body of the size given, whose answer is empty. "Past the window" counts the bytes written beyond the 65,535 the server had allowed. "In one write" gives TCP the same bytes in one piece instead of several, which makes the server see all of them sooner.'; lf; lf.
	stream << 'Past the window a call has two possible endings, by a race in the server (cause B). Only the one that came more often is given, or both when they came as often, for whether the other comes at all is not repeatable; `run.sh` prints the counts. Any other ending is always given.'; lf; lf.
	stream << '| Enveloped | Message | Body | Past the window | Expected | Happened | Result |'; lf.
	stream << '|---:|---:|---:|---:|---|---|---|'; lf.
	runner uploadCases do: [ :each |
		self writeRow: {
				((self integer: each envelopedRequestSize) , (each isInOneWrite
					  ifTrue: [ ', in one write' ]
					  ifFalse: [ '' ])).
				(self integer: each message size).
				(self integer: (GRPCInteropMessage bodySizeForEnvelopedSize: each envelopedRequestSize)).
				(self integer: (each calls max: [ :call | call bytesBeyondWindow ])).
				each expectedText.
				(self happenedIn: each).
				(self verdictOf: each) } ].
	stream lf
]
