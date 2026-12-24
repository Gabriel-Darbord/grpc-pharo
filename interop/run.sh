#!/usr/bin/env bash
# Runs the client and the server of this checkout against grpc-go and against
# each other, without TLS and over TLS. The client also runs against the HPACK
# test cases, and the server against h2spec, against clients whose certificate it
# has to refuse, and against a load of calls. Writes interop/REPORT.md, or the file
# given as the only argument. Fails when a case does, and when the Go client does,
# after it has written the report.
#
# The load is short. For a longer one, with its numbers on the output:
#
#   INTEROP_LOAD_FOR=1m INTEROP_LOAD_CUTS=10000 interop/run.sh other-file.md
#
# At its end the server gets a few new certificates while calls go on. For an hour:
#
#   INTEROP_RENEW_FOR=1h INTEROP_RENEW_EVERY=1m interop/run.sh other-file.md
#
# Needs go, git, curl and unzip. What it downloads is kept in
# ~/.cache/grpc-pharo-interop (or $GRPC_INTEROP_CACHE); everything else lives in
# a temporary directory, removed with the servers and the images at the end.
set -euo pipefail

HPACK_CASES=8a1406e7d14bfcb6c046021f13cc15cfb162726d
H2SPEC=v2.6.0
H2SPEC_COMMIT=70ac2294010887f48b18e2d64f5cccd48421fad1
PHARO_IMAGE=Pharo14.0-SNAPSHOT.build.830.sha.869e4afb96.arch.64bit
PHARO_SHA256=131109614ec7b781a3176bd2e3664b8b4b51baf1419c7eb64bd08bbad1f799b4

here=$(cd "$(dirname "$0")" && pwd)
checkout=$(dirname "$here")
load_calls=100 load_for=${INTEROP_LOAD_FOR:-3s} load_cuts=${INTEROP_LOAD_CUTS:-1000}
renew_for=${INTEROP_RENEW_FOR:-15s} renew_every=${INTEROP_RENEW_EVERY:-5s}
# The programs in interop are built with the version of grpc-go that go.mod names,
# and the server and the client with the same one.
GRPC_GO=$(sed -n 's/^[[:space:]]*google.golang.org\/grpc \(v[0-9.]*\)$/\1/p' "$here/go.mod")
[ -n "$GRPC_GO" ] || { echo "No version of grpc-go in $here/go.mod" >&2; exit 1; }
report=${1:-$here/REPORT.md}
case $report in /*) ;; *) report=$PWD/$report ;; esac
cache=${GRPC_INTEROP_CACHE:-$HOME/.cache/grpc-pharo-interop}
work=$(mktemp -d "${TMPDIR:-/tmp}/grpc-pharo-interop.XXXXXX")
server_pid= tls_server_pid= health_pid= tls_pid= pharo_pid= client_pid= image_pid=

stop() {
	status=$?
	trap - EXIT
	for pid in $image_pid $client_pid $pharo_pid $tls_pid $health_pid $tls_server_pid $server_pid; do end "$pid"; done
	if [ $status -eq 0 ]; then
		rm -rf "$work"
	else
		echo "Failed. The logs are in $work" >&2
	fi
	exit $status
}
# Asks a process to stop, and makes it after two seconds, for one that is
# stalled or suspended does not answer.
end() {
	kill "$1" 2>/dev/null || return 0
	for _ in $(seq 20); do
		kill -0 "$1" 2>/dev/null || break
		sleep 0.1
	done
	kill -KILL "$1" 2>/dev/null || true
	wait "$1" 2>/dev/null || true
}

# Waits until a process ends, for so many seconds. Fails when it goes on.
ends_within() {
	for _ in $(seq $(($2 * 10))); do
		kill -0 "$1" 2>/dev/null || return 0
		sleep 0.1
	done
	return 1
}
# Waits for a server to say where it listens, and prints that. Takes its
# process, its log, and the sed command that finds it.
listening() {
	for _ in $(seq 100); do
		found=$(sed -n "$3" "$2")
		[ -z "$found" ] || { echo "$found"; return; }
		kill -0 "$1" 2>/dev/null || break
		sleep 0.1
	done
	cat "$2" >&2
	echo "The server does not listen" >&2
	return 1
}

trap stop EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# --- What it needs

go_bin=$cache/grpc-go-$GRPC_GO
if [ ! -x "$go_bin/server" ] || [ ! -x "$go_bin/client" ]; then
	echo "Building the interoperability server and client of grpc-go $GRPC_GO"
	GOBIN=$go_bin go install \
		"google.golang.org/grpc/interop/server@$GRPC_GO" \
		"google.golang.org/grpc/interop/client@$GRPC_GO"
fi

image_zip=$cache/$PHARO_IMAGE.zip
if [ ! -f "$image_zip" ]; then
	echo "Downloading $PHARO_IMAGE"
	curl -fsSL -o "$work/image.zip" "https://files.pharo.org/image/140/$PHARO_IMAGE.zip"
	mv "$work/image.zip" "$image_zip"
fi
if command -v sha256sum >/dev/null; then sum=sha256sum; else sum="shasum -a 256"; fi
[ "$($sum "$image_zip" | cut -d' ' -f1)" = $PHARO_SHA256 ] || {
	echo "$image_zip is not the image expected; delete it to download it again" >&2
	exit 1
}

case $(uname -s) in
	Darwin) vm=Pharo.app/Contents/MacOS/Pharo ;;
	Linux) vm=pharo ;;
	*) echo "No Pharo VM known for $(uname -s)" >&2; exit 1 ;;
esac
if [ ! -x "$cache/vm/$vm" ]; then
	echo "Downloading the stable Pharo VM"
	curl -fsSL -o "$work/vm.zip" \
		"https://files.pharo.org/get-files/140/pharo-vm-$(uname -s)-$(uname -m)-stable.zip"
	mkdir -p "$cache/vm"
	unzip -qo "$work/vm.zip" -d "$cache/vm"
fi

hpack=$cache/hpack-test-case-$HPACK_CASES
if [ ! -d "$hpack" ]; then
	echo "Downloading the HPACK test cases"
	git init -q "$work/hpack"
	git -C "$work/hpack" fetch -q --depth 1 https://github.com/http2jp/hpack-test-case "$HPACK_CASES"
	git -C "$work/hpack" checkout -q FETCH_HEAD
	mv "$work/hpack" "$hpack"
fi

# "go install" does not take it, for the path of the module lacks its /v2.
h2spec=$cache/h2spec-$H2SPEC_COMMIT
if [ ! -x "$h2spec" ]; then
	echo "Building h2spec $H2SPEC"
	git init -q "$work/h2spec"
	git -C "$work/h2spec" fetch -q --depth 1 https://github.com/summerwind/h2spec "$H2SPEC_COMMIT"
	git -C "$work/h2spec" checkout -q FETCH_HEAD
	(cd "$work/h2spec" && go build -o "$work/h2spec.bin" ./cmd/h2spec)
	mv "$work/h2spec.bin" "$h2spec"
fi

echo "Building the health service, the servers for TLS and the load program"
(cd "$here" && go build -o "$work/health" ./health && go build -o "$work/tls" ./tls && go build -o "$work/load" ./load)
# The certificates that grpc-go publishes for its tests.
testdata=$(cd "$here" && go list -m -f '{{.Dir}}' google.golang.org/grpc)/testdata
tls_name=foo.test.google.fr

# --- The image, with this checkout and the harness. Two copies of it run: one is
# --- the server, the other one the client.

unzip -q "$image_zip" -d "$work/client"
mv "$work"/client/*.image "$work/client/interop.image"
mv "$work"/client/*.changes "$work/client/interop.changes"

cat >"$work/load.st" <<SMALLTALK
Metacello new baseline: 'GRPC'; repository: 'tonel://$checkout/src'; load: 'server'.
Metacello new baseline: 'GRPCInterop'; repository: 'tonel://$here/src'; load.
#( #GRPCInteropTest #GRPCInteropServerTest ) do: [ :name |
	| result |
	result := (Smalltalk globals at: name) suite run.
	Transcript show: 'Tests of the harness: ', result printString; cr.
	result hasPassed ifFalse: [ Error signal: 'The harness fails its own tests: ', result printString ] ].
SMALLTALK
echo 'GRPCInteropServer runFromEnvironment.' >"$work/server.st"
echo 'GRPCInteropRunner runFromEnvironment.' >"$work/client.st"

echo "Loading this checkout into an image"
(cd "$work/client" && exec "$cache/vm/$vm" --headless interop.image st "$work/load.st" --save --quit) \
	>"$work/load.log" 2>&1 &
image_pid=$!
if ! ends_within $image_pid 300 || ! wait $image_pid; then
	tail -40 "$work/load.log" >&2
	echo "The checkout does not load" >&2
	exit 1
fi
image_pid=
grep '^Tests of the harness' "$work/load.log"
cp -R "$work/client" "$work/server"

# --- The servers, on free ports of their choosing

GRPC_GO_LOG_SEVERITY_LEVEL=info "$go_bin/server" -port 0 >"$work/server.log" 2>&1 &
server_pid=$!
GRPC_GO_LOG_SEVERITY_LEVEL=info "$go_bin/server" -port 0 -use_tls \
	-tls_cert_file "$testdata/server1.pem" -tls_key_file "$testdata/server1.key" >"$work/tls-server.log" 2>&1 &
tls_server_pid=$!
"$work/health" >"$work/health.log" 2>&1 &
health_pid=$!
mkdir "$work/certificates"
"$work/tls" "$work/certificates" >"$work/tls.log" 2>&1 &
tls_pid=$!
listens='s/.*interop server listening on .*:\([0-9][0-9]*\)$/\1/p'
port=$(listening $server_pid "$work/server.log" "$listens")
tls_port=$(listening $tls_server_pid "$work/tls-server.log" "$listens")
ports=$(listening $health_pid "$work/health.log" 's/^listening on \([0-9]*\), driven on \([0-9]*\)$/\1 \2/p')
health_port=${ports% *} driver_port=${ports#* }
tls_driver_port=$(listening $tls_pid "$work/tls.log" 's/^driven on \([0-9]*\)$/\1/p')
(cd "$work/server" && INTEROP_TLS_CASES=$work/certificates exec "$cache/vm/$vm" --headless interop.image st "$work/server.st") \
	>"$work/pharo.log" 2>&1 &
pharo_pid=$!
ports=$(listening $pharo_pid "$work/pharo.log" 's/^listening on \([0-9]*\), driven on \([0-9]*\)$/\1 \2/p')
pharo_port=${ports% *} pharo_driver_port=${ports#* }
# One asks for no certificate, one asks for one, and one requires one.
read -r pharo_tls_port pharo_asking_port pharo_requiring_port \
	<<<"$(sed -n 's/^over TLS on \(.*\)$/\1/p' "$work/pharo.log")"
echo "The Go server listens on port $port, and on port $tls_port over TLS, its health service on port $health_port, the Pharo server on port $pharo_port, and on ports $pharo_tls_port, $pharo_asking_port and $pharo_requiring_port over TLS"

# --- The Go client, against each server. Against its own, it shows that the
# --- server gives what a case expects. It puts no deadline on most of its calls,
# --- so the time limit is here.

go_client_cases="empty_unary large_unary custom_metadata status_code_and_message \
special_status_message unimplemented_method unimplemented_service \
client_streaming server_streaming ping_pong empty_stream \
cancel_after_begin cancel_after_first_response timeout_on_sleeping_server \
rpc_soak channel_soak"

# What the image of the client reads, as NAME=VALUE
results=("INTEROP_GO_CLIENT_CASES=$go_client_cases")
failed_before=

# Runs all cases against a server. The first two arguments start the names of the
# results, and say who the server is. The others tell the client where it is.
run_go_client() {
	local name result variables=$1 server=$2
	shift 2
	for name in $go_client_cases; do
		"$go_bin/client" -server_host 127.0.0.1 "$@" -test_case "$name" \
			>>"$work/go-client.log" 2>&1 &
		client_pid=$!
		if ! ends_within $client_pid 10; then
			end $client_pid
			result="hangs, stopped after 10 seconds"
		elif wait $client_pid; then
			result=pass
		else
			result=FAIL
		fi
		client_pid=
		[ "$result" = pass ] || failed_before=yes
		echo "Go client, $server, $name: $result"
		results+=("${variables}_$name=$result")
	done
}
run_go_client INTEROP_REFERENCE "Go server" -server_port "$port"
run_go_client INTEROP_TLS_REFERENCE "Go server over TLS" -server_port "$tls_port" \
	-use_tls -use_test_ca -ca_file "$testdata/ca.pem" -server_host_override $tls_name
run_go_client INTEROP_GO_CLIENT "Pharo server" -server_port "$pharo_port"
run_go_client INTEROP_GO_CLIENT_TLS "Pharo server over TLS" -server_port "$pharo_tls_port" \
	-use_tls -use_test_ca -ca_file "$work/certificates/authority.pem" -server_host_override localhost

# --- The Pharo server against clients that show a certificate, and that have to
# --- be refused

callers=$work/callers.json
curl -fsS --max-time 120 -o "$callers" "http://127.0.0.1:$tls_driver_port/callers" -G \
	-d "not-asked=127.0.0.1:$pharo_tls_port" -d "asked=127.0.0.1:$pharo_asking_port" \
	-d "required=127.0.0.1:$pharo_requiring_port" -d "driver=http://127.0.0.1:$pharo_driver_port"
if grep -q '"passed": false' "$callers"; then
	cat "$callers"
	failed_before=yes
fi
echo "Clients of the Pharo server over TLS: $(grep -c '"passed": true' "$callers") of $(grep -c '"passed"' "$callers") as expected"

# --- The Pharo server against h2spec

# Takes the start of the names of the results, who the server is, its port, and
# more arguments for h2spec.
run_h2spec() {
	local part passed result variables=$1 server=$2 at=$3
	shift 3
	for part in generic http2 hpack; do
		"$h2spec" "$part" --strict -h 127.0.0.1 -p "$at" "$@" >"$work/h2spec-$part.log" 2>&1 &
		client_pid=$!
		passed=
		if ! ends_within $client_pid 120; then
			end $client_pid
		elif wait $client_pid; then
			passed=yes
		fi
		client_pid=
		result=$(sed -n 's/^\([0-9]* tests, .* failed\).*/\1/p' "$work/h2spec-$part.log")
		if [ -z "$passed" ] || [ -z "$result" ]; then
			cat "$work/h2spec-$part.log"
			failed_before=yes
		fi
		result=${result:-does not end}
		echo "h2spec, $server, $part: $result"
		results+=("${variables}_$part=$result")
	done
}
run_h2spec INTEROP_H2SPEC "Pharo server" "$pharo_port"
run_h2spec INTEROP_H2SPEC_TLS "Pharo server over TLS" "$pharo_tls_port" -t -k

# --- The Pharo server under load. Its limits of time are those of the program.

run_load() {
	local result variable=$1 server=$2 at=$3
	shift 3
	echo "Load, $server"
	if "$work/load" -address "127.0.0.1:$at" -driver "http://127.0.0.1:$pharo_driver_port" \
		-calls "$load_calls" -for "$load_for" -cuts "$load_cuts" "$@"; then
		result="pass. No wrong answer, no failed call, and no connection, call or session of OpenSSL is left."
	else
		result="**FAIL**"
		failed_before=yes
	fi
	results+=("$variable=$result")
}
run_load INTEROP_LOAD "Pharo server" "$pharo_port"
run_load INTEROP_LOAD_TLS "Pharo server over TLS" "$pharo_tls_port" -ca "$work/certificates/authority.pem"
run_load INTEROP_RENEWALS "Pharo server over TLS, with new certificates" "$pharo_tls_port" \
	-ca "$work/certificates/authority.pem" -renew-only \
	-renew "http://127.0.0.1:$tls_driver_port/renew" -every "$renew_every" -renew-for "$renew_for"

# --- The client of this checkout, against both servers

tree=$(git -C "$checkout" rev-parse --short=12 HEAD:src)
[ -z "$(git -C "$checkout" status --porcelain -- src)" ] || tree="$tree, with uncommitted changes"

cd "$work/client"
env "${results[@]}" \
	INTEROP_GO_SERVER="http://127.0.0.1:$port" \
	INTEROP_GO_HEALTH="http://127.0.0.1:$health_port" \
	INTEROP_GO_HEALTH_DRIVER="http://127.0.0.1:$driver_port" \
	INTEROP_PHARO_SERVER="http://127.0.0.1:$pharo_port" \
	INTEROP_PHARO_HEALTH="http://127.0.0.1:$pharo_port" \
	INTEROP_PHARO_HEALTH_DRIVER="http://127.0.0.1:$pharo_driver_port" \
	INTEROP_PHARO_TLS_SERVER="https://127.0.0.1:$pharo_tls_port" \
	INTEROP_PHARO_TLS_HEALTH="https://127.0.0.1:$pharo_tls_port" \
	INTEROP_PHARO_TLS_HEALTH_DRIVER="http://127.0.0.1:$pharo_driver_port" \
	INTEROP_CALLERS="$callers" \
	INTEROP_TLS_SERVER="https://127.0.0.1:$tls_port" \
	INTEROP_TLS_SERVER_NAME="$tls_name" \
	INTEROP_TLS_AUTHORITIES="$testdata/ca.pem" \
	INTEROP_TLS_CASES="$work/certificates" \
	INTEROP_TLS_DRIVER="http://127.0.0.1:$tls_driver_port" \
	INTEROP_REPORT="$report" \
	INTEROP_TREE="$tree" \
	INTEROP_HPACK_CASES="$hpack" \
	INTEROP_HPACK_COMMIT="$HPACK_CASES" \
	INTEROP_GRPC_GO="$GRPC_GO" \
	INTEROP_H2SPEC_VERSION="$H2SPEC" \
	INTEROP_LOAD_CALLS="$load_calls" \
	INTEROP_LOAD_FOR="$load_for" \
	INTEROP_LOAD_CUTS="$load_cuts" \
	INTEROP_RENEW_FOR="$renew_for" \
	INTEROP_RENEW_EVERY="$renew_every" \
	INTEROP_IMAGE="$PHARO_IMAGE" \
	"$cache/vm/$vm" --headless interop.image st "$work/client.st" --quit \
	>"$work/image.log" 2>&1 &
image_pid=$!
# Each call has its own limit in the image. This one is for the image itself.
failed=
if ! ends_within $image_pid 480; then
	end $image_pid
	echo "The image does not end, stopped after 480 seconds" >&2
	failed=yes
elif ! wait $image_pid; then
	failed=yes
fi
image_pid=
grep -E '^(pass |FAIL |Against |      )' "$work/image.log" || true

kill -0 $server_pid || { echo "The server stopped on its own" >&2; exit 1; }
kill -0 $tls_server_pid || { echo "The server over TLS stopped on its own" >&2; exit 1; }
kill -0 $health_pid || { echo "The health service stopped on its own" >&2; exit 1; }
kill -0 $tls_pid || { echo "The servers of interop/tls stopped on their own" >&2; exit 1; }
kill -0 $pharo_pid || { echo "The Pharo server stopped on its own" >&2; exit 1; }
left=$(curl -fsS --max-time 30 "http://127.0.0.1:$pharo_driver_port/stop")
echo "The Pharo server has stopped, with this left: $left"
[ "$left" = "0 connections, 0 calls, 0 processes, 0 sessions" ] || failed_before=yes
if [ -n "$failed" ]; then
	grep -q '^FAIL ' "$work/image.log" || tail -40 "$work/image.log" >&2
	exit 1
fi
[ -z "$failed_before" ] || { echo "The Go client, a client over TLS, h2spec, the load or the stop of the server failed, see above" >&2; exit 1; }
echo "Wrote $report"
