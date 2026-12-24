#!/bin/bash
# newplane.sh PLANE.lua : one made-up aircraft through the new setup and its first flight (FMS=, SETUP=, SETUPONLY=1, SETUPLOG=1, see player.lua)
cd "$(dirname "$0")/../.."; export SIMDIR=$PWD/tools/sim MEMFS=1 MCDU=${MCDU:-$PWD/src/mcdu.lua} SETUP=${SETUP:-$PWD/src/setup.lua}
PLANE=$1 timeout 95 nice -n 15 lua5.4 tools/sim/harness.lua ${FMS:-src/fms.lua} ${SCEN:-tools/sim/scen_prof.lua} /nowhere 2>&1
