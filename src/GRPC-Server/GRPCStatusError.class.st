"
I end a call with a status that is not OK. A handler signals me to say why it does not answer, and the caller gets exactly what I hold.

	GRPCStatusError signalCode: 5 message: 'No such user'

Any other error in a handler becomes the status UNKNOWN with a fixed text, so that the caller learns nothing about the image.
"
Class {
	#name : 'GRPCStatusError',
	#superclass : 'Error',
	#instVars : [
		'status'
	],
	#category : 'GRPC-Server',
	#package : 'GRPC-Server'
}

{ #category : 'signalling' }
GRPCStatusError class >> signalCode: anInteger message: aString [

	^ self signalStatus: (GRPCStatus code: anInteger message: aString details: nil)
]

{ #category : 'signalling' }
GRPCStatusError class >> signalStatus: aGRPCStatus [
	"The details of the status are the bytes of a google.rpc.Status, or nil."

	^ self new
		  status: aGRPCStatus;
		  signal: ('{1}: {2}' format: {
						   aGRPCStatus codeName.
						   (aGRPCStatus message ifNil: [ '' ]) })
]

{ #category : 'accessing' }
GRPCStatusError >> status [

	^ status
]

{ #category : 'accessing' }
GRPCStatusError >> status: aGRPCStatus [

	status := aGRPCStatus
]
