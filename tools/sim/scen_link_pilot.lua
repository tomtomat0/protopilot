-- Whoever sits at the controls wins: a second station (real radio module) plays the other aircraft. CASE=alt (a height chosen by hand while avoiding), exit (leaves the circle by hand:
-- goes in, and goes round in time because the runway is still taken), ignore (a tap on the parked one: lands), rto (somebody rolls onto the runway while this one begins its takeoff)
-- quiet (rules off: nothing is changed), hand (flown by hand: nothing is changed)
local L = dofile((os.getenv("SIMDIR") or "tools/sim") .. "/link_stubs.lua"); local T = dofile("tools/sim/lib_taps.lua"); local C = os.getenv("CASE") or "alt"
local mc0 = T.mc; T.mc = function() local m = mc0(); if not T.ez then T.ez = true; m.setEasy(true); m.dump() end return m end
local S = { t0 = 1000, duration = 900, events = {} }; local air = C ~= "rto"
function S.init(SIM) SIM.disk = SIM.disk; local f = fs.open("/link.txt", "w"); f.write(textutils.serialize({ on = true, code = "TESTGROUP", name = "ME", rem = false, rules = C ~= "quiet" })); f.close()
  if air then SIM.x, SIM.z, SIM.y, SIM.psi, SIM.th, SIM.onGround, SIM.vx, SIM.vz, SIM.vy = 0, 24000, 150, 0, 3, false, 0, -95, 0 else SIM.x, SIM.z, SIM.psi, SIM.y, SIM.th, SIM.onGround = 0, -20, 0, 68.86, 0.5, true end end
local radio = assert(loadfile((os.getenv("PPDIR") or "src") .. "/pp_radio.lua", "bt", _ENV))(); local out = {}
local fm = { isWireless = function() return true end, open = function() end, close = function() end, isOpen = function() return true end, transmit = function(c, r, p) out[#out + 1] = p end }
local R = radio.new{ modem = fm, code = "TESTGROUP", name = "OTHER", id = 0, kind = "plane" }      -- (the lower number: this aircraft has to give way)
local other, nextS, log, seen, F, SIM = nil, 0, {}, nil, nil, nil
local function wait(s) coroutine.yield(s) end
local function crossing() local x0, t0 = SIM.x - 30 * 100, nil; local z = SIM.z - 30 * F.S.gs; local y = 150; return function(t) t0 = t0 or t; return { x = x0 + (t - t0) * 100, y = y, z = z, vx = 100, vy = 0, vz = 0, hdg = 90, ph = "AIR", ap = true, ty = y, sp = 20, ln = 60 } end end
local function parked(z) return function() return { x = 0, y = 68, z = z, vx = 0, vy = 0, vz = 0, hdg = 0, ph = "PARKED", gnd = true, on = true, sp = 20, ln = 60 } end end
local run = coroutine.create(function()
  F.cmd("land flat"); F.cmd("rwy ends HOME 0 0 0 -2000 63"); F.cmd("rwy ends FAR 0 -40000 0 -42000 63")
  local lk = F.api.FR.ao.mods.link
  if air then F.cmd("dest " .. ((C == "exit" or C == "ignore") and "HOME/36" or "FAR/36")); F.cmd("crz 150"); F.cmd("reroute 1"); F.cmd("auto"); wait(10) end
  if C == "alt" or C == "quiet" or C == "hand" then
    if C == "hand" then F.cmd("man on"); wait(1) end
    local v0, l0 = F.M.vert, F.M.lat; other = crossing(); wait(6)
    if C == "alt" then T.chk("gives way", lk.Q.res ~= nil and F.M.vert == "ALT" and F.M.altSel > 180, F.M.msg); F.cmd("ap alt 160"); wait(8); T.chk("the height chosen on board stays", F.M.vert == "ALT" and F.M.altSel == 160 and lk.Q.res == nil, F.M.altSel); wait(18); T.chk("still", F.M.altSel == 160, F.M.altSel)
    else local same = lk.Q.res == nil; for _ = 1, 24 do wait(1); if lk.Q.res or F.M.vert ~= v0 or F.M.lat ~= l0 then same = false end end; T.chk("nothing is changed", same, F.M.vert .. " " .. F.M.lat); T.chk("but it is shown", lk.T[0] ~= nil) end
  elseif C == "exit" or C == "ignore" then
    other = parked(-500); while not lk.Q.hs and not F.S.onGround do wait(1) end; T.chk("circles, says why", lk.Q.hs and tostring(F.M.msg):find("STANDS ON THE RUNWAY") ~= nil, F.M.msg)
    while not F.M.hold do wait(1) end; wait(5)
    if C == "exit" then F.cmd("hold exit"); wait(3); T.chk("not told to circle again", F.M.holdExit == true and not lk.Q.hs)
      local low = 1e9; while F.M.phase ~= "APPROACH" do wait(1) end; T.chk("goes in", true); while F.M.phase == "APPROACH" do low = math.min(low, F.S.ra); wait(0.2) end
      T.chk("goes round in time", F.M.phase == "AIR" and tostring(F.M.msg):find("GOING AROUND") ~= nil and low > 30, ("%s, lowest %.0f m, %s"):format(F.M.phase, low, F.M.msg))
    else T.tap("MORE"); T.tap("ADD-ONS"); T.tap("RADIO LINK"); local y; for i, l in ipairs(T.mc().dump()) do if l:find("OTHER") then y = i end end; T.click(5, y); T.chk("asks first", lk.T[0].ign == nil, T.toast()); T.click(5, y); T.chk("ignored", lk.T[0].ign ~= nil, T.toast())
      while not F.S.onGround do wait(1) end; T.chk("lands", F.M.phase == "ROLLOUT" or F.M.phase == "FLARE", F.M.phase) end
  elseif C == "rto" then
    F.cmd("dest FAR/36"); F.cmd("crz 150"); wait(10); F.cmd("auto"); T.chk("takes off", F.M.phase == "TAKEOFF"); while F.S.V < 25 do wait(0.2) end; other = parked(-900); nextS = 0; local v = 0; for _ = 1, 100 do v = math.max(v, F.S.V); wait(0.2) end
    T.chk("stops in time", F.M.phase ~= "TAKEOFF" and F.S.onGround and SIM.z > -860, ("%s, up to %.0f m/s, stands at %.0f"):format(tostring(F.M.msg), v, -SIM.z)) end
  T.chk("add-on without an error", not F.api.FR.ao.err, F.api.FR.ao.err)
end)
local wake = 0.2
function S.every(F_, SIM_, P, el) F, SIM = F_, SIM_; F.FUEL.hydOk = true
  if tostring(F.M.msg) ~= seen then seen = tostring(F.M.msg); log[#log + 1] = ("%4.0f %s"):format(el, seen) end
  if other and el >= nextS then nextS = el + 1; out = {}; R:send("pos", other(el)); for _, p in ipairs(out) do SIM.event("modem_message", "top", 7447, 7447, p, 900) end end
  if coroutine.status(run) == "suspended" and el >= wake then local ok, w = coroutine.resume(run); if not ok then T.chk("test itself", false, w); S.duration = el end; wake = el + (tonumber(w) or 0) end
  if coroutine.status(run) == "dead" then S.duration = math.min(S.duration, el) end end
function S.report(F, SIM) if coroutine.status(run) ~= "dead" then T.chk("came to its end", false) end; local r = T.report(F, SIM); return (r:find("FAIL") and table.concat(log, "\n") .. "\n" or "") .. C .. "\n" .. r end
return S
