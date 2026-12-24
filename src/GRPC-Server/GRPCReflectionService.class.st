"
I tell a client what the server offers, by the protocol that grpcurl and other tools know: grpc.reflection.v1.ServerReflection.

	server
		addFileDescriptorSet: 'echo.binpb' asFileReference binaryReadStream upToEnd;
		addService: GRPCReflectionService new

The names of the services come from the server. Their messages come from the descriptions that protoc writes, which the user gives to the server:

	protoc --include_imports --descriptor_set_out=echo.binpb echo.proto

A service that nobody described is in the list, and nothing more is known of it.

Who can call the server can read all this. Leave me out when that is too much.
"
Class {
	#name : 'GRPCReflectionService',
	#superclass : 'GRPCServerService',
	#instVars : [
		'server'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'calls' }
GRPCReflectionService >> answerRequestsOf: aGRPCServerCall [
	"A file that the caller has got in this call does not go out again."

	| sent |
	sent := Set new.
	aGRPCServerCall messagesDo: [ :message | aGRPCServerCall send: (self answerTo: message without: sent) ]
]

{ #category : 'calls' }
GRPCReflectionService >> answerTo: aByteArray without: sentNames [

	| request |
	request := self reading: [ GRPCWireReader on: aByteArray ].
	^ GRPCWireWriter streamContents: [ :writer |
			  writer
				  bytes: (request bytesAt: 1) at: 1;
				  bytes: aByteArray at: 2.
			  self reading: [ self write: writer answerTo: request without: sentNames ] ]
]

{ #category : 'private' }
GRPCReflectionService >> descriptors [

	^ server fileDescriptors
]

{ #category : 'accessing' }
GRPCReflectionService >> fileDescriptorSet [
	"Of grpc/reflection/v1/reflection.proto in https://github.com/grpc/grpc-proto, Copyright The gRPC Authors, under the Apache License 2.0, as google.golang.org/grpc v1.86.0 has it"

	^ 'CtANCiNncnBjL3JlZmxlY3Rpb24vdjEvcmVmbGVjdGlvbi5wcm90bxISZ3JwYy5yZWZsZWN0aW9uLnYxIvMCChdTZXJ2ZXJSZWZsZWN0aW9uUmVxdWVzdBISCgRob3N0GAEgASgJUgRob3N0EioKEGZpbGVfYnlfZmlsZW5hbWUYAyABKAlIAFIOZmlsZUJ5RmlsZW5hbWUSNgoWZmlsZV9jb250YWluaW5nX3N5bWJvbBgEIAEoCUgAUhRmaWxlQ29udGFpbmluZ1N5bWJvbBJiChlmaWxlX2NvbnRhaW5pbmdfZXh0ZW5zaW9uGAUgASgLMiQuZ3JwYy5yZWZsZWN0aW9uLnYxLkV4dGVuc2lvblJlcXVlc3RIAFIXZmlsZUNvbnRhaW5pbmdFeHRlbnNpb24SQgodYWxsX2V4dGVuc2lvbl9udW1iZXJzX29mX3R5cGUYBiABKAlIAFIZYWxsRXh0ZW5zaW9uTnVtYmVyc09mVHlwZRIlCg1saXN0X3NlcnZpY2VzGAcgASgJSABSDGxpc3RTZXJ2aWNlc0IRCg9tZXNzYWdlX3JlcXVlc3QiZgoQRXh0ZW5zaW9uUmVxdWVzdBInCg9jb250YWluaW5nX3R5cGUYASABKAlSDmNvbnRhaW5pbmdUeXBlEikKEGV4dGVuc2lvbl9udW1iZXIYAiABKAVSD2V4dGVuc2lvbk51bWJlciKuBAoYU2VydmVyUmVmbGVjdGlvblJlc3BvbnNlEh0KCnZhbGlkX2hvc3QYASABKAlSCXZhbGlkSG9zdBJWChBvcmlnaW5hbF9yZXF1ZXN0GAIgASgLMisuZ3JwYy5yZWZsZWN0aW9uLnYxLlNlcnZlclJlZmxlY3Rpb25SZXF1ZXN0Ug9vcmlnaW5hbFJlcXVlc3QSZgoYZmlsZV9kZXNjcmlwdG9yX3Jlc3BvbnNlGAQgASgLMiouZ3JwYy5yZWZsZWN0aW9uLnYxLkZpbGVEZXNjcmlwdG9yUmVzcG9uc2VIAFIWZmlsZURlc2NyaXB0b3JSZXNwb25zZRJyCh5hbGxfZXh0ZW5zaW9uX251bWJlcnNfcmVzcG9uc2UYBSABKAsyKy5ncnBjLnJlZmxlY3Rpb24udjEuRXh0ZW5zaW9uTnVtYmVyUmVzcG9uc2VIAFIbYWxsRXh0ZW5zaW9uTnVtYmVyc1Jlc3BvbnNlEl8KFmxpc3Rfc2VydmljZXNfcmVzcG9uc2UYBiABKAsyJy5ncnBjLnJlZmxlY3Rpb24udjEuTGlzdFNlcnZpY2VSZXNwb25zZUgAUhRsaXN0U2VydmljZXNSZXNwb25zZRJKCg5lcnJvcl9yZXNwb25zZRgHIAEoCzIhLmdycGMucmVmbGVjdGlvbi52MS5FcnJvclJlc3BvbnNlSABSDWVycm9yUmVzcG9uc2VCEgoQbWVzc2FnZV9yZXNwb25zZSJMChZGaWxlRGVzY3JpcHRvclJlc3BvbnNlEjIKFWZpbGVfZGVzY3JpcHRvcl9wcm90bxgBIAMoDFITZmlsZURlc2NyaXB0b3JQcm90byJqChdFeHRlbnNpb25OdW1iZXJSZXNwb25zZRIkCg5iYXNlX3R5cGVfbmFtZRgBIAEoCVIMYmFzZVR5cGVOYW1lEikKEGV4dGVuc2lvbl9udW1iZXIYAiADKAVSD2V4dGVuc2lvbk51bWJlciJUChNMaXN0U2VydmljZVJlc3BvbnNlEj0KB3NlcnZpY2UYASADKAsyIy5ncnBjLnJlZmxlY3Rpb24udjEuU2VydmljZVJlc3BvbnNlUgdzZXJ2aWNlIiUKD1NlcnZpY2VSZXNwb25zZRISCgRuYW1lGAEgASgJUgRuYW1lIlMKDUVycm9yUmVzcG9uc2USHQoKZXJyb3JfY29kZRgBIAEoBVIJZXJyb3JDb2RlEiMKDWVycm9yX21lc3NhZ2UYAiABKAlSDGVycm9yTWVzc2FnZTKJAQoQU2VydmVyUmVmbGVjdGlvbhJ1ChRTZXJ2ZXJSZWZsZWN0aW9uSW5mbxIrLmdycGMucmVmbGVjdGlvbi52MS5TZXJ2ZXJSZWZsZWN0aW9uUmVxdWVzdBosLmdycGMucmVmbGVjdGlvbi52MS5TZXJ2ZXJSZWZsZWN0aW9uUmVzcG9uc2UoATABQmYKFWlvLmdycGMucmVmbGVjdGlvbi52MUIVU2VydmVyUmVmbGVjdGlvblByb3RvUAFaNGdvb2dsZS5nb2xhbmcub3JnL2dycGMvcmVmbGVjdGlvbi9ncnBjX3JlZmxlY3Rpb25fdjFiBnByb3RvMw==' base64Decoded
]

{ #category : 'registering' }
GRPCReflectionService >> registerOn: aGRPCServer [

	server := aGRPCServer.
	aGRPCServer service: self serviceName method: 'ServerReflectionInfo' bidirectional: [ :call | self answerRequestsOf: call ]
]

{ #category : 'accessing' }
GRPCReflectionService >> serviceName [

	^ 'grpc.reflection.v1.ServerReflection'
]

{ #category : 'private' }
GRPCReflectionService >> serviceNames [

	^ (server methods collect: [ :each | each serviceName ] as: Set) sorted
]

{ #category : 'writing' }
GRPCReflectionService >> write: aGRPCWireWriter answerTo: aGRPCWireReader without: sentNames [
	"The request has one of these fields, whose numbers are those of reflection.proto."

	(aGRPCWireReader includesBytesAt: 3) ifTrue: [
		^ self write: aGRPCWireWriter file: (self descriptors fileNamed: (aGRPCWireReader stringAt: 3)) without: sentNames ].
	(aGRPCWireReader includesBytesAt: 4) ifTrue: [
		^ self write: aGRPCWireWriter file: (self descriptors fileDeclaring: (aGRPCWireReader stringAt: 4)) without: sentNames ].
	(aGRPCWireReader includesBytesAt: 5) ifTrue: [
			| extension |
			extension := aGRPCWireReader messageAt: 5.
			^ self
				  write: aGRPCWireWriter
				  file: (self descriptors fileExtending: (extension stringAt: 1) with: (extension integerAt: 2))
				  without: sentNames ].
	(aGRPCWireReader includesBytesAt: 6) ifTrue: [ ^ self write: aGRPCWireWriter extensionsOf: (aGRPCWireReader stringAt: 6) ].
	(aGRPCWireReader includesBytesAt: 7) ifTrue: [ ^ self writeServicesOn: aGRPCWireWriter ].
	self write: aGRPCWireWriter errorCode: 3 message: 'The request asks for nothing that this server knows'
]

{ #category : 'writing' }
GRPCReflectionService >> write: aGRPCWireWriter errorCode: anInteger message: aString [
	"The caller can go on and ask for something else."

	aGRPCWireWriter
		message: [ :error |
				error
					integer: anInteger at: 1;
					string: aString at: 2 ]
		at: 7
]

{ #category : 'writing' }
GRPCReflectionService >> write: aGRPCWireWriter extensionsOf: aString [

	(self descriptors fileDeclaring: aString) ifNil: [
		^ self write: aGRPCWireWriter errorCode: 5 message: 'No description has a message of this name' ].
	aGRPCWireWriter
		message: [ :numbers |
				numbers string: aString at: 1.
				(self descriptors extensionsOf: aString) do: [ :each | numbers integer: each at: 2 ] ]
		at: 5
]

{ #category : 'writing' }
GRPCReflectionService >> write: aGRPCWireWriter file: aGRPCFileDescriptorOrNil without: sentNames [
	"The file that was asked for goes out in any case. A caller may ask twice."

	| files |
	aGRPCFileDescriptorOrNil ifNil: [
		^ self write: aGRPCWireWriter errorCode: 5 message: 'No description that this server has knows it' ].
	files := (self descriptors withImports: aGRPCFileDescriptorOrNil) reject: [ :each |
		         each ~~ aGRPCFileDescriptorOrNil and: [ sentNames includes: each name ] ].
	aGRPCWireWriter
		message: [ :response |
				files do: [ :each |
						response bytes: each bytes at: 1.
						sentNames add: each name ] ]
		at: 4
]

{ #category : 'writing' }
GRPCReflectionService >> writeServicesOn: aGRPCWireWriter [

	aGRPCWireWriter
		message: [ :response | self serviceNames do: [ :each | response message: [ :service | service string: each at: 1 ] at: 1 ] ]
		at: 6
]
