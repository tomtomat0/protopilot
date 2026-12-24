-- a circle that nobody ends; the runway works. AT= seconds after start when "hold here" is given; FUEL0= mB per engine; PUSH=n: the first n approaches fail (then the computer circles by itself)
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); local ev = S.every
local log, last, n, pushed = {}, nil, 0, false
S.duration = 6000
local AT, PUSH = tonumber(os.getenv("AT")), tonumber(os.getenv("PUSH") or 0)
if os.getenv("OTHER") then S.events[#S.events + 1] = { t = 0.4, fn = function(F) F.cmd("rwy add OTH/18 " .. os.getenv("OTHER") .. " 180 63") end } end
if AT then S.events[#S.events + 1] = { t = AT, fn = function(F) F.cmd("hold here") end } end
function S.every(F, SIM, P, el)
  if SIM.fuel and el - (S.fl or -9) > 5 then S.fl = el; local U = F.FUEL; U.fuelN = (U.fuelN or 0) + 1; U.tanks = {}; U.e[1], U.e[2] = SIM.fuelOf(1), SIM.fuelOf(2) end
  if F.M.phase == "APPROACH" and F.PLAN.dest == "SIM" and SIM.y - 68.86 < 44 then if not pushed then pushed = true; n = n + 1; if n <= PUSH then SIM.x = SIM.x + 60; SIM.z = SIM.z + 60 end end elseif F.M.phase == "AIR" then pushed = false end
  if F.M.phase == "PARKED" and el > 100 then S.duration = el end
  local m = tostring(F.M.msg); if m ~= last then last = m; if not m:find("^SEQ") then log[#log + 1] = ("%.0f:%s[%s]"):format(el, m, math.floor(F.api.FR.fuel.endur or -1)) end end
end
function S.report(F, SIM) return ("HOLDDRY phase=%s dest=%s crashed=%s fuel=%.0f sink=%.2f | %s"):format(F.M.phase, tostring(F.PLAN.dest), tostring(SIM.crashed), SIM.fuel and SIM.fuel[1] or -1, SIM.maxVsTd, table.concat(log, " > ")) end
return S
