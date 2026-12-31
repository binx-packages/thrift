#!/bin/sh
# The README's tables: this package beside the official Go library and the
# Rust crate `thrift`, on this computer, taking turns.
#
#   ./run.sh [rounds] [seconds] [callers]
#
# bytes: an order (shop.thrift) to bytes and back, in nanoseconds.
# servers: each gives an order back to the same Go program that calls it.
# clients: each calls the same Go server.
# Prints the median of the rounds. "tuned" is the same BinX program built
# with --unchecked --no-preempt. Needs Go and Rust; go/shop and
# rust/src/shop.rs come from the official compiler (0.24.0):
#   thrift --gen go:package_prefix=shopbench/ -out go shop.thrift
#   thrift --gen rs -out rust/src shop.thrift
set -eu
cd "$(dirname "$0")"
rounds=${1:-5}
seconds=${2:-3}
callers=${3:-32}
port=26750
mkdir -p .bin
trap 'kill $pid 2>/dev/null || true; rm -f .bin/out' EXIT
pid=0

binx build bench.bx -o .bin/binx
binx build bench.bx -o .bin/binx-tuned --unchecked --no-preempt 2> /dev/null
(cd go && go build -o ../.bin/go .)
(cd rust && CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/target}" cargo build --release --quiet &&
  cp "${CARGO_TARGET_DIR:-target}/release/shopbench" ../.bin/rust)

# Of lines "name what numbers...", the median of each number.
median() {
  python3 -I -c '
import statistics, sys
rows = {}
for line in sys.stdin:
    name, what, *numbers = line.split()
    rows.setdefault((what, name), []).append([float(n) for n in numbers])
for (what, name), all in rows.items():
    print(f"{what:8} {name:11}", *(f"{statistics.median(n):>9.0f}" for n in zip(*all)))'
}

echo "== bytes: write ns, read ns, size"
for _ in $(seq "$rounds"); do
  for protocol in binary compact; do
    for name in binx binx-tuned go rust; do
      echo "$name $protocol $(.bin/$name bytes $protocol 500000)"
    done
  done
done | median

started() {
  .bin/$1 serve $port > /dev/null 2>&1 & pid=$!
  for _ in $(seq 100); do
    nc -z 127.0.0.1 $port 2> /dev/null && return
    sleep 0.05
  done
  echo "nothing listens on port $port" >&2
  exit 1
}

echo "== servers, $callers callers: calls/s, p50 us, p99 us, memory MB"
for _ in $(seq "$rounds"); do
  for name in binx binx-tuned go rust; do
    started $name
    .bin/go load $port "$callers" "$seconds" > .bin/out
    echo "$name binary $(cat .bin/out) $(($(ps -o rss= -p $pid) / 1024))"
    kill $pid 2>/dev/null
    wait $pid 2> /dev/null || true
  done
done | median

echo "== clients, $callers callers: calls/s, p50 us, p99 us"
started go
for _ in $(seq "$rounds"); do
  for name in binx binx-tuned go rust; do
    echo "$name binary $(.bin/$name load $port "$callers" "$seconds")"
  done
done | median
