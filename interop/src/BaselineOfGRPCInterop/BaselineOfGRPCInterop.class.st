"
I load the interoperability harness on top of the grpc-pharo of the same checkout.
The library's own baseline does not know me: nobody who loads grpc-pharo gets the harness.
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
	spec for: #common do: [
		spec
			package: 'GRPC-Interop';
			package: 'GRPC-Interop-Tests' with: [ spec requires: #( 'GRPC-Interop' ) ] ]
]
