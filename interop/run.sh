#!/bin/sh
# This package and the official Go library, each calling the other, in every
# protocol and transport that both have. Needs Go; `go build` fetches the
# library the first time.
#
# interop/go/gen is made from tests/data/shop.thrift by the official compiler
# (0.24.0), with one line changed: Go has no constants of bytes.
#   thrift -r --gen go:package_prefix=thriftcheck/gen/ -out interop/go/gen tests/data/shop.thrift
set -e
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'kill $pid 2>/dev/null; rm -rf "$work"' EXIT
port=26700

(cd interop/go && go build -o "$work/go" .)
binx build interop/check.bx -o "$work/binx"

"$work/go" golden | cmp - tests/data/golden.txt
echo "the bytes in tests/data/golden.txt are the official ones"

# Waits until something listens there.
listening() {
  for _ in $(seq 100); do
    if nc -z 127.0.0.1 "$1" 2>/dev/null; then return; fi
    sleep 0.05
  done
  echo "nothing listens on port $1"; exit 1
}

one() { # protocol transport [many]
  port=$((port + 2))
  "$work/binx" serve $port > /dev/null & pid=$!
  listening $port
  said=$("$work/go" call $port "$@") || { echo "Go calls BinX: $* $said"; exit 1; }
  echo "Go calls BinX: $* $said"
  kill $pid; wait $pid 2>/dev/null || true

  "$work/go" serve $((port + 1)) "$@" > /dev/null & pid=$!
  listening $((port + 1))
  said=$("$work/binx" call $((port + 1)) "$@") || { echo "BinX calls Go: $* $said"; exit 1; }
  echo "BinX calls Go: $* $said"
  kill $pid; wait $pid 2>/dev/null || true
}

for protocol in binary compact json; do
  one $protocol buffered
  one $protocol framed
  one $protocol framed many
  one $protocol "buffered zlib"
  one $protocol "framed zlib"
done
for protocol in binary compact; do
  one $protocol header
  one $protocol "header zlib"
done
echo "all good"
