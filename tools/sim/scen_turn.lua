-- DRIVE > TURN ROUND: ends in the opposite direction, stops by itself; to the left after LEFT; AHEAD holds the direction
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot = T.tap, T.click, T.chk, T.shot
local S = { t0 = 1000, duration = 260, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 36; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local function d(F, h) return math.abs((F.S.hdg - h + 180) % 360 - 180) end
S.events[1] = { t = 0.5, fn = function(F) F.cmd("rwy ends HOME 900 0 900 -2000 63"); T.mc().setEasy(true); tap("MORE"); tap("TAXI"); tap("TURN ROUND"); chk("asks first", T.toast():find("ROOM AT THE SIDE"), T.toast()); tap("ROLL"); tap("TAP AGAIN") end }
S.events[2] = { t = 6, fn = function(F) tap("TURN ROUND"); shot("turning"); chk("turning", F.api.FR.drv.turn) end }
S.events[3] = { t = 95, fn = function(F) chk("round to 216", d(F, 216) < 6, F.S.hdg); chk("stands", F.M.phase == "PARKED" and F.S.V < 0.5, F.S.V); S.a = F.S.hdg; tap("ROLL"); tap("TAP AGAIN") end }
S.events[4] = { t = 100, fn = function(F) click(4, 8); S.a = F.S.hdg end }
S.events[5] = { t = 102, fn = function(F) tap("TURN ROUND"); S.b = F.S.hdg end }
S.events[6] = { t = 106, fn = function(F) chk("goes on to the left", (F.S.hdg - S.b + 180) % 360 - 180 < -1, F.S.hdg - S.b) end }
S.events[7] = { t = 190, fn = function(F) chk("round again", d(F, S.b + 180) < 6, F.S.hdg - S.b); chk("stands again", F.S.V < 0.5); tap("ROLL"); tap("TAP AGAIN") end }
S.events[8] = { t = 194, fn = function(F) click(21, 8) end }
S.events[9] = { t = 198, fn = function(F) tap("TURN ROUND") end }
S.events[10] = { t = 202, fn = function(F) tap("AHEAD"); S.c = F.S.hdg; chk("AHEAD ends the turn", not F.api.FR.drv.turn) end }
S.events[11] = { t = 220, fn = function(F) chk("holds the direction", d(F, S.c) < 2, F.S.hdg - S.c) end }
S.events[12] = { t = 258, fn = function(F) chk("stopped by itself", F.S.V < 0.5) end }
S.every = function(F) if F then F.FUEL.hydOk = true end end
S.report = T.report
return S
