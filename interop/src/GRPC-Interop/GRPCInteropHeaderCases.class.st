"
With the HPACK of pharo-http2, which this library uses, I decode the header blocks of https://github.com/http2jp/hpack-test-case, which several HPACK encoders wrote from the same headers. One file is a story: its blocks belong to one connection, and share their table.

I also encode the plain headers of the directory raw-data with the encoder of pharo-http2, and decode the result.

	cases := GRPCInteropHeaderCases on: 'hpack-test-case' asFileReference.
	cases run.
	cases failures
"
Class {
	#name : 'GRPCInteropHeaderCases',
	#superclass : 'Object',
	#instVars : [
		'directory',
		'counts',
		'failures'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropHeaderCases class >> on: aFileReference [
	"The directory of a copy of hpack-test-case"

	^ self new
		  setDirectory: aFileReference;
		  yourself
]

{ #category : 'private' }
GRPCInteropHeaderCases >> associationsOf: dictionaries [
	"The file gives each header as a dictionary of one entry, for the same name can come twice."

	^ dictionaries collect: [ :each | each associations first ] as: Array
]

{ #category : 'accessing' }
GRPCInteropHeaderCases >> counts [
	"How many blocks were right, by the name of the encoder that wrote them"

	^ counts
]

{ #category : 'accessing' }
GRPCInteropHeaderCases >> failures [
	"The names of the stories that failed, each with its first error"

	^ failures
]

{ #category : 'testing' }
GRPCInteropHeaderCases >> hasPassed [
	"Finding no story is a failure too."

	^ failures isEmpty and: [ (counts includesKey: 'raw-data') and: [ counts size > 1 ] ]
]

{ #category : 'testing' }
GRPCInteropHeaderCases >> hasPassedEncoder: aString [

	| prefix |
	prefix := aString , '/'.
	^ failures noneSatisfy: [ :each | each beginsWith: prefix ]
]

{ #category : 'initialization' }
GRPCInteropHeaderCases >> initialize [

	super initialize.
	counts := OrderedDictionary new.
	failures := OrderedCollection new
]

{ #category : 'running' }
GRPCInteropHeaderCases >> run [

	(directory directories sorted: #basename ascending)
		reject: [ :each | each basename beginsWith: '.' ]
		thenDo: [ :each | self runEncoderIn: each ]
]

{ #category : 'private' }
GRPCInteropHeaderCases >> runCase: aDictionary encoder: anHPACKEncoder decoder: anHPACKDecoder [
	"Some encoders write null for the size of the table that they did not change."

	| block expected |
	expected := self associationsOf: (aDictionary at: 'headers').
	(aDictionary at: 'header_table_size' ifAbsent: [ nil ]) ifNotNil: [ :size | anHPACKDecoder maximumTableSize: size ].
	block := aDictionary
		         at: 'wire'
		         ifPresent: [ :wire | ByteArray readHexFrom: wire ]
		         ifAbsent: [ anHPACKEncoder encode: (expected collect: [ :each | HPACKHeader name: each key value: each value ]) ].
	((anHPACKDecoder decode: block) collect: [ :each | each asAssociation ]) = expected ifFalse: [ self error: 'other headers than expected' ]
]

{ #category : 'private' }
GRPCInteropHeaderCases >> runEncoderIn: aDirectory [

	(aDirectory files sorted: #basename ascending)
		select: [ :each | each extension = 'json' ]
		thenDo: [ :each | self runStory: each of: aDirectory basename ]
]

{ #category : 'private' }
GRPCInteropHeaderCases >> runStory: aFileReference of: encoderName [

	| decoder encoder |
	decoder := HPACKDecoder new.
	encoder := HPACKEncoder new.
	((STONJSON fromString: aFileReference contents) at: 'cases') doWithIndex: [ :case :index |
		[ self runCase: case encoder: encoder decoder: decoder ]
			on: Error
			do: [ :error |
				failures add: ('{1}/{2}, block {3}: {4}' format: {
					 encoderName.
					 aFileReference basename.
					 (index - 1).
					 error description }).
				^ self ].
		counts at: encoderName update: [ :count | count + 1 ] initial: 1 ]
]

{ #category : 'initialization' }
GRPCInteropHeaderCases >> setDirectory: aFileReference [

	directory := aFileReference
]
