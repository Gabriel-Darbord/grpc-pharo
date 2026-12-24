"
I acknowledge the SETTINGS of a client, and I hold them. The process that writes also compresses the headers, so it takes over the new size of the header table when it writes me: what comes after the acknowledgment respects it (RFC 9113, 6.5.3).

	GRPCHTTP2AppliedSettings settings: (GRPCHTTP2Settings withAssociation: 1 -> 0)
"
Class {
	#name : 'GRPCHTTP2AppliedSettings',
	#superclass : 'GRPCHTTP2SettingsFrame',
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'writing' }
GRPCHTTP2AppliedSettings >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [
	"One after the other: a table that becomes small and then large again has lost its entries on the way."

	settings entriesDo: [ :number :value | number = 1 ifTrue: [ aGRPCHTTP2FrameWriter headerTableSizeSetting: value ] ].
	aGRPCHTTP2FrameWriter writeSettingsFrame: GRPCHTTP2SettingsFrame acknowledgment on: aWriteStream
]
