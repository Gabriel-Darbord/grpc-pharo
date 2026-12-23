#!/usr/bin/env bash
# Runs the client of this checkout against the Go interoperability server, with
# TLS and without, against the servers of interop/health and interop/tls, and the
# HPACK test cases. Writes interop/REPORT.md, or the file given as the only
# argument. Fails when a case does, and when the Go client does, after it has
# written the report.
#
# Needs go, git, curl and unzip. What it downloads is kept in
# ~/.cache/grpc-pharo-interop (or $GRPC_INTEROP_CACHE); everything else lives in
# a temporary directory, removed with the server and the image at the end.
set -euo pipefail

HPACK_CASES=8a1406e7d14bfcb6c046021f13cc15cfb162726d
PHARO_IMAGE=Pharo14.0-SNAPSHOT.build.830.sha.869e4afb96.arch.64bit
PHARO_SHA256=131109614ec7b781a3176bd2e3664b8b4b51baf1419c7eb64bd08bbad1f799b4

here=$(cd "$(dirname "$0")" && pwd)
checkout=$(dirname "$here")
# interop/health and interop/tls are built with the version of grpc-go that go.mod
# names, and the server and the client with the same one.
GRPC_GO=$(sed -n 's/^[[:space:]]*google.golang.org\/grpc \(v[0-9.]*\)$/\1/p' "$here/go.mod")
[ -n "$GRPC_GO" ] || { echo "No version of grpc-go in $here/go.mod" >&2; exit 1; }
report=${1:-$here/REPORT.md}
case $report in /*) ;; *) report=$PWD/$report ;; esac
cache=${GRPC_INTEROP_CACHE:-$HOME/.cache/grpc-pharo-interop}
work=$(mktemp -d "${TMPDIR:-/tmp}/grpc-pharo-interop.XXXXXX")
server_pid= tls_server_pid= health_pid= tls_pid= client_pid= image_pid=

stop() {
	status=$?
	trap - EXIT
	for pid in $image_pid $client_pid $tls_pid $health_pid $tls_server_pid $server_pid; do end "$pid"; done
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

echo "Building the health service and the servers for TLS"
(cd "$here" && go build -o "$work/health" ./health && go build -o "$work/tls" ./tls)
# The certificates that grpc-go publishes for its tests.
testdata=$(cd "$here" && go list -m -f '{{.Dir}}' google.golang.org/grpc)/testdata
tls_name=foo.test.google.fr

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
echo "The server listens on port $port, and on port $tls_port over TLS"

# --- The Go client, to know that the server gives what a case expects. It puts
# --- no deadline on most of its calls, so the time limit is here.

reference=() reference_failed=
# Takes the start of the variables for the report, then what tells the Go client
# where the server is.
run_go_client() {
	variables=$1
	shift
	for name in empty_unary large_unary custom_metadata status_code_and_message \
		special_status_message unimplemented_method unimplemented_service \
		client_streaming server_streaming ping_pong empty_stream \
		cancel_after_begin cancel_after_first_response timeout_on_sleeping_server; do
		"$go_bin/client" -server_host 127.0.0.1 "$@" -test_case $name \
			>>"$work/client.log" 2>&1 &
		client_pid=$!
		if ! ends_within $client_pid 5; then
			end $client_pid
			result="hangs, stopped after 5 seconds"
		elif wait $client_pid; then
			result=pass
		else
			result=FAIL
		fi
		client_pid=
		[ "$result" = pass ] || reference_failed=yes
		echo "Go client, $name: $result"
		reference+=("${variables}_$name=$result")
	done
}
run_go_client INTEROP_REFERENCE -server_port "$port"
echo "The Go client over TLS"
run_go_client INTEROP_TLS_REFERENCE -server_port "$tls_port" \
	-use_tls -use_test_ca -ca_file "$testdata/ca.pem" -server_host_override $tls_name

# --- The client of this checkout, in a fresh image

unzip -q "$image_zip" -d "$work/image"
mv "$work"/image/*.image "$work/image/interop.image"
mv "$work"/image/*.changes "$work/image/interop.changes"

tree=$(git -C "$checkout" rev-parse --short=12 HEAD:src)
[ -z "$(git -C "$checkout" status --porcelain -- src)" ] || tree="$tree, with uncommitted changes"

cat >"$work/run.st" <<SMALLTALK
Metacello new baseline: 'GRPC'; repository: 'tonel://$checkout/src'; load.
Metacello new baseline: 'GRPCInterop'; repository: 'tonel://$here/src'; load.
((Smalltalk globals at: #GRPCInteropTest) suite run) in: [ :result |
	Transcript show: 'Tests of the harness: ', result printString; cr.
	result hasPassed ifFalse: [ Error signal: 'The harness fails its own tests: ', result printString ] ].
(Smalltalk globals at: #GRPCInteropRunner) runFromEnvironment.
SMALLTALK

cd "$work/image"
env "${reference[@]}" \
	INTEROP_SERVER="http://127.0.0.1:$port" \
	INTEROP_HEALTH="http://127.0.0.1:$health_port" \
	INTEROP_HEALTH_DRIVER="http://127.0.0.1:$driver_port" \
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
	INTEROP_PHARO="$PHARO_IMAGE" \
	"$cache/vm/$vm" --headless interop.image st "$work/run.st" --quit \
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
grep -E '^(pass |FAIL |Tests of the harness|      )' "$work/image.log" || true

kill -0 $server_pid || { echo "The server stopped on its own" >&2; exit 1; }
kill -0 $tls_server_pid || { echo "The server over TLS stopped on its own" >&2; exit 1; }
kill -0 $health_pid || { echo "The health service stopped on its own" >&2; exit 1; }
kill -0 $tls_pid || { echo "The servers of interop/tls stopped on their own" >&2; exit 1; }
if [ -n "$failed" ]; then
	grep -q '^FAIL ' "$work/image.log" || tail -40 "$work/image.log" >&2
	exit 1
fi
[ -z "$reference_failed" ] || { echo "The Go client fails against its own server" >&2; exit 1; }
echo "Wrote $report"
