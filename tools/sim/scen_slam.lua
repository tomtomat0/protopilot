-- healthy engines, hand-set power jumps between any two settings every 0.3 to 3 s in the climb-out and cruise: any engine alarm is false
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); S.duration = 200
math.randomseed(tonumber(os.getenv("SEED") or 1)); local nx, lv, n, best = 60, 1, 0, 0
local ev0 = S.every; local alarms, last = {}, nil
function S.every(F, SIM, P, el)
  if el > 60 and F.M.phase == "AIR" then
    if el >= nx then nx = el + 0.3 + math.random() * 2.7; lv = math.random() < 0.5 and math.random() * 0.25 or math.random(); n = n + 1 end
    F.M.athr = "MAN"; F.M.thrMan = lv; F.cmd(("thr %.2f"):format(lv))
  end
  local e = F.api.FR.eng and F.api.FR.eng[1]; if e and e.best then best = math.max(best, e.best) end
  local m = tostring(F.M.msg); if m ~= last then last = m; if m:find("OUT %-") or m:find("LANDING AHEAD") or m:find("NO THRUST") then alarms[#alarms + 1] = ("%.0f:%s"):format(el, m) end end
  ev0(F, SIM, P, el)
end
function S.report(F, SIM) print(("SLAM changes=%d best=%.0f lvl=%s alarms=%d %s"):format(n, best, tostring(SIM.thrLv[1]), #alarms, table.concat(alarms, " > "))) end
return S
