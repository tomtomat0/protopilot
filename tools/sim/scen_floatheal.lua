-- a short landing once floated FS metres (a gust): is a runway of 700 m still called too short after one more normal landing?
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); local FS = tonumber(os.getenv("FS") or 426); local a, rep = nil, S.report
local function need(F) F.AIRPORTS["X/36"] = { x = 0, z = 90000, crs = 0, elev = 63, len = 700, apt = "X" }; local A = F.api.APP(F.AIRPORTS["X/36"]); F.AIRPORTS["X/36"] = nil; return A.needS, A.tooShort end
S.events[#S.events + 1] = { t = 0.6, fn = function(F) F.api.LPERF.floatS = { 230, FS }; F.api.FR.first = nil; a = { need(F) } end }
S.report = function(F, SIM) local n, t = need(F); return ("FLOATHEAL %s before %d %s, after a normal landing %d %s | %s"):format((not t) and "PASS" or "FAIL", a[1], tostring(a[2]), n, tostring(t), rep(F, SIM)) end
return S
