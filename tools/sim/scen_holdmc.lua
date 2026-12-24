-- holds set up through the MCDU (headless): 2-lap hold at XWD, missed-approach hold (1 lap) after a forced go-around
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
S.duration = 1900
local MC
local function mc() if not MC then MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS) end return MC end
local log = {}
local function rowOf(name) local d = mc().dump(); for n = 1, 6 do if d[2 * n + 1]:sub(2, 1 + #name) == name then return n end end end
S.events[#S.events + 1] = { t = 0.5, fn = function(F)
  local m = mc(); m.key("FPLN"); m.lsk("L", rowOf("XWD")); m.lsk("L", 4)  -- LAT REV -> HOLD
  m.lsk("L", 1); m.type("2"); m.lsk("R", 2); m.type("1.0"); m.lsk("L", 2)
  log[#log + 1] = "HOLD page:\n" .. table.concat(m.dump(), "\n")
  m.lsk("R", 6)
  local h = F.PLAN.wps[2].hold
  log[#log + 1] = "plan hold: " .. (h and string.format("crs %d turn %s legT %s laps %s", h.crs, h.turn, tostring(h.legT), tostring(h.laps)) or "NONE")
  m.key("PERF"); m.key("NEXT"); m.type("1"); m.lsk("R", 6)
  log[#log + 1] = "maHold=" .. tostring(F.AIRPORTS.SIM.app and F.AIRPORTS.SIM.app.maHold)
end }
local ga, states, lastSt = false, {}, nil
local ev0 = S.every
function S.every(F, SIM, P, el)
  ev0(F, SIM, P, el)
  if not ga and F.M.phase == "APPROACH" and SIM.y < 110 then ga = true; F.cmd("ga"); states[#states + 1] = "GA@" .. math.floor(el) end
  local st = F.M.hold and (F.NAV.wpName .. ":" .. F.M.hold.st) or nil
  if st ~= lastSt then if st then states[#states + 1] = st .. "@" .. math.floor(el) end; lastSt = st end
  if el > 10 and el < 11 and not S.d1 then S.d1 = true end
end
local rep0 = S.report
function S.report(F, SIM) return rep0(F, SIM) .. "\n" .. table.concat(log, "\n") .. "\nstates: " .. table.concat(states, " ") end
return S
