-- the owner's plane as an unknown aircraft: scen_prof, but standing on its wheels at the start
local S = dofile(os.getenv("SIMDIR") .. "/scen_prof.lua"); local i0 = S.init
function S.init(SIM, P) i0(SIM, P); SIM.y = 68.86; SIM.vx, SIM.vy, SIM.vz = 0, 0, 0; SIM.th = 0.3 end
return S
