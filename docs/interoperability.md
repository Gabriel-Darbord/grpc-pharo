# Interoperability

`interop/run.sh` checks a checkout against software of others.

The client calls:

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
- the server of this library, in another image, with all the same cases.

It also reads the [HPACK test cases](https://github.com/http2jp/hpack-test-case),
headers that several other encoders wrote.

The server is called by:

- the interoperability client of grpc-go, with every case that needs no account and no
  load balancer;
- [h2spec](https://github.com/summerwind/h2spec), which sends what HTTP/2 allows and
  forbids;
- a program that makes many calls at once, and cuts connections, see [Load](#load);
- the client of this library.

All of them run a second time over TLS. Then clients of grpc-go come that the server has
to refuse: without a certificate, with one of another authority, with one that has expired
or is not valid yet, or one that is made for servers only. Others refuse the server, for
example because its name is another one. Beside each stands a client that has to pass. The
server is asked which certificate it saw, and why it refused.

It writes [the report](../interop/REPORT.md), which has every case, what was
expected, what happened, and what is not covered. The
CI runs it on every change.

The Go client also runs against the Go server, with TLS and without. So a case that
the Go server or its own client cannot do is not taken for a fault of this library.
It also has to refuse the same certificates.

The script fails when a case fails, when one of the cases it must have did not run,
and when a server or a client stalls.

```sh
interop/run.sh                # writes interop/REPORT.md
interop/run.sh other-file.md  # writes another file
```

It needs Go, Git, curl and unzip, on Linux or macOS. It downloads the Go server and
client, h2spec, the test cases and a Pharo image, each at the version that the script
names, and keeps them in a cache directory. None of them is copied into this
repository.

A case also fails when the client sends more than the server allowed, even if the
server accepts it. For this the harness records the bytes between the client and
its socket.

Three programs in Go belong to the harness. `interop/health` runs the health service
and lets the harness change it. `interop/tls` makes the certificates, runs a server for
each, and asks the Go client about them. It also has the clients that the Pharo server
accepts or refuses, and gives that server new certificates. `interop/load` is for the [load](#load).
`interop/go.mod` names the version of grpc-go for these three and for the whole script.
The certificates of the interoperability server over TLS are the ones that grpc-go
publishes for its tests.

`GRPCInteropServer` is the program in Pharo. It has the test service and the health
service, and the harness drives it as it does `interop/health`.

`GRPCInteropTimings` measures how long calls take. It is not part of the script.
[Its numbers](../interop/TIMINGS.md) compare the client with the ones before, when the TLS
changed and when HTTP/2 moved to pharo-http2.

## Load

`interop/load` calls the Pharo server with the client of grpc-go: one call at a
time, then many at once on one connection and on twenty. Then it opens connections and
cuts each at a random moment, some in the middle of a message, while other clients go
on calling. Some send one byte and then nothing, or random bytes. Over TLS, half of the
cuts come during the handshake, and it also measures handshakes, new and resumed.

At last, the server gets new certificates while clients go on calling, on connections that
stay open and on new ones. Each new certificate has to be seen.

The program fails when an answer is wrong, when a call fails that was not cut, or when the
server still has a connection, a call or a session of OpenSSL afterwards.

The script runs it for a short time. For a longer run:

```sh
INTEROP_LOAD_FOR=1m INTEROP_LOAD_CUTS=10000 interop/run.sh other-file.md
```

And for an hour with a new certificate every minute:

```sh
INTEROP_RENEW_FOR=1h INTEROP_RENEW_EVERY=1m interop/run.sh other-file.md
```

The output has the calls per second, and how long a call took.
[Server](server.md#checks-and-speed) and [its TLS](server-tls.md#speed) have the numbers
of such runs.

## The harness

The harness has its own baseline in `interop/src`. Who loads the library does not
get it.

When you change `src/`, run the script and commit the report. The report names the
Git tree of the `src` it is about.
