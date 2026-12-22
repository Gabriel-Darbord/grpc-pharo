"
I am a place in the library's source: a method, and a piece of its text. I find my line in the Tonel file each time the report is written, so that a link never points at what used to be there. When the text is gone I say so, for the cause that names me must then be read again.
"
Class {
	#name : 'GRPCInteropPlace',
	#superclass : 'Object',
	#instVars : [
		'package',
		'signature',
		'text',
		'comment'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropPlace class >> package: aString signature: signatureString text: textString comment: commentString [

	^ self new
		  setPackage: aString
		  signature: signatureString
		  text: textString
		  comment: commentString
]

{ #category : 'private' }
GRPCInteropPlace >> lineIn: aFileReference [
	"The first line that holds my text, from the start of my method on"

	| lines start |
	aFileReference exists ifFalse: [ ^ nil ].
	lines := aFileReference contents lines.
	start := lines detectIndex: [ :each | each beginsWith: signature , ' [' ] ifNone: [ ^ nil ].
	(start to: lines size) do: [ :index |
		((lines at: index) includesSubstring: text) ifTrue: [ ^ index ].
		(lines at: index) = ']' ifTrue: [ ^ nil ] ].
	^ nil
]

{ #category : 'reporting' }
GRPCInteropPlace >> markdownFrom: aFileReference [
	"A list item that links to me. The directory is the root of the checkout; the report lies one level below it."

	| path |
	path := 'src/' , package , '/' , (signature copyUpTo: Character space) , '.class.st'.
	^ String streamContents: [ :stream |
		  (self lineIn: aFileReference / path)
			  ifNil: [ stream << '- **Not found any more, read the cause again:** `' << signature << '`, `' << text << '`' ]
			  ifNotNil: [ :line | stream << '- [`' << signature << '`, line ' << line printString << '](../' << path << '#L' << line printString << ')' ].
		  stream << ': ' << comment ]
]

{ #category : 'initialization' }
GRPCInteropPlace >> setPackage: aString signature: signatureString text: textString comment: commentString [

	package := aString.
	signature := signatureString.
	text := textString.
	comment := commentString
]
