-- The page RADIO LINK with taps only, commands by radio, and airports offered by others. A second station (id 50) with the real radio module talks to the aircraft.
-- PP=link,radio MEMFS=1 SIMDIR=$PWD/tools/sim MCDU=$PWD/src/mcdu.lua lua5.4 tools/sim/harness.lua src/fms.lua tools/sim/scen_link_ui.lua /nowhere      (SHOTS=1: the pages as text; HOOK=1: typed on the keyboard, PAD=1: on the letter pad of a monitor, neither: the page's own keys, for a mcdu.lua without EZ.extF)
local L = dofile((os.getenv("SIMDIR") or "tools/sim") .. "/link_stubs.lua"); local T = dofile("tools/sim/lib_taps.lua")
local S = { t0 = 1000, duration = 900, events = {} }
function S.init(SIM) SIM.x, SIM.z, SIM.psi, SIM.y, SIM.th, SIM.onGround = 0, -20, 0, 68.86, 0.5, true end
local mc0 = T.mc; T.mc = function() local m = mc0(); if not T.ez then T.ez = true; m.setEasy(true); m.dump() end return m end
local radio = assert(loadfile((os.getenv("PPDIR") or "src") .. "/pp_radio.lua", "bt", _ENV))()
local far = { q = {}, got = {} }
local fm = { isWireless = function() return true end, open = function() end, close = function() end, isOpen = function() return true end, transmit = function(c, r, p) far.q[#far.q + 1] = p end }
local chk, F, SIM, Q = T.chk
local function station(code, id) local r = radio.new{ modem = fm, code = code, name = id == 50 and "TOWER" or "AC" .. id, id = id, kind = id == 50 and "tower" or "plane" }; return r end
local function wait(s) coroutine.yield(s) end
local function send(R, ty, t, dist) far.q = {}; local ok, e = R:send(ty, t); for _, p in ipairs(far.q) do SIM.event("modem_message", "top", 7447, 7447, p, dist or 500) end; far.q = {}; return ok, e end
local function hear(R) local o = {}; for _, p in ipairs(L.out) do local id, ty, t = R:receive({ "modem_message", "top", 7447, 7447, p, 500 }); if id then o[#o + 1] = { ty, t } end end; L.out = {}; return o end
local function ack(R, ref) for _, q in ipairs(hear(R)) do if q[1] == "ack" and q[2].ref == ref then return q[2] end end end
local ref = 0
local function order(R, d, a, keep) if not keep then ref = ref + 1 end; hear(R); send(R, "cmd", { to = tonumber(os.getenv("LID") or 1), ["do"] = d, a = a, ref = ref }); wait(0.6); return ack(R, ref) or {} end
local function say(a) return tostring(a.ok) .. " " .. tostring(a.text) end
local run = coroutine.create(function()
  wait(3); F.cmd("land flat"); F.FUEL.hydOk = true
  F.cmd("rwy ends HOME 0 0 0 -2500 63"); F.cmd("rwy ends FAR 0 -30000 0 -32500 63"); F.cmd("rwy ends EAST 30000 -20000 32500 -20000 63"); F.cmd("dest FAR/36")
  local autos = 0; local c0 = F.cmd; F.cmd = function(l) if l == "auto" then autos = autos + 1 end; return c0(l) end
  local lk = F.api.FR.ao.mods.link; chk("add-on loaded", lk ~= nil and not lk.err, lk and lk.err); L.out = {}; wait(6)
  chk("no code: nothing is sent", #L.out == 0 and not lk.R.on, #L.out)
  T.tap("MORE"); T.tap("ADD-ONS"); if os.getenv("SHOTS") then T.shot("ADD-ONS") end; T.tap("RADIO LINK"); if os.getenv("SHOTS") then T.shot("LINK, no code") end
  chk("NEW CODE is offered", T.has("NEW CODE"))
  local function typ(s) if os.getenv("PAD") then T.mc().touch(3, 5); T.mc().dump() end; for ch in s:gmatch(".") do if os.getenv("HOOK") then T.mc().char(ch); T.mc().dump() else T.tap(ch) end end end
  T.tap("TYPE THE GROUP'S CODE"); if os.getenv("SHOTS") then T.shot("LINK, type a code") end
  typ("AB12XY7"); T.tap("SAVE"); chk("short code refused, with the reason", T.toast():find("AT LEAST 8") and lk.C.code == "", T.toast())
  for _ = 1, 7 do if os.getenv("HOOK") then T.mc().key("CLR") else T.tap("DELETE") end end; typ("BLUE42XY"); if os.getenv("SHOTS") then T.shot("LINK, typed") end; T.tap("SAVE")
  local R = station("BLUE42XY", 50); chk("own code saved, radio on", lk.C.code == "BLUE42XY" and lk.R.on, lk.C.code); wait(6)
  chk("kept in the file", tostring(SIM.disk and SIM.disk["/link.txt"]):find("BLUE42XY") ~= nil)
  local seen = hear(R); chk("position is sent", #seen > 0 and seen[1][1] == "pos" and seen[1][2].ph == "PARKED", #seen)
  if seen[1] then local s = {}; for k in pairs(seen[1][2]) do s[#s + 1] = k end; table.sort(s); chk("runway by place", seen[1][2].on == true and math.abs(seen[1][2].rx or 9e9) < 1 and seen[1][2].rcrs == 0, table.concat(s, " ")) end
  T.tap("CODE BLU.."); if os.getenv("SHOTS") then T.shot("LINK, the code") end; T.tap("NEW CODE"); chk("asks before a new code", lk.C.code == "BLUE42XY", T.toast()); T.tap("NEW CODE"); local code = lk.C.code
  chk("new code: 12 characters, none alike", #code == 12 and not code:find("[01OI]"), code); if os.getenv("SHOTS") then T.shot("LINK, new code") end
  chk("old group is not heard any more", order(R, "stop", {}).ok == nil); R = station(code, 50); T.tap("BACK")
  -- the others
  local A7 = station(code, 7); send(A7, "pos", { x = 3000, y = 180, z = -4000, vx = 0, vy = 0, vz = 90, hdg = 180, ph = "AIR", dest = "HOME/36", dtg = 9000, eta = 95, sp = 20, ln = 60, ap = true, ty = 180 }, 5000)
  local A8 = station(code, 8); send(A8, "pos", { x = 200, y = 68, z = -500, vx = 0, vy = 0, vz = 0, hdg = 0, ph = "PARKED", gnd = true, sp = 20, ln = 60 }, 500); wait(1)
  if os.getenv("SHOTS") then T.shot("LINK, traffic") end; chk("list of the others", T.has("AC7") and T.has("5.0 km") and T.has("TO HOME") and T.has("AC8") and T.has("PARKED"))
  for _, bad in ipairs({ { x = "a" }, { x = 1, y = 2 }, { x = 0 / 0 == 0 and 1 or 1e300, y = 1, z = 1 }, { x = 1, y = 2, z = 3, vx = {}, ph = {}, dest = 5, rx = true, sp = -1e9, hs = "x" } }) do local A9 = station(code, 9); pcall(send, A9, "pos", bad); wait(0.2) end
  chk("nonsense does no harm", not F.api.FR.ao.err, F.api.FR.ao.err)
  -- commands
  local a = order(R, "goto", { apt = "FAR" }); chk("not allowed: refused", a.ok == false and a.text:find("NOT ALLOWED") and F.M.phase == "PARKED", say(a))
  T.tap("REMOTE NOT ALLOWED"); chk("one tap is not enough", not lk.C.rem, T.toast()); T.tap("TAP AGAIN"); chk("two taps allow it", lk.C.rem); wait(5)
  a = order(R, "goto", { x = 9000, z = 9000 }); chk("no runway there: refused, why", a.ok == false and a.text:find("NO RUNWAY WITHIN") ~= nil, say(a))
  a = order(R, "goto", { apt = "MOON" }); chk("unknown airport", a.ok == false, say(a)); a = order(R, "fly", {}); chk("unknown command", a.ok == false, say(a)); a = order(R, "goto", { apt = "HOME" }); chk("is there already", a.ok == false, say(a))
  a = order(R, "route", { apt = "EAST", wps = { { x = "q", z = 1 } } }); chk("bad route", a.ok == false, say(a))
  SIM.keys = { [32] = true }; wait(1); a = order(R, "goto", { apt = "FAR" }); SIM.keys = {}; chk("hands on the controls: refused", a.ok == false and F.M.phase == "PARKED", say(a)); wait(12)
  F.cmd("rwy ends HOME 0 0 0 -250 63"); F.cmd("dest FAR/36"); wait(1); local w1, w2 = order(R, "takeoff", {}), nil; wait(1); w2 = order(R, "takeoff", {})
  chk("a warning is never confirmed by radio", w1.ok == false and w2.ok == false and F.M.phase == "PARKED", say(w1) .. " / " .. say(w2)); F.cmd("rwy ends HOME 0 0 0 -2500 63"); wait(1)
  F.cmd("rwy ends HOME 0 0 0 -250 63"); F.cmd("dest FAR/36"); wait(1); local w1, w2 = order(R, "takeoff", {}), nil; wait(1); w2 = order(R, "takeoff", {})
  chk("a warning is never confirmed by radio", w1.ok == false and w2.ok == false and F.M.phase == "PARKED", say(w1) .. " / " .. say(w2)); F.cmd("rwy ends HOME 0 0 0 -2500 63"); wait(1)
  local n0 = autos; a = order(R, "goto", { apt = "FAR" }); chk("goto: takes off", a.ok == true and F.M.phase == "TAKEOFF" and F.PLAN.dest == "FAR/36", say(a) .. " " .. F.M.phase)
  local b = order(R, "goto", { apt = "FAR" }, true); chk("the same order twice: done once", b.ok == true and b.text == a.text and autos == n0 + 1, autos - n0)
  a = order(R, "abort", {}); chk("abort stops the takeoff", a.ok == true and F.M.phase ~= "TAKEOFF", say(a) .. " " .. F.M.phase)
  while F.M.phase ~= "PARKED" do wait(1) end; wait(3)
  a = order(R, "takeoff", {}); chk("takeoff", a.ok == true and F.M.phase == "TAKEOFF", say(a)); while F.M.phase ~= "AIR" or F.M.liftT do wait(1) end; wait(20)
  a = order(R, "hold", {}); local Rt, i = F.ROUTE(); chk("hold", a.ok == true and Rt[i].kind == "hold", say(a)); a = order(R, "hold", { off = true }); Rt, i = F.ROUTE(); chk("and on again", a.ok == true and Rt[i].kind ~= "hold", say(a))
  a = order(R, "goto", { x = 31000, z = -20100 }); chk("goto a place near a runway", a.ok == true and F.PLAN.dest:find("^EAST") ~= nil and F.M.lat == "LNAV", say(a) .. " " .. F.PLAN.dest)
  a = order(R, "route", { apt = "FAR", wps = { { x = 5000, z = -15000, y = 170, n = "A1" }, { x = -3000, z = -20000 } } }); chk("route in flight", a.ok == true and F.PLAN.dest == "FAR/36" and #F.PLAN.wps == 2, say(a) .. " " .. #F.PLAN.wps)
  a = order(R, "land", {}); chk("land: the nearest", a.ok == true and #F.PLAN.wps == 0, say(a) .. " " .. F.PLAN.dest)
  a = order(R, "takeoff", {}); chk("takeoff in the air: refused", a.ok == false, say(a))
  F.cmd("ap off"); F.cmd("man on"); wait(1); if not F.M.ap or F.M.lat == "MAN" then a = order(R, "goto", { apt = "FAR" }); chk("flown by hand: refused", a.ok == false, say(a)) end
  F.cmd("reroute 1"); F.cmd("auto"); T.tap("REMOTE ALLOWED"); chk("one tap takes it back", not lk.C.rem); a = order(R, "hold", {}); chk("refused again", a.ok == false, say(a))
  -- airports
  local n = 0; for _ in pairs(F.AIRPORTS) do n = n + 1 end
  send(R, "apt", { list = { { n = "WEST", x1 = -30000, z1 = 0, x2 = -32500, z2 = 0, y = 70 }, { n = "HOME", x1 = 0, z1 = 0, x2 = 0, z2 = -2500, y = 63 }, { n = "HOME", x1 = 90000, z1 = 0, x2 = 90000, z2 = -2000, y = 90 }, { n = 5, x1 = 0 }, "x", { n = "BAD", x1 = 1, z1 = 1, x2 = 3, z2 = 3, y = 60 } } }); wait(1)
  local m0 = 0; for _ in pairs(F.AIRPORTS) do m0 = m0 + 1 end; chk("offers: only shown, nothing taken over", #lk.O == 2 and m0 == n, #lk.O)
  T.tap("AIRPORTS 2"); if os.getenv("SHOTS") then T.shot("LINK, airports") end; T.tap("ADD"); chk("a tap saves it, both ways", F.AIRPORTS["WEST/27"] and F.AIRPORTS["WEST/09"], T.toast()); T.tap("ADD"); local ok2 = false; for id, r in pairs(F.AIRPORTS) do if r.apt == "HOME2" then ok2 = true end end; chk("a name in use gets a number", ok2 and F.AIRPORTS["HOME/36"].x == 0, T.toast())
  hear(R); T.tap("SHARE MINE"); local k = 0; for _, q in ipairs(hear(R)) do if q[1] == "apt" then k = k + #q[2].list end end; chk("share mine", k == 5, k)
  local o0 = #lk.O; send(R, "apt", { list = { { n = "HOME", x1 = 45, z1 = 0, x2 = 45, z2 = -2500, y = 63 }, { n = "HOME", x1 = 48, z1 = -10, x2 = 48, z2 = -2490, y = 63 }, { n = "HOME", x1 = 3, z1 = 5, x2 = 3, z2 = -2490, y = 63 } } }); wait(1); chk("one beside mine is offered, the same one measured again is not", #lk.O == o0 + 1, #lk.O .. " after " .. o0)
  T.tap("ADD"); chk("the one beside it joins the airport", F.AIRPORTS["HOME/36L"] and F.AIRPORTS["HOME/36L"].x == 0 and F.AIRPORTS["HOME/36R"] and F.AIRPORTS["HOME/36R"].x == 45, T.toast()); F.api.FR.rwyDel("HOME/36R"); chk("taken away again", F.AIRPORTS["HOME/36"] and not F.AIRPORTS["HOME/36L"], "")
  T.tap("BACK"); T.tap("RADIO ON"); L.out = {}; wait(4); chk("off: nothing is sent", #L.out == 0)
  chk("add-on without an error", not F.api.FR.ao.err, F.api.FR.ao.err)
end)
local wake = 0
function S.every(F_, SIM_, P, el) F, SIM = F_, SIM_; F.FUEL.hydOk = true; F.FUEL.probed = true
  if coroutine.status(run) == "suspended" and el >= wake then local ok, w = coroutine.resume(run); if not ok then T.chk("test itself", false, w); S.duration = el end; wake = el + (tonumber(w) or 0) end
  if coroutine.status(run) == "dead" then S.duration = math.min(S.duration, el) end end
function S.report(F, SIM) return T.report(F, SIM) end
return S
