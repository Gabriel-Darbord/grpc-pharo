# Versioning and releases

Releases follow semantic versioning and use immutable `vMAJOR.MINOR.PATCH` tags.
Before 1.0, compatible fixes increment PATCH; new public APIs and breaking
changes increment MINOR. Breaking changes must be called out in the changelog.
From 1.0 onward, breaking public API changes increment MAJOR.

The public API is the client-facing protocol documented in README.md: endpoints,
channels, unary requests/responses, metadata, status, framing, and transport
configuration. Undocumented private codec and connection helpers may change.

Supported runtimes are Pharo 12, 13, 14, and 15. CI loads the all group and runs
the unit suite on each runtime. Validate changes and update CHANGELOG.md before
tagging a release. Publish the GitHub release only after CI passes, and never
move an existing release tag. Use `main` only when following development.

Consumers can pin a release in their baseline:

```smalltalk
spec baseline: 'GRPC' with: [
	spec repository: 'github://Gabriel-Darbord/grpc-pharo:v0.1.0/src' ]
```
