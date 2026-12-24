"
I give each new connection of a server the certificate of today. The server has one of me while it runs with TLS.

	certificates := GRPCServerCertificates settings: aGRPCTLSServerSettings.
	certificates context. ""for the next connection""
	certificates look ""every second""

look finds out whether a file is another one, or whether somebody has changed the settings. It then opens a new GRPCTLSServerContext. The connections that are open keep the one that they have.

- A file can be found half written, or the new certificate can be there before its key. So I only take what has stayed the same between two looks.
- When the new files cannot be used, I keep what I have and signal the error, once for each state of the files. I try again at each look.
- After a day I open a new context even when nothing has changed. The key that protects the tickets of the clients is then a new one.
"
Class {
	#name : 'GRPCServerCertificates',
	#superclass : 'Object',
	#instVars : [
		'settings',
		'context',
		'openedAt',
		'seenStamps',
		'reportedStamps',
		'mutex'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'constants' }
GRPCServerCertificates class >> maximumAge [
	"How many milliseconds a context serves new connections"

	^ 24 * 60 * 60 * 1000
]

{ #category : 'instance creation' }
GRPCServerCertificates class >> settings: aGRPCTLSServerSettings [
	"Signals a GRPCTLSError when the settings cannot be used."

	^ self new setSettings: aGRPCTLSServerSettings
]

{ #category : 'accessing' }
GRPCServerCertificates >> context [
	"The GRPCTLSServerContext for the next connection"

	^ context
]

{ #category : 'initialization' }
GRPCServerCertificates >> initialize [

	super initialize.
	mutex := GRPCHTTP2Mutex new
]

{ #category : 'private' }
GRPCServerCertificates >> isCurrent: stamps [

	^ (context isUsableWith: stamps) and: [ GRPCServerTimer now - openedAt < self class maximumAge ]
]

{ #category : 'renewing' }
GRPCServerCertificates >> look [
	"Signals an error only when nobody knows it yet."

	mutex critical: [
			| stamps haveSettled |
			stamps := settings stamps.
			haveSettled := stamps = seenStamps.
			seenStamps := stamps.
			(haveSettled and: [ (self isCurrent: stamps) not ]) ifTrue: [ self reloadReporting: stamps ] ]
]

{ #category : 'renewing' }
GRPCServerCertificates >> reload [
	"Reads everything now. Signals a GRPCTLSError when it cannot be used, and keeps what I have."

	mutex critical: [
			context := settings newContext.
			openedAt := GRPCServerTimer now.
			reportedStamps := nil ]
]

{ #category : 'private' }
GRPCServerCertificates >> reloadReporting: stamps [

	[ self reload ]
		on: Error
		do: [ :error |
				stamps = reportedStamps ifFalse: [
						reportedStamps := stamps.
						error pass ] ]
]

{ #category : 'initialization' }
GRPCServerCertificates >> setSettings: aGRPCTLSServerSettings [

	settings := aGRPCTLSServerSettings.
	self reload
]
