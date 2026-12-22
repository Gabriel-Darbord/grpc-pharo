"
I tell the other side what it must respect, or acknowledge that I was told.

	GRPCHTTP2SettingsFrame settings: (GRPCHTTP2Settings withAssociation: 4 -> 65535).
	GRPCHTTP2SettingsFrame acknowledgment
"
Class {
	#name : 'GRPCHTTP2SettingsFrame',
	#superclass : 'GRPCHTTP2Frame',
	#instVars : [
		'settings',
		'acknowledgment'
	],
	#category : 'GRPC-HTTP2',
	#package : 'GRPC-HTTP2'
}

{ #category : 'instance creation' }
GRPCHTTP2SettingsFrame class >> acknowledgment [

	^ self new
		  streamId: 0;
		  acknowledgment: true;
		  settings: GRPCHTTP2Settings new;
		  yourself
]

{ #category : 'reading' }
GRPCHTTP2SettingsFrame class >> read: aGRPCHTTP2FrameHeader from: aReadStream using: aGRPCHTTP2FrameReader [

	^ aGRPCHTTP2FrameReader readSettingsFrame: aGRPCHTTP2FrameHeader from: aReadStream
]

{ #category : 'instance creation' }
GRPCHTTP2SettingsFrame class >> settings: aGRPCHTTP2Settings [

	^ self new
		  streamId: 0;
		  settings: aGRPCHTTP2Settings;
		  acknowledgment: false;
		  yourself
]

{ #category : 'constants' }
GRPCHTTP2SettingsFrame class >> type [

	^ 4
]

{ #category : 'accessing' }
GRPCHTTP2SettingsFrame >> acknowledgment [

	^ acknowledgment
]

{ #category : 'accessing' }
GRPCHTTP2SettingsFrame >> acknowledgment: aBoolean [

	acknowledgment := aBoolean
]

{ #category : 'testing' }
GRPCHTTP2SettingsFrame >> isServerPreface [

	^ acknowledgment not
]

{ #category : 'dispatching' }
GRPCHTTP2SettingsFrame >> receivedBy: aGRPCHTTP2Connection [

	aGRPCHTTP2Connection receiveSettings: self
]

{ #category : 'accessing' }
GRPCHTTP2SettingsFrame >> settings [

	^ settings
]

{ #category : 'accessing' }
GRPCHTTP2SettingsFrame >> settings: aGRPCHTTP2Settings [

	settings := aGRPCHTTP2Settings
]

{ #category : 'writing' }
GRPCHTTP2SettingsFrame >> writeOn: aWriteStream using: aGRPCHTTP2FrameWriter [

	aGRPCHTTP2FrameWriter writeSettingsFrame: self on: aWriteStream
]
