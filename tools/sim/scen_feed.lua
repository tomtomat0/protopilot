-- engines whose tanks are filled from outside in flight (FEED.. in the harness), or that cannot tell their fuel (NOFUELREAD): is there a false fuel warning? A mission of WANT = ok (no word about fuel) or low (the
-- supply ends: it must say so in time). LEARN = what earlier flights learned (burn), so that the old figure is no excuse
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); local ev = S.every; local log, last = {}, nil; S.duration = tonumber(os.getenv("DUR") or 2500); local lo = 1e9
function S.every(F, SIM, P, el)
  if not S.on then S.on = true; if os.getenv("LEARN") then F.api.LEARN.burn = tonumber(os.getenv("LEARN")) end end
  if el - (S.fl or -99) >= 10 then S.fl = el; local U = F.FUEL; U.fuelN = (U.fuelN or 0) + 1; U.tanks = {}; for i = 1, #F.CFG.engines do U.e[i] = not os.getenv("NOFUELREAD") and SIM.fuelOf(i) or nil end; if SIM.fuel then lo = math.min(lo, SIM.fuelOf(1)) end end
  if ev then ev(F, SIM, P, el) end
  local f = F.api.FR.fuel; local m = tostring(F.M.msg); if m ~= last then last = m; if m:find("FUEL") or m:find("ENGINE") or m:find("POWER") or m:find("FIELD") then log[#log + 1] = ("%.0f:%s"):format(el, m) end end
  if f.low or f.said then S.warn = S.warn or el end
  if F.M.phase == "PARKED" and el > 100 and not S.fin then S.fin = true; S.duration = el + 12 end
end
function S.report(F, SIM)
  local L = F.api.LEARN; local want = os.getenv("WANT") or "ok"; local good = want == "low" and S.warn and S.warn > (tonumber(os.getenv("FEEDEND")) or 0) or want == "ok" and #log == 0 and not S.warn and F.M.phase == "PARKED" and not SIM.crashed
  return ("%s FEED %s phase=%s warned=%s lowest=%.0f learned burn=%s fed=%s | %s"):format(good and "PASS" or "FAIL", want, F.M.phase, tostring(S.warn), lo, tostring(L.burn), tostring(L.fed), table.concat(log, " / ")) end
return S
