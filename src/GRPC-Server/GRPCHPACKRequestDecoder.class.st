"
I read the header blocks of the requests of one connection, and keep no more of a block than I am allowed.

	decoder := GRPCHPACKRequestDecoder maximumListSize: 64 * 1024.
	decoder decodeHeaderBlock: #[ 16r82 ]. ""an Array with ':method' -> 'GET'""
	decoder isTooLarge ""false""

A block can be refused for its size, or for a name in uppercase. I still read it to its end, because the blocks that follow refer to it.
"
Class {
	#name : 'GRPCHPACKRequestDecoder',
	#superclass : 'GRPCHPACKDecoder',
	#instVars : [
		'maximumListSize',
		'listSize'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'instance creation' }
GRPCHPACKRequestDecoder class >> maximumListSize: anInteger [
	"In bytes, as RFC 9113 counts them in 6.5.2: 32 for each header, with its name and its value"

	^ self new
		  maximumListSize: anInteger;
		  yourself
]

{ #category : 'private' }
GRPCHPACKRequestDecoder >> addDecodedField: aGRPCHPACKHeaderField [
	"A few bytes can name a large header of the table many times, so I count before I keep."

	listSize := listSize + aGRPCHPACKHeaderField hpackSize.
	self isTooLarge ifFalse: [ super addDecodedField: aGRPCHPACKHeaderField ]
]

{ #category : 'private' }
GRPCHPACKRequestDecoder >> checkLowercaseName: aString [
	"An uppercase name ends one request, and not the connection. GRPCHTTP2RequestHeaders finds it once the block is read."

	
]

{ #category : 'accessing' }
GRPCHPACKRequestDecoder >> decodeHeaderBlock: aByteArray [

	listSize := 0.
	^ super decodeHeaderBlock: aByteArray
]

{ #category : 'initialization' }
GRPCHPACKRequestDecoder >> initialize [

	super initialize.
	listSize := 0
]

{ #category : 'testing' }
GRPCHPACKRequestDecoder >> isTooLarge [
	"Whether the last block held more than I may keep"

	^ listSize > maximumListSize
]

{ #category : 'accessing' }
GRPCHPACKRequestDecoder >> maximumListSize: anInteger [

	maximumListSize := anInteger
]
