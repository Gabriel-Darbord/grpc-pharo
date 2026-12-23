# Interoperability

`interop/run.sh` checks the client of a checkout against software of others:

- the [interoperability server](https://github.com/grpc/grpc-go/tree/master/interop)
  of grpc-go, with the unary and the streaming cases that gRPC describes for all
  its languages, requests and responses of sizes around the limits of flow control,
  and many calls on one connection. All of them run a second time over TLS, against a
  server that refuses a client without ALPN;
- servers with the TLS of Go, each with a certificate made for the run. Most have one
  thing wrong with them, such as an expired certificate or another name, and the
  client must refuse them before it sends a call. One stands behind a peer that cuts
  the bytes into small pieces;
- the [health service](https://github.com/grpc/grpc-go/tree/master/health) of
  grpc-go, whose `Watch` is a stream. The client sees each change of a service
  before the next one is made, then cancels, and the server says that it saw this;
- the [HPACK test cases](https://github.com/http2jp/hpack-test-case), headers
  that several other encoders wrote.

It writes [the report](../interop/REPORT.md), which has every case, what was
expected, what happened, and what is not covered. The
CI runs it on every change.

The Go client runs first, against the same server. So a case that the server or its
own client cannot do is not taken for a fault of this library. It also has to refuse
the same certificates.

The script fails when a case fails, when one of the cases it must have did not run,
and when a server or a client stalls.

```sh
interop/run.sh                # writes interop/REPORT.md
interop/run.sh other-file.md  # writes another file
```

It needs Go, Git, curl and unzip, on Linux or macOS. It downloads the server, the
test cases and a Pharo image, each at the version that the script names, and
keeps them in a cache directory. None of them is copied into this repository.

A case also fails when the client sends more than the server allowed, even if the
server accepts it. For this the harness records the bytes between the client and
its socket.

Two programs in Go belong to the harness. `interop/health` runs the health service and
lets the harness change it. `interop/tls` makes the certificates, runs a server for
each, and asks the Go client about them. `interop/go.mod` names the version of grpc-go
for these two and for the whole script. The certificates of the interoperability server
over TLS are the ones that grpc-go publishes for its tests.

`GRPCInteropTimings` measures how long calls take. It is not part of the script, and
[its numbers](../interop/TIMINGS.md) compare the TLS of now with the one before.

The harness has its own baseline in `interop/src`. Who loads the library does not
get it.

When you change `src/`, run the script and commit the report. The report names the
Git tree of the `src` it is about.
