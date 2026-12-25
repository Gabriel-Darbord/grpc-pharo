# grpc-pharo and grpc-go

Written by `interop/run.sh`. Run it again instead of editing this file.

- Library: the directory `src` with the Git tree `5cc3893f0607`
- Go: `google.golang.org/grpc/interop/server` and `client` v1.86.0
- Image: Pharo14.0-SNAPSHOT.build.830.sha.869e4afb96.arch.64bit. The Pharo client and the Pharo server each run in one of their own.
- OpenSSL: 3.6.0
- Each case of the Pharo client: 100 calls, one after the other, each stopped after 3 seconds, unless its section says otherwise. A case ends at its first call that hangs.

**The Pharo client passes 48 of 48 cases against the Go server without TLS, and 69 of 69 over TLS. It passes 48 of 48 against the Pharo server without TLS, and 48 of 48 over TLS.**

**The Go client passes 16 of 16 cases against the Pharo server without TLS, and 16 of 16 over TLS.**

A case of the Pharo client passes when all its calls give what is expected, and none sends more DATA than the server had allowed by then. The sections before "The Pharo server" are about this client and the Go server.

## Without TLS

### Standard cases, unary

Those of the [interoperability test descriptions](https://github.com/grpc/grpc/blob/50d122b438922ee55e7a2fc54655a05ba33ef293/doc/interop-test-descriptions.md).

The last column is the Go client of the same version against the same server, run once for each case before the client of this library. In its `custom_metadata` it sends and asks for one byte, instead of the sizes of the description. The second `custom_metadata` here does the same.

| Case | Expected | Happened | Result | Go client |
|---|---|---|---|---|
| empty_unary | status `'OK'`, messages `1`, message `ByteArray['']` | As expected | pass | pass |
| large_unary | status `'OK'`, messages `1`, payload body bytes `314159` | As expected | pass | pass |
| custom_metadata | status `'OK'`, messages `1`, payload body bytes `314159`, initial metadata `['test_initial_metadata_value']`, trailing metadata `[ByteArray['ababab']]` | As expected | pass | no such call |
| custom_metadata, as the Go client sends it | status `'OK'`, messages `1`, payload body bytes `1`, initial metadata `['test_initial_metadata_value']`, trailing metadata `[ByteArray['0a0b0a0b0a0b']]` | As expected | pass | pass |
| status_code_and_message | status `'UNKNOWN'`, messages `0`, status message `'test status message'` | As expected | pass | pass |
| special_status_message | status `'UNKNOWN'`, messages `0`, status message `'\t\ntest with whitespace\r\nand Unicode BMP ☺ and non-BMP 😈\t\n'` | As expected | pass | pass |
| unimplemented_method | status `'UNIMPLEMENTED'`, messages `0` | As expected | pass | pass |
| unimplemented_service | status `'UNIMPLEMENTED'`, messages `0` | As expected | pass | pass |

### Standard cases, streaming

Of `custom_metadata` and `status_code_and_message`, this is the half that uses `FullDuplexCall`; the Go client runs both halves as one case. The last case is not in the descriptions: it waits for a message when its deadline passes, while the one before it is often still connecting.

| Case | Expected | Happened | Result | Go client |
|---|---|---|---|---|
| client_streaming | status `'OK'`, messages `1`, aggregated payload size `74922` | As expected | pass | pass |
| server_streaming | status `'OK'`, payload body bytes `[31415,9,2653,58979]` | As expected | pass | pass |
| ping_pong | status `'OK'`, payload body bytes `[31415,9,2653,58979]` | As expected | pass | pass |
| empty_stream | status `'OK'`, messages `0` | As expected | pass | pass |
| custom_metadata | status `'OK'`, payload body bytes `[314159]`, initial metadata `['test_initial_metadata_value']`, trailing metadata `[ByteArray['ababab']]`, initial metadata before the first message `['test_initial_metadata_value']` | As expected | pass | no such call |
| custom_metadata, as the Go client sends it | status `'OK'`, payload body bytes `[1]`, initial metadata `['test_initial_metadata_value']`, trailing metadata `[ByteArray['0a0b0a0b0a0b']]`, initial metadata before the first message `['test_initial_metadata_value']` | As expected | pass | pass |
| status_code_and_message | status `'UNKNOWN'`, messages `0`, status message `'test status message'` | As expected | pass | pass |
| cancel_after_begin | status `'CANCELLED'`, messages `0` | As expected | pass | pass |
| cancel_after_first_response | status `'CANCELLED'`, payload body bytes `[31415]` | As expected | pass | pass |
| timeout_on_sleeping_server | status `'DEADLINE_EXCEEDED'`, messages `0` | As expected | pass | pass |
| timeout_on_sleeping_server, after 50 ms | status `'DEADLINE_EXCEEDED'`, messages `0` | As expected | pass | no such call |

### Upload size

A request with a body of the size given, whose answer is empty. "Past the window" is the most bytes that were sent beyond what the server had allowed. "In one write" gives TCP the same bytes in fewer pieces.

| Enveloped | Message | Body | Past the window | Expected | Happened | Result |
|---:|---:|---:|---:|---|---|---|
| 1,000 | 995 | 989 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 16,382 | 16,377 | 16,371 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 16,383 | 16,378 | 16,372 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 16,384 | 16,379 | 16,373 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 16,385 | 16,380 | 16,374 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 65,534 | 65,529 | 65,521 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 65,535 | 65,530 | 65,522 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 65,536 | 65,531 | 65,523 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 65,540 | 65,535 | 65,527 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 131,071 | 131,066 | 131,058 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 271,841 | 271,836 | 271,828 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 65,536, in one write | 65,531 | 65,523 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 271,841, in one write | 271,836 | 271,828 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |

### Download size

A request of a few bytes that asks for a body of the size given.

| Enveloped | Message | Body | Expected | Happened | Result |
|---:|---:|---:|---|---|---|
| 1,000 | 995 | 989 | status `'OK'`, messages `1`, payload body bytes `989` | As expected | pass |
| 16,384 | 16,379 | 16,373 | status `'OK'`, messages `1`, payload body bytes `16373` | As expected | pass |
| 65,534 | 65,529 | 65,521 | status `'OK'`, messages `1`, payload body bytes `65521` | As expected | pass |
| 65,535 | 65,530 | 65,522 | status `'OK'`, messages `1`, payload body bytes `65522` | As expected | pass |
| 65,536 | 65,531 | 65,523 | status `'OK'`, messages `1`, payload body bytes `65523` | As expected | pass |
| 65,540 | 65,535 | 65,527 | status `'OK'`, messages `1`, payload body bytes `65527` | As expected | pass |
| 131,071 | 131,066 | 131,058 | status `'OK'`, messages `1`, payload body bytes `131058` | As expected | pass |
| 314,172 | 314,167 | 314,159 | status `'OK'`, messages `1`, payload body bytes `314159` | As expected | pass |

### Calls that share a connection

In the other cases each call has a connection of its own. Here all calls of a case use the same one, so they also share its windows and its header tables. Each stream is followed by a unary call.

| Case | Expected | Happened | Result |
|---|---|---|---|
| empty_unary | status `'OK'`, messages `1`, message `ByteArray['']` | As expected | pass |
| large_unary | status `'OK'`, messages `1`, payload body bytes `314159` | As expected | pass |
| status_code_and_message | status `'UNKNOWN'`, messages `0`, status message `'test status message'` | As expected | pass |
| ping_pong | status `'OK'`, payload body bytes `[31415,9,2653,58979]`, then empty_unary `'OK'` | As expected | pass |
| status_code_and_message | status `'UNKNOWN'`, messages `0`, status message `'test status message'`, then empty_unary `'OK'` | As expected | pass |
| cancel_after_begin | status `'CANCELLED'`, messages `0`, then empty_unary `'OK'` | As expected | pass |
| cancel_after_first_response | status `'CANCELLED'`, payload body bytes `[31415]`, then empty_unary `'OK'` | As expected | pass |

### Health service

The health service of the same version of grpc-go, which `interop/health` runs. Each call watches a name the server does not know yet. The harness changes its status once the client has seen the one before, then the client cancels the watch and the server tells why the watch ended.

| Case | Expected | Happened | Result |
|---|---|---|---|
| Health.Watch | statuses `['SERVICE_UNKNOWN','SERVING','NOT_SERVING']`, status `'CANCELLED'`, the server saw `'context canceled'` | As expected | pass |

## Over TLS

The same server and the same cases, with `-use_tls`. The server has the test certificate of grpc-go for `foo.test.google.fr`, and refuses a client that does not offer `h2`. Both clients check the certificate against the test authority of grpc-go.

### Standard cases, unary

Those of the [interoperability test descriptions](https://github.com/grpc/grpc/blob/50d122b438922ee55e7a2fc54655a05ba33ef293/doc/interop-test-descriptions.md).

The last column is the Go client of the same version against the same server, run once for each case before the client of this library. In its `custom_metadata` it sends and asks for one byte, instead of the sizes of the description. The second `custom_metadata` here does the same.

| Case | Expected | Happened | Result | Go client |
|---|---|---|---|---|
| empty_unary | status `'OK'`, messages `1`, message `ByteArray['']` | As expected | pass | pass |
| large_unary | status `'OK'`, messages `1`, payload body bytes `314159` | As expected | pass | pass |
| custom_metadata | status `'OK'`, messages `1`, payload body bytes `314159`, initial metadata `['test_initial_metadata_value']`, trailing metadata `[ByteArray['ababab']]` | As expected | pass | no such call |
| custom_metadata, as the Go client sends it | status `'OK'`, messages `1`, payload body bytes `1`, initial metadata `['test_initial_metadata_value']`, trailing metadata `[ByteArray['0a0b0a0b0a0b']]` | As expected | pass | pass |
| status_code_and_message | status `'UNKNOWN'`, messages `0`, status message `'test status message'` | As expected | pass | pass |
| special_status_message | status `'UNKNOWN'`, messages `0`, status message `'\t\ntest with whitespace\r\nand Unicode BMP ☺ and non-BMP 😈\t\n'` | As expected | pass | pass |
| unimplemented_method | status `'UNIMPLEMENTED'`, messages `0` | As expected | pass | pass |
| unimplemented_service | status `'UNIMPLEMENTED'`, messages `0` | As expected | pass | pass |

### Standard cases, streaming

Of `custom_metadata` and `status_code_and_message`, this is the half that uses `FullDuplexCall`; the Go client runs both halves as one case. The last case is not in the descriptions: it waits for a message when its deadline passes, while the one before it is often still connecting.

| Case | Expected | Happened | Result | Go client |
|---|---|---|---|---|
| client_streaming | status `'OK'`, messages `1`, aggregated payload size `74922` | As expected | pass | pass |
| server_streaming | status `'OK'`, payload body bytes `[31415,9,2653,58979]` | As expected | pass | pass |
| ping_pong | status `'OK'`, payload body bytes `[31415,9,2653,58979]` | As expected | pass | pass |
| empty_stream | status `'OK'`, messages `0` | As expected | pass | pass |
| custom_metadata | status `'OK'`, payload body bytes `[314159]`, initial metadata `['test_initial_metadata_value']`, trailing metadata `[ByteArray['ababab']]`, initial metadata before the first message `['test_initial_metadata_value']` | As expected | pass | no such call |
| custom_metadata, as the Go client sends it | status `'OK'`, payload body bytes `[1]`, initial metadata `['test_initial_metadata_value']`, trailing metadata `[ByteArray['0a0b0a0b0a0b']]`, initial metadata before the first message `['test_initial_metadata_value']` | As expected | pass | pass |
| status_code_and_message | status `'UNKNOWN'`, messages `0`, status message `'test status message'` | As expected | pass | pass |
| cancel_after_begin | status `'CANCELLED'`, messages `0` | As expected | pass | pass |
| cancel_after_first_response | status `'CANCELLED'`, payload body bytes `[31415]` | As expected | pass | pass |
| timeout_on_sleeping_server | status `'DEADLINE_EXCEEDED'`, messages `0` | As expected | pass | pass |
| timeout_on_sleeping_server, after 50 ms | status `'DEADLINE_EXCEEDED'`, messages `0` | As expected | pass | no such call |

### Upload size

A request with a body of the size given, whose answer is empty. "Past the window" is the most bytes that were sent beyond what the server had allowed. "In one write" gives TCP the same bytes in fewer pieces.

| Enveloped | Message | Body | Past the window | Expected | Happened | Result |
|---:|---:|---:|---:|---|---|---|
| 1,000 | 995 | 989 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 16,382 | 16,377 | 16,371 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 16,383 | 16,378 | 16,372 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 16,384 | 16,379 | 16,373 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 16,385 | 16,380 | 16,374 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 65,534 | 65,529 | 65,521 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 65,535 | 65,530 | 65,522 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 65,536 | 65,531 | 65,523 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 65,540 | 65,535 | 65,527 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 131,071 | 131,066 | 131,058 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 271,841 | 271,836 | 271,828 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 65,536, in one write | 65,531 | 65,523 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |
| 271,841, in one write | 271,836 | 271,828 | 0 | status `'OK'`, messages `1`, payload body bytes `0` | As expected | pass |

### Download size

A request of a few bytes that asks for a body of the size given.

| Enveloped | Message | Body | Expected | Happened | Result |
|---:|---:|---:|---|---|---|
| 1,000 | 995 | 989 | status `'OK'`, messages `1`, payload body bytes `989` | As expected | pass |
| 16,384 | 16,379 | 16,373 | status `'OK'`, messages `1`, payload body bytes `16373` | As expected | pass |
| 65,534 | 65,529 | 65,521 | status `'OK'`, messages `1`, payload body bytes `65521` | As expected | pass |
| 65,535 | 65,530 | 65,522 | status `'OK'`, messages `1`, payload body bytes `65522` | As expected | pass |
| 65,536 | 65,531 | 65,523 | status `'OK'`, messages `1`, payload body bytes `65523` | As expected | pass |
| 65,540 | 65,535 | 65,527 | status `'OK'`, messages `1`, payload body bytes `65527` | As expected | pass |
| 131,071 | 131,066 | 131,058 | status `'OK'`, messages `1`, payload body bytes `131058` | As expected | pass |
| 314,172 | 314,167 | 314,159 | status `'OK'`, messages `1`, payload body bytes `314159` | As expected | pass |

### Calls that share a connection

In the other cases each call has a connection of its own. Here all calls of a case use the same one, so they also share its windows and its header tables. Each stream is followed by a unary call.

| Case | Expected | Happened | Result |
|---|---|---|---|
| empty_unary | status `'OK'`, messages `1`, message `ByteArray['']` | As expected | pass |
| large_unary | status `'OK'`, messages `1`, payload body bytes `314159` | As expected | pass |
| status_code_and_message | status `'UNKNOWN'`, messages `0`, status message `'test status message'` | As expected | pass |
| ping_pong | status `'OK'`, payload body bytes `[31415,9,2653,58979]`, then empty_unary `'OK'` | As expected | pass |
| status_code_and_message | status `'UNKNOWN'`, messages `0`, status message `'test status message'`, then empty_unary `'OK'` | As expected | pass |
| cancel_after_begin | status `'CANCELLED'`, messages `0`, then empty_unary `'OK'` | As expected | pass |
| cancel_after_first_response | status `'CANCELLED'`, payload body bytes `[31415]`, then empty_unary `'OK'` | As expected | pass |

### Certificates and handshakes

Servers that `interop/tls` runs with the TLS of Go, each with a certificate made for the run. A server that has to be refused stands beside one that differs in this point only, and passes. "Refused" also means that the client has sent no headers of a call, and that the server has read no byte. Each case is run 10 times.

| Case | Expected | Happened | Result | Go client |
|---|---|---|---|---|
| all is right | status `'OK'` | As expected | pass | passes |
| unknown authority | refused | Cannot connect to the server: The certificate of the server is refused for localhost: no trusted authority has signed it, unable to get local issuer certificate | pass | refuses |
| the same authority, given to the client | status `'OK'` | As expected | pass | passes |
| expired | refused | Cannot connect to the server: The certificate of the server is refused for localhost: certificate has expired | pass | refuses |
| not valid yet | refused | Cannot connect to the server: The certificate of the server is refused for localhost: certificate is not yet valid or the system clock is incorrect | pass | refuses |
| another name | refused | Cannot connect to the server: The certificate of the server is refused for localhost: hostname mismatch | pass | refuses |
| that name, given to the client | status `'OK'` | As expected | pass | passes |
| wildcard | status `'OK'` | As expected | pass | passes |
| wildcard, one level too high | refused | Cannot connect to the server: The certificate of the server is refused for a.b.example.test: hostname mismatch | pass | refuses |
| IP address in the certificate | status `'OK'` | As expected | pass | passes |
| IP address not in the certificate | refused | Cannot connect to the server: The certificate of the server is refused for 127.0.0.1: IP address mismatch | pass | refuses |
| server without ALPN | refused | Cannot connect to the server: The server did not choose HTTP/2 (h2) in the TLS handshake (ALPN), so it does not speak gRPC on this port | pass | refuses |
| server that chooses http/1.1 only | refused | Cannot connect to the server: The TLS handshake failed: tlsv1 alert no application protocol | pass | refuses |
| client certificate asked, none given | refused | The connection to the server failed: TLS failed: tlsv13 alert certificate required | pass | refuses |
| client certificate asked, of an unknown authority | refused | The connection to the server failed: TLS failed: tlsv1 alert unknown ca | pass | refuses |
| client certificate asked and given | status `'OK'` | As expected | pass | passes |
| client certificate asked, none given, TLS 1.2 | refused | Cannot connect to the server: The TLS handshake failed: ssl/tls alert handshake failure | pass | refuses |
| client certificate asked and given, TLS 1.2 | status `'OK'` | As expected | pass | passes |
| TLS 1.2 only | status `'OK'` | As expected | pass | passes |
| TLS 1.1 only | refused | Cannot connect to the server: The TLS handshake failed: tlsv1 alert protocol version | pass | refuses |

### Pieces and many connections

- large messages in pieces: 300 calls through a peer that passes on at most 1 byte at a time in the first call, 2 in the second, and so on. Each sends large messages while the server sends them back. As expected, pass.
- many connections, half of them refused: 1,000 connections, one after the other. Afterwards no SSL, socket or process is left. As expected, pass.

## Header blocks

The [HPACK test cases](https://github.com/http2jp/hpack-test-case) at `8a1406e7d14bfcb6c046021f13cc15cfb162726d`: the same headers, written by several encoders, and decoded by this library. The library also encodes those of `raw-data`, and decodes the result.

| Encoder | Blocks decoded | Result |
|---|---:|---|
| go-hpack | 3,384 | pass |
| haskell-http2-linear | 3,384 | pass |
| haskell-http2-linear-huffman | 3,384 | pass |
| haskell-http2-naive | 3,384 | pass |
| haskell-http2-naive-huffman | 3,384 | pass |
| haskell-http2-static | 3,384 | pass |
| haskell-http2-static-huffman | 3,384 | pass |
| nghttp2 | 3,384 | pass |
| nghttp2-16384-4096 | 3,267 | pass |
| nghttp2-change-table-size | 3,267 | pass |
| node-http2-hpack | 3,384 | pass |
| python-hpack | 3,384 | pass |
| raw-data | 3,384 | pass |
| swift-nio-hpack-huffman | 3,384 | pass |
| swift-nio-hpack-plain-text | 3,384 | pass |

## The Pharo server

It is `GRPCInteropServer`. It has one port without TLS, and three over TLS with a certificate that `interop/tls` makes for the run. The three differ in what they want of a client: one asks for no certificate, one asks for one, and one requires one. Where a table says only "over TLS", it is the first of them.

### With the Go client

The Go client runs each case once, against each of the servers. The soak cases repeat a large call, `channel_soak` with a new connection each time.

| Case | Pharo server | Pharo server over TLS | Go server | Go server over TLS |
|---|---|---|---|---|
| empty_unary | pass | pass | pass | pass |
| large_unary | pass | pass | pass | pass |
| custom_metadata | pass | pass | pass | pass |
| status_code_and_message | pass | pass | pass | pass |
| special_status_message | pass | pass | pass | pass |
| unimplemented_method | pass | pass | pass | pass |
| unimplemented_service | pass | pass | pass | pass |
| client_streaming | pass | pass | pass | pass |
| server_streaming | pass | pass | pass | pass |
| ping_pong | pass | pass | pass | pass |
| empty_stream | pass | pass | pass | pass |
| cancel_after_begin | pass | pass | pass | pass |
| cancel_after_first_response | pass | pass | pass | pass |
| timeout_on_sleeping_server | pass | pass | pass | pass |
| rpc_soak | pass | pass | pass | pass |
| channel_soak | pass | pass | pass | pass |

### With the Pharo client

The cases of "Without TLS", against the Pharo server in another image.

| Server | Cases | Passed | Result |
|---|---|---:|---|
| without TLS | Standard cases, unary | 8 of 8 | pass |
| without TLS | Standard cases, streaming | 11 of 11 | pass |
| without TLS | Health service | 1 of 1 | pass |
| without TLS | Upload size | 13 of 13 | pass |
| without TLS | Download size | 8 of 8 | pass |
| without TLS | Calls that share a connection | 7 of 7 | pass |
| over TLS | Standard cases, unary | 8 of 8 | pass |
| over TLS | Standard cases, streaming | 11 of 11 | pass |
| over TLS | Health service | 1 of 1 | pass |
| over TLS | Upload size | 13 of 13 | pass |
| over TLS | Download size | 8 of 8 | pass |
| over TLS | Calls that share a connection | 7 of 7 | pass |

### Certificates and handshakes

Clients that `interop/tls` runs, with certificates made for the run. All are clients of grpc-go, but for the ones whose name starts with "TLS": those speak only the TLS of Go, because grpc-go always offers `h2`. A client that has to be refused stands beside one that differs in this point only, and passes. One that passes also asks the server who called, and compares the subject, the names and the fingerprint with its certificate.

| Certificate of the client | Client | Expected | The client got | The server says | Result |
|---|---|---|---|---|---|
| not asked | no certificate | passes | passes, called by nobody |  | pass |
| not asked | a certificate that nobody asks for | passes | passes, called by nobody |  | pass |
| not asked | TLS 1.2 only | passes | passes, called by nobody |  | pass |
| not asked | TLS 1.1 only | refused | remote error: tls: protocol version not supported | GRPCTLSError: The TLS handshake failed: unsupported protocol | pass |
| not asked | a client that expects another server name | refused | tls: failed to verify certificate: x509: certificate is valid for localhost, not other.example.test | GRPCTLSError: The TLS handshake failed: ssl/tls alert bad certificate | pass |
| not asked | a client that trusts another authority | refused | tls: failed to verify certificate: x509: certificate signed by unknown authority | GRPCTLSError: The TLS handshake failed: ssl/tls alert bad certificate | pass |
| not asked | TLS without ALPN | refused | the server says that it ends, and sends nothing | GRPCTLSError: The client did not offer HTTP/2 (h2) in the TLS handshake (ALPN), so it does not speak gRPC | pass |
| not asked | TLS that offers http/1.1 only | refused | remote error: tls: no application protocol | GRPCTLSError: The TLS handshake failed: no application protocol | pass |
| not asked | TLS that offers http/1.1 and h2 | passes | passes, and speaks HTTP/2 |  | pass |
| asked | no certificate | passes | passes, called by nobody |  | pass |
| asked | a good certificate | passes | passes, called by CN=grpc-pharo test |  | pass |
| asked | a certificate of another authority | refused | remote error: tls: unknown certificate authority | GRPCTLSError: The certificate of the client is refused: no trusted authority has signed it, unable to get local issuer certificate | pass |
| required | a good certificate | passes | passes, called by CN=grpc-pharo test |  | pass |
| required | a good certificate, TLS 1.2 | passes | passes, called by CN=grpc-pharo test |  | pass |
| required | no certificate | refused | remote error: tls: certificate required | GRPCTLSError: The TLS handshake failed: peer did not return a certificate | pass |
| required | no certificate, TLS 1.2 | refused | remote error: tls: handshake failure | GRPCTLSError: The TLS handshake failed: peer did not return a certificate | pass |
| required | a certificate of another authority | refused | remote error: tls: unknown certificate authority | GRPCTLSError: The certificate of the client is refused: no trusted authority has signed it, unable to get local issuer certificate | pass |
| required | an expired certificate | refused | remote error: tls: expired certificate | GRPCTLSError: The certificate of the client is refused: certificate has expired | pass |
| required | a certificate that is not valid yet | refused | remote error: tls: bad certificate | GRPCTLSError: The certificate of the client is refused: certificate is not yet valid or the system clock is incorrect | pass |
| required | a certificate made for servers only | refused | remote error: tls: unsupported certificate | GRPCTLSError: The certificate of the client is refused: unsuitable certificate purpose | pass |

### With h2spec

[h2spec](https://github.com/summerwind/h2spec) v2.6.0 sends what RFC 7540 and RFC 7541 allow and forbid, and looks at the answer. It runs with `--strict`, which adds what the RFC only recommends.

| Part | Without TLS | Over TLS |
|---|---|---|
| generic | 44 tests, 44 passed, 0 skipped, 0 failed | 44 tests, 44 passed, 0 skipped, 0 failed |
| http2 | 95 tests, 95 passed, 0 skipped, 0 failed | 95 tests, 95 passed, 0 skipped, 0 failed |
| hpack | 8 tests, 8 passed, 0 skipped, 0 failed | 8 tests, 8 passed, 0 skipped, 0 failed |

### Under load

`interop/load` makes calls one at a time, then 100 at once on 1 connection and on 20, for up to 3s each. Then it opens 1000 connections and cuts each at a random moment, while other calls go on. Over TLS, half of them are cut during the handshake. Others then send one byte and wait, or send random bytes instead of a handshake or in the middle of a call. It compares every answer with what it sent, and asks the server what is left at the end. The last line is a run in which the server gets a new certificate every 5s, for 15s: the connections that are open go on calling, and each new certificate has to be seen by new connections.

- Without TLS: pass. No wrong answer, no failed call, and no connection, call or session of OpenSSL is left.
- Over TLS: pass. No wrong answer, no failed call, and no connection, call or session of OpenSSL is left.
- With new certificates: pass. No wrong answer, no failed call, and no connection, call or session of OpenSSL is left.

## Not covered

These cases of the descriptions do not run, neither against the Go server nor against the Pharo server:

- `client_compressed_unary`, `server_compressed_unary`, `client_compressed_streaming`, `server_compressed_streaming`: the Go client does not have them, and the Go server does not support them. The tests of the library cover compression on both sides.
- `cacheable_unary`: it needs a proxy that caches, and the Go client does not have it.
- `compute_engine_creds`, `jwt_token_creds`, `oauth2_auth_token`, `per_rpc_creds`, `google_default_credentials`, `compute_engine_channel_credentials`: they need TLS and an account.
- `orca_per_rpc`, `orca_oob`: they are about the reports that a load balancer reads.
- `max_concurrent_streams_connection_scaling`: it is about a client that opens more connections, and the Go client does not have it.
- The cases that the descriptions only plan, such as `long_lived_channel` and `concurrent_large_unary`: no client has them.
