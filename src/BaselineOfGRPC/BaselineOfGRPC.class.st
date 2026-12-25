"
I say how to load the library. The default group is the client. The group server adds the server, and the group all adds the tests of both.

	Metacello new
		baseline: 'GRPC';
		repository: 'github://Gabriel-Darbord/grpc-pharo/src';
		load: 'server'
"
Class {
	#name : 'BaselineOfGRPC',
	#superclass : 'BaselineOf',
	#category : 'BaselineOfGRPC',
	#package : 'BaselineOfGRPC'
}

{ #category : 'baselines' }
BaselineOfGRPC >> baseline: spec [

	<baseline>
	spec for: #common do: [ self baselineCommon: spec ]
]

{ #category : 'baselines' }
BaselineOfGRPC >> baselineCommon: spec [

	spec
		package: 'GRPC-Core';
		package: 'GRPC-HTTP2' with: [ spec requires: #( 'GRPC-Core' ) ];
		package: 'GRPC-Server' with: [ spec requires: #( 'GRPC-HTTP2' ) ];
		package: 'GRPC-Tests' with: [ spec requires: #( 'GRPC-Core' 'GRPC-HTTP2' ) ];
		package: 'GRPC-Server-Tests' with: [ spec requires: #( 'GRPC-Server' 'GRPC-Tests' ) ].

	spec
		group: 'default' with: #( 'core' );
		group: 'core' with: #( 'GRPC-Core' 'GRPC-HTTP2' );
		group: 'server' with: #( 'core' 'GRPC-Server' );
		group: 'tests' with: #( 'GRPC-Tests' 'GRPC-Server-Tests' );
		group: 'all' with: #( 'default' 'server' 'tests' )
]
