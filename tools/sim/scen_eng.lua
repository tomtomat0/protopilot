-- engine failures and fuel. WHEN = roll (standing start, V > 12) | rot (V > 45) | clb (ra > 25) | crz (el > 60) | app (APPROACH, ra < 60) | none
-- BACK = seconds after which the engine runs again; DEAD = which engine (default 1; "all")
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
local W, BACK, DEAD = os.getenv("WHEN") or "crz", tonumber(os.getenv("BACK") or 0), os.getenv("DEAD") or "1"
local st, seen, log, last = {}, {}, {}, nil
S.duration = tonumber(os.getenv("DUR") or 1100)
local ev0 = S.every
function S.every(F, SIM, P, el)
  local ra = SIM.y - 68.86
  -- the program's own fuel task does not run here: pass the gauges on every 2 s, as it does in the game
  if SIM.fuel and el - (st.fT or -9) >= 2 then st.fT = el
    F.FUEL.fuelN = (F.FUEL.fuelN or 0) + 1; F.FUEL.tanks = {}; for i = 1, 2 do F.FUEL.e[i] = SIM.fuelOf(i) end end
  local hit = (W == "roll" and F.M.phase == "TAKEOFF" and F.S.V > 12) or (W == "rot" and F.M.phase == "TAKEOFF" and F.S.V > 45)
    or (W == "clb" and F.M.phase == "AIR" and ra > 25) or (W == "crz" and el > 60 and F.M.phase == "AIR") or (W == "app" and F.M.phase == "APPROACH" and ra < 60)
  local function set(v) if DEAD == "all" then for i = 1, 8 do SIM.engDead[i] = v end else SIM.engDead[tonumber(DEAD)] = v end end
  if hit and not st.t then st.t = el; set(true) end
  if st.t and BACK > 0 and el > st.t + BACK and not st.b then st.b = true; set(nil) end
  if st.t and F.M.phase == "AIR" and el > st.t + 4 then st.minV = math.min(st.minV or 999, F.S.V); st.minRa = math.min(st.minRa or 999, ra) end
  local m = tostring(F.M.msg)
  if m ~= last then last = m; log[#log + 1] = ("%.0f:%s"):format(el, m) end
  -- parked early (rejected takeoff) ends it too
  if W == "roll" and st.t and F.M.phase == "PARKED" and not S.parkedT then S.parkedT = el; S.duration = el + 1 end
  ev0(F, SIM, P, el)
  if S.parkedT and not st.x then st.x = true; S.duration = S.parkedT + 5 end
end
-- NEAR=1: a second runway close to the first leg; FAR=1: the trip goes 60 km out
if os.getenv("NEAR") then S.events[#S.events + 1] = { t = 0.5, fn = function(F) F.cmd("rwy add NEAR/18 4500 -9000 180 63") end } end
if os.getenv("FAR") then S.events[#S.events + 1] = { t = 0.6, fn = function(F) F.cmd("rwy add FAR/36 0 -60000 0 63"); F.cmd("wp clr"); F.cmd("dest FAR/36") end } end
if os.getenv("RLEN") then S.events[#S.events + 1] = { t = 0.2, fn = function(F) F.AIRPORTS.SIM.len = tonumber(os.getenv("RLEN")) end } end
local rep0 = S.report
function S.report(F, SIM)
  return ("ENG slip=" .. ("%.0f"):format(SIM.maxBeta or 0) .. " when=%s deadN=%s lowest speed %.0f lowest height %.0f burn=%s endur=%s\n  %s\n%s"):format(W, tostring(F.api.FR.deadN), st.minV or -1, st.minRa or -1,
    tostring(F.api.LEARN and F.api.LEARN.burn), tostring(F.api.FR.fuel.endur), table.concat(log, " > "), rep0(F, SIM))
end
return S
