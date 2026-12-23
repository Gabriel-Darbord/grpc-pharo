"
I hold the address of something that OpenSSL allocated for an object, and free it once: when I am asked to, or after the object is garbage collected.

	handle := GRPCOpenSSLHandle
		          on: GRPCLibSSL uniqueInstance newContext
		          library: GRPCLibSSL uniqueInstance
		          freeSelector: #freeContext:
		          owner: anObject.
	handle isFree. ""false""
	handle free

I do not know my owner, for it would then never be collected. In an image that was saved and started again, Pharo makes every address null. Then I am free too, for that memory belonged to a process that has ended.
"
Class {
	#name : 'GRPCOpenSSLHandle',
	#superclass : 'Object',
	#instVars : [
		'address',
		'library',
		'freeSelector'
	],
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'instance creation' }
GRPCOpenSSLHandle class >> on: anExternalAddress library: aLibrary freeSelector: aSelector owner: anObject [

	| handle |
	handle := self new
		          setAddress: anExternalAddress library: aLibrary freeSelector: aSelector;
		          yourself.
	anObject finalizationRegistry add: anObject finalizer: handle.
	^ handle
]

{ #category : 'accessing' }
GRPCOpenSSLHandle >> address [

	^ address
]

{ #category : 'finalization' }
GRPCOpenSSLHandle >> finalize [

	self free
]

{ #category : 'freeing' }
GRPCOpenSSLHandle >> free [

	GRPCOpenSSLLibrary critical: [
			self isFree ifFalse: [
					library perform: freeSelector with: address.
					address beNull ] ]
]

{ #category : 'testing' }
GRPCOpenSSLHandle >> isFree [

	^ address isNull
]

{ #category : 'initialization' }
GRPCOpenSSLHandle >> setAddress: anExternalAddress library: aLibrary freeSelector: aSelector [

	address := anExternalAddress.
	library := aLibrary.
	freeSelector := aSelector
]
