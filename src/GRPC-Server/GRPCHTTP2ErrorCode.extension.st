Extension { #name : 'GRPCHTTP2ErrorCode' }

{ #category : '*GRPC-Server' }
GRPCHTTP2ErrorCode class >> compressionError [

	^ 9
]

{ #category : '*GRPC-Server' }
GRPCHTTP2ErrorCode class >> enhanceYourCalm [
	"The peer costs more than it should."

	^ 11
]

{ #category : '*GRPC-Server' }
GRPCHTTP2ErrorCode class >> flowControlError [

	^ 3
]

{ #category : '*GRPC-Server' }
GRPCHTTP2ErrorCode class >> frameSizeError [

	^ 6
]

{ #category : '*GRPC-Server' }
GRPCHTTP2ErrorCode class >> internalError [

	^ 2
]

{ #category : '*GRPC-Server' }
GRPCHTTP2ErrorCode class >> noError [

	^ 0
]

{ #category : '*GRPC-Server' }
GRPCHTTP2ErrorCode class >> protocolError [

	^ 1
]

{ #category : '*GRPC-Server' }
GRPCHTTP2ErrorCode class >> streamClosed [

	^ 5
]
