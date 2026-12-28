-- VTOLs in the plane simulator: SPEC.vt (a file for the hover part) is flown by the physics of suite/hover/sim.lua. What the flight computer sees and moves stays as the harness has it.
local G = ...; local SPEC, SIM, P = G.SPEC, G.SIM, G.P
local dir = (os.getenv("SIMDIR") or "tools/sim") .. "/../../suite/hover/"; local a0 = arg; arg = { [0] = dir .. "x.lua" }; local Sim = dofile(dir .. "sim.lua"); arg = a0
local deg, rad, atan2 = math.deg, math.rad, math.atan2
Sim.press0 = Sim.press
local W = Sim.new(SPEC.vt, { ground = 63, seed = 3, udr = tonumber(os.getenv("UDR") or 0.6), hdg = 0, gust = tonumber(os.getenv("GUST")), ud = tonumber(os.getenv("UD")) }); SIM.W = W
for i, e in ipairs(W.A) do if e.id:find("^push") then e.eng = tonumber(e.id:match("%d+")) end end
for n, m in pairs(W.per) do if type(n) == "string" and not n:find("^%-?%d+,") then G.named[n] = m end end
sublevel.getAngularVelocity = function() local o = W.ow or { 0, 0, 0 }; return { x = o[1], y = o[2], z = o[3] } end
local function q4(psi, th, ph)      -- heading, nose up, right side down (degrees) -> attitude of a body with its nose to the west (-x), right side to the north (-z)
  local function mul(a, b) return { a[1] * b[1] - a[2] * b[2] - a[3] * b[3] - a[4] * b[4], a[1] * b[2] + a[2] * b[1] + a[3] * b[4] - a[4] * b[3], a[1] * b[3] - a[2] * b[4] + a[3] * b[1] + a[4] * b[2], a[1] * b[4] + a[2] * b[3] - a[3] * b[2] + a[4] * b[1] } end
  local function ax(x, y, z, a) local s = math.sin(rad(a) / 2); return { math.cos(rad(a) / 2), x * s, y * s, z * s } end
  return mul(mul(ax(0, 1, 0, 270 - psi), ax(0, 0, -1, th)), ax(-1, 0, 0, ph)) end
local last
local function take()      -- a scenario has put the aircraft somewhere else: the physics follows
  if last and SIM.x == last.x and SIM.y == last.y and SIM.z == last.z and SIM.vx == last.vx and SIM.vz == last.vz and SIM.psi == last.psi then return end
  W.x, W.y, W.z, W.v = SIM.x, SIM.y + (SIM.onGround and 0.02 or 0), SIM.z, { SIM.vx, SIM.vy, SIM.vz }; W.w = { 0, 0, 0 }; W.q = q4(SIM.psi, SIM.th, SIM.ph); Sim.frame(W) end
local half, seen = false, 0
return function(dt)
  half = not half; if half then return end
  take(); W.o.terrain = SIM.groundH and function(x, z) return 63 + SIM.groundH(x, z) end or nil
  if (P.windX or 0) ~= 0 or (P.windZ or 0) ~= 0 then W.o.wind = { P.windX or 0, P.windZ or 0 } end
  for _, e in ipairs(W.A) do if e.eng then e.cmd = SIM.engLv(e.eng) / 15 end end
  -- the flaps: as they stand, with the lag of their bearings
  local c = SPEC.deflect(); local k = 1 - math.exp(-0.05 / 0.25); SIM.el, SIM.ail, SIM.rudd = SIM.el + (c.pitch - SIM.el) * k, SIM.ail + (c.roll - SIM.ail) * k, (SIM.rudd or 0) + (c.yaw - (SIM.rudd or 0)) * k
  local L = {}; local function put(p, d, f) L[#L + 1] = { { p.f, -p.r, p.u }, d, f } end
  for _, p in ipairs(SPEC.flaps.pitch) do put(p, { 0, 0, 1 }, -SPEC.flaps.pitch.F * SIM.el) end      -- (nose up: the tail is pushed down)
  for _, p in ipairs(SPEC.flaps.roll) do put(p, { 0, 0, 1 }, SPEC.flaps.roll.F * SIM.ail * (p.r > 0 and -1 or 1)) end
  for _, p in ipairs(SPEC.flaps.yaw) do put(p, { 0, 1, 0 }, SPEC.flaps.yaw.F * SIM.rudd) end      -- (nose right: the tail goes left)
  if SPEC.flaps.tail then local f = W.v[1] * W.F[1] + W.v[2] * W.F[2] + W.v[3] * W.F[3]; local u = W.v[1] * W.U[1] + W.v[2] * W.U[2] + W.v[3] * W.U[3]; local t = SPEC.flaps.tail      -- the tailplane: B sin(angle), set at `inc` degrees
    if f > 3 then put(t, { 0, 0, 1 }, t.B * (-u / f + rad(t.inc))) end
    local l = W.v[1] * W.L[1] + W.v[2] * W.L[2] + W.v[3] * W.L[3]; if f > 3 then put({ f = t.f, r = 0, u = 1 }, { 0, 1, 0 }, -t.B * 0.7 * l / f) end end
  W.flaps = L; W.steer = SIM.steer * rad(30); W.brake = 0.02 + 0.35 * math.max(0, math.min(1, SIM.brake or 0))
  Sim.physics(W)
  local F, l, U = W.F, W.L, W.U
  SIM.x, SIM.y, SIM.z, SIM.vx, SIM.vy, SIM.vz = W.x, W.y, W.z, W.v[1], W.v[2], W.v[3]
  SIM.psi, SIM.th, SIM.ph = deg(atan2(F[1], -F[3])) % 360, deg(math.asin(math.max(-1, math.min(1, F[2])))), deg(atan2(l[2], U[2]))
  SIM.V = math.sqrt(W.v[1] ^ 2 + W.v[2] ^ 2 + W.v[3] ^ 2); SIM.press = W.p; SIM.alpha = SIM.V > 1 and SIM.th - deg(math.asin(math.max(-1, math.min(1, W.v[2] / SIM.V)))) or 0
  SIM.onGround = W.touch; SIM.minClr = math.min(SIM.minClr or 1e9, SIM.y - P.gearY - (SIM.groundH and SIM.groundH(SIM.x, SIM.z) or 0))
  if (W.tds or 0) > seen then seen = W.tds; SIM.maxVsTd = math.max(SIM.maxVsTd, W.td.v); SIM.events[#SIM.events + 1] = ("t=%.1f TOUCHDOWN vs=%.2f pitch=%.1f roll=%.1f V=%.1f at %.0f %.0f"):format(SIM.t, -W.td.v, SIM.th, SIM.ph, W.td.h, W.x, W.z) end
  if W.crash and not SIM.crashed and not SIM.inSetup then SIM.crashed = true; SIM.events[#SIM.events + 1] = ("t=%.1f CRASH %s V=%.1f vs=%.1f pitch=%.1f roll=%.1f"):format(SIM.t, W.crash, SIM.V, SIM.vy, SIM.th, SIM.ph) end
  last = { x = SIM.x, y = SIM.y, z = SIM.z, vx = SIM.vx, vz = SIM.vz, psi = SIM.psi }
end
