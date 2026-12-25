"
I check the Pharo server of the harness: what it offers next to the standard cases, how it is driven, and what the report says of it. The standard cases themselves are run by interop/run.sh, from another image and from the Go client.
"
Class {
	#name : 'GRPCInteropServerTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'channel'
	],
	#category : 'GRPC-Interop-Tests',
	#package : 'GRPC-Interop-Tests'
}

{ #category : 'private' }
GRPCInteropServerTest >> callersFile [
	"What interop/tls writes, with one client that should have been refused"

	| file |
	file := FileSystem memory root / 'callers.json'.
	file writeStreamDo: [ :stream |
			stream nextPutAll:
				'[{"name": "no certificate", "server": "required", "expected": "refused", "client": "passes", "says": "no handshake failed", "passed": false}]' ].
	^ file
]

{ #category : 'private' }
GRPCInteropServerTest >> echoRequest: aString with: aByteArray [
	"The deadline is for a test that would wait without end."

	^ (GRPCRequest service: 'grpcpharo.interop.Echo' method: aString payload: aByteArray)
		  timeoutNanos: 5 * 1000 * 1000 * 1000;
		  yourself
]

{ #category : 'private' }
GRPCInteropServerTest >> endpoint [

	^ GRPCEndpoint scheme: 'http' host: '127.0.0.1' port: server server port
]

{ #category : 'private' }
GRPCInteropServerTest >> runnerThatDidNotRun [

	^ (GRPCInteropRunner endpoint: self endpoint)
		  health: (GRPCInteropHealth endpoint: self endpoint driverUrl: server urlOfDriver);
		  yourself
]

{ #category : 'running' }
GRPCInteropServerTest >> setUp [

	super setUp.
	server := GRPCInteropServer new.
	server start.
	channel := GRPCChannel endpoint: self endpoint transport: GRPCHTTP2Transport new
]

{ #category : 'running' }
GRPCInteropServerTest >> tearDown [

	server stop.
	super tearDown
]

{ #category : 'tests' }
GRPCInteropServerTest >> testHealthCanBeDrivenAsTheOneOfGo [

	| health |
	health := GRPCInteropHealth endpoint: self endpoint driverUrl: server urlOfDriver.
	health runTimes: 3 within: 5 seconds.
	self assert: health watchCase calls size equals: 3.
	self assertEmpty: health watchCase happenedTexts
]

{ #category : 'tests' }
GRPCInteropServerTest >> testNothingIsLeftAfterStop [

	self testSayAnswersItsMessage.
	self assert: (ZnClient new beOneShot get: server urlOfDriver , '/stop') equals: '0 connections, 0 calls, 0 processes, 0 sessions'
]

{ #category : 'tests' }
GRPCInteropServerTest >> testRepeatGoesOnUntilTheCallEnds [

	channel openStream: (self echoRequest: 'Repeat' with: #[  ]) during: [ :call |
			call
				send: #[ 7 ];
				endSending.
			10 timesRepeat: [ self assert: call receive equals: #[ 7 ] ].
			call cancel ]
]

{ #category : 'tests' }
GRPCInteropServerTest >> testReportNamesWhatFailedAgainstThePharoServer [
	"Written without a run. So the case with one call that hung is told apart from those with none."

	| pharoRunner report |
	pharoRunner := GRPCInteropRunner endpoint: self endpoint.
	pharoRunner health: (GRPCInteropHealth endpoint: self endpoint driverUrl: server urlOfDriver).
	pharoRunner downloadCases first runAgainst: self endpoint times: 1 within: 5 seconds.
	report := String streamContents: [ :stream |
			          GRPCInteropReport new
				          pharoRunner: pharoRunner secure: self runnerThatDidNotRun;
				          variables: self variables;
				          writePharoServerOn: stream ].
	self assert: (report includesSubstring: '| without TLS | Download size | 1 of 8 | **FAIL** |').
	self assert: (report includesSubstring: '| over TLS | Download size | 0 of 8 | **FAIL** |').
	self assert: (report includesSubstring: '| empty_unary | pass | FAIL | hangs | pass |').
	self assert: (report includesSubstring: '| required | no certificate | refused | passes | no handshake failed | **FAIL** |').
	self assert: (report includesSubstring: '| hpack | 8 of 8 | 7 of 8 |')
]

{ #category : 'tests' }
GRPCInteropServerTest >> testSayAnswersItsMessage [

	self assert: (channel executeUnaryRequest: (self echoRequest: 'Say' with: #[ 1 2 3 ])) messageFrames first payload equals: #[ 1 2 3 ]
]

{ #category : 'tests' }
GRPCInteropServerTest >> testTalkAnswersEachMessage [

	channel openStream: (self echoRequest: 'Talk' with: #[  ]) during: [ :call |
			#( #[ 1 ] #[ 2 2 ] ) do: [ :each |
					call send: each.
					self assert: call receive equals: each ].
			call endSending.
			self assert: call receive isNil ]
]

{ #category : 'tests' }
GRPCInteropServerTest >> testWhoAnswersNobodyWithoutTLS [

	self assert: (channel executeUnaryRequest: (self echoRequest: 'Who' with: #[  ])) payload utf8Decoded equals: 'nobody'
]

{ #category : 'private' }
GRPCInteropServerTest >> variables [
	"Those of run.sh"

	^ {
		  ('INTEROP_GO_CLIENT_CASES' -> 'empty_unary').
		  ('INTEROP_GO_CLIENT_empty_unary' -> 'pass').
		  ('INTEROP_GO_CLIENT_TLS_empty_unary' -> 'FAIL').
		  ('INTEROP_REFERENCE_empty_unary' -> 'hangs').
		  ('INTEROP_TLS_REFERENCE_empty_unary' -> 'pass').
		  ('INTEROP_CALLERS' -> self callersFile).
		  ('INTEROP_H2SPEC_VERSION' -> 'v2.6.0').
		  ('INTEROP_H2SPEC_generic' -> '1 of 1').
		  ('INTEROP_H2SPEC_http2' -> '2 of 2').
		  ('INTEROP_H2SPEC_hpack' -> '8 of 8').
		  ('INTEROP_H2SPEC_TLS_generic' -> '1 of 1').
		  ('INTEROP_H2SPEC_TLS_http2' -> '2 of 2').
		  ('INTEROP_H2SPEC_TLS_hpack' -> '7 of 8').
		  ('INTEROP_LOAD_CALLS' -> '100').
		  ('INTEROP_LOAD_FOR' -> '3s').
		  ('INTEROP_LOAD_CUTS' -> '1000').
		  ('INTEROP_LOAD' -> 'pass').
		  ('INTEROP_LOAD_TLS' -> 'pass').
		  ('INTEROP_RENEW_FOR' -> '15s').
		  ('INTEROP_RENEW_EVERY' -> '5s').
		  ('INTEROP_RENEWALS' -> 'pass') } asDictionary
]
