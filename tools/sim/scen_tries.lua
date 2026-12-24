-- the first runway never works: the plane is pushed aside at 60 m on every approach to it. OTHER=1: a second airport exists
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); S.duration = 2600
local ev0, log, last, pushed, n = S.every, {}, nil, false, 0
if os.getenv("OTHER") then S.events[#S.events + 1] = { t = 0.4, fn = function(F) F.cmd("rwy add OTH/18 9000 -9000 180 63") end } end
function S.every(F, SIM, P, el)
  local M = F.M
  if M.phase == "APPROACH" and F.PLAN.dest == "SIM" and SIM.y - 68.86 < 44 then if not pushed then pushed = true; n = n + 1; SIM.x = SIM.x + 60; SIM.z = SIM.z + 60 end elseif M.phase == "AIR" then pushed = false end
  local m = tostring(M.msg); if m ~= last then last = m; if not m:find("^SEQ") then log[#log + 1] = ("%.0f:%s"):format(el, m) end end
  ev0(F, SIM, P, el)
  if M.hold and n >= 3 and not S.h then S.h = el; S.duration = el + 400 end
end
function S.report(F, SIM) return ("TRIES pushed=%d dest=%s phase=%s hold=%s crashed=%s y=%.0f | %s"):format(n, tostring(F.PLAN.dest), F.M.phase, tostring(F.M.hold ~= nil), tostring(SIM.crashed), SIM.y, table.concat(log, " > ")) end
return S
