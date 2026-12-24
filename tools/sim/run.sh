#!/bin/bash
# run.sh <scenario> [fms.lua] -- fresh sandbox each run
D=$(dirname "$0"); B=${TMPDIR:-/tmp}/pp-box-$USER/$(basename $1 .lua)
rm -rf "$B"; mkdir -p "$B"
lua5.4 "$D/harness.lua" "${2:-$D/../../src/fms.lua}" "$1" "$B"; echo "exit $?"
