-- the page of an airport with several runways, for the manual
local T = dofile("tools/sim/lib_taps.lua"); local S = { t0 = 1000, duration = 6, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63")
  for _, x in ipairs({ 8000, 8200, 8400 }) do F.cmd(("rwy ends CITY %d -8000 %d -11000 63"):format(x, x)) end; F.cmd("rwy ends CITY 6800 -9400 9400 -9400 63") end }
S.events[2] = { t = 4, fn = function(F) T.mc().ezReset(); T.tap("AIRPORTS"); T.click(23, 5); if not T.has("4 runways") then T.mc().ezReset(); T.tap("AIRPORTS"); T.click(23, 8) end; T.shot("apt") end }
function S.report(F, SIM) return T.report(F, SIM) end
return S
