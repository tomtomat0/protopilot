-- taps only: no runway chosen, fly to a place, circle round it, then an area, choose the runway in the air, land
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot, has = T.tap, T.click, T.chk, T.shot, T.has
local S = { t0 = 1000, duration = 3300, events = {} }
local X, Z = 6000, -14000
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true
  F.cmd("rwy ends HOME 0 0 0 -2000 63"); F.cmd("rwy ends FAR 3000 -46000 3000 -48000 63"); T.mc().setEasy(true); F.cmd("land flat")
  tap("FLY"); shot("pick"); tap("ANY PLACE"); shot("stops"); tap("TYPE X AND Z"); click(9, 8); T.mc().type(tostring(X)); T.mc().key("ENTER"); T.mc().type(tostring(Z)); shot("typed"); tap("GO THERE")
  local w = F.PLAN.wps[1]; chk("one place, no destination", w and w.x == X and w.z == Z and not F.PLAN.dest and #F.PLAN.wps == 1); chk("circle round it", w and w.hold and w.hold.orb, w and w.hold and w.hold.orb)
  shot("circle"); local r0 = w.hold.orb; tap("+"); chk("radius up", F.PLAN.wps[1].hold.orb > r0, F.PLAN.wps[1].hold.orb); tap("LEFT"); chk("left", F.PLAN.wps[1].hold.turn == "L")
  tap("AREA"); shot("area"); chk("area", F.PLAN.wps[1].hold.area ~= nil, F.PLAN.wps[1].hold.area and F.PLAN.wps[1].hold.area.w); tap("MAP"); shot("map area"); tap("FLY"); shot("ready area")
  tap("PATTERN"); tap("OVER IT"); shot("over it"); tap("ROUND IT"); tap("BACK"); shot("stop"); tap("BACK"); tap("MAP"); shot("map circle"); tap("MORE"); tap("EXTRAS"); shot("extras"); chk("icon arrow", has("ARROW")); tap("MAP ICON"); chk("icon big", has("BIG ARROW")); tap("MAP"); shot("map big arrow")
  tap("MORE"); tap("EXTRAS"); tap("MAP ICON"); tap("MAP"); shot("map plane"); tap("MORE"); tap("EXTRAS"); tap("MAP ICON"); tap("MAP"); shot("map dot"); tap("MORE"); tap("EXTRAS"); tap("MAP ICON"); chk("arrow again", has("ARROW") and not has("BIG ARROW"))
  tap("FPLN"); shot("route"); tap("FLY"); shot("ready"); tap("PICK RUNWAY"); shot("pick later"); tap("FLY TO FAR"); chk("runway added, place kept", F.PLAN.dest == "FAR/36" and #F.PLAN.wps == 1 and F.PLAN.wps[1].hold ~= nil, tostring(F.PLAN.dest) .. " " .. #F.PLAN.wps); shot("both"); F.PLAN.dest = nil; F.api.savePlan(); tap("FLY") end }
local st = 0; local a, b = 1e9, 0
function S.every(F, SIM, P, el)
  local M = F.M; F.FUEL.hydOk = true; local d = math.sqrt((SIM.x - X) ^ 2 + (SIM.z - Z) ^ 2)
  if st == 0 and el > 14 then st = 1; tap("\16 TAKE OFF"); tap("TAP AGAIN"); chk("starts", M.phase ~= "PARKED", M.phase .. " " .. tostring(M.msg)) end
  if st == 1 and el > 60 and not S.s1 then S.s1 = true; shot("on the way") end
  if st == 1 and M.hold then st = 2; S.t = el; chk("circling by itself", true, math.floor(el)) end
  if st == 2 and el > S.t + 100 then a, b = math.min(a, d), math.max(b, d) end
  if st == 2 and el > S.t + 400 then st = 3; chk("round", b - a < 200, math.floor(a) .. ".." .. math.floor(b)); tap("FLY"); shot("circling"); tap("MAP"); shot("map circling"); tap("FLY"); tap("HOLD PATTERN"); shot("live circle"); tap("AREA"); chk("area instead, while circling", F.PLAN.wps[1].hold.area ~= nil and not F.PLAN.wps[1].hold.orb, M.msg); st = 2.2; S.z = el end
  if st == 2.2 and el > S.z + 6 then st = 2.4; S.z = el; shot("live area"); chk("flies the area", F.api.FR.arCur() ~= nil and not M.hold, M.msg); tap("ROUND IT"); chk("circle again", F.PLAN.wps[1].hold.orb ~= nil) end
  if st == 2.4 and el > S.z + 90 then st = 3; chk("circles again", M.hold and M.hold.st == "ORB", M.msg); tap("FLY")
    tap("NEXT PLACE"); shot("next"); tap("TYPE X AND Z"); click(9, 8); T.mc().type("8000"); T.mc().key("ENTER"); T.mc().type("-22000"); tap("GO THERE"); tap("AREA"); local w = F.PLAN.wps[1]; chk("next place", w and w.x == 8000 and w.hold.area and #F.PLAN.wps == 1 and not F.PLAN.dest); S.t = el end
  if st == 3 and F.api.FR.arCur() and F.api.FR.arCur().ar >= 2 then st = 4; S.t = el; tap("FLY"); shot("lanes"); tap("MAP"); shot("map lanes"); tap("FLY"); chk("lanes", has("% DONE")); chk("time left", (F.api.FR.arLeft() or 0) > 60, F.api.FR.arLeft()) end
  if st == 4 and el > S.t + 60 then st = 5; tap("STOP AREA"); tap("TAP AGAIN"); shot("stopped"); chk("stopped", not F.api.FR.arCur(), M.msg); S.t = el end
  if st == 5 and el > S.t + 200 then st = 6; chk("waits there", M.hold ~= nil, M.msg); shot("waiting"); tap("DIVERT"); shot("divert"); click(5, 5); chk("runway chosen", F.PLAN.dest ~= nil, F.PLAN.dest) end
  if st == 6 and M.phase == "PARKED" then st = 7; chk("landed", true, M.msg); S.duration = el + 1 end
end
function S.report(F, SIM) chk("finished", st == 7, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); return T.report(F, SIM) end
return S
