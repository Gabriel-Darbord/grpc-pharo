# Changelog

## v0.1.0 — 2026-10-26

First tagged release of the existing pure-Pharo unary gRPC client, supporting
Pharo 12–15. Includes HTTP/2, HPACK, metadata/trailers, deadlines, optional gzip
requests, and graceful GOAWAY handling for active unary streams.

- Add `GRPCRequest>>maxResponseSize:`. The default is `nil` (unlimited),
  preserving existing clients; callers can opt into a non-negative byte limit.
- Exclude the five-byte message envelope from the configured message limit.
- Enforce the DATA budget across fragmented HTTP/2 frames before allocating or
  reading an oversized payload. Signal `GRPCMessageTooLarge` and close the stream
  on rejection.
- Add boundary, pre-read rejection, stream cleanup, and configuration tests.
- Establish semantic versioning, exact release-tag installation examples, and
  CI on Pharo 12, 13, 14, and 15.

Streaming RPCs, generated stubs, server support, and compressed responses remain
unsupported.
