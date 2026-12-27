"
I run the tests of my superclass once more, with a block of streamFactory: that opens a GRPCHTTP2SecureStream. So a stream of the user can do what the transport does by itself.

"
Class {
	#name : 'GRPCHTTP2SecureStreamFactoryTest',
	#superclass : 'GRPCHTTP2SecureStreamingTest',
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'private' }
GRPCHTTP2SecureStreamFactoryTest >> newPeer [

	^ super newPeer
		  useStreamFactory;
		  yourself
]
