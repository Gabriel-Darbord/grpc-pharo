"
I am one thing that the answer of a case must hold: its name, the value expected, and a block that reads the value from a GRPCResponse.

	observation := GRPCInteropObservation
		               named: 'status'
		               expect: 'OK'
		               by: [ :response | response status codeName ].
	observation isMetBy: (GRPCResponse new status: GRPCStatus ok)

I write the values in STON, which keeps a text with line ends on one line.
"
Class {
	#name : 'GRPCInteropObservation',
	#superclass : 'Object',
	#instVars : [
		'name',
		'expectedValue',
		'reader'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropObservation class >> named: aString expect: anObject by: aBlock [

	^ self new
		  setName: aString expectedValue: anObject reader: aBlock;
		  yourself
]

{ #category : 'reporting' }
GRPCInteropObservation >> expectedText [

	^ self textOf: expectedValue
]

{ #category : 'testing' }
GRPCInteropObservation >> isMetBy: aGRPCResponse [

	^ (self valueIn: aGRPCResponse) = expectedValue
]

{ #category : 'initialization' }
GRPCInteropObservation >> setName: aString expectedValue: anObject reader: aBlock [

	name := aString.
	expectedValue := anObject.
	reader := aBlock
]

{ #category : 'reporting' }
GRPCInteropObservation >> textIn: aGRPCResponse [

	^ self textOf: (self valueIn: aGRPCResponse)
]

{ #category : 'private' }
GRPCInteropObservation >> textOf: anObject [

	^ '{1} `{2}`' format: {
		  name.
		  (STON toString: anObject) }
]

{ #category : 'private' }
GRPCInteropObservation >> valueIn: aGRPCResponse [
	"An answer that cannot be read is a value too, and never the one expected."

	^ [ reader value: aGRPCResponse ]
		  on: Error
		  do: [ :error | 'unreadable: {1}' format: { error description } ]
]
