-- A stranger with a modem tries to take the plane over. He hears everything on the channel, but does not have the group code: orders with another code, made-up signatures, a recorded
-- order played again (at once, later, changed). Then the same order from the real tower, so that the test proves something. REM=0: orders are not allowed on board: the tower is refused too
local L = dofile((os.getenv("SIMDIR") or "tools/sim") .. "/link_stubs.lua"); local T = dofile("tools/sim/lib_taps.lua"); local REM = os.getenv("REM") ~= "0"
local S = { t0 = 1000, duration = 400, events = {} }
function S.init(SIM) local f = fs.open("/link.txt", "w"); f.write(textutils.serialize({ on = true, code = "K7QXM2PWRT4B", name = "ME", rem = REM, rules = true })); f.close()
  SIM.x, SIM.z, SIM.y, SIM.psi, SIM.th, SIM.onGround, SIM.vx, SIM.vz, SIM.vy = 0, 24000, 150, 0, 3, false, 0, -95, 0 end
local radio = assert(loadfile((os.getenv("PPDIR") or "src") .. "/pp_radio.lua", "bt", _ENV))(); local out = {}
local fm = { isWireless = function() return true end, open = function() end, close = function() end, isOpen = function() return true end, transmit = function(c, r, p) out[#out + 1] = p end }
local function station(code) return radio.new{ modem = fm, code = code, name = "TOWER", id = 50, kind = "tower" } end
local tower, F, SIM = station("K7QXM2PWRT4B"), nil, nil; local calls = {}
local function wait(s) coroutine.yield(s) end
local function play(p) local q = {}; for k, v in pairs(p) do q[k] = v end; SIM.event("modem_message", "top", 7447, 7447, q, 50) end
local function packet(R, ty, d) out = {}; assert(R:send(ty, d)); return out[1] end
local function state() return ("%s %s %s %s %s"):format(F.M.phase, tostring(F.M.lat), tostring(F.M.vert), tostring(F.PLAN and F.PLAN.dest or F.M.dest), tostring(F.M.hold ~= nil)) end
local run = coroutine.create(function()
  F.cmd("land flat"); F.cmd("rwy ends HOME 0 0 0 -2000 63"); F.cmd("rwy ends FAR 0 -40000 0 -42000 63"); F.cmd("dest FAR/36"); F.cmd("crz 150"); F.cmd("reroute 1"); F.cmd("auto"); wait(10)
  local lk = F.api.FR.ao.mods.link; local real, n = F.cmd, 0; F.cmd = function(l) n = n + 1; calls[#calls + 1] = l; return real(l) end
  local was = state(); local function none(what) wait(2); T.chk(what, n == 0 and state() == was, state() .. " after " .. table.concat(calls, ", ")) end
  local id = 1; local O = { { "goto", { apt = "HOME" } }, { "hold" }, { "land" }, { "stop" }, { "abort" }, { "route", { apt = "HOME", wps = { { x = 9000, z = 9000 } } } } }
  for _, c in ipairs({ "TESTGROUP", "K7QXM2PWRT4C", "K7QXM2PW" }) do for i, o in ipairs(O) do play(packet(station(c), "cmd", { to = id, ["do"] = o[1], a = o[2], ref = i })) end; none("orders with another code: nothing (" .. c .. ")") end
  local g = tower.g; for i, o in ipairs(O) do local p = packet(station("STRANGER1"), "cmd", { to = id, ["do"] = o[1], a = o[2], ref = i }); p.g = g; play(p); p.n = p.n:sub(1, 26) .. "ab"; p.m = ("0"):rep(32); play(p); p.n = p.n:sub(1, 26) .. "ac"; p.b = '{"i":50,"t":"cmd","d":{"to":1,"do":"hold"}}'; play(p) end
  none("the right group, but no valid signature: nothing")
  local rec = packet(tower, "cmd", { to = id, ["do"] = "hold", ref = 77 }); play(rec); wait(2)
  if not REM then T.chk("not allowed on board: the tower is refused too", n == 0 and state() == was, state()); return end
  T.chk("the real tower is obeyed", n > 0, state()); F.cmd("hold exit"); F.cmd("dir FAR/36"); F.cmd("auto"); wait(5); n, calls, was = 0, {}, state()
  play(rec); none("its order played again: nothing"); local ch = {}; for k, v in pairs(rec) do ch[k] = v end
  ch.n = rec.n:sub(1, 27) .. (rec.n:sub(28) == "0" and "1" or "0"); play(ch); none("with another number: nothing")
  local late = {}; for k, v in pairs(rec) do late[k] = v end; local e = math.floor(os.epoch("utc")); late.n = ("%06x%06x"):format(e // 16777216 % 16777216, e % 16777216) .. rec.n:sub(13); play(late); none("with a new time: nothing")
  ch = {}; for k, v in pairs(rec) do ch[k] = v end; ch.b = rec.b:sub(1, -2) .. string.char((rec.b:byte(-1) + 1) % 256); play(ch); none("one letter changed: nothing")
  wait(15); play(rec); none("played again later: nothing")
  T.chk("the radio still works", lk.C.on and not F.api.FR.ao.err, F.api.FR.ao.err)
end)
local wake = 0.2
function S.every(F_, SIM_, P, el) F, SIM = F_, SIM_; F.FUEL.hydOk = true
  if coroutine.status(run) == "suspended" and el >= wake then local ok, w = coroutine.resume(run); if not ok then T.chk("test itself", false, w); S.duration = el end; wake = el + (tonumber(w) or 0) end
  if coroutine.status(run) == "dead" then S.duration = math.min(S.duration, el) end end
function S.report(F, SIM) if coroutine.status(run) ~= "dead" then T.chk("came to its end", false) end; local r = T.report(F, SIM); return (r:find("FAIL") and table.concat(calls, "\n") .. "\n" or "") .. "ATTACK\n" .. r end
return S
