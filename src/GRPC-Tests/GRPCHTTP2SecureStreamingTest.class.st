"
I run every test of my superclass a second time, over TLS.
"
Class {
	#name : 'GRPCHTTP2SecureStreamingTest',
	#superclass : 'GRPCHTTP2StreamingTest',
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'testing' }
GRPCHTTP2SecureStreamingTest class >> shouldInheritSelectors [

	^ true
]

{ #category : 'private' }
GRPCHTTP2SecureStreamingTest >> newPeer [

	^ GRPCHTTP2SecureSocketPeer new
]
