"
I am one header, a name with a value, in a table of HPACK. Each character of mine is one byte as it is sent. #asAssociation answers readable text.

	(GRPCHPACKHeaderField name: 'x-tenant' value: 'blue') hpackSize

My class has the static table, the headers that every connection knows from the start.
"
Class {
	#name : 'GRPCHPACKHeaderField',
	#superclass : 'Object',
	#instVars : [
		'name',
		'value'
	],
	#classVars : [
		'NameToFirstIndex',
		'StaticTable'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHPACKHeaderField class >> name: aNameString value: aValueString [

	^ self new
		  name: aNameString;
		  value: aValueString;
		  yourself
]

{ #category : 'private' }
GRPCHPACKHeaderField class >> nameToFirstIndex [

	NameToFirstIndex ifNotNil: [ ^ NameToFirstIndex ].
	NameToFirstIndex := Dictionary new.
	self staticTable withIndexDo: [ :eachField :index | NameToFirstIndex at: eachField name ifAbsentPut: [ index ] ].
	^ NameToFirstIndex
]

{ #category : 'private' }
GRPCHPACKHeaderField class >> resetCaches [

	StaticTable := nil.
	NameToFirstIndex := nil
]

{ #category : 'private' }
GRPCHPACKHeaderField class >> staticTable [

	StaticTable ifNotNil: [ ^ StaticTable ].
	StaticTable := {
		               (self name: ':authority' value: '').
		               (self name: ':method' value: 'GET').
		               (self name: ':method' value: 'POST').
		               (self name: ':path' value: '/').
		               (self name: ':path' value: '/index.html').
		               (self name: ':scheme' value: 'http').
		               (self name: ':scheme' value: 'https').
		               (self name: ':status' value: '200').
		               (self name: ':status' value: '204').
		               (self name: ':status' value: '206').
		               (self name: ':status' value: '304').
		               (self name: ':status' value: '400').
		               (self name: ':status' value: '404').
		               (self name: ':status' value: '500').
		               (self name: 'accept-charset' value: '').
		               (self name: 'accept-encoding' value: 'gzip, deflate').
		               (self name: 'accept-language' value: '').
		               (self name: 'accept-ranges' value: '').
		               (self name: 'accept' value: '').
		               (self name: 'access-control-allow-origin' value: '').
		               (self name: 'age' value: '').
		               (self name: 'allow' value: '').
		               (self name: 'authorization' value: '').
		               (self name: 'cache-control' value: '').
		               (self name: 'content-disposition' value: '').
		               (self name: 'content-encoding' value: '').
		               (self name: 'content-language' value: '').
		               (self name: 'content-length' value: '').
		               (self name: 'content-location' value: '').
		               (self name: 'content-range' value: '').
		               (self name: 'content-type' value: '').
		               (self name: 'cookie' value: '').
		               (self name: 'date' value: '').
		               (self name: 'etag' value: '').
		               (self name: 'expect' value: '').
		               (self name: 'expires' value: '').
		               (self name: 'from' value: '').
		               (self name: 'host' value: '').
		               (self name: 'if-match' value: '').
		               (self name: 'if-modified-since' value: '').
		               (self name: 'if-none-match' value: '').
		               (self name: 'if-range' value: '').
		               (self name: 'if-unmodified-since' value: '').
		               (self name: 'last-modified' value: '').
		               (self name: 'link' value: '').
		               (self name: 'location' value: '').
		               (self name: 'max-forwards' value: '').
		               (self name: 'proxy-authenticate' value: '').
		               (self name: 'proxy-authorization' value: '').
		               (self name: 'range' value: '').
		               (self name: 'referer' value: '').
		               (self name: 'refresh' value: '').
		               (self name: 'retry-after' value: '').
		               (self name: 'server' value: '').
		               (self name: 'set-cookie' value: '').
		               (self name: 'strict-transport-security' value: '').
		               (self name: 'transfer-encoding' value: '').
		               (self name: 'user-agent' value: '').
		               (self name: 'vary' value: '').
		               (self name: 'via' value: '').
		               (self name: 'www-authenticate' value: '') }.
	^ StaticTable
]

{ #category : 'comparing' }
GRPCHPACKHeaderField >> = anObject [

	self class = anObject class ifFalse: [ ^ false ].
	^ self name = anObject name and: [ self value = anObject value ]
]

{ #category : 'converting' }
GRPCHPACKHeaderField >> asAssociation [

	^ (self decodeText: name) -> (self decodeText: value)
]

{ #category : 'private' }
GRPCHPACKHeaderField >> decodeText: aString [
	"My strings hold one byte in each character. A value that is not UTF-8 is answered as it is."

	^ [ aString asByteArray utf8Decoded ]
		  on: ZnCharacterEncodingError
		  do: [ aString ]
]

{ #category : 'comparing' }
GRPCHPACKHeaderField >> hash [

	^ self name hash bitXor: self value hash
]

{ #category : 'accessing' }
GRPCHPACKHeaderField >> hpackSize [

	^ 32 + self name size + self value size
]

{ #category : 'accessing' }
GRPCHPACKHeaderField >> name [

	^ name
]

{ #category : 'accessing' }
GRPCHPACKHeaderField >> name: aString [

	name := aString
]

{ #category : 'evaluating' }
GRPCHPACKHeaderField >> value [

	^ value
]

{ #category : 'accessing' }
GRPCHPACKHeaderField >> value: aString [

	value := aString
]
