-- shared: a world with three 1600 m runways, a trip START > TEST > HOME > FAR set up by taps only, the screen drawn twice a second as in the game
local T = dofile("tools/sim/lib_taps.lua")
local L = { T = T, take = {}, shots = {} }
local E = os.getenv
function L.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
function L.world(F, len)
  F.FUEL.hydOk = true; F.cmd("land flat"); len = len or 1600
  F.cmd("rwy ends START 0 200 0 -1800 63"); F.cmd(("rwy ends TEST 1000 -14000 1000 %d 63"):format(-14000 - (tonumber(E("TLEN")) or len)))
  F.cmd("rwy ends HOME 9000 -30000 9000 -31600 63"); F.cmd("rwy ends FAR 9000 -14000 9000 -15600 63")
  T.mc().setEasy(true)
end
function L.setup(F)      -- taps only: WHERE TO? > TEST, then ROUTE > + THEN FLY ON TO > HOME, FAR
  local function pick(n) for i, r in ipairs(T.mc().dump()) do if i > 3 and r:sub(1, 25):find(n, 1, true) then T.click(5, i); return end end; T.chk("pick " .. n, false) end
  pick("TEST"); T.tap("FPLN"); T.shot("route, no further landing"); T.tap("+ THEN FLY ON TO"); T.shot("empty list"); T.tap("+ ADD LANDING"); T.shot("where to")
  T.tap("TO HOME"); T.tap("+ ADD LANDING"); T.tap("TO FAR"); T.shot("two further landings"); T.tap("BACK"); T.shot("route with them"); T.tap("FLY"); T.shot("ready")
end
function L.go() T.tap("\16 TAKE OFF"); T.tap("TAP AGAIN") end
function L.tick(F, SIM, el)      -- notes every takeoff and whether somebody tapped for it
  if not L.dT or el >= L.dT + 0.5 then L.dT = el; T.mc().dump() end
  if F.M.phase ~= L.ph then if F.M.phase == "TAKEOFF" then L.take[#L.take + 1] = ("%.0f to %s"):format(el, tostring(F.PLAN.dest)) end; L.ph = F.M.phase end
end
return L
