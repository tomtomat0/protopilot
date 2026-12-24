-- lever pushed forward by hand and forgotten for 25 s, then given back: how fast does it get, how far do speed and height sag?
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
local ev0, rep0 = S.every, S.report; S.duration = 1700
local sag, t0, back, vmax, vmin, ylo, yhi, y0, said, vEnd
function S.every(F, SIM, P, el)
  local M = F.M
  if not t0 and M.phase == "AIR" and SIM.y > 120 and el > 150 and math.abs(F.S.vs) < 1 then t0 = el; y0 = SIM.y; vmax, vmin, ylo, yhi = 0, 999, 999, 0; SIM.lever.state = tonumber(os.getenv("LV") or 9) end
  if t0 and el < t0 + 70 then
    vmax = math.max(vmax, F.S.V); ylo = math.min(ylo, SIM.y); yhi = math.max(yhi, SIM.y)
    if tostring(M.msg):find("TOO FAST") then said = true end
    if not back and el > t0 + 25 then back = el; F.cmd("athr on"); F.cmd("spd managed") end
    if back and el > back + 2 then sag = math.max(sag or 0, (F.M.vtS or F.M.spdSel or 0) - F.S.V) end
    if back then vmin = math.min(vmin, F.S.V); vEnd = F.S.V end
  end
  ev0(F, SIM, P, el)
end
function S.report(F, SIM)
  local ok = t0 and vmax < 142 and said and vmin > 80
  return ("%s FAST (most below target %.0f) max %.0f m/s, warned %s, after giving back lowest %.0f (settled %.0f), height %+.0f..%+.0f m\n"):format(ok and "PASS" or "FAIL", sag or -1, vmax or -1, tostring(said), vmin or -1, vEnd or -1, (ylo or 0) - (y0 or 0), (yhi or 0) - (y0 or 0)) .. rep0(F, SIM)
end
return S
