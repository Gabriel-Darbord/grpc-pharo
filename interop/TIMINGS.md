# Time over TLS, before and after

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
before, and Linux can take 40 ms to confirm. `GRPCHTTP2SecureStream` turns this off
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

Start the server of grpc-go with `-use_tls` and its test certificate. For the old
TLS, which is in the commits before this file, also set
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
