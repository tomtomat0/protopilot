-- does the start screen warn when the fuel on board does not reach the destination?
local S = { t0 = 1000, duration = 6, events = {} }
local MC, out = nil, {}
function S.init(SIM) SIM.y = 68.86; SIM.psi = 36; SIM.th = 0.5; SIM.onGround = true; SIM.x = 0; SIM.z = 0 end
local function shot(F, tag) if not MC then MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS) end; MC.setEasy(true); out[#out + 1] = "-- " .. tag .. "\n" .. table.concat(MC.dump(), "\n") end
S.events[1] = { t = 0.2, fn = function(F) F.FUEL.hydOk = true; F.cmd("rwy add FAR/36 0 -60000 0 63"); F.cmd("dest FAR/36"); F.FUEL.tanks = {}; F.FUEL.fuelN = 1; F.FUEL.e[1] = 5000; F.FUEL.e[2] = 5000; F.api.LEARN.burn = 20; shot(F, "UNASKED"); F.api.FR.set.tank = true end }
S.events[2] = { t = 2, fn = function(F) shot(F, "LITTLE") end }
S.events[3] = { t = 3, fn = function(F) F.FUEL.e[1] = 90000; shot(F, "PLENTY") end }
function S.report() local t = table.concat(out, "\n"); local a, b = t:match("LITTLE(.-)%-%- PLENTY(.*)"); local u = t:match("UNASKED(.-)%-%- LITTLE")
  local ok = u and not u:find("Fuel for", 1, true) and a and a:find("Fuel for", 1, true) and not b:find("Fuel for", 1, true); return (ok and "PASS FUELSCR" or "FAIL FUELSCR") .. "\n" .. t end
return S
