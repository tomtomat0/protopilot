dofile("tools/sim/lib_air.lua")
-- how long a trip takes: DIST m from the start, cruise height CRZ, top speed VMO; from brake release to touchdown. CRZ=fast: what Protopilot suggests
local S = { t0 = 1000, duration = tonumber(os.getenv("DUR") or 2400), events = {} }
local D = tonumber(os.getenv("DIST") or 20000); local LEN = 1600
local c = math.rad(36); local dx, dz = math.sin(c), -math.cos(c)
function S.init(SIM) SIM.y = 68.86; SIM.psi = 36; SIM.th = 0.5; SIM.onGround = true; SIM.x = 0; SIM.z = 0 end
S.events[1] = { t = 0.1, fn = function(F)
  F.FUEL.hydOk = true
  local function R(n, a) F.cmd(("rwy ends %s %d %d %d %d 63"):format(n, math.floor(dx * a), math.floor(dz * a), math.floor(dx * (a + LEN)), math.floor(dz * (a + LEN)))) end
  R("SIM", 0); R("FAR", D); F.cmd("land flat"); if os.getenv("CURVE") then F.cmd("air use SERVER") end
  if os.getenv("VMO") then F.cmd("vmo " .. os.getenv("VMO")) end
  F.cmd("dest FAR/04"); local h = os.getenv("CRZ") or "150"
  S.crz = h; if h ~= "fast" then F.cmd("crz " .. h) end
end }
S.events[2] = { t = 2, fn = function(F)
  if S.crz == "fast" then local r = F.api.FR.fastCrz(); print("SUGGESTED " .. (r and ("y %d v %.0f v0 %.0f dt %s vmo %s"):format(r.y, r.v, r.v0, tostring(r.dt and math.floor(r.dt)), tostring(r.vmo)) or "nothing")); F.cmd("crz fast"); print("SUGG " .. tostring(F.M.msg)); S.crz = "fast " .. tostring(F.PLAN.crz) end
  F.cmd("auto") end }
local t0, t1, vm = nil, nil, 0
function S.every(F, SIM, P, el)
  if F.M.phase == "TAKEOFF" and not t0 then t0 = el end
  vm = math.max(vm, SIM.V)
  if F.M.phase == "AIR" then S.lift = S.lift or el; S.ymax = math.max(S.ymax or 0, SIM.y) end
  if F.M.phase == "ROLLOUT" and S.lift and el > S.lift + 20 and not t1 then t1 = el; S.duration = el + 3 end
end
function S.report(F, SIM) return ("TRIP dist %d crz %s vmo %s: %s s, vmax %.0f, ymax %.0f, sink %.1f"):format(D, S.crz, tostring(F.CFG and F.CFG.Vmo), t1 and math.floor(t1 - t0) or "-", vm, S.ymax or 0, SIM.maxVsTd) end
return S
