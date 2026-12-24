"
I hold the cases and run them against a server. interop/run.sh starts the servers and calls me from a fresh image. There I run against the Go server without TLS, and against the Pharo server without TLS and over TLS. My subclass runs against the Go server over TLS. Then the report is written:

	GRPCInteropRunner runFromEnvironment

I run one call at a time. The transport makes a connection for each, except in the cases that are there to share one. Each case is called #callsPerCase times, for what goes wrong between a client and a server can depend on which of them is faster.

I only pass with all the cases that #requiredCaseNames names, so a case that is lost is a failure too.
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
		'headerCases',
		'streamCases',
		'sharedStreamCases',
		'health'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropRunner class >> endpoint: aGRPCEndpoint [

	^ self new
		  setEndpoint: aGRPCEndpoint;
		  yourself
]

{ #category : 'private' }
GRPCInteropRunner class >> pharoSecureRunnerIn: aDictionary [

	^ (self runnerFor: 'INTEROP_PHARO_TLS' in: aDictionary)
		  tlsSettings: (GRPCTLSSettings new
				   certificateAuthoritiesFile: ((aDictionary at: 'INTEROP_TLS_CASES') asFileReference / 'authority.pem') fullName;
				   serverName: 'localhost';
				   yourself);
		  yourself
]

{ #category : 'running' }
GRPCInteropRunner class >> runFromEnvironment [
	"The interface with run.sh. The report is written before a failure is signalled."

	| goRunner pharoRunner pharoSecureRunner secureRunner variables |
	variables := OSEnvironment current.
	goRunner := self runnerFor: 'INTEROP_GO' in: variables.
	goRunner
		headerCases: (GRPCInteropHeaderCases on: (variables at: 'INTEROP_HPACK_CASES') asFileReference);
		run.
	secureRunner := self secureRunnerIn: variables.
	secureRunner run.
	pharoRunner := self runnerFor: 'INTEROP_PHARO' in: variables.
	pharoRunner run.
	pharoSecureRunner := self pharoSecureRunnerIn: variables.
	pharoSecureRunner run.
	(GRPCInteropReport on: goRunner secure: secureRunner)
		pharoRunner: pharoRunner secure: pharoSecureRunner;
		variables: variables;
		writeTo: (variables at: 'INTEROP_REPORT') asFileReference.
	({
		 goRunner.
		 secureRunner.
		 pharoRunner.
		 pharoSecureRunner } allSatisfy: [ :each | each hasPassed ]) ifFalse: [ self error: 'Some cases fail, see the report' ]
]

{ #category : 'private' }
GRPCInteropRunner class >> runnerFor: aString in: aDictionary [
	"The string starts the names of the variables that say where a server is."

	| address |
	address := [ :suffix | aDictionary at: aString , suffix ].
	^ (self endpoint: (GRPCEndpoint fromString: (address value: '_SERVER')))
		  health:
			  (GRPCInteropHealth
				   endpoint: (GRPCEndpoint fromString: (address value: '_HEALTH'))
				   driverUrl: (address value: '_HEALTH_DRIVER'));
		  yourself
]

{ #category : 'private' }
GRPCInteropRunner class >> secureRunnerIn: aDictionary [

	^ (GRPCInteropSecureRunner endpoint: (GRPCEndpoint fromString: (aDictionary at: 'INTEROP_TLS_SERVER')))
		  tlsSettings: (GRPCTLSSettings new
				   certificateAuthoritiesFile: (aDictionary at: 'INTEROP_TLS_AUTHORITIES');
				   serverName: (aDictionary at: 'INTEROP_TLS_SERVER_NAME');
				   yourself);
		  servers:
		  (GRPCInteropTLSServers
			   in: (aDictionary at: 'INTEROP_TLS_CASES') asFileReference
			   driverUrl: (aDictionary at: 'INTEROP_TLS_DRIVER'));
		  yourself
]

{ #category : 'accessing' }
GRPCInteropRunner >> allCases [

	^ self serverCases , { health watchCase }
]

{ #category : 'accessing' }
GRPCInteropRunner >> callsPerCase [
	"Enough to see an ending that comes now and then. Together, those of large_unary use up the windows of a connection some hundred times."

	^ 100
]

{ #category : 'cases' }
GRPCInteropRunner >> customMetadata [
	"The Go client sends other sizes, so there is nothing to compare with."

	^ (self
		   echoCaseNamed: 'custom_metadata'
		   message: self largeUnaryMessage
		   bodySize: self largeUnaryResponseSize
		   trailer: #[ 171 171 171 ])
		  referenceName: nil;
		  yourself
]

{ #category : 'cases' }
GRPCInteropRunner >> customMetadataOfGoClient [
	"One byte each way"

	| message |
	message := (GRPCInteropMessage requestWithResponseSize: 1) , (GRPCInteropMessage requestWithBodySize: 1).
	^ (self
		   echoCaseNamed: 'custom_metadata, as the Go client sends it'
		   message: message
		   bodySize: 1
		   trailer: #[ 10 11 10 11 10 11 ])
		  referenceName: 'custom_metadata';
		  yourself
]

{ #category : 'accessing' }
GRPCInteropRunner >> downloadCases [

	^ downloadCases
]

{ #category : 'private' }
GRPCInteropRunner >> downloadOfEnvelopedSize: anInteger [

	| bodySize |
	bodySize := GRPCInteropMessage bodySizeForEnvelopedSize: anInteger.
	^ self successCaseNamed: 'download' message: (GRPCInteropMessage requestWithResponseSize: bodySize) bodySize: bodySize
]

{ #category : 'cases' }
GRPCInteropRunner >> downloadSizes [
	"In the envelope. The window is 65,535; 65,540 is a message that fills it without its envelope, 314,172 the one of large_unary."

	^ #( 1000 16384 65534 65535 65536 65540 131071 314172 )
]

{ #category : 'private' }
GRPCInteropRunner >> echoCaseNamed: aString message: aByteArray bodySize: anInteger trailer: trailerBytes [
	"The server sends the two keys back, one in the headers and the other in the trailers."

	| case header headerKey trailerKey |
	headerKey := 'x-grpc-test-echo-initial'.
	header := 'test_initial_metadata_value'.
	trailerKey := 'x-grpc-test-echo-trailing-bin'.
	case := self successCaseNamed: aString message: aByteArray bodySize: anInteger.
	case request metadata
		addKey: headerKey value: header;
		addKey: trailerKey value: trailerBytes.
	^ case
		  observe: 'initial metadata' expect: { header } by: [ :response | (response initialMetadata allValuesAt: headerKey) asArray ];
		  observe: 'trailing metadata'
		  expect: { trailerBytes }
		  by: [ :response | (response trailingMetadata allValuesAt: trailerKey) asArray ];
		  yourself
]

{ #category : 'cases' }
GRPCInteropRunner >> emptyUnary [

	^ (GRPCInteropCase named: 'empty_unary' request: (GRPCRequest service: self serviceName method: 'EmptyCall' payload: #[  ]))
		  observeStatus: 'OK';
		  observeMessages: 1;
		  observe: 'message' expect: #[  ] by: [ :response | response payload ];
		  yourself
]

{ #category : 'testing' }
GRPCInteropRunner >> hasPassed [
	"The cases of header blocks need no server, so only one of the runners has them."

	^ self missingCaseNames isEmpty and: [
		  (headerCases isNil or: [ headerCases hasPassed ]) and: [ self allCases allSatisfy: [ :each | each isPassed ] ] ]
]

{ #category : 'accessing' }
GRPCInteropRunner >> headerCases [

	^ headerCases
]

{ #category : 'accessing' }
GRPCInteropRunner >> headerCases: aGRPCInteropHeaderCases [

	headerCases := aGRPCInteropHeaderCases
]

{ #category : 'accessing' }
GRPCInteropRunner >> health [

	^ health
]

{ #category : 'accessing' }
GRPCInteropRunner >> health: aGRPCInteropHealth [

	health := aGRPCInteropHealth
]

{ #category : 'initialization' }
GRPCInteropRunner >> initialize [

	super initialize.
	standardCases := self makeStandardCases.
	streamCases := GRPCInteropStreamCases new all.
	uploadCases := self makeUploadCases.
	downloadCases := self downloadSizes collect: [ :each | self downloadOfEnvelopedSize: each ].
	sharedCases := self makeSharedCases.
	sharedStreamCases := GRPCInteropStreamCases new sharing: self emptyUnary
]

{ #category : 'cases' }
GRPCInteropRunner >> largeUnary [

	^ self successCaseNamed: 'large_unary' message: self largeUnaryMessage bodySize: self largeUnaryResponseSize
]

{ #category : 'cases' }
GRPCInteropRunner >> largeUnaryMessage [

	^ (GRPCInteropMessage requestWithResponseSize: self largeUnaryResponseSize) , (GRPCInteropMessage requestWithBodySize: 271828)
]

{ #category : 'cases' }
GRPCInteropRunner >> largeUnaryResponseSize [

	^ 314159
]

{ #category : 'cases' }
GRPCInteropRunner >> makeSharedCases [
	"An empty answer, a large one, and an error, each time after others of its kind"

	^ {
		  self emptyUnary.
		  self largeUnary.
		  self statusCodeAndMessage } do: [ :each | each beOnOneConnection ]
]

{ #category : 'cases' }
GRPCInteropRunner >> makeStandardCases [
	"In the order of interop-test-descriptions.md, with the values it asks for"

	^ {
		  self emptyUnary.
		  self largeUnary.
		  self customMetadata.
		  self customMetadataOfGoClient.
		  self statusCodeAndMessage.
		  self specialStatusMessage.
		  (self unimplementedCaseNamed: 'unimplemented_method' service: self serviceName).
		  (self unimplementedCaseNamed: 'unimplemented_service' service: 'grpc.testing.UnimplementedService') }
]

{ #category : 'cases' }
GRPCInteropRunner >> makeUploadCases [

	| inOneWrite |
	inOneWrite := self uploadSizesInOneWrite collect: [ :each |
		              (self uploadOfEnvelopedSize: each)
			              beInOneWrite;
			              yourself ].
	^ (self uploadSizes collect: [ :each | self uploadOfEnvelopedSize: each ]) , inOneWrite
]

{ #category : 'testing' }
GRPCInteropRunner >> missingCaseNames [
	"The names, with the kind of call, of the standard cases that were not run"

	^ self requiredCaseNames associations flatCollect: [ :each |
			  | cases |
			  cases := each key = #unary
				           ifTrue: [ standardCases ]
				           ifFalse: [ streamCases ].
			  each value
				  reject: [ :name | cases anySatisfy: [ :case | case name = name and: [ case calls isNotEmpty ] ] ]
				  thenCollect: [ :name |
						  '{1} ({2})' format: {
								  name.
								  each key } ] ]
]

{ #category : 'reporting' }
GRPCInteropRunner >> referenceVariableOf: aString [
	"The environment variable that says how the Go client did in this case"

	^ 'INTEROP_REFERENCE_' , aString
]

{ #category : 'accessing' }
GRPCInteropRunner >> requiredCaseNames [
	"Of interop-test-descriptions.md, what the server of grpc-go supports without credentials"

	^ {
		  (#unary
		   ->
			   #( 'empty_unary' 'large_unary' 'custom_metadata' 'status_code_and_message' 'special_status_message' 'unimplemented_method'
			      'unimplemented_service' )).
		  (#stream -> #( 'client_streaming' 'server_streaming' 'ping_pong' 'empty_stream' 'custom_metadata' 'status_code_and_message'
		      'cancel_after_begin' 'cancel_after_first_response' 'timeout_on_sleeping_server' )) } asDictionary
]

{ #category : 'running' }
GRPCInteropRunner >> run [

	self runServerCases.
	health runTimes: self callsPerCase within: self timeLimit.
	self showCase: health watchCase.
	headerCases ifNotNil: [ self runHeaderCases ].
	self showMissingCases
]

{ #category : 'running' }
GRPCInteropRunner >> runHeaderCases [

	headerCases run.
	self show: 'header blocks' passed: headerCases hasPassed details: headerCases failures
]

{ #category : 'running' }
GRPCInteropRunner >> runServerCases [

	self showLine: ('Against {1}:{2}' format: {
				 endpoint host.
				 endpoint port }).
	self serverCases do: [ :each |
			each runAgainst: endpoint times: self callsPerCase within: self timeLimit.
			self showCase: each ]
]

{ #category : 'accessing' }
GRPCInteropRunner >> serverCases [
	"Those for the interoperability server"

	^ standardCases , streamCases , uploadCases , downloadCases , sharedCases , sharedStreamCases
]

{ #category : 'private' }
GRPCInteropRunner >> serviceName [

	^ 'grpc.testing.TestService'
]

{ #category : 'initialization' }
GRPCInteropRunner >> setEndpoint: aGRPCEndpoint [

	endpoint := aGRPCEndpoint
]

{ #category : 'accessing' }
GRPCInteropRunner >> sharedCases [

	^ sharedCases
]

{ #category : 'accessing' }
GRPCInteropRunner >> sharedStreamCases [

	^ sharedStreamCases
]

{ #category : 'private' }
GRPCInteropRunner >> show: aString passed: aBoolean details: details [

	| verdict |
	verdict := aBoolean
		           ifTrue: [ 'pass' ]
		           ifFalse: [ 'FAIL' ].
	self showLine: ('{1}  {2}' format: {
		 verdict.
		 aString }).
	details do: [ :each | self showLine: ('      {1}' format: { each }) ]
]

{ #category : 'private' }
GRPCInteropRunner >> showCase: aCase [

	self show: aCase title passed: aCase isPassed details: aCase happenedTexts
]

{ #category : 'private' }
GRPCInteropRunner >> showLine: aString [

	Stdio stdout
		nextPutAll: aString;
		lf;
		flush
]

{ #category : 'reporting' }
GRPCInteropRunner >> showMissingCases [

	self missingCaseNames ifNotEmpty: [ :names | self show: 'standard cases that did not run' passed: false details: names ]
]

{ #category : 'cases' }
GRPCInteropRunner >> specialStatusMessage [

	^ self
		  statusCaseNamed: 'special_status_message'
		  message: ('<t><n>test with whitespace<r><n>and Unicode BMP {1} and non-BMP {2}<t><n>' expandMacros format: {
			   (Character value: 16r263A).
			   (Character value: 16r1F608) })
]

{ #category : 'accessing' }
GRPCInteropRunner >> standardCases [

	^ standardCases
]

{ #category : 'private' }
GRPCInteropRunner >> statusCaseNamed: aString message: messageString [

	^ (self unaryCallNamed: aString message: (GRPCInteropMessage requestWithStatusCode: 2 message: messageString))
		  observeStatus: 'UNKNOWN';
		  observeMessages: 0;
		  observe: 'status message' expect: messageString by: [ :response | response status message ];
		  yourself
]

{ #category : 'cases' }
GRPCInteropRunner >> statusCodeAndMessage [

	^ self statusCaseNamed: 'status_code_and_message' message: 'test status message'
]

{ #category : 'accessing' }
GRPCInteropRunner >> streamCases [

	^ streamCases
]

{ #category : 'private' }
GRPCInteropRunner >> successCaseNamed: aString message: aByteArray bodySize: anInteger [

	^ (self unaryCallNamed: aString message: aByteArray)
		  observeStatus: 'OK';
		  observeMessages: 1;
		  observeBodySize: anInteger;
		  yourself
]

{ #category : 'accessing' }
GRPCInteropRunner >> timeLimit [
	"Of one call. A call that passes takes some ten milliseconds here."

	^ 3 seconds
]

{ #category : 'accessing' }
GRPCInteropRunner >> tlsSettings: aGRPCTLSSettings [
	"For a server over TLS"

	self serverCases do: [ :each | each recorder tlsSettings: aGRPCTLSSettings ].
	health ifNotNil: [ health watchCase recorder tlsSettings: aGRPCTLSSettings ]
]

{ #category : 'private' }
GRPCInteropRunner >> unaryCallNamed: aString message: aByteArray [

	^ GRPCInteropCase named: aString request: (GRPCRequest service: self serviceName method: 'UnaryCall' payload: aByteArray)
]

{ #category : 'private' }
GRPCInteropRunner >> unimplementedCaseNamed: aString service: serviceString [

	^ (GRPCInteropCase named: aString request: (GRPCRequest service: serviceString method: 'UnimplementedCall' payload: #[  ]))
		  observeStatus: 'UNIMPLEMENTED';
		  observeMessages: 0;
		  yourself
]

{ #category : 'accessing' }
GRPCInteropRunner >> uploadCases [

	^ uploadCases
]

{ #category : 'private' }
GRPCInteropRunner >> uploadOfEnvelopedSize: anInteger [
	"The answer is asked to be empty, so that only the request can meet a limit."

	| message |
	message := GRPCInteropMessage requestWithBodySize: (GRPCInteropMessage bodySizeForEnvelopedSize: anInteger).
	^ self successCaseNamed: 'upload' message: message bodySize: 0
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
