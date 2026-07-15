Class {
	#name : 'GRPCEndpoint',
	#superclass : 'Object',
	#instVars : [
		'scheme',
		'host',
		'port'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'instance creation' }
GRPCEndpoint class >> fromString: aString [

	^ self fromZnUrl: (ZnUrl fromString: aString)
]

{ #category : 'instance creation' }
GRPCEndpoint class >> fromZnUrl: aZnUrl [

	^ self
		scheme: aZnUrl scheme
		host: aZnUrl host
		port: aZnUrl port
]

{ #category : 'instance creation' }
GRPCEndpoint class >> scheme: aSchemeString host: aHostString port: anIntegerOrNil [

	^ self new
		scheme: aSchemeString;
		host: aHostString;
		port: anIntegerOrNil;
		yourself
]

{ #category : 'accessing' }
GRPCEndpoint >> authority [

	(self port isNil or: [ self port = self defaultPort ])
		ifTrue: [ ^ self host ].
	^ String streamContents: [ :stream |
		stream
			nextPutAll: self host;
			nextPut: $:;
			print: self port ]
]

{ #category : 'private' }
GRPCEndpoint >> defaultPort [

	self scheme = 'http' ifTrue: [ ^ 80 ].
	self scheme = 'https' ifTrue: [ ^ 443 ].
	^ nil
]

{ #category : 'accessing' }
GRPCEndpoint >> host [

	^ host
]

{ #category : 'accessing' }
GRPCEndpoint >> host: aString [

	host := aString
]

{ #category : 'testing' }
GRPCEndpoint >> isSecure [

	^ self scheme = 'https'
]

{ #category : 'accessing' }
GRPCEndpoint >> port [

	^ port
]

{ #category : 'accessing' }
GRPCEndpoint >> port: anIntegerOrNil [

	port := anIntegerOrNil
]

{ #category : 'accessing' }
GRPCEndpoint >> scheme [

	^ scheme
]

{ #category : 'accessing' }
GRPCEndpoint >> scheme: aString [

	scheme := aString ifNil: [ 'http' ]
]
