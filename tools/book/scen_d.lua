-- pictures for the manual: the search bar of a long list. SHOTDIR=dir MEMFS=1
local T = dofile("tools/sim/lib_taps.lua"); local shot = T.shot
local S = { t0 = 1000, duration = 50, events = {} }; local done
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.x, SIM.z = 0, 0; SIM.onGround = true end
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; F.FUEL.total = 96000; F.FUEL.burner = 4000; F.FUEL.e = { 16000, 16000 }; F.FUEL.tanks = { 1 }; F.FUEL.scanned = 1
  if done or el < 40 then return end; done = true; local MC = T.mc(); MC.setEasy(true); F.cmd("rwy ends HOME 0 600 0 -2400 63")
  for i, q in ipairs({ { "LAKE", 5, -14 }, { "MILL", -9, -7 }, { "FAR", 16, -20 }, { "HARBOR", -12, 9 }, { "TOWER", 21, 4 }, { "ISLAND", -24, -12 }, { "DESERT", 8, 27 }, { "PORT", -19, 25 }, { "CASTLE", 30, -18 }, { "CANYON", -31, 14 }, { "NORTH", 3, -38 }, { "SOUTH", -6, 41 } }) do
    F.cmd(("rwy ends %s %d %d %d %d 63"):format(q[1], q[2] * 1000, q[3] * 1000, q[2] * 1000, q[3] * 1000 - 2400)) end
  MC.ezReset(); shot("list"); MC.touch(5, 4); MC.dump(); shot("keys"); MC.touch(34, 4); MC.dump(); shot("c"); MC.touch(28, 4); MC.dump(); shot("ca"); MC.touch(5, 8); MC.dump(); shot("chosen"); print(F.PLAN.dest)
end
function S.report(F, SIM) return T.report(F, SIM) end
return S
