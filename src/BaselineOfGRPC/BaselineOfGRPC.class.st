"
I say how to load the library. The default group is what a program needs; the group all adds the tests.

	Metacello new
		baseline: 'GRPC';
		repository: 'github://Gabriel-Darbord/grpc-pharo/src';
		load: 'all'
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
		package: 'GRPC-Tests' with: [ spec requires: #( 'GRPC-Core' 'GRPC-HTTP2' ) ].

	spec
		group: 'default' with: #( 'core' );
		group: 'core' with: #( 'GRPC-Core' 'GRPC-HTTP2' );
		group: 'tests' with: #( 'GRPC-Tests' );
		group: 'all' with: #( 'default' 'tests' )
]
