-- scen_prof with landing flaps: what was measured, the approach speed, the touchdown (speed, point, sink), how far it rolled. FLAPBAD=1|2: that side's flap never moves (from the approach on: FLAPBADT)
local S = dofile(os.getenv("SIMDIR") .. "/scen_prof.lua"); local ev, rp = S.every, S.report; local z = {}
local G = tonumber(os.getenv('GUST') or 0); local gx, gz = 0, 0; local i0 = S.init; function S.init(a, b) i0(a, b); math.randomseed(tonumber(os.getenv('SEED') or 1)) end
function S.every(F, SIM, P, el)
  if G > 0 then gx = gx * 0.97 + (math.random() - 0.5) * G * 0.5; gz = gz * 0.97 + (math.random() - 0.5) * G * 0.5; P.windX, P.windZ = gx, gz end
  ev(F, SIM, P, el); if not F then return end
  local ph = F.M.phase; local V = math.sqrt(SIM.vx ^ 2 + SIM.vy ^ 2 + SIM.vz ^ 2)
  if os.getenv("FLAPBAD") and (os.getenv("FLAPBADT") == nil or ph == "APPROACH") then SIM.flapBad = tonumber(os.getenv("FLAPBAD")) end
  if ph == "TAKEOFF" and not z.x0 then z.x0, z.z0 = SIM.x, SIM.z end
  if z.x0 and not z.to and SIM.y - P.gearY > 1.5 then z.to = math.sqrt((SIM.x - z.x0) ^ 2 + (SIM.z - z.z0) ^ 2) end
  if ph == "AIR" and SIM.y - P.gearY > 40 then z.up = true end
  if F.M.msg and tostring(F.M.msg):find("FLAP") and z.m ~= F.M.msg then z.m = F.M.msg; z.ms = (z.ms or "") .. " <" .. z.m .. ">" end
  if ph == "APPROACH" and SIM.y - P.gearY < 60 and SIM.y - P.gearY > 40 then z.va, z.pa, z.fa = V, SIM.th, F.api.FR.lfLv or 0 end
  if F.api.FR.lfT then z.dh = math.max(z.dh or 0, math.abs(SIM.y - (F.NAV.hTgt or SIM.y))) end
  if z.up and SIM.onGround and not z.vt then z.vt, z.xt, z.zt, z.pt = V, SIM.x, SIM.z, SIM.th end
  if ph == "AIR" and z.vt then z.vt = nil; z.n = (z.n or 0) + 1 end
end
function S.report(F, SIM, P)
  local L = F.api.LEARN.fl; local f = "-"
  if L then f = ("L%d %s F %s"):format(L.L or -1, tostring(L.why or ""), table.concat((function() local t = {}; for i = 1, 5 do t[i] = ("%.3f"):format(L.F[i] or 0) end return t end)(), " ")) end
  local rw = F.AIRPORTS and F.AIRPORTS["B/04"]; local d = z.xt and rw and math.sqrt((z.xt - rw.x) ^ 2 + (z.zt - rw.z) ^ 2) or -1
  local roll = z.xt and math.sqrt((z.xt - SIM.x) ^ 2 + (z.zt - SIM.z) ^ 2) or -1
  local r = rp(F, SIM, P)
  return ("FLAP %s | to %.0f | app V %.1f pitch %.1f flap %s | touch V %.1f pitch %.1f at %.0f roll %.0f total %.0f sink %.2f | phase %s crashed %s again %d | try dh %.1f |%s\n%s"):format(f, z.to or -1, z.va or -1, z.pa or -1, tostring(z.fa), z.vt or -1, z.pt or -1, d, roll, d + roll, SIM.maxVsTd, F.M.phase, tostring(SIM.crashed), z.n or 0, z.dh or 0, z.ms or "", r)
end
return S
