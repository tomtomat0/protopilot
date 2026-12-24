#!/bin/bash
# unknown mountains, all cases at once. mtn.sh [fms.lua] < cases (one env list per line; default list below)
export SIMDIR=$PWD/tools/sim MCDU=${MCDU:-$PWD/src/mcdu.lua}; F=${1:-src/fms.lua}; O=$(mktemp -d); i=0
while read -r e; do i=$((i+1)); (T=$(mktemp -d); echo "## $e"; env $e nice timeout 60 lua5.4 tools/sim/harness.lua $F tools/sim/scen_mtn.lua $T 2>&1 | grep -aE "MTN|^  [0-9]|CTRL|CRASH" | sort -u | head -5) > $O/$(printf %02d $i) & done
wait; cat $O/* | cut -c1-${W:-560}
