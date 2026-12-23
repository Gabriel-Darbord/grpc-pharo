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
