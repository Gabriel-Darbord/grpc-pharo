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
		package: 'GRPC-Tests' with: [ spec requires: #( 'GRPC-Core' ) ].

	spec
		group: 'default' with: #( 'core' );
		group: 'core' with: #( 'GRPC-Core' );
		group: 'tests' with: #( 'GRPC-Tests' );
		group: 'all' with: #( 'default' 'tests' )
]
