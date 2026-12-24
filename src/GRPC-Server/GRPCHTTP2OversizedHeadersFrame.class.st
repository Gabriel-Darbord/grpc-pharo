"
I am a block of headers that is larger than the server accepts. I was read to my end, so the connection can go on, but I hold only my first headers.

	GRPCHTTP2OversizedHeadersFrame streamId: 1 headers: { } endStream: true
"
Class {
	#name : 'GRPCHTTP2OversizedHeadersFrame',
	#superclass : 'GRPCHTTP2HeadersFrame',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'dispatching' }
GRPCHTTP2OversizedHeadersFrame >> receivedBy: aGRPCHTTP2ServerConnection [

	aGRPCHTTP2ServerConnection receiveOversizedHeaders: self
]
