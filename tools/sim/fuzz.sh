#!/bin/bash
# setup + first flight of random aircraft: fuzz.sh FIRST LAST [fms.lua]   (one line each)
cd "$(dirname "$0")/../.."; export MEMFS=1 SIMDIR=$PWD/tools/sim MCDU=$PWD/src/mcdu.lua; F=${3:-src/fms.lua}; O=$(mktemp -d); echo "$O"
renice -n 15 $$ >/dev/null 2>&1; find /tmp -maxdepth 5 -xdev -type f -user "$USER" -path '/tmp/tmp.*' \( -name log.csv -o -name sim_out.txt \) -mmin +45 -delete 2>/dev/null      # /tmp is memory: old simulator logs starve the game
for n in $(seq $1 $2); do ( python3 tools/sim/mkfuzz.py $n $O/$n.lua; PLANE=$O/$n.lua timeout 85 lua5.4 tools/sim/harness.lua $F tools/sim/scen_prof.lua $O/b$n > $O/$n.txt 2>&1; [ $? = 124 ] && echo "TIMEOUT" >> $O/$n.txt ) & [ $(jobs -r | wc -l) -ge ${J:-3} ] && wait -n; done; wait
for n in $(seq $1 $2); do r=$(grep "END PROF" $O/$n.txt); ok=FAIL; echo "$r" | grep -q "phase=PARKED.*crashed=false" && ok="ok  "; echo "$r" | grep -q "TOO LITTLE THRUST.*" && echo "$r" | grep -q "sink 0.00 crashed=false" && ok="ok- "; echo "$ok $n $(head -1 $O/$n.lua | cut -c4-)"; [ "$ok" = FAIL ] && { grep -E "CTRL|TIMEOUT|rror" $O/$n.txt | head -2 | cut -c1-200; echo "$r" | sed 's/.*| elEff/   elEff/' | cut -c1-640; }; done
