-- PLANE=: runway B never works (pushed aside low on every final); OTH is another airport. NOPUSH=1: a normal flight. Reports card and arrival time errors
local S = dofile(os.getenv("SIMDIR") .. "/scen_prof.lua"); local ev = S.every; local log, last, n, pushed, eta = {}, nil, 0, false, {}
function S.every(F, SIM, P, el)
  if not F then return end
  ev(F, SIM, P, el); S.duration = 3600
  if el > 1 and not S.o then S.o = true; F.cmd("rwy ends OTH 30000 -12000 30000 -17000 63") end
  local M, FR = F.M, F.api.FR
  if not os.getenv("NOPUSH") then if M.phase == "APPROACH" and F.PLAN.dest:find("^B") and F.S.ra < 50 then if not pushed and n < 1 then pushed = true; n = n + 1; SIM.x = SIM.x + 120; SIM.z = SIM.z + 120 end elseif M.phase == "AIR" then pushed = false end end

  local m = tostring(M.msg); if m ~= last then last = m; if m:find("TRIES") or m:find("GO AROUND") or m:find("ERR") or m:find("ARR") or m:find("FLIP") or m:find("TOUCHD") then log[#log + 1] = ("%.0f:%s"):format(el, m) end; if m:find("TOUCHD") then S.td = el end end
  if M.phase == "PARKED" and el > 60 then S.duration = el end
end
function S.report(F, SIM) local L = F.api.FR.last or {}; local e = {}; for _, q in ipairs(eta) do if S.td then e[#e + 1] = ("%.0f/%.0f"):format(q[2], S.td - q[1]) end end
  return ("SG phase=%s dest=%s crashed=%s card=%.2f sim=%.2f side=%.1f d=%.0f | %s | eta %s"):format(F.M.phase, tostring(F.PLAN.dest), tostring(SIM.crashed), L.sink or -1, SIM.maxVsTd, L.side or -1, L.d or -1, table.concat(log, " > "), table.concat(e, " ")) end
return S
