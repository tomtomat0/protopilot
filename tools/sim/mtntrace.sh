#!/bin/bash
# trace the last kilometres before a mountain: mtntrace.sh Z_FROM Z_TO ENV...
A=$1; Z=$2; shift 2; T=$(mktemp -d)
sed 's/^  local m = tostring(F.M.msg); if m/  if SIM.z < '$A' and SIM.z > '$Z' and el >= (st.pr or 0) then st.pr = el + 0.45; local R = F.api.FR; print(("TR %.1f z=%.0f y=%.0f clr=%.0f ra=%.0f V=%.0f fpa=%.1f T.fpa=%.1f pitch=%.1f al=%.1f q=%.1f el=%.2f thr=%.2f rise=%.1f nose=%s mtn=%s"):format(el, SIM.z, SIM.y, clr, F.S.ra, F.S.V, F.S.fpa, F.T and F.T.fpa or 0, SIM.th, F.S.alpha, SIM.q, SIM.el, SIM.thrLv[1]\/15, R.raR and R.raR.v or 0, R.ga and ("%.0f"):format(R.ga.d) or "-", tostring(R.mtn ~= nil))) end\n&/' tools/sim/scen_mtn.lua > $T/s.lua
env "$@" SIMDIR=$PWD/tools/sim MCDU=$PWD/src/mcdu.lua timeout 60 lua5.4 tools/sim/harness.lua ${F:-src/fms.lua} $T/s.lua $T 2>&1 | grep -aE "^TR|CTRL|MTN" | cut -c1-230 | tail -${N:-24}
