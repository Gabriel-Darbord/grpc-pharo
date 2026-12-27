# Versioning

A release has a tag `vMAJOR.MINOR.PATCH`. A tag never moves.

Before version 1.0, PATCH grows for a fix that keeps programs working, and MINOR
for new messages and for changes that can break a program. From version 1.0 on,
MAJOR grows for a change that can break a program. The
[changelog](../CHANGELOG.md) names every such change.

The public messages are those that the pages of this documentation show: channels,
endpoints, requests, responses, metadata, status, errors, the settings of the
transport, and the server with its calls, services and limits. The classes of
[pharo-http2](https://github.com/Gabriel-Darbord/pharo-http2), whose names start with
`H2` and `HPACK`, are not among them, except the messages that these pages show.

Each release loads one commit of pharo-http2, the one that it was tested with. When your
program loads pharo-http2 itself in another version, Metacello finds two versions of one
project, and you have to choose one.

The badge of the README names the supported versions of Pharo.

To depend on a release in a baseline:

```smalltalk
spec baseline: 'GRPC' with: [
	spec repository: 'github://Gabriel-Darbord/grpc-pharo:v0.1.0/src' ]
```

A release is published when the CI passes on its commit.

## Upgrade an image that has an older version

The safest way is a new image: load the new version there. Nothing below is needed then.

In an image that has a version without pharo-http2, which means v0.1.0 or an earlier `main`,
Metacello keeps the baseline that is already there. That one does not know pharo-http2. So
`onConflictUseIncoming; load` reports no error, but does not load pharo-http2, and each call
then fails with an `UndeclaredVariableRead` or a similar error. This loads all of it:

```smalltalk
IceRepository registry
	select: [ :each | each name = 'grpc-pharo' ]
	thenDo: [ :each | each forget ].
Metacello new
	baseline: 'GRPC';
	repository: 'github://Gabriel-Darbord/grpc-pharo:main/src';
	onConflictUseIncoming;
	ignoreImage;
	get;
	load.
```

- `ignoreImage; get` makes Metacello read the new baseline.
- The first expression makes Iceberg forget its repository, and leaves the files on the disk.
  Only Pharo 12 needs it, for there Iceberg would stay at the old version. Commit and push
  your own changes of grpc-pharo before.
- For the server, end with `load: 'server'`.

The same expressions repair an image in which pharo-http2 is missing.
