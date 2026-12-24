-- CIRCLE HERE, then CONTINUE after AT seconds of circling: how long until it flies on, how well is it lined up, does it land
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); S.duration = 1800
local AT, st, e0 = tonumber(os.getenv("AT") or 90), 0, S.every
function S.every(F, SIM, P, el)
  local M = F.M
  if st == 0 and M.phase == "AIR" and M.lat == "LNAV" and el > (tonumber(os.getenv("FROM")) or 40) then st = 1; S.t0c = el; F.cmd("hold here") end
  if st == 1 and M.hold and el > S.t0c + AT then st = 2; S.t1 = el; S.leg = M.hold.st; F.cmd("hold exit") end
  if st == 2 and not M.hold then st = 3; S.t2 = el; S.x = F.NAV.xtk or 0 end
  if st == 3 and M.hold then S.again = true end
  e0(F, SIM, P, el)
end
local r0 = S.report; function S.report(F, SIM) return ("EXIT asked in %s took %.0f s, xtk %.0f again=%s crashed=%s "):format(tostring(S.leg), (S.t2 or 9999) - (S.t1 or 0), S.x or -1, tostring(S.again), tostring(SIM.crashed)) .. r0(F, SIM) end
return S
