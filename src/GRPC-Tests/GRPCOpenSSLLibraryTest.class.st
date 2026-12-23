"
I test how OpenSSL is found, also for the platforms where I do not run.

	GRPCOpenSSLLibraryTest suite run
"
Class {
	#name : 'GRPCOpenSSLLibraryTest',
	#superclass : 'TestCase',
	#category : 'GRPC-Tests-TLS',
	#package : 'GRPC-Tests',
	#tag : 'TLS'
}

{ #category : 'tests' }
GRPCOpenSSLLibraryTest >> testDoesNotFindAFileThatIsNotThere [

	self assert: (GRPCLibSSL uniqueInstance fileOfVersion: '0.0') isNil
]

{ #category : 'tests' }
GRPCOpenSSLLibraryTest >> testHasATextForAnErrorWithoutAName [

	| crypto |
	crypto := GRPCLibCrypto uniqueInstance.
	self assert: (crypto textOfUnnamedError: 16r14094460) equals: 'tlsv1 alert no application protocol'.
	self assert: (crypto textOfUnnamedError: 16r14094001) equals: 'error 0x14094001 of OpenSSL'
]

{ #category : 'tests' }
GRPCOpenSSLLibraryTest >> testHasOneUserAlsoAfterADeadline [
	"A deadline can stop a process that waits for its turn. The one after it still waits."

	| inside leave done entered |
	inside := Semaphore new.
	leave := Semaphore new.
	done := Semaphore new.
	entered := OrderedCollection new.
	[
		GRPCOpenSSLLibrary critical: [
				inside signal.
				leave wait ].
		done signal ] forkAt: Processor activePriority + 1.
	inside wait.
	[
		[ GRPCOpenSSLLibrary critical: [ entered add: 1 ] ] valueWithin: 20 milliSeconds onTimeout: [ entered add: 2 ].
		[
			GRPCOpenSSLLibrary critical: [ entered add: 3 ].
			done signal ] forkAt: Processor activePriority + 1.
		self assert: entered asArray equals: #( 2 ) ] ensure: [ leave signal ].
	2 timesRepeat: [ self deny: (done waitTimeoutSeconds: 5) ].
	self assert: entered asArray equals: #( 2 3 )
]

{ #category : 'tests' }
GRPCOpenSSLLibraryTest >> testLooksInTheSystemFirstOnLinux [
	"The first name has no directory. This also runs on Windows, whose paths have another separator."

	| candidates |
	candidates := GRPCLibSSL uniqueInstance unixCandidatesOfVersion: '3'.
	self assert: candidates first equals: 'libssl.so.3'.
	candidates allButFirstDo: [ :each |
			self assert: each asFileReference basename equals: 'libssl.so.3'.
			self assert: each asFileReference isAbsolute ]
]

{ #category : 'tests' }
GRPCOpenSSLLibraryTest >> testLooksOnlyBesideTheVirtualMachineOnWindows [

	self
		assert: (GRPCLibCrypto uniqueInstance windowsCandidatesOfVersion: '1.1')
		equals: { (Smalltalk vm binary parent / 'libcrypto-1_1-x64.dll') fullName }
]

{ #category : 'tests' }
GRPCOpenSSLLibraryTest >> testTellsWhichFilesItLookedFor [

	self
		should: [ GRPCOpenSSLLibrary signalNotFound ]
		raise: GRPCTLSError
		whoseDescriptionIncludes: (GRPCLibSSL uniqueInstance candidatesOfVersion: '3') first
		description: 'The error names the files'
]

{ #category : 'tests' }
GRPCOpenSSLLibraryTest >> testTheFileIsOfTheVersionThatItsNameSays [

	| number |
	number := GRPCLibCrypto uniqueInstance versionNumber.
	self assert: GRPCOpenSSLLibrary version equals: (number >= 16r30000000
			 ifTrue: [ '3' ]
			 ifFalse: [ '1.1' ])
]
