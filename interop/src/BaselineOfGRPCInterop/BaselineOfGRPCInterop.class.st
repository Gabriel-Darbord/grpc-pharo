"
I load the interoperability harness. The grpc-pharo of the same checkout must be loaded before me, with its server:

	Metacello new
		baseline: 'GRPC';
		repository: 'tonel://grpc-pharo/src';
		load: 'server'.
	Metacello new
		baseline: 'GRPCInterop';
		repository: 'tonel://grpc-pharo/interop/src';
		load

The baseline of the library does not know me, so nobody who loads grpc-pharo gets the harness.
"
Class {
	#name : 'BaselineOfGRPCInterop',
	#superclass : 'BaselineOf',
	#category : 'BaselineOfGRPCInterop',
	#package : 'BaselineOfGRPCInterop'
}

{ #category : 'baselines' }
BaselineOfGRPCInterop >> baseline: spec [

	<baseline>
	spec for: #common do: [ self baselineCommon: spec ]
]

{ #category : 'baselines' }
BaselineOfGRPCInterop >> baselineCommon: spec [

	spec
		package: 'GRPC-Interop';
		package: 'GRPC-Interop-Tests' with: [ spec requires: #( 'GRPC-Interop' ) ]
]
