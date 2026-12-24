local T = dofile("tools/sim/lib_taps.lua"); local S = { t0 = 1000, duration = 3, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("rwy ends HOME 0 0 0 -2000 63"); T.mc().setEasy(false)
 for _, h in ipairs({ { orb = 4000, crs = 0 }, { crs = 0, area = { w = 6000, l = 6000, s = 1000 } }, { crs = 10, turn = "R", legT = 60 } }) do T.mc().key("FPLN"); if T.has("ERASE") then T.mc().key("L6"); T.mc().key("L5") end; F.PLAN.dest = nil; F.PLAN.wps = { { name = "PT1", x = 6000, z = -14000, id = 1, hold = h } }; F.PLAN.nid = 2; F.api.savePlan(); T.mc().key("FPLN"); for k = 1, 5 do T.mc().dump(); T.mc().key("L" .. k); if T.has("LAT REV") then break end end; T.shot("latrev"); T.mc().key("L4"); T.shot("pro"); T.mc().type("2500"); T.mc().key("R3"); T.shot("pro2") end end }
function S.every() end
function S.report(F, SIM) return T.report(F, SIM) end
return S
