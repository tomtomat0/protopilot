#!/bin/bash
# setup + first flight of every aircraft in tools/sim/planes, in parallel: planes.sh [fms.lua]
cd "$(dirname "$0")/../.."; export SIMDIR=$PWD/tools/sim MCDU=$PWD/src/mcdu.lua; F=${1:-src/fms.lua}; O=$(mktemp -d); 
renice -n 15 $$ >/dev/null 2>&1; find /tmp -maxdepth 5 -xdev -type f -user "$USER" -path '/tmp/tmp.*' \( -name log.csv -o -name sim_out.txt \) -mmin +45 -delete 2>/dev/null      # /tmp is memory: old simulator logs starve the game
for p in tools/sim/planes/*.lua; do n=$(basename $p .lua); ( PLANE=$PWD/$p timeout 100 lua5.4 tools/sim/harness.lua $F tools/sim/scen_prof.lua $O/$n > $O/$n.txt 2>&1 ) & done; wait
for p in tools/sim/planes/*.lua; do n=$(basename $p .lua); echo "=== $n ($O/$n)"; grep -vE "^$|SEQ" $O/$n.txt | awk '!s[$0]++' | cut -c1-1300 | tail -${LINES_:-7}; done
