-- a circle or an area over real mountains (scen_real's ground and map), no destination, then DIVERT B. PK=orb|area|plain PX PZ offset of the place from runway B, RAD
local S = dofile("tools/sim/scen_real.lua"); local E = os.getenv; local K = E("PK") or "orb"; local N = function(k, d) return tonumber(E(k)) or d end
local e1, ev, rp = S.events[1].fn, S.every, S.report; local st, log, last, lo, lw, B, t, at = 0, {}, nil, 1e9, "", nil, nil, nil; S.duration = N("DUR", 2400)
S.events[1].fn = function(F) e1(F); S.bad = nil; B = F.PLAN.dest; local r = F.AIRPORTS[B]; F.PLAN.dest = nil
  local h = K == "orb" and { crs = 0, orb = N("RAD", 4000) } or K == "area" and { crs = N("CRS", 0), area = { w = N("AW", 3000), l = N("AL", 3000), s = N("AS", 1000) } } or nil
  F.PLAN.wps = { { name = "PT1", x = math.floor(r.x + N("PX", 0)), z = math.floor(r.z + N("PZ", 0)), id = 1, hold = h } }; F.PLAN.nid = 2; F.api.savePlan() end
function S.every(F, SIM, P, el)
  if not F then return end; local M = F.M; local m = tostring(M.msg); if m ~= last then last = m; if not m:find("^SEQ") then log[#log + 1] = math.floor(el) .. ":" .. m end end
  if E("DBG") and M.phase == "AIR" and el < 60 and math.floor(el / 2) ~= S.dg then S.dg = math.floor(el / 2); local FR = F.api.FR; local R, i = F.ROUTE(); local o = {}; for k = i, math.min(#R, i + 3) do local q = R[k]; o[#o + 1] = ("%s%s %.0f,%.0f h%s"):format(q.kind, q.ar or "", q.x, q.z, tostring(FR.hAt(q.x, q.z))) end
    print(("PATMTN %.0f at %.0f %.0f y%.0f trk %.0f see %s in %s ww %s way %s | %s"):format(el, SIM.x, SIM.z, SIM.y, F.S.trk, tostring(FR.hmSee), tostring(FR.hmSeeD), tostring(FR.hmWw), tostring(FR.hmWay), table.concat(o, " > "))) end
  local pre = { S.bad }; ev(F, SIM, P, el); if not pre[1] then S.bad = nil end
  if M.phase == "AIR" and SIM.V ~= 0 and el > 60 and SIM.groundH then local r = SIM.y - P.gearY - SIM.groundH(SIM.x, SIM.z); if st < 4 and r < lo then lo = r; lw = ("%.0f s, %s"):format(el, M.hold and "circling" or tostring(F.NAV.wpName)) end end
  if st == 0 and M.phase == "AIR" then st = 1 end
  if st == 1 and M.hold then st = 2; t = el end
  if st == 2 and el > t + N("GOAL", 500) then st = 3; F.cmd("dest " .. B); F.cmd("divert " .. B); st = 4 end
  if st == 4 and M.phase == "PARKED" and not at then at = el; S.duration = el + 1 end
end
function S.report(F, SIM)
  return ("%s PATMTN %s st %d lowest %.0f m (%s) crashed %s t=%.0f | %s"):format(at and not SIM.crashed and lo > 5 and "PASS" or "FAIL", K, st, lo, lw, tostring(SIM.crashed or false), S.duration, table.concat(log, " > "))
end
return S
