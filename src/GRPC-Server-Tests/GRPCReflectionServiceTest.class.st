"
I check the reflection service as a client sees it. The server describes its own services, health and reflection, and one that I describe by hand.
"
Class {
	#name : 'GRPCReflectionServiceTest',
	#superclass : 'GRPCServerTestCase',
	#category : 'GRPC-Server-Tests',
	#package : 'GRPC-Server-Tests'
}

{ #category : 'helpers' }
GRPCReflectionServiceTest >> ask: aBlock [
	"Answers a reader of the answer. The block writes the request."

	self reflectDuring: [ :call | ^ self ask: aBlock on: call ]
]

{ #category : 'helpers' }
GRPCReflectionServiceTest >> ask: aBlock on: aGRPCStreamingCall [

	aGRPCStreamingCall send: (GRPCWireWriter streamContents: aBlock).
	^ GRPCWireReader on: aGRPCStreamingCall receive
]

{ #category : 'helpers' }
GRPCReflectionServiceTest >> assert: aGRPCWireReader isError: anInteger [

	self assert: ((aGRPCWireReader messageAt: 7) integerAt: 1) equals: anInteger
]

{ #category : 'helpers' }
GRPCReflectionServiceTest >> exampleSet [
	"two.proto imports one.proto, and adds the field 100 to its message."

	^ GRPCWireWriter streamContents: [ :set |
			  set
				  message: [ :file |
						  file
							  string: 'one.proto' at: 1;
							  string: 'demo' at: 2;
							  message: [ :message |
									  message
										  string: 'Outer' at: 1;
										  message: [ :field | field string: 'size' at: 1 ] at: 2;
										  message: [ :inner | inner string: 'Inner' at: 1 ] at: 3 ]
							  at: 4;
							  message: [ :enum |
									  enum
										  string: 'Color' at: 1;
										  message: [ :value | value string: 'RED' at: 1 ] at: 2 ]
							  at: 5 ]
				  at: 1;
				  message: [ :file |
						  file
							  string: 'two.proto' at: 1;
							  string: 'one.proto' at: 3;
							  message: [ :service |
									  service
										  string: 'Echo' at: 1;
										  message: [ :method | method string: 'Say' at: 1 ] at: 2 ]
							  at: 6;
							  message: [ :extension |
									  extension
										  string: 'more' at: 1;
										  string: '.demo.Outer' at: 2;
										  integer: 100 at: 3 ]
							  at: 7 ]
				  at: 1 ]
]

{ #category : 'helpers' }
GRPCReflectionServiceTest >> fileNamesIn: aGRPCWireReader [

	^ ((aGRPCWireReader messageAt: 4) allBytesAt: 1) collect: [ :each | (GRPCWireReader on: each) stringAt: 1 ]
]

{ #category : 'helpers' }
GRPCReflectionServiceTest >> reflectDuring: aBlock [

	^ self channel
		  openStream: ((GRPCRequest service: 'grpc.reflection.v1.ServerReflection' method: 'ServerReflectionInfo')
				   timeoutNanos: 5 * 1000 * 1000 * 1000;
				   yourself)
		  during: aBlock
]

{ #category : 'running' }
GRPCReflectionServiceTest >> setUp [

	super setUp.
	server
		addService: GRPCHealthService new;
		addService: GRPCReflectionService new;
		addFileDescriptorSet: self exampleSet;
		start
]

{ #category : 'tests' }
GRPCReflectionServiceTest >> testAnswerRepeatsTheRequest [

	| answer |
	answer := self ask: [ :request |
			          request
				          string: 'localhost' at: 1;
				          string: '' at: 7 ].
	self assert: (answer stringAt: 1) equals: 'localhost'.
	self assert: ((answer messageAt: 2) stringAt: 1) equals: 'localhost'
]

{ #category : 'tests' }
GRPCReflectionServiceTest >> testDamagedDescription [

	self should: [ server addFileDescriptorSet: #[ 10 9 1 ] ] raise: GRPCProtocolError
]

{ #category : 'tests' }
GRPCReflectionServiceTest >> testDamagedRequest [

	self reflectDuring: [ :call |
			call send: #[ 58 200 1 ].
			self assert: call receive isNil.
			self assert: call status code equals: 13 ].
	self assertEmpty: errors
]

{ #category : 'tests' }
GRPCReflectionServiceTest >> testEmptyRequest [

	self assert: (self ask: [ :request |  ]) isError: 3
]

{ #category : 'tests' }
GRPCReflectionServiceTest >> testExtensions [

	| answer |
	answer := self ask: [ :request |
			          request
				          message: [ :extension |
						          extension
							          string: 'demo.Outer' at: 1;
							          integer: 100 at: 2 ]
				          at: 5 ].
	self assert: (self fileNamesIn: answer) first equals: 'two.proto'.
	answer := self ask: [ :request | request string: 'demo.Outer' at: 6 ].
	self assert: ((answer messageAt: 5) stringAt: 1) equals: 'demo.Outer'.
	self assert: ((answer messageAt: 5) integerAt: 2) equals: 100.
	self assert: (self ask: [ :request | request string: 'demo.None' at: 6 ]) isError: 5
]

{ #category : 'tests' }
GRPCReflectionServiceTest >> testFileByName [

	self assert: (self fileNamesIn: (self ask: [ :request | request string: 'one.proto' at: 3 ])) equals: #( 'one.proto' ).
	self
		assert: (self fileNamesIn: (self ask: [ :request | request string: 'two.proto' at: 3 ]))
		equals: #( 'two.proto' 'one.proto' ).
	self assert: (self ask: [ :request | request string: 'none.proto' at: 3 ]) isError: 5
]

{ #category : 'tests' }
GRPCReflectionServiceTest >> testFileBySymbol [

	#( 'demo.Outer' 'demo.Outer.size' 'demo.Outer.Inner' 'demo.Color' 'demo.RED' ) do: [ :each |
		self assert: (self fileNamesIn: (self ask: [ :request | request string: each at: 4 ])) equals: #( 'one.proto' ) ].
	#( 'Echo' 'Echo.Say' 'more' ) do: [ :each |
		self assert: (self fileNamesIn: (self ask: [ :request | request string: each at: 4 ])) first equals: 'two.proto' ].
	self assert: (self ask: [ :request | request string: 'demo.None' at: 4 ]) isError: 5
]

{ #category : 'tests' }
GRPCReflectionServiceTest >> testFileIsSentOnce [

	self reflectDuring: [ :call |
			self assert: (self fileNamesIn: (self ask: [ :request | request string: 'one.proto' at: 3 ] on: call)) equals: #( 'one.proto' ).
			self assert: (self fileNamesIn: (self ask: [ :request | request string: 'two.proto' at: 3 ] on: call)) equals: #( 'two.proto' ) ]
]

{ #category : 'tests' }
GRPCReflectionServiceTest >> testFilesOfTheServer [
	"The descriptions of my own services are in the package."

	self
		assert: (self fileNamesIn: (self ask: [ :request | request string: 'grpc.health.v1.Health.Watch' at: 4 ]))
		equals: #( 'grpc/health/v1/health.proto' ).
	self
		assert: (self fileNamesIn: (self ask: [ :request | request string: 'grpc.reflection.v1.ServerReflection' at: 4 ]))
		equals: #( 'grpc/reflection/v1/reflection.proto' )
]

{ #category : 'tests' }
GRPCReflectionServiceTest >> testOlderName [
	"Some tools ask only for v1alpha."

	| answer request |
	request := GRPCWireWriter streamContents: [ :writer | writer string: 'grpc.reflection.v1alpha.ServerReflection' at: 4 ].
	self channel
		openStream: ((GRPCRequest service: 'grpc.reflection.v1alpha.ServerReflection' method: 'ServerReflectionInfo')
				 timeoutNanos: 5 * 1000 * 1000 * 1000;
				 yourself)
		during: [ :call |
				call send: request.
				answer := GRPCWireReader on: call receive ].
	self assert: (self fileNamesIn: answer) equals: #( 'grpc/reflection/v1alpha/reflection.proto' )
]

{ #category : 'tests' }
GRPCReflectionServiceTest >> testServices [
	"Those that can be called, described or not"

	| answer |
	server service: 'demo.Bare' method: 'Say' unary: [ :message | message ].
	answer := self ask: [ :request | request string: '' at: 7 ].
	self
		assert: (((answer messageAt: 6) allMessagesAt: 1) collect: [ :each | each stringAt: 1 ])
		equals:
		#( 'demo.Bare' 'grpc.health.v1.Health' 'grpc.reflection.v1.ServerReflection' 'grpc.reflection.v1alpha.ServerReflection' )
]
