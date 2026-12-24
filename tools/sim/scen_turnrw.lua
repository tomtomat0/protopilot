-- TURN ROUND on a runway: ends on its middle line, in the other direction, standing
local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot = T.tap, T.chk, T.shot
local S = { t0 = 1000, duration = 300, events = {} }; local X0, L = tonumber(os.getenv("X0") or 4), os.getenv("LEFT")
function S.init(SIM) SIM.y = 68.86; SIM.psi = 3; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = X0, -1300 end
S.events[1] = { t = 0.5, fn = function(F) F.cmd("rwy ends HOME 0 0 0 -2000 63"); T.mc().setEasy(true); tap("MORE"); tap("TAXI"); tap("ROLL"); tap("TAP AGAIN") end }
S.events[2] = { t = 4, fn = function(F) if L then T.click(4, 8) end end }
S.events[3] = { t = 5, fn = function(F) tap("TURN ROUND"); chk("on a runway", F.api.FR.drv.line) end }
S.events[4] = { t = 80, fn = function() shot("lining up") end }
function S.every(F, SIM, P, el) if F then F.FUEL.hydOk = true; S.mx = math.max(S.mx or 0, math.abs(SIM.x)); if el > 20 and F.M.phase == "PARKED" and not S.p then S.p = el; S.duration = el + 1
  chk("lined up", math.abs((F.S.hdg - 180 + 180) % 360 - 180) < 5 and math.abs(SIM.x) < 5, ("hdg %.1f, %.1f m beside, z %.0f, after %.0f s, went %.0f m aside"):format(F.S.hdg, SIM.x, SIM.z, el, S.mx)) end end end
function S.report(F, SIM) chk("stopped", S.p, S.p); chk("main wheels helped, at walking pace", (SIM.mN or 0) >= 4 and (SIM.mTop or 99) < 9, ("%d commands, up to %.1f m/s"):format(SIM.mN or 0, SIM.mTop or -1)); chk("main wheels straight again", (SIM.steerM or 0) == 0, SIM.steerM); return T.report(F, SIM) end
return S
