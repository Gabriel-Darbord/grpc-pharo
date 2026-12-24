"
I watch a health service and drive it: the one of grpc-go, which interop/health runs, or the one of GRPCInteropServer: a status only changes once the client has seen the one before.

	health := GRPCInteropHealth endpoint: aGRPCEndpoint driverUrl: 'http://127.0.0.1:8080'.
	health runTimes: 10 within: 3 seconds.
	health watchCase isPassed

The contract of Watch: a name that nobody has set gives SERVICE_UNKNOWN, and then each new status. The watch never ends on its own, so the client cancels it. The server then tells how it saw the watch end.
"
Class {
	#name : 'GRPCInteropHealth',
	#superclass : 'Object',
	#instVars : [
		'endpoint',
		'driverUrl',
		'watchCase'
	],
	#category : 'GRPC-Interop',
	#package : 'GRPC-Interop'
}

{ #category : 'instance creation' }
GRPCInteropHealth class >> endpoint: aGRPCEndpoint driverUrl: aString [

	^ self new setEndpoint: aGRPCEndpoint driverUrl: aString
]

{ #category : 'private' }
GRPCInteropHealth >> askDriver: pathString service: aString status: statusStringOrNil [

	| client |
	client := ZnClient new.
	client
		url: driverUrl , pathString;
		queryAt: 'service' put: aString;
		timeout: 5;
		numberOfRetries: 0;
		enforceHttpSuccess: true.
	statusStringOrNil ifNotNil: [ client queryAt: 'status' put: statusStringOrNil ].
	^ [ client get ] ensure: [ client close ]
]

{ #category : 'initialization' }
GRPCInteropHealth >> initialize [

	super initialize.
	watchCase := (GRPCInteropStreamCase named: 'Health.Watch' request: (GRPCRequest service: 'grpc.health.v1.Health' method: 'Watch'))
		             script: [ :call :answer | self watchWith: call noting: answer ];
		             observe: 'statuses'
		             expect: #( 'SERVICE_UNKNOWN' 'SERVING' 'NOT_SERVING' )
		             by: [ :answer | answer messageFrames collect: [ :each | GRPCInteropMessage healthStatusOfResponse: each payload ] ];
		             observeStatus: 'CANCELLED';
		             observe: 'the server saw' expect: 'context canceled' by: [ :answer | answer noteNamed: 'the server saw' ];
		             yourself
]

{ #category : 'running' }
GRPCInteropHealth >> runTimes: anInteger within: aDuration [

	watchCase runAgainst: endpoint times: anInteger within: aDuration
]

{ #category : 'initialization' }
GRPCInteropHealth >> setEndpoint: aGRPCEndpoint driverUrl: aString [

	endpoint := aGRPCEndpoint.
	driverUrl := aString
]

{ #category : 'accessing' }
GRPCInteropHealth >> watchCase [

	^ watchCase
]

{ #category : 'private' }
GRPCInteropHealth >> watchWith: aGRPCStreamingCall noting: aGRPCInteropStreamAnswer [
	"Under a name of its own, for the server remembers the status of each."

	| messages name |
	name := 'watched-' , UUID new asString.
	aGRPCStreamingCall
		send: (GRPCInteropMessage healthRequestFor: name);
		endSending.
	messages := OrderedCollection with: aGRPCStreamingCall receive.
	#( 'SERVING' 'NOT_SERVING' ) do: [ :each |
			self askDriver: '/set' service: name status: each.
			messages add: aGRPCStreamingCall receive ].
	aGRPCStreamingCall cancel.
	aGRPCInteropStreamAnswer note: (self askDriver: '/ended' service: name status: nil) as: 'the server saw'.
	^ messages asArray
]
