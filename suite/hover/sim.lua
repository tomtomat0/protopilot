-- 6-degree-of-freedom simulator for the hover core: a rigid body, engines with their real laws, air, ground, gusts, and a fake ComputerCraft around it.
-- It does not use the core's model. Everything the core believes comes from craft.txt and the (late, noisy) readings.
local Sim = {}
local floor, max, min, sqrt, abs, sin, cos, exp, pi = math.floor, math.max, math.min, math.sqrt, math.abs, math.sin, math.cos, math.exp, math.pi
local rad, deg, atan2 = math.rad, math.deg, math.atan2 or math.atan
local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end
local HERE = (arg and arg[0] or "sim.lua"):match("^(.*/)") or "./"
Sim.HERE = HERE
-- random numbers of our own: the same on every Lua
function Sim.rng(seed) local s = (seed * 7919 + 12345) % 2147483647; if s == 0 then s = 1 end
  local function u() s = (s * 16807) % 2147483647; return s / 2147483647 end
  for _ = 1, 5 do u() end
  return function(a, b) if not a then return u() end return a + (b - a) * u() end, function() return sqrt(-2 * math.log(max(u(), 1e-9))) * cos(2 * pi * u()) end
end
local function copy(t) if type(t) ~= "table" then return t end local o = {}; for k, v in pairs(t) do o[k] = copy(v) end return o end
Sim.copy = copy
-- air of the mod (Hermite between the points, parts-a.md)
local PTS = { { -38.366277, 1.5, -0.006 }, { 63, 1, -0.004 }, { 263, 0.44932896, -0.0017973158 }, { 280, 0.41979029, -0.0016791612 }, { 320, 0, -0.02098951454 } }
local function press(y)
  if y <= PTS[1][1] then return PTS[1][2] end; if y >= PTS[#PTS][1] then return PTS[#PTS][2] end
  for i = 1, #PTS - 1 do local a, b = PTS[i], PTS[i + 1]; if y <= b[1] then local h = b[1] - a[1]; local t = (y - a[1]) / h; local t2, t3 = t * t, t * t * t
    return (2 * t3 - 3 * t2 + 1) * a[2] + (t3 - 2 * t2 + t) * h * a[3] + (3 * t2 - 2 * t3) * b[2] + (t3 - t2) * h * b[3] end end
end
Sim.press = press
-- the air of a server with its own data pack: "height:pressure:slope,..." (suite/app gives it with air=...)
function Sim.setAir(s)
  local t = {}; for y, v, m in tostring(s or ""):gmatch("([^:,]+):([^:,]+):([^:,]+)") do t[#t + 1] = { tonumber(y), tonumber(v), tonumber(m) } end
  if #t >= 2 then PTS = t end; return #t
end
local function fv(t) if not t then return { 0, 0, 0 } end return { t.f or 0, -(t.r or 0), t.u or 0 } end      -- file (forward, right, up) -> forward, left, up
local function norm(v) local l = sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2); return { v[1] / l, v[2] / l, v[3] / l } end
local function X3(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function turn(v, k, s) local c, n, x = cos(s), sin(s), X3(k, v); local d = (k[1] * v[1] + k[2] * v[2] + k[3] * v[3]) * (1 - c); return { v[1] * c + x[1] * n + k[1] * d, v[2] * c + x[2] * n + k[2] * d, v[3] * c + x[3] * n + k[3] * d } end
local FW = { north = { 0, 0, -1 }, south = { 0, 0, 1 }, east = { 1, 0, 0 }, west = { -1, 0, 0 } }

-- W = Sim.new(craft file, options): the TRUE aircraft is the file with the errors in o applied
function Sim.new(c, o)
  o = o or {}
  local R, N = Sim.rng(o.seed or 1)
  local W = { c = c, o = o, R = R, N = N, T = 0, wall = 1000, files = {}, crash = nil, maxTilt = 0, writes = 0 }
  local mK = o.mass or 1
  W.m = c.mass * mK
  local I = c.inertia; W.J = { I.roll * mK * (o.jr or 1), I.pitch * mK * (o.jp or 1), I.yaw * mK * (o.jy or 1) }
  local dc = fv(o.com); local c0 = fv(c.comOffset); for i = 1, 3 do dc[i] = dc[i] + c0[i] end      -- the true centre of mass, in the coordinates of the positions in the file
  W.dc = dc
  local function pos(p) p = fv(p); return { p[1] - dc[1], p[2] - dc[2], p[3] - dc[3] } end
  W.A, W.sh, W.by = {}, {}, {}
  for n, s in pairs(c.shafts or {}) do W.sh[n] = { cmd = 0, f = 0, tau = (s.tau or 0.1) } end
  for i, a in ipairs(c.act) do
    local e = { a = a, i = i, id = a.id, pos = pos(a.pos), dir = norm(fv(a.dir)), max = a.max * (o.thrust and o.thrust[i] or o.thrustAll or 1), tau = max(a.tau * (o.tau or 1), 0.02), vdep = a.vdep or 0, pexp = a.pexp or 1, cmd = 0, f = 0, spin = 0, alive = true, tl = {}, vc = { 0, 0 }, sg = o.flip and o.flip[a.id] and -1 or 1 }
    for _, k in ipairs({ "tilt", "tilt2" }) do local t = a[k]; if t then e.tl[#e.tl + 1] = { ax = norm(fv(t.axis)), lo = t.from, hi = t.to, rate = t.rate, tau = t.tau or 0.1, s = 0, cmd = 0 } end end
    if a.vector then local m = o.vmap; for k = 1, 2 do e.tl[k].to = m and m[k] or X3(e.tl[k].ax, e.dir) end end      -- the side the jet swings to (vmap: not where the file thinks)
    W.A[i] = e; W.by[a.id] = e
  end
  W.B = {}; W.st = {}; local lf = c.lift
  if lf then
    for _, b in ipairs(lf.burn and (lf.burn[1] and lf.burn or { lf.burn }) or {}) do W.B[#W.B + 1] = { a = b, pos = pos(b.pos), max = b.max * (o.lift or o.thrustAll or 1), cap = b.cap or 1, gas = 0, cmd = 0 } end
    for _, s in ipairs(lf.parts or {}) do W.st[#W.st + 1] = { f = s.force, pos = pos(s.pos), pexp = s.pexp or 0 } end
    if lf.static then W.st[#W.st + 1] = { f = lf.static, pos = pos(lf.pos), pexp = lf.pexp or 1 } end
  end
  W.wing = c.wings and { A = c.wings.A * (o.wing or 1), B = c.wings.B * (o.wing or 1), pos = pos(c.wings.pos) }
  local dr = c.drag or {}
  W.D = { (dr.f or 1) * (o.drag or 1), (dr.r or 1) * (o.drag or 1), (dr.u or 1) * (o.drag or 1) }
  W.dp = dr.pos and pos(dr.pos)
  local s = c.size; W.g0 = o.ground or 64; W.gear = c.gear or s.height / 2
  W.corner = {}; for _, sx in ipairs({ -1, 1 }) do for _, sy in ipairs({ -1, 1 }) do for _, h in ipairs({ -1, 1 }) do
    W.corner[#W.corner + 1] = { sx * s.length * 0.3 - (dc[1] - c0[1]), sy * s.span * 0.3 - (dc[2] - c0[2]), (h < 0 and -W.gear or s.height - W.gear) - (dc[3] - c0[3]), top = h > 0 } end end end
  if c.feet then W.corner = {}; for i, p in ipairs(c.feet) do local q = pos(p); q.top, q.steer = p.top, p.steer; W.corner[i] = q end end      -- (its real wheels and the ends of the hull: tools/sim/vt_phys.lua)
  W.x, W.y, W.z = o.x or 0, W.g0 + W.gear + (dc[3] - c0[3]) + 0.02, o.z or 0; W.v = { 0, 0, 0 }; W.w = { 0, 0, 0 }
  local f = FW[c.forward or "north"]; local a = -(rad(o.hdg or 0) - atan2(f[1], -f[3])); W.q = { cos(a / 2), 0, sin(a / 2), 0 }
  W.wind = { 0, 0, 0 }; W.gust = { 0, 0, 0 }; W.gt = { 0, 0, 0 }
  W.hist = {}
  Sim.frame(W); Sim.env(W); Sim.record(W)
  return W
end
function Sim.frame(W)      -- body axes (forward, left, up) in the world
  local w, x, y, z = W.q[1], W.q[2], W.q[3], W.q[4]
  local function qr(a) local cx, cy, cz = y * a[3] - z * a[2], z * a[1] - x * a[3], x * a[2] - y * a[1]; return { a[1] + 2 * (w * cx + y * cz - z * cy), a[2] + 2 * (w * cy + z * cx - x * cz), a[3] + 2 * (w * cz + x * cy - y * cx) } end
  local f = FW[W.c.forward or "north"]; W.F, W.L, W.U = qr(f), qr(X3({ 0, 1, 0 }, f)), qr({ 0, 1, 0 })
  W.tilt = deg(math.acos(clamp(W.U[2], -1, 1)))
end
function Sim.ground(W, x, z) return W.o.terrain and W.o.terrain(x, z) or W.g0 end

function Sim.engines(W, dt)      -- once per tick, as the game does it
  for _, s in pairs(W.sh) do s.f = s.f + (s.cmd - s.f) * (1 - exp(-dt / s.tau)) end
  for _, e in ipairs(W.A) do
    local c = e.follow and e.follow.cmd or e.cmd * e.sg
    if e.sh then c = c * e.sh.f end
    local c1 = c
    if e.a.spool then      -- thruster: half a second from or to nothing, else at once
      if c <= 0 then e.spin = max(e.spin - dt / e.a.spool, 0); c = (e.lc or 0) * e.spin else e.lc = c; e.spin = min(e.spin + dt / e.a.spool, 1); c = c * e.spin end end
    e.f = e.f + (c - e.f) * (1 - exp(-dt / e.tau))
    if ((c1 == 0) ~= (e.c0 == 0) or c1 * (e.c0 or 0) < 0) and not e.a.spool and not e.a.surf then e.flick = max((e.flick or 0) - (W.T - (e.ft or 0)), 0) + 5; e.ft = W.T; W.flick = max(W.flick or 0, e.flick) end; e.c0 = c1      -- Create's flicker score
    for k, t in ipairs(e.tl) do local q = e.a.vector and e.vc[k] * t.hi or t.cmd; local d = (q - t.s) * (1 - exp(-dt / t.tau)); t.s = clamp(t.s + clamp(d, -t.rate * dt, t.rate * dt), t.lo, t.hi) end
  end
  for _, b in ipairs(W.B) do local d = min(b.cmd, b.cap) - b.gas; b.gas = b.gas + d / 180 * (1 + 5 / (1 + 3 * (d / (0.05 * b.cap)) ^ 2)) end
end
function Sim.dir(e, ub)      -- where an engine pushes, in body axes
  local d, a = e.dir, e.a
  if a.hinge then      -- smart propeller: turns about one axis so that it points as far up as it can, 45 degrees at most
    local h = norm(fv(a.hinge)); local x = X3(d, ub); return turn(d, h, clamp(atan2(x[1] * h[1] + x[2] * h[2] + x[3] * h[3], d[1] * ub[1] + d[2] * ub[2] + d[3] * ub[3]), -rad(a.cone or 45), rad(a.cone or 45))) end
  if a.level then local c = ub[1] * d[1] + ub[2] * d[2] + ub[3] * d[3]; local cn = rad(a.cone or 12); if c >= cos(cn) then return ub end
    local k = norm({ ub[1] - c * d[1], ub[2] - c * d[2], ub[3] - c * d[3] }); local q, m = sin(cn), cos(cn); return { d[1] * m + k[1] * q, d[2] * m + k[2] * q, d[3] * m + k[3] * q } end
  if a.vector then local t1, t2 = e.tl[1], e.tl[2]; local x, y = t1.s / 30 * 0.57735, t2.s / 30 * 0.57735; local p, q = t1.to, t2.to; return norm({ d[1] + x * p[1] + y * q[1], d[2] + x * p[2] + y * q[2], d[3] + x * p[3] + y * q[3] }) end
  for k = #e.tl, 1, -1 do d = turn(d, e.tl[k].ax, rad(e.tl[k].s)) end
  return d
end
function Sim.contact(W, out)      -- ground: springs, damping, friction at the corners of the hull; world force and body torque
  local F, L, U, v, w = W.F, W.L, W.U, W.v, W.w
  W.touch = false
  for _, k in ipairs(W.corner) do
    local px, py, pz = F[1] * k[1] + L[1] * k[2] + U[1] * k[3], F[2] * k[1] + L[2] * k[2] + U[2] * k[3], F[3] * k[1] + L[3] * k[2] + U[3] * k[3]
    local gd = Sim.ground(W, W.x + px, W.z + pz) - (W.y + py)
    if gd > 0 then
      W.touch = true
      local wx, wy, wz = w[1] * F[1] + w[2] * L[1] + w[3] * U[1], w[1] * F[2] + w[2] * L[2] + w[3] * U[2], w[1] * F[3] + w[2] * L[3] + w[3] * U[3]
      local ux, uy, uz = v[1] + wy * pz - wz * py, v[2] + wz * px - wx * pz, v[3] + wx * py - wy * px
      local vh = sqrt(v[1] ^ 2 + v[3] ^ 2)
      if W.air then W.air = nil; W.td = { v = -v[2], tilt = W.tilt, x = W.x, z = W.z, h = vh, t = W.T }; W.tds = (W.tds or 0) + 1; W.tdWorst = max(W.tdWorst or 0, -v[2]) end
      if not W.crash then
        if v[2] < -4 then W.crash = string.format("hit the ground at %.1f m/s", -v[2]) elseif W.tilt > 60 then W.crash = "turned over" elseif vh > (W.c.feet and 120 or W.c.wheels and 40 or 5) or W.c.wheels and vh > 5 and abs(v[1] * L[1] + v[3] * L[3]) > 4 then W.crash = "hit something at speed" end
        if W.crash then W.crashT = W.T * 0.05 end
      end
      local kn = W.m * 11 / 4 / 0.06; local fn = max(kn * gd - uy * W.m * 1.2, 0); local us = sqrt(ux * ux + uz * uz); local ff = -min(0.6 * fn, W.m * 6 * us) / max(us, 1e-3)
      local ax, ay, az = ff * ux, fn, ff * uz
      if W.c.wheels then      -- wheels: they roll, and grip sideways (each way by itself)
        local hf = max(sqrt(F[1] ^ 2 + F[3] ^ 2), 1e-3); local gx, gz = F[1] / hf, F[3] / hf; if k.steer and W.steer then local c, s = cos(W.steer), sin(W.steer); gx, gz = gx * c - gz * s, gx * s + gz * c end; local uf, ul = ux * gx + uz * gz, uz * gx - ux * gz
        local pf, pl = -min((W.brake or 0.02) * fn, W.m * 6 * abs(uf)) * (uf < 0 and -1 or 1), -min(0.6 * fn, W.m * 1.5 * abs(ul)) * (ul < 0 and -1 or 1); ax, az = pf * gx - pl * gz, pf * gz + pl * gx end
      out[1], out[2], out[3] = out[1] + ax, out[2] + ay, out[3] + az
      local mx, my, mz = py * az - pz * ay, pz * ax - px * az, px * ay - py * ax
      out[4] = out[4] + mx * F[1] + my * F[2] + mz * F[3]; out[5] = out[5] + mx * L[1] + my * L[2] + mz * L[3]; out[6] = out[6] + mx * U[1] + my * U[2] + mz * U[3]
    end
  end
end
-- one game tick of physics (4 sub-steps)
local O3 = { 0, 0, 0 }
function Sim.physics(W)
  local o, dt, n = W.o, 0.05, 4
  local h = dt / n
  if o.wind or o.gust then local g = o.gust or 0      -- gusts: slow wander plus turning kicks
    for i = 1, 3 do W.gust[i] = W.gust[i] + (-W.gust[i] / 1.5) * dt + g * sqrt(2 * dt / 1.5) * W.N() * (i == 2 and 0.4 or 1); W.gt[i] = W.gt[i] * (1 - dt / 0.6) + g * 0.02 * sqrt(2 * dt / 0.6) * W.N() end
    local wd = o.wind or { 0, 0 }; W.wind = { wd[1] + W.gust[1], W.gust[2], wd[2] + W.gust[3] } end
  local p = press(W.y); W.p = p
  local Q = W.dq; while Q and Q[1] and Q[1][1] <= W.T do local q = table.remove(Q, 1); q[2](q[3], q[4]) end
  Sim.engines(W, dt)
  for _ = 1, n do
    Sim.frame(W)
    local F, L, U, v, w = W.F, W.L, W.U, W.v, W.w
    local ub = { F[2], L[2], U[2] }
    local wi = W.wind; local a1, a2, a3 = v[1] - wi[1], v[2] - wi[2], v[3] - wi[3]
    local ab = { a1 * F[1] + a2 * F[2] + a3 * F[3], a1 * L[1] + a2 * L[2] + a3 * L[3], a1 * U[1] + a2 * U[2] + a3 * U[3] }      -- speed through the air, body axes
    local fx, fy, fz, tx, ty, tz = 0, 0, 0, 0, 0, 0
    local function add(ps, d, f) local a, b, c = d[1] * f, d[2] * f, d[3] * f; fx, fy, fz = fx + a, fy + b, fz + c; tx = tx + ps[2] * c - ps[3] * b; ty = ty + ps[3] * a - ps[1] * c; tz = tz + ps[1] * b - ps[2] * a end
    for _, e in ipairs(W.A) do if e.alive and e.f ~= 0 then
      local d, a, f = Sim.dir(e, ub), e.a, nil
      if a.surf then f = e.max * p * max(ab[1], 0) * e.f
      else
        local q = e.pos; local s = e.f < 0 and -1 or 1; local w = o.rotflow and w or O3      -- measured in the game (4 propellers, 850 ticks): turning does not change the thrust, moving does
        local vn = ((ab[1] + w[2] * q[3] - w[3] * q[2]) * d[1] + (ab[2] + w[3] * q[1] - w[1] * q[3]) * d[2] + (ab[3] + w[1] * q[2] - w[2] * q[1]) * d[3]) * s
        local lv = abs(e.f)
        if a.spool and d[3] > 0.7 then local free = floor(W.y + q[1] * F[2] + q[2] * L[2] + q[3] * U[2] - 0.5 - Sim.ground(W, W.x, W.z)); lv = min(lv, max(free, 0) / 10) end      -- the jet needs free room: 10 blocks for full power
        f = s * max(e.max * lv - e.vdep * (e.max / a.max) * max(vn, 0), 0) * p ^ e.pexp
      end
      add(e.pos, d, f); local tq = (a.tq or 0) * f; tx, ty, tz = tx + d[1] * tq, ty + d[2] * tq, tz + d[3] * tq
    end end
    for _, s in ipairs(W.flaps or O3) do if s ~= 0 then add(s[1], s[2], s[3] * p * max(ab[1], 0)) end end      -- flaps moved from outside (tools/sim/vt_phys.lua)
    for _, b in ipairs(W.B) do add(b.pos, ub, b.max * b.gas * p) end
    for _, s in ipairs(W.st) do add(s.pos, ub, min(s.f, s.pexp == 0 and W.m * 11 or 1e12) * p ^ s.pexp) end
    local wg = W.wing; if wg and ab[1] > 1 then local V = sqrt(ab[1] ^ 2 + ab[2] ^ 2 + ab[3] ^ 2); add(wg.pos, { 0, 0, 1 }, p * V * (wg.A + wg.B * clamp(-ab[3] / V, -0.4, 0.4))) end
    -- air drag, along each axis; and its damping of turns
    local D = W.D; fx = fx - D[1] * p * ab[1]; fy = fy - D[2] * p * ab[2]; fz = fz - D[3] * p * ab[3]
    if W.dp then local x, y, z = -D[1] * p * ab[1], -D[2] * p * ab[2], -D[3] * p * ab[3]; local q = W.dp; tx = tx + q[2] * z - q[3] * y; ty = ty + q[3] * x - q[1] * z; tz = tz + q[1] * y - q[2] * x end
    local sz = W.c.size; local kd = (o.damp or 1) * p / 12
    tx = tx - kd * D[3] * sz.span ^ 2 * w[1]; ty = ty - kd * D[3] * sz.length ^ 2 * w[2]; tz = tz - kd * D[2] * sz.length ^ 2 * w[3]
    if o.gust then tx = tx + W.gt[1] * W.J[1]; ty = ty + W.gt[2] * W.J[2]; tz = tz + W.gt[3] * W.J[3] end
    local G = { 0, 0, 0, tx, ty, tz }; Sim.contact(W, G); tx, ty, tz = G[4], G[5], G[6]
    local J, g, ud = W.J, o.nogyro and 0 or 1, o.ud or 0.09      -- 0.09: Sable's universal drag, measured in the game as mass * 0.09 * v
    w[1] = w[1] + h * (tx + g * (J[2] - J[3]) * w[2] * w[3]) / J[1]; w[2] = w[2] + h * (ty + g * (J[3] - J[1]) * w[1] * w[3]) / J[2]; w[3] = w[3] + h * (tz + g * (J[1] - J[2]) * w[1] * w[2]) / J[3]
    for i = 1, 3 do w[i] = w[i] * (1 - (o.udr or 0) * h) end
    v[1] = v[1] + h * ((fx * F[1] + fy * L[1] + fz * U[1] + G[1]) / W.m - ud * v[1]); v[2] = v[2] + h * ((fx * F[2] + fy * L[2] + fz * U[2] + G[2]) / W.m - 11 - ud * v[2]); v[3] = v[3] + h * ((fx * F[3] + fy * L[3] + fz * U[3] + G[3]) / W.m - ud * v[3])
    W.x, W.y, W.z = W.x + h * v[1], W.y + h * v[2], W.z + h * v[3]
    local ox, oy, oz = w[1] * F[1] + w[2] * L[1] + w[3] * U[1], w[1] * F[2] + w[2] * L[2] + w[3] * U[2], w[1] * F[3] + w[2] * L[3] + w[3] * U[3]
    W.ow = { ox, oy, oz }
    local q = W.q; local a, b, c, d = q[1], q[2], q[3], q[4]; local s = h / 2
    local n1, n2, n3, n4 = a - s * (ox * b + oy * c + oz * d), b + s * (ox * a + oy * d - oz * c), c + s * (oy * a + oz * b - ox * d), d + s * (oz * a + ox * c - oy * b)
    local l = sqrt(n1 * n1 + n2 * n2 + n3 * n3 + n4 * n4); W.q = { n1 / l, n2 / l, n3 / l, n4 / l }
  end
  Sim.frame(W); W.T = W.T + 1
  local gh = W.y - Sim.ground(W, W.x, W.z) - W.gear
  if gh > 1 then W.air = true; W.flew = true; W.maxTilt = max(W.maxTilt, W.tilt); W.maxH = max(W.maxH or 0, gh) end
  if W.y ~= W.y then W.crash = W.crash or "numbers blew up" end
end

-- ---------------------------------------------------------------- the fake computer ---
local function ser(t) if type(t) == "table" then local o = {}; for k, v in pairs(t) do if type(v) ~= "function" then o[#o + 1] = "[" .. (type(k) == "string" and string.format("%q", k) or tostring(k)) .. "]=" .. ser(v) end end return "{" .. table.concat(o, ",") .. "}" end
  if type(t) == "string" then return string.format("%q", t) elseif type(t) == "number" then return string.format("%.17g", t) end return tostring(t) end
local function unser(s) local f = (loadstring or load)("return " .. s); if not f then return nil end return f() end
Sim.ser, Sim.unser = ser, unser
function Sim.record(W)
  local r, n = W.o.noise or 0.002, W.N
  local om = W.ow or { 0, 0, 0 }
  if W.o.omFrame == "body" then      -- the same numbers in the aircraft's own frame
    local f = FW[W.c.forward or "north"]; local l = X3({ 0, 1, 0 }, f); local w = W.w; om = { w[1] * f[1] + w[2] * l[1], w[3], w[1] * f[3] + w[2] * l[3] } end
  local q = W.q; local g = W.o.grid or 0.352; local function st(v) return g > 0 and floor(v / g + 0.5) * g or v end      -- measured in the game: the speeds east and south come in steps of 0.352 m/s
  local s = { x = W.x + r * n(), y = W.y + r * n(), z = W.z + r * n(), v = { st(W.v[1]) + r * n(), W.v[2] + r * n(), st(W.v[3]) + r * n() }, q = { q[1] + r * 0.1 * n(), q[2] + r * 0.1 * n(), q[3] + r * 0.1 * n(), q[4] + r * 0.1 * n() }, om = { om[1] + r * n(), om[2] + r * n(), om[3] + r * n() } }
  local H = W.hist; H[#H + 1] = s; if #H > 4 then table.remove(H, 1) end
end
local function key(per) if type(per) == "table" then local r = per.router or per; return r[1] .. "," .. r[2] .. "," .. r[3] end return per end
function Sim.env(W)
  local E = setmetatable({}, { __index = _G }); W.env = E; local c, o = W.c, W.o
  local function rd() local H = W.hist; return H[max(#H - (o.late or 0), 1)] end
  local base = c.computer and { x = c.computer.x + 0.5, y = c.computer.y + 0.5, z = c.computer.z + 0.5 } or c.com or { x = 0, y = 0, z = 0 }
  E.sublevel = {
    getLogicalPose = function() local s = rd(); return { position = { x = s.x, y = s.y, z = s.z }, orientation = { a = s.q[1], v = { x = s.q[2], y = s.q[3], z = s.q[4] } } } end,
    getLinearVelocity = function() local s = rd(); return { x = s.v[1], y = s.v[2], z = s.v[3] } end,
    getAngularVelocity = function() if o.omFrame == "none" then error("no such method") end; local s = rd(); return { x = s.om[1], y = s.om[2], z = s.om[3] } end,
    getMass = function() return o.live and W.m or c.mass end,
    getCenterOfMass = function() local d = c.computer and W.dc or fv(o.live and o.com or nil); local f = FW[c.forward or "north"]; local l = X3({ 0, 1, 0 }, f); if c.computer then local a = fv(c.computerAt); d = { d[1] - a[1], d[2] - a[2], d[3] - a[3] } end; return { x = base.x + f[1] * d[1] + l[1] * d[2], y = base.y + d[3], z = base.z + f[3] * d[1] + l[3] * d[2] } end,
    getInertiaTensor = function() if not o.live then error("no") end; local f = FW[c.forward or "north"]; local J = W.J; local z = abs(f[3]) > 0.5; return { { z and J[2] or J[1], 0, 0 }, { 0, J[3], 0 }, { 0, 0, z and J[1] or J[2] } } end,
  }
  E.aerodynamics = { getAirPressure = function(_, y) return press(y) end, getGravity = function() return { x = 0, y = -11, z = 0 } end,
    getRaw = function() return { pressureFunction = { getPoints = function() local t = {}; for y = -40, math.max(320, PTS[#PTS][1]), 20 do t[#t + 1] = { altitude = y, value = press(y) } end; return t end } } end }
  local fl = W.files
  E.fs = { exists = function(p) return fl[p] ~= nil end, delete = function(p) fl[p] = nil end, move = function(a, b) fl[b] = fl[a]; fl[a] = nil end, getSize = function(p) return #(fl[p] or "") end, getFreeSpace = function() return o.disk or 900000 end,
    open = function(p, m) if m == "r" or m == "rb" then local s = fl[p]; return { readAll = function() return s end, close = function() end } end; local b = {}; return { write = function(s) b[#b + 1] = s end, close = function() fl[p] = table.concat(b) end } end }
  E.textutils = { serialize = ser, unserialize = unser }
  E.os = setmetatable({ epoch = function() return W.wall * 1000 end, clock = function() return W.T * 0.05 end }, { __index = os })
  -- a call that the server runs on its main thread takes a tick: side by side they share it, one after the other they queue
  local lastCall, nest = {}, 0
  local function mainThread() local co = coroutine.running(); if nest > 0 then if lastCall[co] == W.T then coroutine.yield() end; lastCall[co] = W.T end end
  E.parallel = { waitForAll = function(...) if nest == 0 then lastCall = {}; coroutine.yield() end
      local L = {}; nest = nest + 1; for i = 1, select("#", ...) do L[i] = coroutine.create((select(i, ...))) end
      while true do local left = {}; for _, co in ipairs(L) do local ok, e = coroutine.resume(co); if not ok then nest = nest - 1; error(e, 0) end; if coroutine.status(co) ~= "dead" then left[#left + 1] = co end end
        if #left == 0 then break end; L = left; nest = nest - 1; coroutine.yield(); nest = nest + 1 end
      nest = nest - 1 end }
  E.sleep = function() coroutine.yield() end
  E._G = E; E._ENV = E
  -- peripherals: which name moves what
  local P, sig = {}, {}; W.per, W.sig = P, sig
  local function late(fn) local n = o.clag or 0; if n <= 0 then return fn end      -- clag: every command reaches its engine this many ticks later (relays, routers, long shafts)
    return function(x, y) local Q = W.dq or {}; W.dq = Q; Q[#Q + 1] = { W.T + n, fn, x, y } end end
  local function meth(name, call, fn) fn = late(fn); P[name] = P[name] or {}; local old = P[name][call]; P[name][call] = old and function(...) old(...); fn(...) end or function(...) W.writes = W.writes + 1; fn(...) end end
  local function share(ct, v) local lo, hi = ct.lo or 0, ct.hi or 15; local s = clamp((v - lo) / (hi - lo), 0, 1); return ct.inv and 1 - s or s end
  local function bind(ct, fn)
    local k, call = key(ct.per), ct.call or "setAnalogOutput"
    if ct.side then meth(k, call, function(sd, v) assert(v == floor(v) and v >= 0 and v <= 15, "bad signal"); if sd == ct.side then sig[k .. sd] = v; fn(share(ct, v)) end end); P[k].getAnalogOutput = function(sd) return sig[k .. sd] or 0 end
    else local lo, hi = ct.lo or 0, ct.hi or 15; meth(k, call, function(v) assert(tonumber(v) and v >= min(lo, hi) - 1e-6 and v <= max(lo, hi) + 1e-6, "bad value " .. tostring(v)); if ct.unit == "rpm" or ct.unit == nil then assert(v == floor(v), "not a whole number") end; sig[k] = v; fn(share(ct, v)) end); P[k][call:gsub("^set", "get")] = function() return sig[k] or lo end end
  end
  local rs = {}
  local bind0 = bind
  bind = function(ct, fn)      -- redstone through the redstone router: router-relative place and a side
    if type(ct.per) == "table" and not ct.call then local k = key(ct.per); rs[k] = rs[k] or {}; rs[k][#rs[k] + 1] = { side = ct.side, fn = function(v) fn(share(ct, v)) end } else bind0(ct, fn) end end
  local rr = { setRedstone = function(x, y, z, sd, v) mainThread(); assert(v == floor(v) and v >= 0 and v <= 15, "bad signal"); local k = x .. "," .. y .. "," .. z; sig[k .. sd] = v; W.writes = W.writes + 1
      for _, b in ipairs(rs[k] or {}) do if b.side == "all" then local m = 0; for _, q in ipairs({ "north", "south", "east", "west", "top", "bottom" }) do m = max(m, sig[k .. q] or 0) end; late(b.fn)(m) elseif b.side == sd then late(b.fn)(v) end end end,
    getRedstone = function(x, y, z, sd) return sig[x .. "," .. y .. "," .. z .. sd] or 0 end, clearAll = function() end }
  for n, s in pairs(c.shafts or {}) do local h = W.sh[n]; bind(s.ctl, function(x) h.cmd = x end) end
  for i, a in ipairs(c.act) do local e = W.A[i]
    if a.shaft then e.sh = W.sh[a.shaft] end
    if a.follow then e.follow = W.by[a.follow.id]
    elseif a.neg then local p, m = 0, 0; bind(a.ctl, function(x) p = x; e.cmd = p - m end); bind(a.neg, function(x) m = x; e.cmd = p - m end)
    else bind(a.ctl, function(x) if a.min and a.min < 0 then e.cmd = a.min / a.max + (1 - a.min / a.max) * x elseif a.curve then e.cmd = a.curve[floor(x * (#a.curve - 1) + 0.5) + 1] else e.cmd = x end end) end
    if a.vector then local k = key(a.vector.per); meth(k, a.vector.call, function(x, y) e.vc = { clamp(floor(x * 15 + 0.5) / 15, -1, 1), clamp(floor(y * 15 + 0.5) / 15, -1, 1) } end); for _, q in ipairs(a.init or {}) do meth(k, q.call, function() e.inited = true end) end end
    for k, t in ipairs({ a.tilt or false, a.tilt2 or false }) do if t and t.ctl then bind(t.ctl, function(x) e.tl[k].cmd = t.from + (t.to - t.from) * x end) end end
  end
  for i, b in ipairs(W.B) do bind(b.a.ctl, function(x) b.cmd = x end) end
  local router = { wrap = function(x, y, z) return P[x .. "," .. y .. "," .. z] end }
  E.peripheral = { wrap = function(n) return P[n] end, find = function(t) if t == "peripheral_router" then return router elseif t == "redstone_router" then return rr end end }
end
-- load the core and start its loop as a coroutine
function Sim.boot(W, core)
  local p = core or W.o.core or Sim.core or (HERE .. "hover.lua"); local s = Sim.src and Sim.src[p]
  if not s then local f = assert(io.open(p, "r")); s = f:read("*a"); f:close(); Sim.src = Sim.src or {}; Sim.src[p] = s end
  local fn; if setfenv then fn = assert(loadstring(s, "@hover.lua")); setfenv(fn, W.env) else fn = assert(load(s, "@hover.lua", "t", W.env)) end
  W.files["/craft.txt"] = W.files["/craft.txt"] or ser(W.c)
  if W.o.clock and not W.files["/hover_cfg.txt"] then W.files["/hover_cfg.txt"] = ser({ clock = W.o.clock }) end
  local H = fn(); W.H = H
  W.co = coroutine.create(H.controlLoop); local ok, e = coroutine.resume(W.co); if not ok then error("boot: " .. tostring(e)) end
  return H
end
-- one game tick: the computer gets its turn (unless the server is too busy), then the physics
function Sim.tick(W)
  local o = W.o
  local pace = o.pace or 1; W.wall = W.wall + 0.05 / pace * (1 + (o.jitter or 0.1) * (W.R() - 0.5))
  if o.hiccup and W.T % floor(o.hiccup * 20) == floor(o.hiccup * 10) then W.wall = W.wall + (o.hiccupS or 0.7) end      -- the server stands still for a moment (saving the world, a garbage collection): real time goes on, the game does not
  local go = true
  if W.dark then go = false; if W.T >= W.dark then W.dark = nil; Sim.boot(W) end      -- the computer is restarting
  elseif o.skip then if W.nextGo and W.T < W.nextGo then go = false else W.nextGo = W.T + 1 + (W.R() < o.skipP and floor(W.R(1, o.skip + 0.99)) or 0) end end
  if go then local t0 = Sim.time and Sim.time(); local ok, e = coroutine.resume(W.co); if t0 then W.cpu = (W.cpu or 0) + Sim.time() - t0; W.frames = (W.frames or 0) + 1 end; if not ok then W.crash = W.crash or "program stopped: " .. tostring(e) end end
  Sim.physics(W); Sim.record(W)
end
function Sim.reboot(W, t, hold) W.dark = W.T + floor(t * 20); if not hold then for _, e in ipairs(W.A) do e.cmd = 0 end; for k in pairs(W.sig) do W.sig[k] = nil end end end      -- hold: the engines keep their last command while the computer is away
function Sim.loadCraft(n) local f = assert(io.open(n:find("[/\\]") and n or (HERE .. "craft/" .. n .. ".txt"), "r")); local s = f:read("*a"); f:close(); return unser(s) end
-- the independent judge: the largest lift that can be had without a turning moment (projected gradient on the true engines), as a multiple of the weight
function Sim.oracle(W, p)
  local A, m, J = W.A, W.m, W.J; local gas = 0
  p = p or press(W.y); for _, b in ipairs(W.B) do gas = gas + b.max * b.cap * p end; for _, s in ipairs(W.st) do gas = gas + min(s.f, m * 11) end
  local g = {}; for _, e in ipairs(A) do if not e.a.surf and e.alive then local d, q = e.dir, e.pos; local F = e.max * p ^ e.pexp; if e.a.spool and d[3] > 0.7 then F = F * clamp(floor(W.gear + e.pos[3] + W.dc[3] - 0.5), 0, 10) / 10 end; local tx, ty = q[2] * d[3] - q[3] * d[2], q[3] * d[1] - q[1] * d[3]; if e.a.level or W.c.kind == "airship" then tx, ty = 0, 0 end; g[#g + 1] = { F * d[3] / m / 11, F * tx / J[1], F * ty / J[2], (e.a.min or 0) / e.a.max } end end
  local n = #g; local sr, sp = 1e-6, 1e-6; for i = 1, n do sr = max(sr, abs(g[i][2])); sp = max(sp, abs(g[i][3])) end
  local function best(k) local us = {}; for i = 1, n do us[i] = 0.5 end; local st = 0.3 / max(n, 1)
    for it = 1, 1501 do local z, r, q = gas / m / 11 - k, 0, 0; for i = 1, n do z = z + g[i][1] * us[i]; r = r + g[i][2] / sr * us[i]; q = q + g[i][3] / sp * us[i] end
      if it == 1501 then return z > -0.02 and abs(r) < 0.03 and abs(q) < 0.03 end
      for i = 1, n do us[i] = clamp(us[i] - st * (z * g[i][1] * 2 + r * g[i][2] / sr + q * g[i][3] / sp), g[i][4], 1) end end end
  local a, b = 0, 4; for _ = 1, 9 do local k = (a + b) / 2; if best(k) then a = k else b = k end end
  return a
end
return Sim
