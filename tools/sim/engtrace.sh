#!/bin/bash
# trace of one engine-failure case: engtrace.sh WHEN [seconds after failure] [env...]
W=$1; N=${2:-25}; shift 2; T=$(mktemp -d)
sed 's/^  ev0(F, SIM, P, el)$/  if st.t and el < st.t + '$N' and el >= (st.pr or 0) then st.pr = el + 1; print(("TR %5.1f V=%5.1f ra=%5.1f vs=%5.1f fpa=%.1f roll=%5.1f al=%4.1f beta=%5.1f rud=%5.2f ail=%5.2f thr=%.2f cap=%s spd=%s yI=%.2f"):format(el - st.t, F.S.V, ra, F.S.vs, F.S.fpa, SIM.ph, F.S.alpha or 0, F.S.beta, F.surfCmd and F.surfCmd.yaw or 0, SIM.ail, math.max(SIM.thrLv[1], SIM.thrLv[2]) \/ 15, tostring(F.api.FR.thrCap):sub(1,4), tostring(F.M.spdSel):sub(1,5), F.api.FR.yawI)) end\n  ev0(F, SIM, P, el)/' tools/sim/scen_eng.lua > $T/s.lua
env WHEN=$W "$@" SIMDIR=$PWD/tools/sim MCDU=$PWD/src/mcdu.lua timeout 60 lua5.4 tools/sim/harness.lua ${F:-src/fms.lua} $T/s.lua $T 2>&1 | grep -aE "^TR|CTRL" | cut -c1-190
