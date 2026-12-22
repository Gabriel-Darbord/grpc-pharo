"
I name the error codes that RST_STREAM and GOAWAY carry (RFC 9113, 7), for the messages of errors.

	GRPCHTTP2ErrorCode describe: 3. ""'FLOW_CONTROL_ERROR (3)'""
"
Class {
	#name : 'GRPCHTTP2ErrorCode',
	#superclass : 'Object',
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'constants' }
GRPCHTTP2ErrorCode class >> cancel [

	^ 8
]

{ #category : 'printing' }
GRPCHTTP2ErrorCode class >> describe: anInteger [

	^ '{1} ({2})' format: {
		  (self names at: anInteger + 1 ifAbsent: [ 'unknown error code' ]).
		  anInteger }
]

{ #category : 'constants' }
GRPCHTTP2ErrorCode class >> names [

	^ #( 'NO_ERROR' 'PROTOCOL_ERROR' 'INTERNAL_ERROR' 'FLOW_CONTROL_ERROR' 'SETTINGS_TIMEOUT' 'STREAM_CLOSED' 'FRAME_SIZE_ERROR'
	     'REFUSED_STREAM' 'CANCEL' 'COMPRESSION_ERROR' 'CONNECT_ERROR' 'ENHANCE_YOUR_CALM' 'INADEQUATE_SECURITY'
	     'HTTP_1_1_REQUIRED' )
]

{ #category : 'constants' }
GRPCHTTP2ErrorCode class >> refusedStream [
	"The server did not start on the call."

	^ 7
]
