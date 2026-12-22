"
I hold the cases, run them against a server, and write the report. interop/run.sh starts the server and calls me from a fresh image:

	GRPCInteropRunner runFromEnvironment

I run one call at a time. The transport makes a connection for each, except in the cases that are there to share one. Each case is called #callsPerCase times, for what goes wrong between a client and a server can depend on which of them is faster.
"
Class {
	#name : 'GRPCInteropRunner',
	#superclass : 'Object',
	#instVars : [
		'endpoint',
		'standardCases',
		'uploadCases',
		'downloadCases',
		'sharedCases',
		'headerCases'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropRunner class >> endpoint: aGRPCEndpoint [

	^ self new setEndpoint: aGRPCEndpoint
]

{ #category : 'running' }
GRPCInteropRunner class >> runFromEnvironment [
	"The interface with run.sh. The report is written before a failure is signalled."

	| environment runner |
	environment := Smalltalk os environment.
	runner := self endpoint: (GRPCEndpoint fromString: (environment at: 'INTEROP_SERVER')).
	runner
		headerCases: (GRPCInteropHeaderCases in: (environment at: 'INTEROP_HPACK_CASES') asFileReference);
		run.
	(GRPCInteropReport on: runner)
		environment: environment;
		writeTo: (environment at: 'INTEROP_REPORT') asFileReference.
	runner hasPassed ifFalse: [ Error signal: 'Some cases fail, see the report' ]
]

{ #category : 'accessing' }
GRPCInteropRunner >> allCases [

	^ standardCases , uploadCases , downloadCases , sharedCases
]

{ #category : 'accessing' }
GRPCInteropRunner >> callsPerCase [
	"Enough to see an ending that comes now and then. Together, those of large_unary use up the windows of a connection some hundred times."

	^ 100
]

{ #category : 'accessing' }
GRPCInteropRunner >> downloadCases [

	^ downloadCases
]

{ #category : 'cases' }
GRPCInteropRunner >> downloadOfEnvelopedSize: anInteger [

	| bodySize |
	bodySize := GRPCInteropMessage bodySizeForEnvelopedSize: anInteger.
	^ (GRPCInteropCase named: 'download')
		  message: (GRPCInteropMessage requestWithResponseSize: bodySize);
		  observeStatus: 'OK';
		  observeMessages: 1;
		  observeBodySize: bodySize;
		  yourself
]

{ #category : 'cases' }
GRPCInteropRunner >> downloadSizes [
	"In the envelope. The window is 65,535; 65,540 is a message that fills it without its envelope, 314,172 the one of large_unary."

	^ #( 1000 16384 65534 65535 65536 65540 131071 314172 )
]

{ #category : 'testing' }
GRPCInteropRunner >> hasPassed [

	^ headerCases hasPassed and: [ self allCases allSatisfy: [ :each | each isPassed ] ]
]

{ #category : 'accessing' }
GRPCInteropRunner >> headerCases [

	^ headerCases
]

{ #category : 'accessing' }
GRPCInteropRunner >> headerCases: aGRPCInteropHeaderCases [

	headerCases := aGRPCInteropHeaderCases
]

{ #category : 'initialization' }
GRPCInteropRunner >> initialize [

	super initialize.
	standardCases := self makeStandardCases.
	uploadCases := (self uploadSizes collect: [ :each | self uploadOfEnvelopedSize: each ])
	               , (self uploadSizesInOneWrite collect: [ :each | (self uploadOfEnvelopedSize: each) inOneWrite; yourself ]).
	downloadCases := self downloadSizes collect: [ :each | self downloadOfEnvelopedSize: each ].
	"An empty answer, a large one, and an error, each time after others of its kind"
	sharedCases := {
		               self makeStandardCases first.
		               self largeUnary.
		               (self statusCaseNamed: 'status_code_and_message' message: 'test status message') }.
	sharedCases do: [ :each | each onOneConnection ]
]

{ #category : 'cases' }
GRPCInteropRunner >> largeUnary [

	^ (GRPCInteropCase named: 'large_unary')
		  message: self largeUnaryMessage;
		  observeStatus: 'OK';
		  observeMessages: 1;
		  observeBodySize: 314159;
		  yourself
]

{ #category : 'cases' }
GRPCInteropRunner >> largeUnaryMessage [

	^ (GRPCInteropMessage requestWithResponseSize: 314159) , (GRPCInteropMessage requestWithBodySize: 271828)
]

{ #category : 'cases' }
GRPCInteropRunner >> makeStandardCases [
	"In the order of interop-test-descriptions.md, with the values it asks for"

	| emptyUnary |
	emptyUnary := (GRPCInteropCase named: 'empty_unary')
		              method: 'EmptyCall';
		              observeStatus: 'OK';
		              observeMessages: 1;
		              observe: 'message bytes'
		              expect: 0
		              by: [ :response | response payload ifNotNil: [ :payload | payload size ] ];
		              yourself.
	^ {
		  emptyUnary.
		  self largeUnary.
		  ((self withEchoedMetadata: self largeUnary binary: #[ 171 171 171 ] named: 'custom_metadata')
			   referenceName: nil;
			   yourself).
		  ((self
				withEchoedMetadata: self tinyUnary
				binary: #[ 10 11 10 11 10 11 ]
				named: 'custom_metadata, as the Go client sends it')
			   referenceName: 'custom_metadata';
			   yourself).
		  (self statusCaseNamed: 'status_code_and_message' message: 'test status message').
		  (self
			   statusCaseNamed: 'special_status_message'
			   message: self specialStatusMessage).
		  (self unimplementedCaseNamed: 'unimplemented_method' service: 'grpc.testing.TestService').
		  (self unimplementedCaseNamed: 'unimplemented_service' service: 'grpc.testing.UnimplementedService') }
]

{ #category : 'private' }
GRPCInteropRunner >> onlyValueAt: aString in: aGRPCMetadata [
	"The value of a key that must come once, or all of them when it does not"

	| values |
	values := aGRPCMetadata allValuesAt: aString.
	^ values size = 1
		  ifTrue: [ values first ]
		  ifFalse: [ values ]
]

{ #category : 'running' }
GRPCInteropRunner >> run [

	self allCases do: [ :each |
		each runAgainst: endpoint times: self callsPerCase within: self timeLimit.
		self show: (each isPassed
				 ifTrue: [ 'pass  ' ]
				 ifFalse: [ 'FAIL  ' ]) , each name , ', sends ' , (GRPCInteropReport integer: each envelopedRequestSize) , ' bytes'.
		each happenedTexts do: [ :text | self show: '      ' , text ] ].
	headerCases run.
	self show: (headerCases hasPassed
			 ifTrue: [ 'pass  ' ]
			 ifFalse: [ 'FAIL  ' ]) , 'header blocks'.
	headerCases failures do: [ :each | self show: '      ' , each ]
]

{ #category : 'initialization' }
GRPCInteropRunner >> setEndpoint: aGRPCEndpoint [

	endpoint := aGRPCEndpoint
]

{ #category : 'accessing' }
GRPCInteropRunner >> sharedCases [

	^ sharedCases
]

{ #category : 'private' }
GRPCInteropRunner >> show: aString [

	Stdio stdout
		<< aString;
		lf;
		flush
]

{ #category : 'cases' }
GRPCInteropRunner >> specialStatusMessage [
	"\t\ntest with whitespace\r\nand Unicode BMP U+263A and non-BMP U+1F608\t\n"

	^ String streamContents: [ :stream |
		  stream
			  tab;
			  lf;
			  nextPutAll: 'test with whitespace';
			  cr;
			  lf;
			  nextPutAll: 'and Unicode BMP ';
			  nextPut: (Character value: 16r263A);
			  nextPutAll: ' and non-BMP ';
			  nextPut: (Character value: 16r1F608);
			  tab;
			  lf ]
]

{ #category : 'accessing' }
GRPCInteropRunner >> standardCases [

	^ standardCases
]

{ #category : 'cases' }
GRPCInteropRunner >> statusCaseNamed: aString message: messageString [

	^ (GRPCInteropCase named: aString)
		  message: (GRPCInteropMessage requestWithStatusCode: 2 message: messageString);
		  observeStatus: 'UNKNOWN';
		  observeMessages: 0;
		  observe: 'status message' expect: messageString by: [ :response | response status message ];
		  yourself
]

{ #category : 'accessing' }
GRPCInteropRunner >> timeLimit [
	"Of one call. A call that passes takes some ten milliseconds here."

	^ 3 seconds
]

{ #category : 'cases' }
GRPCInteropRunner >> tinyUnary [
	"One byte each way, the sizes the Go client gives to custom_metadata"

	^ (GRPCInteropCase named: 'tiny_unary')
		  message: (GRPCInteropMessage requestWithResponseSize: 1) , (GRPCInteropMessage requestWithBodySize: 1);
		  observeStatus: 'OK';
		  observeMessages: 1;
		  observeBodySize: 1;
		  yourself
]

{ #category : 'cases' }
GRPCInteropRunner >> unimplementedCaseNamed: aString service: serviceString [

	^ (GRPCInteropCase named: aString)
		  service: serviceString;
		  method: 'UnimplementedCall';
		  observeStatus: 'UNIMPLEMENTED';
		  observeMessages: 0;
		  yourself
]

{ #category : 'accessing' }
GRPCInteropRunner >> uploadCases [

	^ uploadCases
]

{ #category : 'cases' }
GRPCInteropRunner >> uploadOfEnvelopedSize: anInteger [
	"The answer is asked to be empty, so that only the request can meet a limit."

	^ (GRPCInteropCase named: 'upload')
		  message: (GRPCInteropMessage requestWithBodySize: (GRPCInteropMessage bodySizeForEnvelopedSize: anInteger));
		  observeStatus: 'OK';
		  observeMessages: 1;
		  observeBodySize: 0;
		  yourself
]

{ #category : 'cases' }
GRPCInteropRunner >> uploadSizes [
	"In the envelope. A quarter of the window is 16,383, where grpc-go first gives bytes back; a DATA frame holds 16,384; the window is 65,535; 65,540 is a message that fills it without its envelope, 271,841 the one of large_unary."

	^ #( 1000 16382 16383 16384 16385 65534 65535 65536 65540 131071 271841 )
]

{ #category : 'cases' }
GRPCInteropRunner >> uploadSizesInOneWrite [
	"The server forgives most of the clients that write past its window, for it widens the window as soon as it reads the envelope. It does not when all bytes come at once, so these cases show such a client best."

	^ #( 65536 271841 )
]

{ #category : 'cases' }
GRPCInteropRunner >> withEchoedMetadata: aCase binary: aByteArray named: aString [

	^ aCase
		  name: aString;
		  metadataAt: 'x-grpc-test-echo-initial' put: 'test_initial_metadata_value';
		  metadataAt: 'x-grpc-test-echo-trailing-bin' put: aByteArray;
		  observe: 'initial metadata' expect: 'test_initial_metadata_value' by: [ :response |
			  self onlyValueAt: 'x-grpc-test-echo-initial' in: response initialMetadata ];
		  observe: 'trailing metadata' expect: aByteArray by: [ :response |
			  self onlyValueAt: 'x-grpc-test-echo-trailing-bin' in: response trailingMetadata ];
		  yourself
]
