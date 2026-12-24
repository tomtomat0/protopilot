-- pages on the ground: a place typed by numbers, messages, landings, extras, driving
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot, has = T.tap, T.click, T.chk, T.shot, T.has
local S = { t0 = 1000, duration = 500, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 36; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0
  -- the simulator runs only the control loop: here the radar search runs beside it, one step per tick
  local all, sl = parallel.waitForAll, sleep
  parallel.waitForAny = function(first, ...) local l = { ... }; S.co = coroutine.create(l[#l]); first() end
  parallel.waitForAll = function(...) if S.co and coroutine.running() == S.co then for _, f in ipairs({ ... }) do f() end; coroutine.yield() else return all(...) end end
  sleep = function(n) if S.co and coroutine.running() == S.co then for _ = 1, n * 20 do coroutine.yield() end elseif sl then sl(n) end end
end
S.events[1] = { t = 0.5, fn = function(F)
  F.cmd("rwy ends HOME 0 0 0 -2000 63"); F.cmd("rwy ends FAR 3000 -26000 3000 -28000 63"); F.cmd("dest FAR/36"); T.mc().setEasy(true)
  F.cmd("rwy ends FAR 5000 -27000 7000 -27000 63"); F.cmd("dest FAR/36"); tap("FPLN"); tap("LANDING"); shot("four ends"); click(22, 3); shot("four ends, page 2"); tap("RUNWAY 27"); chk("27 chosen", F.PLAN.dest == "FAR/27", F.PLAN.dest); tap("BACK"); tap("FLY"); F.cmd("dest FAR/36")
  local f = fs.open("/logbook.txt", "w"); f.write(textutils.serialize({ { from = "HOME", dest = "FAR/36", sink = 0.7, side = 0.4, d = 28123, t = 340, fuel = 9000 }, { from = "FAR", dest = "HOME/18", sink = 3.4, side = 12.6, d = 128123, t = 3400 },
    { dest = "HOME/18", sink = 1.4, side = 2, d = 9000, t = 100 }, { from = "HOME", dest = "GONE/09", sink = 2.4, side = 2, d = 9000, t = 100 }, { from = "HOME", dest = "HOME/36", sink = 1.1, side = 1, d = 20000, t = 260 } })); f.close()
  shot("ready"); tap("FPLN"); tap("+ WAYPOINT"); tap("TYPE X AND Z"); shot("spot form empty")
  tap("ADD AS WPT"); chk("spot without numbers refused", T.toast():find("TYPE X"), T.toast())
  click(9, 6); T.mc().type("BASE7"); T.mc().key("ENTER"); T.mc().type("-2000"); T.mc().key("ENTER"); T.mc().type("-9000x"); shot("spot form")
  tap("ADD AS WPT"); local w = F.PLAN.wps[1]; chk("stop added by numbers", w and w.name == "BASE7" and w.x == -2000 and w.z == -9000, w and w.x); chk("spot saved", F.WPDB.BASE7 ~= nil); shot("route")
  tap("+ WAYPOINT"); shot("add a stop"); tap("TYPE X AND Z"); T.mc().type("999999"); T.mc().key("ENTER"); T.mc().type("1"); tap("ONLY SAVE IT"); chk("far place refused", T.toast():find("CHECK THE NUMBERS"), T.toast()); tap("BACK"); tap("BACK")
  tap("CLEAR WPTS"); tap("TAP AGAIN")
  tap("MORE"); shot("more"); tap("LOGBOOK"); shot("landings"); click(23, 3); shot("landings 2"); tap("BACK")
  F.api.msg("CTRL ERR /fms.lua:1234: attempt to index a nil value (local 'xyz')"); F.api.msg("CTRL ERR /fms.lua:1234: attempt to index a nil value (local 'xyz')"); F.api.msg("ENGINE 1 OUT - LAND SOON"); F.api.msg("TOO FAST - THRUST HELD BACK")
  F.FUEL.hydOk = true; shot("message row"); tap("MESSAGES"); shot("messages"); chk("problem text readable", has("attempt") and has("nil value")); chk("points to MESSAGES", F.api.FR.hist[1] ~= nil); tap("BACK")
  tap("EXTRAS"); shot("extras"); tap("LOOK FOR RADARS"); chk("radar search", T.toast():find("LOOKING"), T.toast()); F.api.FR.mapPut(500, 500, 90); tap("FORGET THE GROUND"); chk("asks first", next(F.api.FR.map) ~= nil); tap("TAP AGAIN"); chk("ground forgotten", next(F.api.FR.map) == nil)
  chk("pro mode is here", has("PRO MODE")); tap("BACK"); tap("TAXI"); shot("drive") end }
local st, h0, hs = 0
function S.every(F, SIM, P, el)
  F.FUEL.hydOk = true
  if S.co then local ok, e = coroutine.resume(S.co); if not ok then chk("radar loop", false, e); S.co = nil end end
  if st == 0 and el > 20 and not S.se then S.se = true; tap("MORE"); tap("EXTRAS"); chk("page says searching", has("searching")); tap("BACK"); tap("TAXI") end
  if st == 0 and el > 200 then st = 1; chk("search ended", not F.api.FR.radarBusy and not F.api.FR.radarWant, F.M.msg); tap("BACK"); tap("MORE"); tap("EXTRAS"); shot("after the search"); chk("radars on the page", has(os.getenv("RADAR") and "below and ahead" or "none")); tap("BACK"); tap("TAXI"); tap("ROLL"); chk("one tap does not roll", F.M.phase == "PARKED"); tap("TAP AGAIN"); chk("rolls", F.M.phase == "TAXI") end
  if st == 1 and el > 206 then st = 2; h0 = SIM.psi; tap("RIGHT \16"); shot("driving") end
  if st == 2 then S.vmax = math.max(S.vmax or 0, SIM.V or F.S.V) end
  if st == 2 and el > 220 then st = 3; hs = F.S.hdg; chk("turns right", (hs - 36) % 360 > 20 and (hs - 36) % 360 < 300, math.floor(hs)); chk("walking pace", F.S.V < 9, F.S.V); tap("AHEAD"); tap("ROLL ON"); tap("FLY"); chk("page stays in FLY", has("TAXI")) end
  if st == 3 and el > 248 then st = 4; chk("still rolling after ROLL ON", F.S.V > 2, F.S.V) end
  if st == 4 and el > 270 then st = 5; chk("stopped and parked by itself", F.M.phase == "PARKED" and F.S.V < 0.5, F.M.phase .. " " .. F.S.V)
    tap("MORE"); tap("TAXI"); tap("ROLL"); tap("TAP AGAIN"); S.t = el end
  if st == 5 and el > S.t + 8 then st = 6; tap("STOP"); S.t = el end
  if st == 6 and el > S.t + 15 then st = 7; chk("STOP parks it", F.M.phase == "PARKED" and F.S.V < 0.5, F.M.phase); tap("ROLL"); tap("TAP AGAIN"); S.t = el end
  if st == 7 and el > S.t + 5 then st = 8; tap("BACK"); chk("BACK stops it", F.api.FR.drv == nil); S.duration = el + 1 end
end
function S.report(F, SIM) chk("finished", st == 8, st); return T.report(F, SIM) end
return S
