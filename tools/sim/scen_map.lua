-- the MAP tab by taps only: choose an airport, add stops, remove one, zoom, turn, and the same in flight with a landing at the end
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, has = T.tap, T.click, T.chk, T.has
local S = { t0 = 1000, duration = 1500, events = {} }; local st, nxt, go = 0, 0, 0
function S.init(SIM, P) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.FUEL.probed = true; T.mc().setEasy(true); F.cmd("land flat")
  F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends FAR 3000 -46000 3000 -48000 63"); F.cmd("rwy ends EAST 16000 -6000 16000 -8000 63") end }
-- where on the screen a place of the world is (the picture is north up)
local function at(x, z) T.mc().dump(); local v = T.mc().mapView(); return math.floor((((x - v.cx) / v.mp + 51.5) - 0.5) / 2) + 1, math.floor((((z - v.cz) / v.mp + 20) - 0.5) / 3) + 3 end
local function see(h) T.shot(h); for _, l in ipairs(T.mc().dump()) do if l:find("PAGE ERROR") or l:find("attempt to") then chk(h, false, l) end end end
function S.every(F, SIM, P, el)
  if not F then return end
  F.FUEL.hydOk = true; local M = F.M
  if el >= nxt then nxt = el + 1; T.mc().dump() end
  if st == 0 and el > 3 then st = 1
    tap("BIG MAP"); chk("small map opens the big one", has("no destination yet")); see("nothing chosen")
    local c, r = at(3000, -46000); click(c, r); see("FAR tapped"); tap("FLY HERE"); chk("trip to FAR", F.PLAN.dest and F.PLAN.dest:find("^FAR"), F.PLAN.dest)
    c, r = at(-8000, -26000); click(c, r); tap("ADD WPT HERE"); chk("one stop", #F.PLAN.wps == 1, T.toast())
    c, r = at(-10000, -12000); click(c, r); tap("ADD WPT HERE"); chk("the nearer one goes first", #F.PLAN.wps == 2 and F.PLAN.wps[1].z > F.PLAN.wps[2].z, T.toast()); see("two stops")
    c, r = at(16000, -6000); click(c, r); tap("OVERFLY IT"); chk("over EAST", #F.PLAN.wps == 3, T.toast()); local i; for k, w in ipairs(F.PLAN.wps) do if w.x > 10000 then i = k end end
    c, r = at(F.PLAN.wps[i].x, F.PLAN.wps[i].z); click(c, r); see("that stop tapped"); tap("REMOVE WPT"); chk("removed", #F.PLAN.wps == 2, T.toast())
    c, r = at(F.PLAN.wps[2].x, F.PLAN.wps[2].z); click(c, r); tap("EDIT WPT"); chk("page of the stop", has("wpt 2 of 2")); tap("BACK"); tap("MAP")
    for _ = 1, 12 do tap("ZOOM IN") end; chk("closest", T.toast():find("CLOSER"), T.toast()); see("closest"); for _ = 1, 12 do tap("ZOOM OUT") end; chk("furthest", T.toast():find("FURTHER"), T.toast()); see("furthest"); tap("ALL")
    tap("TURN MAP"); see("nose up"); tap("TURN MAP"); click(30, 8); tap("CENTER"); see("centred"); tap("ALL"); click(20, 6); tap("CLOSE"); chk("nothing left open", has("NEXT"))
    tap("FLY") end
  if st == 1 and M.phase == "PARKED" and el > go + 13 then go = el; tap("\16 TAKE OFF"); print("TO " .. T.toast()); tap("TAP AGAIN") end
  if st == 1 and M.phase == "AIR" and M.lat == "LNAV" and SIM.z < -5000 then st = 2; tap("MAP"); see("in flight"); chk("says what is next", has("NEXT   " .. F.PLAN.wps[1].name), F.PLAN.wps[1].name)
    local n = #F.PLAN.wps; local c, r = at(2000, -34000); click(c, r); tap("ADD WPT HERE"); chk("added in flight, last", #F.PLAN.wps == n + 1 and F.PLAN.wps[n + 1].z < -30000, T.toast())
    c, r = at(16000, -6000); click(c, r); tap("FLY HERE"); chk("asks first", F.PLAN.dest:find("^FAR"), T.toast()); tap("CLOSE") end
  if st == 2 and SIM.z < -36000 then st = 3; chk("flew over the added stop", math.abs(SIM.x - 2000) < 1500, SIM.x); see("behind it") end
  if st == 3 and M.phase == "PARKED" then st = 4; chk("landed", tostring(M.msg):find("ARRIVED FAR"), M.msg); see("landed"); SIM.t = 1e9; S.duration = 0 end
end
function S.report(F, SIM) if st < 4 then chk("finished", false, st) end; return T.report(F, SIM) end
return S
