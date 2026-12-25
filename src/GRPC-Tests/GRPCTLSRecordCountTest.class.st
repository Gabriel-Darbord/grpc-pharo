"
I test how records of TLS are counted, in pieces of every size.

	GRPCTLSRecordCountTest run: #testDataAllowsMore
"
Class {
	#name : 'GRPCTLSRecordCountTest',
	#superclass : 'TestCase',
	#instVars : [
		'count'
	],
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'helpers' }
GRPCTLSRecordCountTest >> add: anInteger recordsOf: size inPiecesOf: pieceSize [

	| bytes record |
	record := #[ 23 3 3 ] , {
		          (size // 256).
		          (size \\ 256) } asByteArray , (ByteArray new: size withAll: 23).
	bytes := ByteArray streamContents: [ :out | anInteger timesRepeat: [ out nextPutAll: record ] ].
	1 to: bytes size by: pieceSize do: [ :start |
			| piece |
			piece := bytes copyFrom: start to: (start + pieceSize - 1 min: bytes size).
			count add: piece , #[ 255 255 ] size: piece size ]
]

{ #category : 'running' }
GRPCTLSRecordCountTest >> setUp [

	super setUp.
	count := GRPCTLSRecordCount new
]

{ #category : 'tests' }
GRPCTLSRecordCountTest >> testCountsPiecesOfEverySize [

	| most |
	most := GRPCTLSRecordCount maximumWithoutData.
	#( 1 2 3 4 5 6 7 100 304 305 306 1000 100000 ) do: [ :pieceSize |
			#( 0 1 22 300 ) do: [ :size |
					count := GRPCTLSRecordCount new.
					self add: most recordsOf: size inPiecesOf: pieceSize.
					self deny: count isExcessive.
					self add: 1 recordsOf: size inPiecesOf: pieceSize.
					self assert: count isExcessive ] ]
]

{ #category : 'tests' }
GRPCTLSRecordCountTest >> testDataAllowsMore [

	self add: 2000 + GRPCTLSRecordCount maximumWithoutData + 2 recordsOf: 1 inPiecesOf: 1000.
	2000 timesRepeat: [ count noteData ].
	self deny: count isExcessive.
	self add: 1 recordsOf: 1 inPiecesOf: 1000.
	self assert: count isExcessive
]
