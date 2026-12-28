-- taxi by hand from the Easy screen: TAXI > BY HAND, thrust with - and +, STOP + PARK
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot = T.tap, T.click, T.chk, T.shot; local W = dofile("tools/sim/walklib.lua")
local S = { t0 = 1000, duration = 160, events = {} }; local st, v = 0, 0
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M = F.M; T.mc().dump()
  if st == 0 and el > 3 then st = 1; tap("MORE"); tap("TAXI"); shot("taxi"); W.look(T.mc(), "taxi"); print("TWok", F.api.TWok()); if not F.api.TWok() then tap("MANUAL"); chk("says a typewriter is needed", T.toast():find("TYPEWRITER"), T.toast()); st = 9; return end
    tap("MANUAL"); chk("by hand", F.api.FR.mn and M.phase == "PARKED", M.phase .. " " .. T.toast()); shot("hand"); W.look(T.mc(), "hand"); for _ = 1, 4 do click(24, 10) end; chk("thrust 27 %", math.abs(M.thrMan - 4 / 15) < 0.01, M.thrMan) end
  if st == 1 then v = math.max(v, F.S.V); if v > 8 or el > 60 then st = 2; shot("rolling"); chk("it rolls", v > 1 and M.phase == "MANUAL", v); tap("FLY"); chk("page stays on FLY", T.has("hold: brakes")); tap("STOP"); chk("parked", M.phase == "PARKED" and M.thrMan == 0, M.phase) end end
  if st == 2 and el > 150 then st = 3; chk("stands", F.S.V < 0.5, F.S.V); shot("after") end
end
function S.report(F, SIM) chk("finished", st == 3 or st == 9, st); chk("readable", #W.warn == 0, table.concat(W.warn, "|"):sub(1, 300)); return T.report(F, SIM) end
return S
