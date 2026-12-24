#!/bin/bash
# first flight of the made-up aircraft with something special: [VAR=..] pf.sh FIRST LAST   (FMS=, SETUP=, MCDU=, SCEN=, MUT=, NOKN=1, WRONG=roll ... see harness.lua)
cd "$(dirname "$0")/../.."; P=$PWD; export SIMDIR=$P/tools/sim MCDU=${MCDU:-$P/src/mcdu.lua}; O=$(mktemp -d); PD=${PLANES:-$P/tools/sim/planes40}
for n in $(seq $1 $2); do ( L=$PD/$n.lua; [ -n "$MUT" ] && { export BASEPLANE=$L; L=$P/tools/sim/mut.lua; }; mkdir $O/$n
  PLANE=$L timeout 80 nice -n 15 lua5.4 tools/sim/harness.lua ${FMS:-src/fms.lua} ${SCEN:-tools/sim/scen_prof.lua} $O/$n > $O/$n.txt 2>&1; [ $? = 124 ] && echo TIMEOUT >> $O/$n.txt; rm -rf $O/$n ) & [ $(jobs -r | wc -l) -ge ${JOBS:-9} ] && wait -n; done; wait
g=0; for n in $(seq $1 $2); do r=$(grep -a "END PROF" $O/$n.txt); if echo "$r" | grep -q "phase=PARKED.*crashed=false" || echo "$r" | grep "TOO LITTLE THRUST" | grep -q "crashed=false"; then g=$((g+1)); else echo "FAIL $n $(grep -aE "CTRL|TIMEOUT|rror|attempt|reach" $O/$n.txt | head -2 | cut -c1-240) $(echo "$r" | cut -c1-${W:-420})"; fi; done
echo "${T:-run}: $g of $(($2-$1+1)) good"; rm -rf $O
