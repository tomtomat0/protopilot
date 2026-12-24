#!/bin/bash
# engine-failure and fuel cases, all at the same time. eng.sh [fms.lua]
export SIMDIR=$PWD/tools/sim MCDU=${MCDU:-$PWD/src/mcdu.lua}; F=${1:-src/fms.lua}; O=$(mktemp -d)
while IFS=: read -r n e; do
  (T=$(mktemp -d); env $e nice timeout 60 lua5.4 tools/sim/harness.lua $F tools/sim/scen_eng.lua $T 2>&1 | grep -aE "^ENG|^  [0-9]+:|^END|CTRL|rror|CRASH|TAILSTR|STALL" | sort -u | head -8 | cut -c1-${W:-650} > $O/$n) &
done <<L
roll:WHEN=roll
rot:WHEN=rot
clb:WHEN=clb
crz:WHEN=crz
crzback:WHEN=crz BACK=30
app:WHEN=app
none:WHEN=none
allshort:WHEN=crz DEAD=all BACK=8
fuel:WHEN=none FUEL0=20000 BURN=20
fuellow:WHEN=none FUEL0=3000 BURN=20 FAR=1 NEAR=1
fuelmay:WHEN=none FUEL0=5200 BURN=20 FAR=1
nokn:WHEN=none NOKN=1 FUEL0=20000 BURN=20
rotlong:WHEN=rot RLEN=2000
L
wait; for f in $O/*; do echo "== $(basename $f)"; cat $f; done
