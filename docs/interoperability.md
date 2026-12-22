# Interoperability

`interop/run.sh` checks the client of a checkout against software of others:

- the [interoperability server](https://github.com/grpc/grpc-go/tree/master/interop)
  of grpc-go, with the unary cases that gRPC describes for all its languages,
  requests and responses of sizes around the limits of flow control, and many
  calls on one connection;
- the [HPACK test cases](https://github.com/http2jp/hpack-test-case), headers
  that several other encoders wrote.

It writes [the report](../interop/REPORT.md), which has every case, what was
expected, what happened, and what is not covered. It fails when a case fails. The
CI runs it on every change.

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

The harness has its own baseline in `interop/src`. Who loads the library does not
get it.

When you change `src/`, run the script and commit the report. The report names the
Git tree of the `src` it is about.
