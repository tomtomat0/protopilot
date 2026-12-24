#!/bin/bash
# the owner's plane flown with a profile made by setup, as if it were unknown: own_as_new.sh PROFILE [scenario]
cd "$(dirname "$0")/../.."; export SIMDIR=$PWD/tools/sim MCDU=$PWD/src/mcdu.lua; T=$(mktemp -d); cp "$1" $T/aircraft.txt; [ -f "$2" ] && { cp "$2" $T/frame.txt; }
timeout 100 nice -n 15 lua5.4 tools/sim/harness.lua ${FMS:-src/fms.lua} ${SCEN:-tools/sim/scen_prof.lua} $T 2>&1 | grep -avE "^$|SEQ" | awk '!s[$0]++' | tail -6 | cut -c1-1500; rm -rf $T
