"
I am one key of a GRPCMetadata with one value. I know how the value is written in an HTTP header: bytes become base64.

	(GRPCMetadataEntry key: 'x-trace-bin' value: #[ 1 2 3 ]) httpHeaderValues
"
Class {
	#name : 'GRPCMetadataEntry',
	#superclass : 'Object',
	#instVars : [
		'key',
		'value'
	],
	#category : 'GRPC-Core',
	#package : 'GRPC-Core'
}

{ #category : 'instance creation' }
GRPCMetadataEntry class >> key: aString value: anObject [

	^ self new
		  key: aString;
		  value: anObject;
		  yourself
]

{ #category : 'private' }
GRPCMetadataEntry >> base64Encoder [

	^ ZnBase64Encoder new
		  noPadding;
		  yourself
]

{ #category : 'accessing' }
GRPCMetadataEntry >> httpHeaderValues [

	self isBinary ifFalse: [ ^ { self value } ].
	^ { (self base64Encoder encode: self value) }
]

{ #category : 'testing' }
GRPCMetadataEntry >> isBinary [

	^ self key endsWith: '-bin'
]

{ #category : 'accessing' }
GRPCMetadataEntry >> key [

	^ key
]

{ #category : 'accessing' }
GRPCMetadataEntry >> key: aString [

	key := aString
]

{ #category : 'evaluating' }
GRPCMetadataEntry >> value [

	^ value
]

{ #category : 'accessing' }
GRPCMetadataEntry >> value: anObject [

	value := anObject
]
