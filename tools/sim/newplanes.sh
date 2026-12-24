#!/bin/bash
# newplanes.sh NAME : setup and first flight of all 100 made-up aircraft, judged as tools/sim/pf.sh does (env as in newplane.sh / player.lua)
cd "$(dirname "$0")/../.."; O=$(mktemp -d)
ls tools/sim/planes40/[0-9]*.lua tools/sim/planes60/*.lua | xargs -P ${J:-3} -I{} sh -c 'tools/sim/newplane.sh {} > '$O'/$(echo {} | sed "s/.*planes//; s/.lua//" | tr / _).txt 2>&1'
g=0; w=0; for f in $O/*; do r=$(grep -a "END PROF" $f); grep -qa "TOO LITTLE THRUST" <<< "$r" && w=$((w+1))
 if echo "$r" | grep -q "phase=PARKED.*crashed=false" || echo "$r" | grep "TOO LITTLE THRUST" | grep -q "crashed=false"; then g=$((g+1)); else echo "FAIL $(basename $f .txt) $(grep -aE "WIRING|rror|attempt" $f | head -2 | cut -c1-200) $(echo "$r" | cut -c1-420)"; fi; done
echo "$g of $(ls $O | wc -l) good (of these $w refused: too little thrust)"
