-- to an airport whose runway gets neighbours 60 m beside it while the plane is on its way: the name changes, the runway and the landing do not
local T = dofile("tools/sim/lib_taps.lua"); local S = { t0 = 1000, duration = 900, events = {} }; local X, r0, seen = tonumber(os.getenv("PX") or 3000), nil, nil
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd(("rwy ends CITY %d -12000 %d -15000 63"):format(X, X)); F.cmd("dest CITY/36"); r0 = F.AIRPORTS["CITY/36"] end }
S.events[2] = { t = 3, fn = function(F) F.cmd("auto") end }
S.events[3] = { t = 60, fn = function(F) F.cmd(("rwy ends CITY %d -12000 %d -15000 63"):format(X + 60, X + 60)); T.chk("36L in flight", F.PLAN.dest == "CITY/36L", F.PLAN.dest) end }
S.events[4] = { t = 75, fn = function(F) F.cmd(("rwy ends CITY %d -12000 %d -15000 63"):format(X - 60, X - 60)); T.chk("36C in flight", F.PLAN.dest == "CITY/36C" and F.AIRPORTS["CITY/36C"] == r0, F.PLAN.dest) end }
function S.every(F, SIM, P, el)
  if F.M.phase == "ROLLOUT" and not seen then seen = el; T.chk("touches down on its runway", math.abs(SIM.x - X) < 6, ("%.1f m beside the middle"):format(SIM.x - X)); F.cmd(("rwy ends CITY %d -12000 %d -15000 63"):format(X + 200, X + 200)); T.chk("no new one while it lands there", tostring(F.M.msg):find("LANDING THERE NOW") ~= nil, F.M.msg) end
  if seen and F.M.phase == "PARKED" and S.duration == 900 then S.duration = el + 1; T.chk("knows where it stands", (F.api.rwyUnder(40, 400) or ""):find("CITY/..C") ~= nil, F.api.rwyUnder(40, 400)); T.chk("stays on it", math.abs(SIM.x - X) < 10, SIM.x - X) end
end
function S.report(F, SIM) T.chk("landed and parked", F.M.phase == "PARKED", F.M.phase); return T.report(F, SIM) end
return S
