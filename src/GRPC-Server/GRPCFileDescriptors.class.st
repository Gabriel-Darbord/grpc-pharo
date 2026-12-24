"
I hold the descriptions of the .proto files that a server knows, for GRPCReflectionService to look up.

	descriptors := GRPCFileDescriptors new withAll: fileDescriptorSet.
	(descriptors fileDeclaring: 'demo.Echo') name. ""'echo.proto'""

I never change: #withAll: answers another one, so a call can go on reading me while a service is added.
"
Class {
	#name : 'GRPCFileDescriptors',
	#superclass : 'Object',
	#instVars : [
		'files'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'private' }
GRPCFileDescriptors >> addWithImports: aGRPCFileDescriptor to: anOrderedCollection [
	"Each file once, although two can import the same one, or a damaged description itself"

	(anOrderedCollection includes: aGRPCFileDescriptor) ifTrue: [ ^ self ].
	anOrderedCollection add: aGRPCFileDescriptor.
	aGRPCFileDescriptor dependencies do: [ :each |
		files at: each ifPresent: [ :file | self addWithImports: file to: anOrderedCollection ] ]
]

{ #category : 'accessing' }
GRPCFileDescriptors >> extensionsOf: aString [

	^ (files values flatCollect: [ :each | each extensionsOf: aString ]) sorted
]

{ #category : 'accessing' }
GRPCFileDescriptors >> fileDeclaring: aString [
	"nil when no file declares the name"

	^ files detect: [ :each | each symbols includes: aString ] ifNone: [ nil ]
]

{ #category : 'accessing' }
GRPCFileDescriptors >> fileExtending: aString with: anInteger [

	^ files detect: [ :each | (each extensionsOf: aString) includes: anInteger ] ifNone: [ nil ]
]

{ #category : 'accessing' }
GRPCFileDescriptors >> fileNamed: aString [

	^ files at: aString ifAbsent: [ nil ]
]

{ #category : 'initialization' }
GRPCFileDescriptors >> initialize [

	super initialize.
	files := Dictionary new
]

{ #category : 'initialization' }
GRPCFileDescriptors >> setFiles: aDictionary [

	files := aDictionary
]

{ #category : 'copying' }
GRPCFileDescriptors >> withAll: aByteArray [
	"The bytes are a FileDescriptorSet. A file of a name that I have replaces mine."

	| changed |
	changed := files copy.
	((GRPCWireReader on: aByteArray) allBytesAt: 1) do: [ :each |
			| file |
			file := GRPCFileDescriptor on: each.
			changed at: file name put: file ].
	^ self class new
		  setFiles: changed;
		  yourself
]

{ #category : 'accessing' }
GRPCFileDescriptors >> withImports: aGRPCFileDescriptor [
	"The file, and those that a reader of it needs, as far as I have them"

	| result |
	result := OrderedCollection new.
	self addWithImports: aGRPCFileDescriptor to: result.
	^ result
]
