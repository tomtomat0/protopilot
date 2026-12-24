-- an engine stops in level flight at height H above the ground (CRZ = cruise altitude), speed as it comes; result: touchdown sink
-- CMD="air use SERVER;..." = commands at the start, EXTL=1 = extended limits
local S = dofile(os.getenv("SIMDIR") .. "/scen_eng.lua")
S.events[#S.events + 1] = { t = 0.5, fn = function(F) for c in (os.getenv("CMD") or ""):gmatch("[^;]+") do F.cmd(c) end; if os.getenv("EXTL") then F.api.FR.set.ext = true end; F.cmd("crz " .. os.getenv("CRZ")) end }
return S
