-- the landing page: other end chosen on the ground, changed back in flight (WHEN: far = in cruise, near = 9 km before), steeper; lands that way
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot, has = T.tap, T.click, T.chk, T.shot, T.has
local S = { t0 = 1000, duration = 2500, events = {} }
local WHEN, GS = os.getenv("WHEN") or "far", tonumber(os.getenv("GS") or 4)
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.cmd("rwy ends FAR 3000 -36000 3000 -38000 63"); F.cmd("dest FAR/36"); T.mc().setEasy(true); F.cmd("land flat")
  shot("ready"); tap("LANDING"); shot("landing page"); tap("RUNWAY 18"); chk("other end at once on the ground", F.PLAN.dest == "FAR/18", F.PLAN.dest); tap("BACK"); tap("FPLN"); tap("LANDING"); shot("18 chosen"); tap("FLY") end }
local st = 0
function S.every(F, SIM, P, el)
  local M = F.M; F.FUEL.hydOk = true; local left = math.sqrt((SIM.x - 3000) ^ 2 + (SIM.z + 36000) ^ 2)
  if M.phase == "PARKED" and st == 0 and el > 12 and el > (S.go or 0) then S.go = el + 3; F.cmd("auto") end
  if st == 0 and M.phase == "AIR" and M.lat == "LNAV" and el > 50 and math.abs(F.S.vs) < 0.5 and SIM.y > 100 and (WHEN == "far" or (WHEN == "near" and left < 14000)) then st = 1
    tap("FPLN"); tap("LANDING"); tap("RUNWAY 36"); chk("one tap changes nothing", F.PLAN.dest == "FAR/18"); shot("armed"); tap("RUNWAY 36"); chk("back to 36", F.PLAN.dest == "FAR/36", T.toast()); S.t = el end
  if WHEN == "ga" and st == 0 and M.phase == "APPROACH" and F.S.ra < 60 then st = 0.5; S.t = el; tap("FLY"); tap("GO AROUND"); tap("TAP AGAIN") end
  if st == 0.5 and el > S.t + 5 then st = 1; S.t = el; tap("FPLN"); tap("LANDING"); tap("RUNWAY 36"); tap("RUNWAY 36"); chk("other end after an aborted landing", F.PLAN.dest == "FAR/36", T.toast()) end
  if st == 1 and el > S.t + 2 then st = 2; local R = F.ROUTE(); chk("the route ends at 36", R[#R].name == "FAR/36", R[#R].name)
    for _ = 1, 9 do local g = F.api.APP(F.AIRPORTS["FAR/36"]).gs; if g == GS then break end; click(g < GS and 24 or 15, 11) end; chk("way down " .. GS, F.api.APP(F.AIRPORTS["FAR/36"]).gs == GS); shot("steeper"); S.t = el end
  if st == 2 and el > S.t + 2 then st = 3; local R = F.ROUTE(); local f = R[#R - 1]; chk("final starts where it must", math.abs(math.abs(f.z + 36000) - F.api.APP(F.AIRPORTS["FAR/36"]).fafDist) < 5, math.floor(math.abs(f.z + 36000))) end
  if st == 3 and M.phase == "APPROACH" and F.S.ra < 80 and F.S.ra > 40 then S.f = F.S.fpa end
  if st == 3 and M.phase == "APPROACH" and F.S.ra < 70 and not S.l then S.l = true; tap("FPLN"); tap("LANDING"); tap("RUNWAY 18"); chk("not any more on the final", F.PLAN.dest == "FAR/36", T.toast()) end
  if st == 3 and M.phase == "PARKED" then st = 4; chk("landed northwards", tostring(M.msg):find("ARRIVED FAR/36") and math.abs((F.S.hdg + 180) % 360 - 180) < 10, M.msg); chk("flew that way down", S.f and math.abs(-S.f - GS) < 0.8, S.f); local L = F.api.FR.last or {}; chk("soft and in the middle", (L.sink or 9) < 3 and (L.side or 99) < 8, ("%.1f m/s %.1f m"):format(L.sink or 9, L.side or 99)); S.duration = el + 1 end
end
function S.report(F, SIM) chk("finished", st == 4, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); return T.report(F, SIM) end
return S
