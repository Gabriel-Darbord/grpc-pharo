# Measurements

Two changes were measured: [HTTP/2 from pharo-http2](#http2-from-pharo-http2), and
[TLS from OpenSSL](#time-over-tls-before-and-after), which came before it.

## HTTP/2 from pharo-http2

Until commit `de98faf`, grpc-pharo had an HTTP/2 of its own. Now it loads
[pharo-http2](https://github.com/Gabriel-Darbord/pharo-http2). Both were measured one after
the other on the same Mac, on 27 December 2026, in Pharo 14. The other side was grpc-go
v1.86.0 on the same computer.

### The server

Each number is the median of three runs of `interop/load`, per second:

| What | Before | After | Before, TLS | After, TLS |
|---|---:|---:|---:|---:|
| calls with 100 bytes, one at a time | 8,390 | 8,890 | 7,490 | 8,030 |
| calls with 100 bytes, 100 at once on 1 connection | 22,800 | 26,700 | 23,000 | 26,400 |
| calls with 100 bytes, 100 at once on 20 connections | 18,100 | 19,300 | 17,100 | 18,900 |
| calls with 1 MB in both directions, one at a time | 68 | 108 | 58 | 93 |
| calls with 1 MB in both directions, 20 at once on 5 connections | 59 | 131 | 45 | 103 |
| new connections, one at a time | 6,240 | 6,230 | 1,590 | 1,580 |
| new connections, 20 at once | 17,200 | 13,900 | 2,960 | 2,770 |

### The client

Each number is in milliseconds, and is the median of several runs in new images: ten for the
first two rows, and three for the others. In the first two rows, a run takes the median of
many calls:

| What | Before | After | Before, TLS | After, TLS |
|---|---:|---:|---:|---:|
| Small call, with its connection | 0.30 | 0.29 | 1.48 | 1.59 |
| Small call, on an open connection | 0.11 | 0.11 | 0.12 | 0.14 |
| 1,000 small calls in a row, each with its connection | 282 | 307 | 1,868 | 1,996 |
| 1,000 small calls of 20 processes, each with its connection | 174 | 216 | 690 | 738 |
| 10 MB from the server, one message | 192 | 144 | 225 | 117 |
| 10 MB to the server, ten messages of one stream | 73 | 60 | 94 | 72 |

The two rows with 1,000 calls give the whole time, so they also count the time in which the
image collects its garbage. A median of single calls hides that. No call failed. The socket
of a call is destroyed when the call returns, so the sockets do not pile up. If they did,
they would fill a table of the virtual machine, and the image would collect all its garbage
again and again to find a free place in it.

100,000 small calls on one open connection took 9.4 seconds before and 11.2 seconds after,
and 10.3 and 12.3 seconds over TLS.

The numbers for 10 MB depend on when the image collects its garbage. In a series before this
one, one image out of five with the new code always took 98 ms from the server and 88 ms to
it.

### Memory and loading

| What | Before | After |
|---|---:|---:|
| Memory of the client, before and after 100,000 calls | 63.82 and 63.83 MB | 63.72 and 63.77 MB |
| Memory of the server, before and after 250,000 calls | 63.82 and 63.88 MB | 63.71 and 63.80 MB |
| Time to load the client in a new image | 0.5 s | 2.7 s |
| Time to load the server in a new image | 0.7 s | 2.9 s |

### Is it worth it?

Three things are slower:

- **Small calls of the client.** One call takes at most about 0.1 ms longer. 1,000 calls,
  each with its connection, take 7 to 9% longer in a row, and 7 to 24% longer from 20
  processes. pharo-http2 has one process that reads and one that writes for each connection,
  and the program waits for them. The old client did all of a unary call in the process of
  the program.
- **Many new connections to the server at the same time**, by 7 to 20%, for the same reason:
  the server starts two processes for each connection, and not one.
- **Loading**, by about 2 seconds. Most of it is the download of pharo-http2.

A call over a network takes longer than these differences, and a program that makes many
calls keeps its connection open. In return large messages are faster in the client and in
the server, and the server does more small calls. The client answers a PING and a change of
settings also while the program does something else. And there is one HTTP/2 to test and to
repair, not two.

## Time over TLS, before and after

How long calls to the Go interoperability server v1.86.0 took over the TLS that
grpc-pharo had before, which is the one of the SqueakSSL plugin, and over the TLS
of OpenSSL that replaced it. Each number is the median of several calls, in
milliseconds.

| What | Old TLS | Old TLS, with the stream of Zodiac | OpenSSL, nothing checked | OpenSSL, certificate checked |
|---|---:|---:|---:|---:|
| Small call, with its connection | 2.66 | 2.58 | 2.85 | 2.75 |
| Small call, on an open connection | 0.14 | 0.17 | 0.25 | 0.30 |
| 10 MB from the server, one message | 265 | 265 | 285 | 288 |
| 10 MB to the server, ten messages of one stream | 98 | 98 | 94 | 96 |

A small call on an open connection takes about 0.1 ms longer. The rest is within a
few percent, except that a large download takes about 8% longer. Checking the
certificate costs too little to be seen: the authorities are read once, not for each
connection.

The old TLS never checked a certificate. It could only be measured against a
server that was told to accept a client without ALPN. The same server without
that setting closes the connection after the handshake:

```
credentials: cannot check peer: missing selected ALPN property
```

Measured on 23 December 2026, on a Mac with an Apple processor, in Pharo 14 with
OpenSSL 3.6.0. The server ran on the same computer, so there is no network in these
numbers.

## Small writes on Linux

The system can hold a small write back until the other side has confirmed the one
before, and Linux can take 40 ms to confirm. The library turns this off
(`TCP_NODELAY`). In a Linux container, 500 connections one after the other, half of them refused,
took 10.4 seconds before that and 1.1 seconds after.
Connections without TLS turn it off too, on both sides. That was measured in a Linux
container, against a server in another image, with the option on and off. An x86-64
machine was emulated, so only the comparison counts. Each number is the median of 5:

| Without TLS | On, both sides | Off in the server | Off in the client |
|---|---:|---:|---:|
| a call with 100 kB | 2.2 ms | 131 ms | 127 ms |
| a call with 1 MB | 63 ms | 1,185 ms | 978 ms |
| the first call of a connection | 0.95 ms | | 44 ms |
| a stream that sends 3 messages, then receives 3 | 0.16 ms | 43 ms | |

So the option stays.

## Measure again

Start the server of grpc-go with `-use_tls` and its test certificate. For the
TLS before OpenSSL, which is in the commits before this file, also set
`GRPC_ENFORCE_ALPN_ENABLED=false` for it. Load `BaselineOfGRPCInterop` from
`interop/src`, then:

```smalltalk
transport := GRPCHTTP2Transport new.
transport tlsSettings
	certificateAuthoritiesFile: '/path/to/grpc-go/testdata/ca.pem';
	serverName: 'foo.test.google.fr'.
(GRPCInteropTimings
	endpoint: (GRPCEndpoint fromString: 'https://127.0.0.1:10000')
	transport: transport) all
```

The calls that have a connection of their own use many ports of the computer. A port is only
free again some time after its connection has closed, 30 seconds on a Mac. When a call says
that it cannot connect, wait a minute before the next run.

For the numbers of the server, see [Load](../docs/interoperability.md#load).
