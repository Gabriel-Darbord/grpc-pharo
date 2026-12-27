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
