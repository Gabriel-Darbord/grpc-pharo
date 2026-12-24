"
I am the description of one .proto file, as protoc writes it: a FileDescriptorProto. I know the names that the file declares, and the files it imports.

	(GRPCFileDescriptor on: bytes) symbols. ""#( 'demo.Echo' 'demo.Echo.Say' 'demo.Text' 'demo.Text.text' )""

#extensions has the number of each field that the file adds to a message of another one, under the name of that message.
"
Class {
	#name : 'GRPCFileDescriptor',
	#superclass : 'Object',
	#instVars : [
		'bytes',
		'name',
		'dependencies',
		'symbols',
		'extensions'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'instance creation' }
GRPCFileDescriptor class >> on: aByteArray [

	^ self new
		  setBytes: aByteArray;
		  yourself
]

{ #category : 'private' }
GRPCFileDescriptor >> addEnum: aGRPCWireReader in: scopeString [
	"The names of the values belong to the scope of the enum, not to the enum."

	self addNameOf: aGRPCWireReader in: scopeString.
	self addNamesOf: (aGRPCWireReader allMessagesAt: 2) in: scopeString
]

{ #category : 'private' }
GRPCFileDescriptor >> addExtension: aGRPCWireReader in: scopeString [

	| type |
	self addNameOf: aGRPCWireReader in: scopeString.
	type := (aGRPCWireReader stringAt: 2) withoutPrefix: '.'.
	(extensions at: type ifAbsentPut: [ OrderedCollection new ]) add: (aGRPCWireReader integerAt: 3)
]

{ #category : 'private' }
GRPCFileDescriptor >> addMessage: aGRPCWireReader in: scopeString [

	| scope |
	scope := self addNameOf: aGRPCWireReader in: scopeString.
	self addNamesOf: (aGRPCWireReader allMessagesAt: 2) in: scope.
	self addNamesOf: (aGRPCWireReader allMessagesAt: 8) in: scope.
	(aGRPCWireReader allMessagesAt: 3) do: [ :each | self addMessage: each in: scope ].
	(aGRPCWireReader allMessagesAt: 4) do: [ :each | self addEnum: each in: scope ].
	(aGRPCWireReader allMessagesAt: 6) do: [ :each | self addExtension: each in: scope ]
]

{ #category : 'private' }
GRPCFileDescriptor >> addNameOf: aGRPCWireReader in: scopeString [
	"In all of these descriptions, the first field is the name. Answers it with its scope."

	| symbol |
	symbol := self nameOf: aGRPCWireReader in: scopeString.
	symbols add: symbol.
	^ symbol
]

{ #category : 'private' }
GRPCFileDescriptor >> addNamesOf: readers in: scopeString [

	readers do: [ :each | self addNameOf: each in: scopeString ]
]

{ #category : 'private' }
GRPCFileDescriptor >> addService: aGRPCWireReader in: scopeString [

	| scope |
	scope := self addNameOf: aGRPCWireReader in: scopeString.
	self addNamesOf: (aGRPCWireReader allMessagesAt: 2) in: scope
]

{ #category : 'accessing' }
GRPCFileDescriptor >> bytes [

	^ bytes
]

{ #category : 'accessing' }
GRPCFileDescriptor >> dependencies [
	"The names of the files that this one imports"

	^ dependencies
]

{ #category : 'accessing' }
GRPCFileDescriptor >> extensionsOf: aString [
	"The numbers of the fields that the file adds to a message"

	^ extensions at: aString ifAbsent: [ #(  ) ]
]

{ #category : 'initialization' }
GRPCFileDescriptor >> initialize [

	super initialize.
	symbols := Set new.
	extensions := Dictionary new
]

{ #category : 'accessing' }
GRPCFileDescriptor >> name [

	^ name
]

{ #category : 'private' }
GRPCFileDescriptor >> nameOf: aGRPCWireReader in: scopeString [

	| string |
	string := aGRPCWireReader stringAt: 1.
	scopeString ifEmpty: [ ^ string ].
	^ '.' join: {
			  scopeString.
			  string }
]

{ #category : 'initialization' }
GRPCFileDescriptor >> setBytes: aByteArray [

	| reader package |
	bytes := aByteArray.
	reader := GRPCWireReader on: aByteArray.
	name := reader stringAt: 1.
	package := reader stringAt: 2.
	dependencies := reader allStringsAt: 3.
	(reader allMessagesAt: 4) do: [ :each | self addMessage: each in: package ].
	(reader allMessagesAt: 5) do: [ :each | self addEnum: each in: package ].
	(reader allMessagesAt: 6) do: [ :each | self addService: each in: package ].
	(reader allMessagesAt: 7) do: [ :each | self addExtension: each in: package ]
]

{ #category : 'accessing' }
GRPCFileDescriptor >> symbols [
	"The names that the file declares, each with its scope"

	^ symbols
]
