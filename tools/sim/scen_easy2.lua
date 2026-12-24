-- the pages added in work/easy2, by taps only. CASE = stops (heights, speed, circle course) | abort (stopping a takeoff, big steps, aborted landing) | speed (landing speed, all normal) | dest (nothing chosen, no steam)
-- WAY=L|R, THEN=0|1|H : what is chosen on the page AFTER AN ABORT
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot, has = T.tap, T.click, T.chk, T.shot, T.has
local W = dofile("tools/sim/walklib.lua")
local E = os.getenv; local CASE, WAY, THEN = E("CASE") or "stops", E("WAY") or "L", E("THEN") or "1"
local S = { t0 = 1000, duration = 2400, events = {} }
function S.init(SIM, P) if not SPEC then SIM.y = 68.86; SIM.th = 0.5 end; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local st, s2, ndraw = 0, {}, 0
local function see(h) shot(h); W.look(T.mc(), h) end      -- (looks for texts that are cut off, covered or cannot be read)
local function crossed(F, i, el) return F.NAV.wpName ~= nil and F.PLAN.wps[i] and F.NAV.wpName ~= F.PLAN.wps[i].name end
local function row(F, nm) for i, w in ipairs(F.PLAN.wps) do if w.name == nm then return 3 + i, w end end end
local function wp(F, nm) return select(2, row(F, nm)) end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat")
  F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends FAR 3000 -46000 3000 -48000 63"); F.cmd("rwy ends EAST 16000 -6000 16000 -8000 63") end }
local function stopsSetup(F)
  F.cmd("wp add AA 0 -12000"); F.cmd("wp add BB 0 -21000"); F.cmd("wp add CC 0 -30000"); F.cmd("dest FAR/36"); F.cmd("crz 190"); tap("FPLN"); see("route")
  click(3, row(F, "AA")); see("stop AA"); for _ = 1, 2 do click(10, 12) end; see("height there"); chk("210 exactly", wp(F, "AA").alt == 210 and wp(F, "AA").altType == "@", T.toast())
  tap("AT THIS ALTITUDE"); chk("not lower", wp(F, "AA").altType == "A", T.toast()); click(10, 12); chk("stays 'not lower' with +", wp(F, "AA").altType == "A" and wp(F, "AA").alt == 220); for _ = 1, 3 do click(10, 12) end; chk("not above the top", wp(F, "AA").alt <= F.CFG.ceiling and T.toast():find("CEILING"), T.toast()); while wp(F, "AA").alt > 210 do click(3, 12) end
  for _ = 1, 8 do click(24, 14) end; chk("speed 125 to AA", wp(F, "AA").spd == 125, T.toast()); see("speed to it"); tap("AUTO"); chk("AUTO takes it back", wp(F, "AA").spd == nil, T.toast()); for _ = 1, 30 do click(24, 14) end; chk("never above the top speed", wp(F, "AA").spd == F.CFG.Vmo, T.toast())
  for _ = 1, 60 do click(15, 14) end; chk("never below the slowest", wp(F, "AA").spd == F.api.FR.spdLo(), T.toast()); tap("AUTO"); for _ = 1, 8 do click(24, 14) end; tap("BACK")
  click(3, row(F, "BB")); for _ = 1, 20 do click(3, 12) end; chk("not below the airport's safe height", math.abs(wp(F, "BB").alt - 143 - F.CFG.gearOffset) < 1 and T.toast():find("NOT LOWER"), T.toast()); click(10, 12); tap("AT THIS ALTITUDE"); tap("AT OR ABOVE THIS"); chk("not higher than 150", wp(F, "BB").alt == 150 and wp(F, "BB").altType == "B", T.toast()); see("BB not higher"); tap("BACK")
  click(3, row(F, "CC")); tap("HOLD THERE: NO"); tap("HOLD PATTERN"); chk("arrives flying 000", wp(F, "CC").hold.crs == 0, wp(F, "CC").hold.crs); click(24, 9); for _ = 1, 9 do click(24, 12) end; see("circle at CC"); chk("comes over it flying 090", wp(F, "CC").hold.crs == 90, T.toast())
  tap("AUTO"); chk("AUTO: as it arrives", wp(F, "CC").hold.crs == 0, T.toast()); click(15, 12); chk("350 after 000", wp(F, "CC").hold.crs == 350); for _ = 1, 10 do click(24, 12) end; chk("one round", wp(F, "CC").hold.laps == 1); tap("BACK"); tap("BACK"); tap("FLY"); see("ready")
end
local function start(F, el) if F.M.phase == "PARKED" and el > (s2.go or 13) then s2.go = el + 6; tap("\16 TAKE OFF"); tap("TAP AGAIN") end end
function S.every(F, SIM, P, el)
  if not F then return end
  F.FUEL.hydOk = true; F.FUEL.probed = true; local M, S1 = F.M, F.S
  if el >= ndraw then ndraw = el + 0.5; T.mc().dump() end
  if CASE == "stops" then
    if st == 0 and el > 3 then stopsSetup(F); st = 1 end
    if st == 1 then start(F, el); if M.phase == "AIR" then st = 2 end end
    if st == 2 and M.phase == "AIR" and M.lat == "LNAV" and F.NAV.wpName == "AA" and SIM.z < -9000 and not s2.v then s2.v = S1.V; see("on the way to AA") end
    if st == 2 and SIM.z < -11300 then st = 3; chk("AA: not lower than 210", SIM.y > 205, ("%.0f"):format(SIM.y)); chk("flew there at 125 m/s", s2.v and math.abs(s2.v - 125) < 4, s2.v) end
    if st == 3 and SIM.z < -20700 then st = 4; chk("BB: not higher than 150 (levels off softly)", SIM.y < 158, ("%.0f"):format(SIM.y)); tap("FPLN"); see("AA is behind"); chk("AA done", has("done")); tap("FLY") end
    if st == 4 and SIM.z < -25000 then st = 5; chk("stays so low afterwards", SIM.y < 155, ("%.0f"):format(SIM.y)) end
    if st == 5 and M.hold then st = 6; s2.h = el; see("circling at CC") end
    if st == 6 and M.hold and M.hold.lap >= 1 or st == 6 and not M.hold then st = 7; chk("comes over CC flying 090", math.abs((S1.trk - 90 + 180) % 360 - 180) < 35, ("%.0f, %.0f m from it"):format(S1.trk, math.sqrt(SIM.x ^ 2 + (SIM.z + 30000) ^ 2))) end
    if st == 7 and not M.hold and M.phase == "AIR" and SIM.z < -31000 then st = 8; chk("one round only", true, ("%.0f s"):format(el - s2.h)) end
    if st == 8 and M.phase == "PARKED" then st = 9; chk("landed", tostring(M.msg):find("ARRIVED FAR"), M.msg); chk("softly", (F.api.FR.last or {}).sink < 2, F.api.FR.last.sink); S.duration = el + 1 end
  elseif CASE == "abort" then
    if st == 0 and el > 3 then st = 1; F.cmd("dest EAST/36"); tap("FPLN"); tap("LANDING"); see("landing page"); tap("MISSED APPR"); see("after an abort"); chk("normal: right, again at once", not has("ALL AUTO"))
      tap("LEFT"); chk("turns left", F.AIRPORTS["EAST/36"].app.side == "L", T.toast()); tap("HOLD AND WAIT"); chk("waits", F.AIRPORTS["EAST/36"].app.maHold == "H", T.toast()); see("chosen"); tap("ALL AUTO"); chk("all back to normal", F.AIRPORTS["EAST/36"].app == nil, T.toast())
      if WAY == "L" then tap("LEFT") end; if THEN == "1" then tap("HOLD ONCE, THEN RETRY") elseif THEN == "H" then tap("HOLD AND WAIT") end; tap("BACK"); chk("BACK: landing page", T.mc().easyState().scr == "land"); tap("BACK"); tap("FLY") end
    if st == 1 then start(F, el); if M.phase == "TAKEOFF" and S1.V > 22 then st = 2; see("takeoff"); tap("AIRPORTS"); click(4, 8); chk("no new place on the roll", F.PLAN.dest == "EAST/36" and T.toast():find("ROLLING"), T.toast()); tap("FPLN"); tap("LANDING"); tap("RUNWAY 18"); chk("nor another runway end", F.PLAN.dest == "EAST/36", T.toast())
      tap("FLY"); tap("REJECT TAKEOFF"); chk("stops", M.phase == "ROLLOUT", T.toast()); see("stopping") end end
    if st == 2 and M.phase == "PARKED" then st = 3; chk("stands", S1.V < 1.5, ("%.1f m/s, %.0f m rolled"):format(S1.V, -SIM.z)); see("stands"); chk("ready to go again", has("READY TO FLY TO")); s2.go = el + 6 end
    if st == 3 then start(F, el); if M.phase == "TAKEOFF" and M.rotate then st = 4; see("nose up"); if F.api.FR.first then print("first takeoff of a new plane: it may stop even with the nose up") else chk("no button any more", not has("REJECT")); F.cmd("rto"); chk("too late", M.phase == "TAKEOFF", M.msg) end end end
    if st == 4 and M.phase == "AIR" and M.lat == "LNAV" and SIM.y > 110 then st = 5; s2.t = el; see("panel"); tap("HDG"); see("which way"); tap("W"); chk("270", M.lat == "HDG" and M.hdgSel == 270, T.toast()); chk("back on FLY", has("SPEED")); see("turning"); tap("HDG"); tap("90 \16"); chk("90 to the right of it", M.hdgSel == 0, T.toast()); tap("LNAV (AUTO)"); chk("the trip again", M.lat == "LNAV")
      tap("ALT"); see("how high"); tap("+50"); chk("+50", M.vert == "ALT", M.altSel); local a = M.altSel; tap("+50"); tap("+100"); tap("+100"); chk("not above the top", M.altSel <= F.CFG.ceiling, T.toast()); tap("-100"); tap("-100"); tap("-100"); tap("-100"); chk("not into the ground", M.altSel >= 80, T.toast()); tap("LEVEL OFF"); chk("stays", math.abs(M.altSel - SIM.y) < 25 and has("SPEED"), M.altSel); tap("ALT"); tap("AUTO"); chk("height AUTO", M.vert == "VNAV")
      tap("SPEED"); see("how fast"); tap("FASTEST"); chk("fastest", M.spdSel == F.CFG.Vmo, T.toast()); tap("+20"); chk("no faster", M.spdSel == F.CFG.Vmo); tap("SLOWEST"); chk("slowest", M.spdSel == F.api.FR.spdLo(), T.toast()); tap("NORMAL"); tap("-10"); chk("75", M.spdSel == math.max(F.CFG.Vcrz - 10, F.api.FR.spdLo()), T.toast()); tap("AUTO"); chk("speed AUTO", not M.spdSelMode); see("panel again") end
    if st == 5 and M.phase == "APPROACH" and S1.ra < 50 then st = 6; s2.x = SIM.x; tap("GO AROUND"); tap("TAP AGAIN"); s2.t = el end
    if st == 6 then s2.dx = (SIM.x - 16000 < -(1500)) and "L" or (SIM.x - 16000 > 1500) and "R" or s2.dx; if M.hold then s2.hold = s2.hold or el; if not s2.sh then s2.sh = true; see("circling after the abort") end end
      if THEN == "H" and s2.hold and el > s2.hold + 60 and not s2.c then s2.c = el; tap("EXIT HOLD") end
      if s2.dx and not s2.d0 then s2.d0 = s2.dx; chk("turned to the side chosen", s2.dx == WAY, s2.dx) end
      if M.phase == "PARKED" then st = 9; chk("circled first", (s2.hold ~= nil) == (THEN ~= "0"), THEN); chk("landed on the second try", tostring(M.msg):find("ARRIVED EAST"), M.msg .. (" %.0f s after the abort"):format(el - s2.t)); S.duration = el + 1 end end
  elseif CASE == "speed" then
    if st == 0 and el > 3 then st = 1; F.cmd("dest FAR/36"); F.cmd("crz 200"); local v0, n0 = F.CFG.Vapp, F.api.ldgNeed(80, false); tap("PERF"); chk("nothing to reset", not has("ALL AUTO")); see("speeds")
      for _ = 1, 9 do click(15, 10) end; chk("slowest landing", F.CFG.Vapp < v0 and F.CFG.Vapp >= v0 * 0.93, T.toast()); chk("needs less room", F.api.ldgNeed(80, false) < n0, F.api.ldgNeed(80, false) .. " / " .. n0); s2.lo = F.CFG.Vapp; for _ = 1, 9 do click(24, 10) end; chk("fastest landing", F.CFG.Vapp > v0 and F.CFG.Vapp <= v0 * 1.06, T.toast()); chk("needs more room", F.api.ldgNeed(80, false) > n0, F.api.ldgNeed(80, false)); s2.hi = F.CFG.Vapp
      F.api.savePerf(); chk("PRO saves the normal speed", textutils.unserialize(fs.open("/fms_perf.txt", "r").readAll()).Vapp == v0, v0); click(15, 12); click(24, 14); see("changed"); tap("ALL AUTO"); chk("asks first", F.CFG.Vapp ~= v0, T.toast()); tap("TAP AGAIN"); chk("all normal", F.CFG.Vapp == v0 and F.CFG.maxBank == F.api.FR.nrm.bank and F.api.FR.isNormal(), T.toast()); chk("same need as before", F.api.ldgNeed(80, false) == n0)
      for _ = 1, 9 do click((E("SLOW") and 15) or 24, 10) end; s2.v = F.CFG.Vapp; tap("FLY") end
    if st == 1 then start(F, el); if M.phase == "AIR" then st = 2 end end
    if st == 2 and M.phase == "AIR" and SIM.z < -20000 then for _, l in ipairs(T.mc().dump()) do local m = l:match("descent in (%d+) min") or l:match("top of descent now") and 0.5; if m and not s2.tod then s2.tod = el + m * 60; see("before the way down") end end; if S1.vs < -2 and SIM.y < 198 then st = 3; chk("goes down when it said", s2.tod and math.abs(el - s2.tod) < 45, ("%.0f s off"):format(el - (s2.tod or 0))) end end
    if (st == 2 or st == 3) and M.phase == "APPROACH" and S1.ra < 28 and not s2.a then s2.a = S1.V; s2.v = F.CFG.Vapp; s2.m = F.api.FR.vMin(); tap("PERF"); click(15, 10); chk("not while landing", F.CFG.Vapp == s2.v, T.toast()); tap("FLY") end
    if st == 3 and M.phase == "PARKED" then st = 9; chk("came in at that speed", s2.a and math.abs(s2.a - math.max(s2.v, s2.m)) < 4, s2.a); chk("landed", tostring(M.msg):find("ARRIVED FAR"), M.msg); chk("softly", F.api.FR.last.sink < 2.2, F.api.FR.last.sink); tap("PLANE"); see("this plane"); S.duration = el + 1 end
  elseif CASE == "dest" then
    if st == 0 and el > 3 then st = 1; F.cmd("dest FAR/36") end
    if st == 1 then start(F, el); if M.phase == "AIR" and M.lat == "LNAV" and SIM.y > 120 then st = 2; tap("FLY"); local U = F.api.FR.fuel; if U then local q = { U.endur, U.said }; U.endur = 125 * 60; T.mc().dump(); chk("fuel to spare", has("spare")); see("much fuel"); U.endur, U.said = 120, true; see("little fuel"); chk("fuel: needs", has("fuel 2 min, needs")); U.endur, U.said = q[1], q[2] else chk("fuel known", false) end
      F.PLAN.dest = nil; F.cmd("ap hdg 45"); see("nothing chosen"); chk("says what to do", has("tap DIVERT")); tap("HDG"); tap("LNAV (AUTO)"); chk("no trip to go back to", T.toast():find("DIVERT"), T.toast()); tap("BACK"); tap("DIVERT"); see("new place"); click(4, 5); chk("flies there", F.PLAN.dest ~= nil and M.lat == "LNAV", F.PLAN.dest); st = 9; S.duration = el + 1 end end
  end
end
function S.report(F, SIM) chk("finished", st == 9, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); chk("every text whole and readable", #W.warn == 0, table.concat(W.warn, " | "):sub(1, 400)); return "EASY2 " .. CASE .. " " .. WAY .. THEN .. "\n" .. T.report(F, SIM) end
return S
