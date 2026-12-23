"
I tell whether the system can load a library, on macOS and Linux.

	GRPCDynamicLinker uniqueInstance canLoad: 'libssl.so.3'

A call through uFFI does not tell it. When the virtual machine cannot load a library, it looks for the function in all that is loaded already, and can find it in a library of another version.
"
Class {
	#name : 'GRPCDynamicLinker',
	#superclass : 'FFILibrary',
	#category : 'GRPC-HTTP2-TLS',
	#package : 'GRPC-HTTP2',
	#tag : 'TLS'
}

{ #category : 'testing' }
GRPCDynamicLinker >> canLoad: aString [
	"The name or the path of a library. One that loads stays loaded."

	^ (self dlopen: aString utf8Encoded , #[ 0 ] flags: self resolveNow) isNull not
]

{ #category : 'private' }
GRPCDynamicLinker >> dlopen: path flags: flags [

	^ self ffiCall: #( void * dlopen #( void * path , int flags ) )
]

{ #category : 'accessing - platform' }
GRPCDynamicLinker >> libraryName [
	"dlopen is in the virtual machine itself, or in what it is linked with."

	^ nil
]

{ #category : 'constants' }
GRPCDynamicLinker >> resolveNow [
	"RTLD_NOW, the same number on macOS and Linux"

	^ 2
]
