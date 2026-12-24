#!/bin/bash
# sweep of joins to the final: OFF (m beside the centreline), ANG (deg the plane flew away), AT (m before the FAF)
export SIMDIR=$PWD/tools/sim MCDU=$PWD/src/mcdu.lua
for cfg in "$@"; do set -- $cfg
  echo "OFF=$1 ANG=$2 AT=$3: $(OFF=$1 ANG=$2 AT=$3 ./tools/sim/run.sh tools/sim/scen_join.lua 2>&1 | grep -E "^t=[0-9]+ (GO|NO|APPR|route)|END|rror" | cut -c1-75 | sed 's/parkedT=\([0-9]*\)[.0-9]*/T=\1/; s/ off-centreline=/@/; s/route given back/back/; s/ off the centreline,/ off/; s/ before the FAF//; s/ along=.*//' | tr '\n' ';')"
done
