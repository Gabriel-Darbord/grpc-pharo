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

	self baselineHTTP2: spec.
	spec
		package: 'GRPC-Core';
		package: 'GRPC-HTTP2' with: [ spec requires: #( 'GRPC-Core' 'HTTP2Client' ) ];
		package: 'GRPC-Server' with: [ spec requires: #( 'GRPC-HTTP2' 'HTTP2Server' ) ];
		package: 'GRPC-Tests' with: [ spec requires: #( 'GRPC-HTTP2' 'HTTP2Tests' ) ];
		package: 'GRPC-Server-Tests' with: [ spec requires: #( 'GRPC-Server' 'GRPC-Tests' ) ].

	spec
		group: 'default' with: #( 'core' );
		group: 'core' with: #( 'GRPC-Core' 'GRPC-HTTP2' );
		group: 'server' with: #( 'core' 'GRPC-Server' );
		group: 'tests' with: #( 'GRPC-Tests' 'GRPC-Server-Tests' );
		group: 'all' with: #( 'default' 'server' 'tests' )
]

{ #category : 'baselines' }
BaselineOfGRPC >> baselineHTTP2: spec [
	"The two sides of HTTP/2 and what both need, at one commit. A client does not load the server. My tests make certificates and strange peers with the tests of HTTP/2."

	self baselineHTTP2: spec as: 'HTTP2Client' loading: 'client'.
	self baselineHTTP2: spec as: 'HTTP2Server' loading: 'server'.
	self baselineHTTP2: spec as: 'HTTP2Tests' loading: 'tests'
]

{ #category : 'baselines' }
BaselineOfGRPC >> baselineHTTP2: spec as: aProjectName loading: aGroupName [

	spec baseline: aProjectName with: [
			spec
				className: 'BaselineOfHTTP2';
				loads: { aGroupName };
				repository: self http2Repository ]
]

{ #category : 'baselines' }
BaselineOfGRPC >> http2Repository [
	"With the commit of pharo-http2 that this version is tested with"

	^ 'github://Gabriel-Darbord/pharo-http2:a4e9ac640ebf2675853a4cf47cb4bc3990dea97f/src'
]
