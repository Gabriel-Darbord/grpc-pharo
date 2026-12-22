"
I decode the header blocks of https://github.com/http2jp/hpack-test-case, which several HPACK encoders wrote from the same headers. One file is a story: its blocks belong to one connection, and share their table.

I also encode the plain headers of the directory raw-data with the encoder of this library, and decode the result.

	(GRPCInteropHeaderCases in: 'hpack-test-case' asFileReference) run; failures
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
GRPCInteropHeaderCases class >> in: aFileReference [

	^ self new setDirectory: aFileReference
]

{ #category : 'private' }
GRPCInteropHeaderCases >> associationsOf: dictionaries [

	^ dictionaries collect: [ :each | each associations first key asString -> each associations first value ] as: Array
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

{ #category : 'initialization' }
GRPCInteropHeaderCases >> initialize [

	super initialize.
	counts := OrderedDictionary new.
	failures := OrderedCollection new
]

{ #category : 'running' }
GRPCInteropHeaderCases >> run [

	((directory directories reject: [ :each | each basename beginsWith: '.' ]) sorted: [ :a :b | a basename <= b basename ])
		do: [ :encoder |
			((encoder files select: [ :each | each extension = 'json' ]) sorted: [ :a :b | a basename <= b basename ]) do: [ :story |
				self runStory: story of: encoder basename ] ]
]

{ #category : 'private' }
GRPCInteropHeaderCases >> runCase: aDictionary encoder: aGRPCHPACKEncoder decoder: aGRPCHPACKDecoder [

	| block expected |
	expected := self associationsOf: (aDictionary at: 'headers').
	(aDictionary at: 'header_table_size' ifAbsent: [ nil ]) ifNotNil: [ :size | aGRPCHPACKDecoder headerTableSizeSetting: size ].
	block := aDictionary
		         at: 'wire'
		         ifPresent: [ :wire | ByteArray readHexFrom: wire ]
		         ifAbsent: [ aGRPCHPACKEncoder encodeHeaderBlock: expected ].
	(aGRPCHPACKDecoder decodeHeaderBlock: block) = expected ifFalse: [ Error signal: 'other headers than expected' ]
]

{ #category : 'private' }
GRPCInteropHeaderCases >> runStory: aFileReference of: encoderName [

	| decoder encoder |
	decoder := GRPCHPACKDecoder new.
	encoder := GRPCHPACKEncoder new.
	((STONJSON fromString: aFileReference contents) at: 'cases') doWithIndex: [ :case :index |
		[ self runCase: case encoder: encoder decoder: decoder ] on: Error do: [ :error |
			failures add: encoderName , '/' , aFileReference basename , ', block ' , (index - 1) printString , ': ' , error description.
			^ self ].
		counts at: encoderName put: (counts at: encoderName ifAbsent: [ 0 ]) + 1 ]
]

{ #category : 'initialization' }
GRPCInteropHeaderCases >> setDirectory: aFileReference [

	directory := aFileReference
]
