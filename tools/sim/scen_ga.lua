-- one landing aborted at AT m above the ground (SIDE = L|R): how long until it is down, at the first new try?
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); S.duration = 1500
local AT, SIDE = tonumber(os.getenv("AT") or 40), os.getenv("SIDE") or "R"
local g, td, n, t0, lx, low = nil, nil, 0, nil, 0, 999
S.every = function(F, SIM, P, el)
  local M, S1 = F.M, F.S
  if not g and (M.phase == "APPROACH" or M.phase == "FLARE") and S1.ra < AT then g = el; local r = F.AIRPORTS[F.PLAN.dest]; r.app = r.app or {}; r.app.side = (SIDE == "L") and "L" or nil; F.cmd("ga"); return end
  if g and el > g + 20 and M.phase == "AIR" then low = math.min(low, S1.ra); lx = math.max(lx, math.sqrt(SIM.x ^ 2 + SIM.z ^ 2)) end
  if g and el > g + 5 then local c = tostring(M.msg):find("GO AROUND"); if c and el > g + 60 and not t0 then n = n + 1; t0 = el elseif not c then t0 = nil end end
  if g and not td and M.phase == "ROLLOUT" then td = { t = el - g, v = S1.V } end
  if td and M.phase == "PARKED" then S.duration = 0 end
end
S.report = function(F, SIM) return ("GA at %d %s: down after %s s, tries again %d, furthest %.1f km, lowest %.0f, phase %s crashed=%s at %.0f,%.0f msg %s %s"):format(AT, SIDE, td and ("%.0f"):format(td.t) or "-", n, lx / 1000, low, F.M.phase, tostring(SIM.crashed), SIM.x, SIM.z, tostring(F.M.msg), (td and n == 0 and not SIM.crashed) and "PASS" or "FAIL") end
return S
