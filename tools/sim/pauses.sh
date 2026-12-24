#!/bin/bash
# pauses.sh FMS SECONDS "times": the owner's plane, ONE pause of the computer at each of these moments of a flight; crashes and worst touchdown
cd "$(dirname "$0")/../.."; export F=$1 SP=$2 D=$(mktemp -d) SIMDIR=$PWD/tools/sim MCDU=$PWD/src/mcdu.lua
cat > $D/s.lua <<'L'
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); local e0, at, d = S.every, tonumber(os.getenv("AT")), false
function S.every(F, SIM, P, el) if not d and el >= at then d = true; S.ph = F.M.phase; S.r = F.S.roll; SIM.lagS = tonumber(os.getenv("SP")) end; e0(F, SIM, P, el) end
local r0 = S.report; function S.report(F, SIM) return ("PAUSE at %d in %s bank %.0f crashed=%s "):format(at, tostring(S.ph), S.r or 0, tostring(SIM.crashed)) .. r0(F, SIM) end
return S
L
one() { T=$(mktemp -d $D/o.XXXX); AT=$1 timeout 80 lua5.4 ${H:-tools/sim/harness.lua} $F $D/s.lua $T 2>&1 | grep -aE "^PAUSE" | tail -1; }; export -f one
for t in $3; do echo $t; done | nice xargs -P 6 -I{} bash -c 'one {}' | sort -k3n > $D/res
[ -n "$SHOW" ] && cut -c1-190 $D/res; echo "$(basename $F) one pause of $SP s: $(wc -l < $D/res) flights, crashed $(grep -c crashed=true $D/res) at: $(grep crashed=true $D/res | awk '{print $3"("$5","$7")"}' | tr '\n' ' ')"
