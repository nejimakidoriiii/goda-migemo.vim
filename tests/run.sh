#!/usr/bin/env bash
set -euo pipefail

root=$(pwd)
runtime=${1:?Usage: bash tests/run.sh /absolute/path/to/goda.vim}
test -f "$runtime/autoload/goda.vim"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export NVIM_APPNAME=nvim
export GODA_TEST_DATA="$work/data"
export GODA_TEST_BIN="$GODA_TEST_DATA/nvim/goda-migemo/goda-migemo"
export GODA_TEST_DICT="$work/migemo.compact"
mkdir -p "$(dirname "$GODA_TEST_BIN")"

go test ./...
go vet ./...
go build -o "$GODA_TEST_BIN" ./cmd/goda-migemo
"$GODA_TEST_BIN" compact tests/fixtures/migemo.tsv "$GODA_TEST_DICT"

export GODA_TEST_RUNTIME="$runtime" MIGEMO_TEST_PROFILE="$root/tests/profile.lua"
export MIGEMO_TEST_PLUG='<Plug>(goda-migemo-convert)'

nvim=$(command -v nvim)
timeout -k 2s 15s "$nvim" --headless -u NONE -i NONE -l tests/unit.lua
if [[ ${MIGEMO_TEST_TRACE:-0} == 1 ]]; then
  export GODA_TEST_STARTUP_DICT="$work/startup.compact"
  export GODA_TEST_STARTUP_PID="$work/startup.pid"
  cp "$GODA_TEST_DICT" "$GODA_TEST_STARTUP_DICT"
  timeout -k 2s 60s strace -f -yy -qq -s 4096 -o "$work/trace" \
    -e trace=execve,execveat,socket,connect,openat,read,write,clone,clone3 -e inject=connect:error=ENETUNREACH \
    "$nvim" --headless -u NONE -i NONE -l tests/search.lua
  python3 tests/trace.py "$work/trace" "$nvim" "$GODA_TEST_BIN" "$GODA_TEST_DICT" \
    "$GODA_TEST_STARTUP_DICT" "$GODA_TEST_STARTUP_PID"
else
  timeout -k 2s 30s "$nvim" --headless -u NONE -i NONE -l tests/search.lua
fi
