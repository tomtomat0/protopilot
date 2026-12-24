-- climb and sink with a rate chosen by taps on the autopilot panel, then AUTO again and land
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot, has = T.tap, T.click, T.chk, T.shot, T.has
local S = { t0 = 1000, duration = 1500, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.cmd("rwy ends FAR 3000 -56000 3000 -58000 63"); F.cmd("dest FAR/36"); T.mc().setEasy(true); F.cmd("land flat") end }
local st, vm, vn = 0, 0, 0
function S.every(F, SIM, P, el)
  local M = F.M; F.FUEL.hydOk = true
  if M.phase == "PARKED" and st == 0 and el > 12 and el > (S.go or 0) then S.go = el + 3; F.cmd("auto") end
  if st == 0 and M.phase == "AIR" and M.lat == "LNAV" and el > 50 and math.abs(F.S.vs) < 0.5 and SIM.y > 105 then st = 1; S.h = SIM.y
    tap("FLY"); chk("no RATE button while automatic", not has("V/S")); shot("panel auto")
    click(15, 15); click(15, 15); click(15, 15); click(15, 15); click(15, 15); chk("RATE button by hand", has("V/S")); shot("panel by hand"); tap("V/S"); tap("1 m/s"); chk("2 m/s chosen", M.rate == 2, T.toast()); shot("panel with rate"); S.t = el; S.tgt = M.altSel end
  if st == 1 and os.getenv("V") and math.floor(el) ~= S.fl then S.fl = math.floor(el); print("vs", el, F.S.vs, SIM.y, M.altSel, M.vert) end
  if st == 3 and os.getenv("V") and math.floor(el) ~= S.fl then S.fl = math.floor(el); print("vs3", el, F.S.vs, SIM.y, M.altSel, M.vert, M.rate) end
  local function mean(k, a) S.n = S.n or {}; S.c = S.c or {}; S.n[k] = (S.n[k] or 0) + a; S.c[k] = (S.c[k] or 0) + 1 end
  if st == 1 and el > S.t + 8 and S.tgt - SIM.y > 15 then mean("up", F.S.vs) end
  if st == 1 and SIM.y > S.tgt - 1.5 then st = 2; chk("climbed at 2 m/s", math.abs(S.n.up / S.c.up - 2) < 0.25, S.n.up / S.c.up); S.t = el end
  if st == 2 and el > S.t + 15 then st = 3; chk("holds that height", math.abs(SIM.y - S.tgt) < 3, SIM.y - S.tgt); for _ = 1, 9 do click(3, 15) end; tap("2 m/s"); tap("3 m/s"); chk("5 m/s chosen", M.rate == 5, M.rate); S.t = el; S.tgt = M.altSel end
  if st == 3 and el > S.t + 7 and SIM.y - S.tgt > 48 then mean("dn", F.S.vs) end
  if st == 3 and SIM.y < S.tgt + 1 then st = 4; chk("sank at 5 m/s", math.abs(S.n.dn / S.c.dn + 5) < 0.5, S.n.dn / S.c.dn); click(20, 15) end
  if st == 4 and M.vert == "VNAV" and not S.a then S.a = el end
  if st == 4 and S.a and el > S.a + 1 then st = 5; chk("AUTO forgets the rate", M.rate == nil) end
  if st == 5 and M.phase == "PARKED" then st = 6; chk("landed", tostring(M.msg):find("ARRIVED FAR"), M.msg); T.shot("card"); S.duration = el + 1 end
end
function S.report(F, SIM) chk("finished", st == 6, st .. " " .. F.M.phase); return T.report(F, SIM) end
return S
