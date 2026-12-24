-- FLEX by taps only: chosen on PERF > TAKEOFF, shown on the start screen and on the roll, TOGA on the way (TOGA=1), and the PRO page FLIGHT PHASE
local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot, has = T.tap, T.chk, T.shot, T.has
local W = dofile("tools/sim/walklib.lua")
local S = { t0 = 1000, duration = 90, events = {} }; local st, nxt, thr, up = 0, 0, 0, nil; local TG = os.getenv("TOGA")
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi, SIM.x, SIM.z, SIM.onGround = 180, 0, 0, true end
local function see(h) shot(h); W.look(T.mc(), h) end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.api.LPERF.to30 = { 665 }
  F.cmd("rwy ends A 0 0 0 1600 63"); F.cmd("rwy ends B 0 20000 0 22000 63"); F.cmd("dest B/18") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, FR = F.M, F.api.FR
  if el >= nxt then nxt = el + 1; T.mc().dump() end
  if st == 0 and el > 3 then st = 1
    tap("PERF"); tap("TAKEOFF"); see("full thrust"); chk("full thrust at first", FR.set.toThr == nil and has("always all there is") and has("Runway needed: 805 m"))
    tap("FULL"); chk("full already", T.toast():find("ALREADY"), T.toast())
    tap("FLEX"); chk("FLEX chosen", FR.set.toThr == "flex", T.toast()); see("FLEX"); chk("says how much and how far", has("FLEX 60 % is enough here") and has("Runway needed: 934 m"))
    tap("FLEX"); chk("FLEX already", T.toast():find("ALREADY"), T.toast())
    F.AIRPORTS["A/18"].len = 700; see("short runway"); chk("short: full, and why", has("Full: runway is short")); F.AIRPORTS["A/18"].len = 1600
    tap("FLY"); see("start screen"); chk("start screen names it", has("Thrust: FLEX 60 %"))
    T.mc().setEasy(false); chk("PRO page", true); T.mc().setEasy(true)
    tap("\16 TAKE OFF"); tap("TAP AGAIN"); chk("rolling", M.phase == "TAKEOFF" and M.flex, tostring(M.msg))
  elseif st == 1 and SIM.V > 30 then st = 2; see("on the roll"); chk("shown on the roll", has("FLEX 60 %")); chk("thrust 60 %", FR.thrNow() < 0.62 and FR.thrNow() > 0.58, FR.thrNow())
    if TG then tap("TOGA"); chk("TOGA", M.toMix and not M.flex, M.msg); see("TOGA set") end
  elseif st == 2 then thr = math.max(thr, SIM.V < 60 and FR.thrNow() or 0)
    if not SIM.onGround and SIM.y - P.gearY > 3 then st = 3; up = el; chk("lifts off", true, math.floor(SIM.z)); chk(TG and "full thrust after TOGA" or "never more than 60 %", TG and thr > 0.95 or not TG and thr < 0.62, thr)
      local l = F.api.LPERF; chk(TG and "mixed takeoff not learned" or "learns the FLEX distance", TG and not l.tofx60 or not TG and l.tofx60 and l.tofx60[1] > 500, l.tofx60 and l.tofx60[1]) end
  elseif st == 3 and el > up + 12 then st = 4; see("in the air"); chk("climbs", SIM.y > 100, SIM.y); S.duration = el end
end
S.report = T.report
return S
