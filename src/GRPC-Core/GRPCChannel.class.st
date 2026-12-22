"
I am what a client keeps for a server: where it is, how it is reached, and what every request to it carries.

	channel := GRPCChannel
		           endpoint: (GRPCEndpoint fromString: 'http://127.0.0.1:4317')
		           transport: GRPCHTTP2Transport new.
	channel defaultMetadata addKey: 'x-tenant' value: 'blue'.
	response := channel executeUnaryRequest: aGRPCRequest

I hold no connection, so I need not be closed.
"
Class {
	#name : 'GRPCChannel',
	#superclass : 'Object',
	#instVars : [
		'endpoint',
		'transport',
		'defaultMetadata',
		'userAgent'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'instance creation' }
GRPCChannel class >> endpoint: aGRPCEndpoint transport: aGRPCTransport [

	^ self new
		  endpoint: aGRPCEndpoint;
		  transport: aGRPCTransport;
		  yourself
]

{ #category : 'accessing' }
GRPCChannel >> defaultMetadata [

	^ defaultMetadata
]

{ #category : 'accessing' }
GRPCChannel >> defaultMetadata: aGRPCMetadata [

	defaultMetadata := aGRPCMetadata
]

{ #category : 'accessing' }
GRPCChannel >> endpoint [

	^ endpoint
]

{ #category : 'accessing' }
GRPCChannel >> endpoint: aGRPCEndpoint [

	endpoint := aGRPCEndpoint
]

{ #category : 'executing' }
GRPCChannel >> executeUnaryRequest: aGRPCRequest [

	^ self transport
		  executeUnaryRequest: aGRPCRequest
		  endpoint: self endpoint
		  defaultMetadata: self defaultMetadata
		  userAgent: self userAgent
]

{ #category : 'initialization' }
GRPCChannel >> initialize [

	super initialize.
	defaultMetadata := GRPCMetadata new.
	userAgent := 'grpc-pharo/0.1.0'
]

{ #category : 'accessing' }
GRPCChannel >> transport [

	^ transport
]

{ #category : 'accessing' }
GRPCChannel >> transport: aGRPCTransport [

	transport := aGRPCTransport
]

{ #category : 'accessing' }
GRPCChannel >> userAgent [

	^ userAgent
]

{ #category : 'accessing' }
GRPCChannel >> userAgent: aString [

	userAgent := aString
]
