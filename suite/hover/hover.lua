-- Protopilot HOVER: the flight core for everything that can stand still in the air (helicopter, multicopter, VTOL, airship).
-- Reads /craft.txt (format: suite/BLUEPRINT.md + suite/hover/CRAFT.md). No screen in here: see hoverui.lua.
-- Body axes used inside: x forward, y LEFT, z up (right-handed). +roll = right side down, +pitch(y) = nose DOWN, +yaw(z) = turn LEFT.
local VERSION = "H1.0"
local abs, min, max, sqrt, sin, cos, exp, floor, pi = math.abs, math.min, math.max, math.sqrt, math.sin, math.cos, math.exp, math.floor, math.pi
local atan2 = math.atan2 or math.atan
local rad, deg = math.rad, math.deg
local HM = {}      -- the terrain map, see further down
local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end
local function round(v) return floor(v + 0.5) end
local function angDiff(a, b) return (a - b + 180) % 360 - 180 end      -- degrees
local fmt = string.format
local unpk = table.unpack or unpack

local H = { VERSION = VERSION }
local C = { terrMargin = 10, delay = 0.10, wR = 2000, wZ = 120, wY = 12, wH = 1, eps = 2e-4, wkv = 0.3, wtilt = 0.6, p2t = 0.12, kL = 4.5, spk = 0.6, wboost = 0.8, spin = 1.8, sQ = 4, sR = 1, spKi = 0.1, spI = 0.15, tuneH = 3, minTW = 1.08 }
local S = { t = 0, dt = 0.05, x = 0, y = 0, z = 0, vx = 0, vy = 0, vz = 0, hdg = 0, pitch = 0, roll = 0, p = 0, q = 0, r = 0, V = 0, gs = 0, vs = 0, tilt = 0, press = 1, grav = 11, mass = 1, onGround = true, n = 0, short = 0 }
local M = { phase = "PARKED", mode = "HOLD", stick = { f = 0, r = 0, u = 0, y = 0 }, route = {}, idx = 1, msg = "" }
local K = { kF = 1, eta = { 1, 1, 1 }, tauK = 1, d0 = { 0, 0, 0 } }      -- what the first flight taught (saved in /hover_tune.txt)
H.S, H.M, H.C, H.K, H.pads, H.msgs = S, M, C, K, {}, {}
local craft, A, SH, SLOW                    -- craft file, fast actuators, shared shafts, slow lift (burners)
local X = {}                                -- everything the controller remembers from frame to frame

-- ---------------------------------------------------------------- time: the ONLY clock ---
-- The computer's own count of game ticks, 0.05 s each: an aircraft moves just as far with every tick, however long the tick takes. (Until 3.5.17 it was the real clock, put right by the way
-- really flown. On a server whose ticks change all the time that came too late, and the first flight measured the controls up to a third too weak)
function H.clock() return os.clock() end

-- ---------------------------------------------------------------- files ---
function H.load(p, def)
  for _, q in ipairs({ p, p .. ".bak" }) do
    if fs.exists(q) then
      local ok, t = pcall(function() local f = fs.open(q, "r"); local s = f.readAll(); f.close(); return textutils.unserialize(s) end)
      if ok and type(t) == "table" then return t end
    end
  end
  return def
end
function H.save(p, t)      -- first the new file, then the old one away: a computer that stops in between loses nothing
  return (pcall(function()
    local f = fs.open(p .. ".tmp", "w"); f.write(textutils.serialize(t)); f.close()
    if fs.exists(p) then if fs.exists(p .. ".bak") then fs.delete(p .. ".bak") end; fs.move(p, p .. ".bak") end
    fs.move(p .. ".tmp", p)
  end))
end
function H.msg(s) M.msg = s; M.msgT = S.t; local L = H.msgs; L[#L + 1] = { t = S.t, s = s }; if #L > 60 then table.remove(L, 1) end; H.newMsgs = (H.newMsgs or 0) + 1 end
local msg = H.msg
function H.saveCfg() H.save("/hover_cfg.txt", { terr = C.terr, terrMargin = C.terrMargin, gt = C.gt, pads = H.pads, lim = C.lim, cruise = C.cruise, noEng = C.noEng, log = C.log, tank = C.tank, mon = C.mon, ov = C.ov, wait = C.wait }) end

-- ---------------------------------------------------------------- the craft ---
local function vec(t) if not t then return { 0, 0, 0 } end return { t.f or t[1] or 0, -(t.r or t[2] or 0), t.u or t[3] or 0 } end
local function unit(v) local l = sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2); if l < 1e-9 then return { 0, 0, 1 } end return { v[1] / l, v[2] / l, v[3] / l } end
local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function rot(v, k, s)      -- v turned by s (rad) about the unit vector k
  local c, n = cos(s), sin(s); local x = cross(k, v); local d = (k[1] * v[1] + k[2] * v[2] + k[3] * v[3]) * (1 - c)
  return { v[1] * c + x[1] * n + k[1] * d, v[2] * c + x[2] * n + k[2] * d, v[3] * c + x[3] * n + k[3] * d }
end
local AXF = { north = { 0, 0, -1 }, south = { 0, 0, 1 }, east = { 1, 0, 0 }, west = { -1, 0, 0 } }

-- one output: a value 0..1 to a peripheral or a redstone side (vector thrusters take two values -1..1 in one call)
H.SIDE = {}
function H.sink(ctl)
  local o = { last = nil }
  if not ctl then return o end
  local lo, hi = ctl.lo or 0, ctl.hi or (ctl.unit == "rpm" and 256 or ctl.unit == "0..1" and 1 or 15); if ctl.unit == "0..1" and not ctl.hi then hi = 1 end
  local whole = (ctl.unit or "redstone") == "redstone" or ctl.unit == "rpm"
  local function value(c) if ctl.inv then c = 1 - c end; local v = lo + (hi - lo) * c; return whole and round(v) or v end
  local function back(v) v = tonumber(v); if not v or hi == lo then return nil end; local c = clamp((v - lo) / (hi - lo), 0, 1); return ctl.inv and 1 - c or c end
  local w, call = nil, ctl.call
  if type(ctl.per) == "table" then
    local p = ctl.per.router or ctl.per      -- { router = { x, y, z } }: through the routers of CC: Relative Routing
    if (not call or call == "setRedstone") and ctl.side == "all" then      -- the redstone router feeds a block from every side
      local v = 0; local six = {}; for i, sd in ipairs({ "north", "south", "east", "west", "top", "bottom" }) do six[i] = function() H.RR.setRedstone(p[1], p[2], p[3], H.SIDE[sd] or sd, v) end end
      o.put = function(c) v = value(c); if H.RR then parallel.waitForAll(unpk(six)) end end      -- side by side: each call takes a tick of the server
      o.get = function() return back(H.RR.getRedstone(p[1], p[2], p[3], "north")) end
      o.missing = not H.RR; return o
    end
    if not call or call == "setRedstone" then
      o.put = function(c) H.RR.setRedstone(p[1], p[2], p[3], ctl.side, value(c)) end
      o.get = function() return back(H.RR.getRedstone(p[1], p[2], p[3], ctl.side)) end
      o.missing = not H.RR; return o
    end
    w = H.PR and H.PR.wrap(p[1], p[2], p[3])
  else w = peripheral.wrap(ctl.per); call = call or "setAnalogOutput" end
  o.missing = not (w and w[call]); if o.missing then return o end
  if ctl.init then for _, q in ipairs(ctl.init) do if w[q.call] then pcall(w[q.call], unpk(q.args or {})) end end end
  if ctl.pair then o.put2 = function(a, b) w[call](a, b) end
  elseif ctl.side then o.put = function(c) w[call](ctl.side, value(c)) end else o.put = function(c) w[call](value(c)) end end
  local g = w[ctl.read or (call:gsub("^set", "get"))]; if g and not ctl.pair then o.get = function() return back(g(ctl.side)) end end
  return o
end
local function curveF(cv, c)      -- command 0..1 -> share of the full force
  if not cv then return c end
  local x = clamp(c, 0, 1) * (#cv - 1); local i = min(floor(x), #cv - 2); return cv[i + 1] + (cv[i + 2] - cv[i + 1]) * (x - i)
end
local function curveInv(cv, f)
  if not cv then return f end
  if f <= cv[1] then return 0 end
  for i = 1, #cv - 1 do if f <= cv[i + 1] then return (i - 1 + (f - cv[i]) / max(cv[i + 1] - cv[i], 1e-6)) / (#cv - 1) end end
  return 1
end

function H.setup(c)
  craft = c; H.craft = c; A, SH, SLOW = {}, {}, {}; H.A, H.SH, H.SLOW = A, SH, SLOW; H.bad = nil
  local L = c.limits or {}; c.limits = L
  local ship = c.kind == "airship"; X.ship = ship
  C.lim = C.lim or {}
  local function lim(k, d) return C.lim[k] or L[k] or d end
  X.limV = (C.lim.speed or (craft.limits or {}).speed) ~= nil
  X.lim = { tilt = rad(lim("tilt", ship and 0 or 22)), climb = lim("climb", ship and 2 or 5), sink = lim("sink", ship and 1.5 or 4), speed = lim("speed", ship and 8 or 14), yaw = rad(lim("yawRate", ship and 12 or 40)) }
  H.lim = X.lim
  X.fwd = AXF[c.forward or "north"] or AXF.north
  X.left = cross({ 0, 1, 0 }, X.fwd)
  X.dcom = { 0, 0, 0 }
  local shaftOf = {}
  for name, s in pairs(c.shafts or {}) do
    local h = { name = name, tau = s.tau or 0.1, steps = s.steps or 0, min = s.min or 0.1, f = 0, cmd = 0, out = H.sink(s.ctl) }; SH[#SH + 1] = h; shaftOf[name] = h
    if h.out.missing then H.bad = H.bad or {}; H.bad[#H.bad + 1] = "shaft " .. name end
  end
  local byId, all = {}, {}
  for i, a in ipairs(c.act or {}) do
    local o = { id = a.id or i, src = a, pos0 = vec(a.pos), dir = unit(vec(a.dir or { 0, 0, 1 })), max = a.max, mn = clamp((a.min or 0) / a.max, -1, 1), pexp = a.pexp or 1, vdep = a.vdep or 0, tq = a.tq or 0, room = (a.room == true or a.room == nil and a.spool and vec(a.dir)[3] > 0.7) and (c.gear or (c.size or {}).height and c.size.height / 2 or 2) + vec(a.pos)[3] - 0.5 or nil, unsure = a.unsure, sg = 1,
      tau0 = max(a.tau or 0.1, 0.02), steps = a.steps or 15, curve = a.curve, level = a.level and not a.hinge, hinge = a.hinge and unit(vec(a.hinge)), cone = rad(a.cone or 12), surf = a.surf, health = 1, f = 0, cmd = 0, lvl = 0, tl = {}, zT = -9, sh = a.shaft and shaftOf[a.shaft] or nil, slaves = {} }
    if a.surf then o.mn = -1 end
    -- rotors and thrusters are never stopped in the air: starting takes half a second and breaks shafts in the end. Only thrusters that push sideways (no shaft): two that idle against each other at different heights tilt a craft that hangs. And strong ones that push ahead (idle0): the lowest step of a plane's engines drives it away or leans it by 10 degrees. With a dead engine they are needed at once, so then they idle
    o.idle = (o.mn < 0 or a.surf) and o.mn or max(o.mn, a.idle or (a.spool and not a.vector and a.dir and abs(a.dir.r or 0) > 0.7 and 0) or (o.steps > 0 and curveF(a.curve, 1 / o.steps) or 0.04))
    o.idle0 = a.spool and not a.vector and a.dir and not a.surf and o.mn >= 0 and o.steps > 0 and abs(a.dir.f or 0) > 0.7 and (a.max or 0) * curveF(a.curve, 1 / o.steps) > 0.3 * (craft.mass or 1e9) or nil
    for _, k in ipairs({ "tilt", "tilt2" }) do local t = a[k]; if t then
      o.tl[#o.tl + 1] = { ax = unit(vec(t.axis)), lo = rad(t.from or -10), hi = rad(t.to or 10), rate = rad(t.rate or 60), tau = t.tau or 0.1, steps = t.steps or 15, s = clamp(rad(t.rest or 0), rad(t.from or -10), rad(t.to or 10)), out = H.sink(t.ctl), sched = (t.to or 0) - (t.from or 0) >= 60 }
      local q = o.tl[#o.tl]; q.cmd = q.s; if q.out.missing then H.bad = H.bad or {}; H.bad[#H.bad + 1] = tostring(o.id) .. " tilt" end
    end end
    if a.vector then o.vunsure = a.vector.unsure; o.vec = H.sink({ per = a.vector.per, call = a.vector.call or "setVector", pair = true }) end
    if not a.follow then
      if a.ctl then a.ctl.init = a.init end
      o.out = H.sink(a.ctl); o.neg = a.neg and H.sink(a.neg) or nil
      if o.out.missing or o.vec and o.vec.missing then H.bad = H.bad or {}; H.bad[#H.bad + 1] = tostring(o.id) end
      if a.slow then o.slow = true; SLOW[#SLOW + 1] = o else A[#A + 1] = o end
    end
    all[#all + 1] = o; byId[o.id] = o
  end
  for _, o in ipairs(all) do local f = o.src.follow; if f then local m = byId[type(f) == "table" and f.id or f]      -- bolted to another one's shaft: it has no command of its own
    if m then m.slaves[#m.slaves + 1] = { o = o, k = type(f) == "table" and f.k or 1 } end end end
  local lf = c.lift
  for _, b in ipairs(lf and lf.burn and (lf.burn[1] and lf.burn or { lf.burn }) or {}) do
    SLOW[#SLOW + 1] = { id = b.id or "burner", src = b, pos0 = vec(b.pos or lf.pos), world = true, dir = { 0, 0, 1 }, max = b.max, mn = 0, pexp = b.pexp or lf.pexp or 1, vdep = 0, tq = 0, tau0 = b.tau or 6, cap = b.cap or 1, gas = b.law ~= "lag",
      steps = b.steps or 15, health = 1, f = 0, cmd = 0, lvl = 0, tl = {}, zT = -9, out = H.sink(b.ctl), slow = true, slaves = {} }
    if SLOW[#SLOW].out.missing then H.bad = H.bad or {}; H.bad[#H.bad + 1] = tostring(b.id or "burner") end
  end
  X.stat = {}
  if lf and lf.static and lf.static ~= 0 then X.stat[1] = { f = lf.static, pos0 = vec(lf.pos), pexp = lf.pexp or 1 } end
  for _, s in ipairs(lf and lf.parts or {}) do X.stat[#X.stat + 1] = { f = s.force, pos0 = vec(s.pos), pexp = s.pexp or 0 } end      -- levitite: the same force at every height
  X.gndY = nil; X.wing = c.wings and c.wings.B and c.wings or nil
  if X.wing then X.wing.p0 = vec(X.wing.pos) end
  local I = c.inertia or {}; local s = c.size or {}; local mm = c.mass or 100
  local sp, le, hh = s.span or 8, s.length or 8, s.height or 3
  X.J = { { I.roll or mm * (sp ^ 2 + hh ^ 2) / 14, 0, 0 }, { 0, I.pitch or mm * (le ^ 2 + hh ^ 2) / 14, 0 }, { 0, 0, I.yaw or mm * (sp ^ 2 + le ^ 2) / 14 } }
  local dr = c.drag or {}; X.drag = { dr.f or 0, dr.r or dr.f or 0, dr.u or dr.f or 0 }
  S.mass = mm; X.gear = c.gear or hh / 2
  local lv, nl = 0, 0; for _, o in ipairs(all) do if o.dir[3] > 0.5 then if o.level then lv = lv + o.max else nl = nl + o.max end end end
  X.levelOnly = lv > 0 and nl < 0.05 * lv
  local hf, hl, ho = 0, 0, 0; for _, o in ipairs(all) do if o.dir[3] > 0.5 then if o.hinge and abs(o.hinge[1]) > 0.7 then hf = hf + o.max elseif o.hinge then hl = hl + o.max else ho = ho + o.max end end end
  X.lvRoll, X.lvPitch = hf > 0 and hl + ho < 0.3 * hf, hl > 0 and hf + ho < 0.3 * hl      -- smart propellers: upright about one axis only, on the other the hull has to lean
  H.massProps()
end
function H.massProps()      -- arms and inverse inertia from the live centre of mass and inertia
  local J = X.J; local a, b, c1, d, e, f = J[1][1], J[1][2], J[1][3], J[2][2], J[2][3], J[3][3]
  local D = a * (d * f - e * e) - b * (b * f - c1 * e) + c1 * (b * e - c1 * d)
  if D <= 0 then b, c1, e = 0, 0, 0; D = a * d * f end
  X.Ji = { { (d * f - e * e) / D, (c1 * e - b * f) / D, (b * e - c1 * d) / D }, { 0, (a * f - c1 * c1) / D, (b * c1 - a * e) / D }, { 0, 0, (a * d - b * b) / D } }
  X.Ji[2][1] = X.Ji[1][2]; X.Ji[3][1] = X.Ji[1][3]; X.Ji[3][2] = X.Ji[2][3]
  local dc = X.dcom
  local function arm(o) local p = o.pos0; o.pos = { p[1] - dc[1], p[2] - dc[2], p[3] - dc[3] } end
  for _, L in ipairs({ A, SLOW, X.stat }) do for _, o in ipairs(L) do arm(o); for _, w in ipairs(o.slaves or {}) do arm(w.o) end end end
end
function H.readMass()      -- mass, centre of mass and inertia as the game has them now (cargo, fuel, changes by the builder)
  pcall(function() local m = sublevel.getMass(); if m and m > 0 then S.mass = m end end)
  X.dcom = vec(craft.comOffset)
  pcall(function()      -- the arms in the file count from the centre of mass in the file (com, plot coordinates), or from the computer's own block (computer = { x, y, z })
    local b, h = craft.com, 0; if craft.computer then b, h = craft.computer, 0.5 end; if not b then return end
    local c = sublevel.getCenterOfMass(); local dx, dy, dz = c.x - (b.x or b[1]) - h, c.y - (b.y or b[2]) - h, c.z - (b.z or b[3]) - h; local at = vec(h > 0 and craft.computerAt or nil)
    if abs(dx) + abs(dy) + abs(dz) > 0.6 * ((craft.size or {}).length or 20) then H.comOff = true; return end      -- the plot moved with a rebuild: the file's arms are the better guess
    local F, L = X.fwd, X.left
    X.dcom = { dx * F[1] + dz * F[3] + at[1], dx * L[1] + dz * L[3] + at[2], dy + at[3] }
  end)
  pcall(function()
    local T = sublevel.getInertiaTensor(); if not T then return end
    local B = { X.fwd, X.left, { 0, 1, 0 } }; local J = {}
    for i = 1, 3 do J[i] = {}; for j = 1, 3 do local s = 0; for a = 1, 3 do for b = 1, 3 do s = s + B[i][a] * T[a][b] * B[j][b] end end; J[i][j] = s end end
    if J[1][1] > 0 and J[2][2] > 0 and J[3][3] > 0 then X.J = J end
  end)
  H.massProps()
end

-- ---------------------------------------------------------------- effectiveness ---
-- 6 accelerations (roll, pitch, yaw in rad/s2; forward, left, up in m/s2) per unit of force, for a force along d at pos
local function G6(o, d, m, eta, out)
  local p, Ji, tq = o.pos, X.Ji, o.tq or 0
  local tx, ty, tz = p[2] * d[3] - p[3] * d[2] + tq * d[1], p[3] * d[1] - p[1] * d[3] + tq * d[2], p[1] * d[2] - p[2] * d[1] + tq * d[3]
  out[1] = (Ji[1][1] * tx + Ji[1][2] * ty + Ji[1][3] * tz) * eta[1]
  out[2] = (Ji[2][1] * tx + Ji[2][2] * ty + Ji[2][3] * tz) * eta[2]
  out[3] = (Ji[3][1] * tx + Ji[3][2] * ty + Ji[3][3] * tz) * eta[3]
  out[4], out[5], out[6] = d[1] / m, d[2] / m, d[3] / m
  return out
end
local function dirOf(o, ub)      -- direction now, and its change per rad of each tilt
  local d = o.dir
  if o.hinge then local h = o.hinge; local x = cross(d, ub); local a = atan2(x[1] * h[1] + x[2] * h[2] + x[3] * h[3], d[1] * ub[1] + d[2] * ub[2] + d[3] * ub[3]); d = rot(d, h, clamp(a, -o.cone, o.cone))
  elseif o.world then d = ub elseif o.level then      -- keeps itself upright in the world, inside its cone
    local c = ub[1] * d[1] + ub[2] * d[2] + ub[3] * d[3]
    if c > cos(o.cone) then d = ub else local k = { ub[1] - c * d[1], ub[2] - c * d[2], ub[3] - c * d[3] }; k = unit(k); local s, q = sin(o.cone), cos(o.cone); d = { d[1] * q + k[1] * s, d[2] * q + k[2] * s, d[3] * q + k[3] * s } end
  end
  local t = o.tl; if #t == 0 then return d end
  if #t == 1 then d = rot(d, t[1].ax, t[1].s); return d, cross(t[1].ax, d) end
  local d1 = rot(d, t[2].ax, t[2].s); d = rot(d1, t[1].ax, t[1].s)
  return d, cross(t[1].ax, d), rot(cross(t[2].ax, d1), t[1].ax, t[1].s)
end
local function fullForce(o, E)      -- force at full command in this air, standing still
  if o.surf then return o.max * E.p * max(E.vf, 0) * o.health end
  return o.max * E.p ^ o.pexp * K.kF * o.health
end
-- a propeller loses thrust when it moves the way it pushes (vdep per m/s, at any rpm; never more than it has)
local function loss(o, E, f)
  if o.vdep == 0 or not E.vb then return 0 end
  local d, v = o.d, E.vb
  local s = f < 0 and -1 or 1
  local n = v[1] * d[1] + v[2] * d[2] + v[3] * d[3]      -- only the straight speed counts, turning does not (measured in the game)
  n = n * s; if n <= 0 then return 0 end
  return -s * min(o.vdep * E.p * K.kF * o.health * n, abs(f) * o.F)
end
-- the channels the allocation can move. E = { p, vf, vb, ub, om; f = nominal force shares for a check on the ground }
H.liftCap, H.liftCut = 5, 0.6      -- and the less, the faster it rises without being told to
function H.columns(E, ch)
  local n, m = 0, S.mass
  for i = 1, #A do
    local o = A[i]
    if o.health > 0.05 then
      local d, d1, d2 = dirOf(o, E.ub); o.d = d
      local F = fullForce(o, E); o.F = F
      o.G = G6(o, d, m, K.eta, o.G or {})
      n = n + 1; local c = ch[n] or { B = {} }; ch[n] = c
      c.o, c.t = o, nil; local B, G = c.B, o.G
      for a = 1, 6 do B[a] = G[a] * F end
      for _, w in ipairs(o.slaves) do
        local q = w.o; q.d = dirOf(q, E.ub); q.F = fullForce(q, E) * w.k; q.G = G6(q, q.d, m, K.eta, q.G or {})
        for a = 1, 6 do B[a] = B[a] + q.G[a] * q.F end
      end
      local top = o.sh and (E.f and 1 or max(o.sh.f, o.sh.min)) or 1
      c.lo, c.hi = o.idle0 and not X.anyDead and 0 or o.idle, top; if o.mn < 0 then c.lo = max(o.mn, -top) end
      if o.unsure and not E.sure or o.cut then c.lo, c.hi = 0, 0 end      -- not used before its direction is known; or switched off because the one opposite is dead
      if X.weakN and abs(o.dir[1]) > 0.7 and #o.tl == 0 then c.hi = max(c.lo, 0); if o.mn < 0 then c.lo = 0 end end      -- balancing on swivelling engines: a pusher would only drive it away
      local rm = o.room and not E.noroom and X.gndY and S.y - X.gndY < 12 and floor(o.room + S.y - X.gndY); if rm and rm < 10 then c.hi = min(c.hi, max(rm, 0) / 10) end      -- a jet needs 10 free blocks for full power
      c.pref = clamp(o.src.pref or 0, c.lo, c.hi)
      local f0 = E.f and E.f[o] or o.fp or o.f
      for k = 1, #o.tl do
        local t = o.tl[k]; local dd = k == 1 and d1 or d2
        n = n + 1; local q = ch[n] or { B = {} }; ch[n] = q
        q.o, q.t, q.k, q.j = o, t, i, k
        q.B = G6(o, dd, m, K.eta, q.B); local B2 = q.B
        local ff = max(f0, 0.02) * F
        for a = 1, 6 do B2[a] = B2[a] * ff end
        local r = E.f and 9 or max(t.rate * 0.35, 0.02)
        q.lo, q.hi = max(t.lo - t.s, -r), min(t.hi - t.s, r)
        if q.lo > q.hi or o.vunsure and not E.sure then q.lo, q.hi = 0, 0; if o.voff and not E.f then q.lo = clamp(-t.s, -r, r); q.hi = q.lo end end
        q.pref = clamp((t.want or 0) - t.s, q.lo, q.hi)
      end
    end
  end
  for i = n + 1, #ch do ch[i] = nil end
  -- far stronger than it needs (ten times its weight): trying to stay level after an engine failure it shot up 50 m in the real game before it knew.
  -- So no more than LIFTCAP times its weight at once
  if not E.f and not X.ship then local up = 0; for i = 1, n do local c = ch[i]; if not c.t and c.B[6] > 0 then up = up + c.B[6] end end
    local k = clamp(H.liftCap - H.liftCut * max(S.vy - (X.tvy or 0) - 3, 0), 1, H.liftCap) * S.grav / max(up, 0.01); if k < 1 then for i = 1, n do local c = ch[i]; if not c.t and c.B[6] > 0 and c.hi > k then c.hi = max(c.lo, k); if c.pref > c.hi then c.pref = c.hi end end end end end
  return n
end
-- forces nobody commands from moment to moment: gas, levitite, burners, wings, the propellers' loss by their own speed -> 6 accelerations
function H.passive(E, out)
  for a = 1, 6 do out[a] = 0 end
  local g = X.gt or {}; X.gt = g; local m = S.mass
  local function add(o, d, F) G6(o, d, m, K.eta, g); for a = 1, 6 do out[a] = out[a] + g[a] * F end end
  for _, s in ipairs(X.stat) do add(s, E.ub, min(s.f, s.pexp == 0 and m * S.grav or 1e9) * E.p ^ s.pexp) end
  for _, o in ipairs(SLOW) do add(o, dirOf(o, E.ub), o.max * E.p ^ o.pexp * o.health * (E.f and (E.slow or 0) or o.f)) end
  E.wing = 0
  if E.f then return out end
  local dr = X.drag; for a = 1, 3 do out[a + 3] = out[a + 3] - (dr[a] * E.p / m + 0.09) * E.vb[a] end      -- the hull in still air (0.09: Sable's general drag, measured in the game); what the wind does on top is found by the observer
  for i = 1, #A do local o = A[i]; if o.G and o.health > 0.05 then
    local f = o.f; local l = loss(o, E, f); if l ~= 0 then local G = o.G; for a = 1, 6 do out[a] = out[a] + G[a] * l end end
    for _, w in ipairs(o.slaves) do local q = w.o; l = loss(q, E, f); if l ~= 0 then for a = 1, 6 do out[a] = out[a] + q.G[a] * l end end end
  end end
  local w = X.wing
  if w and E.vf > 2 then
    local V = sqrt(E.vb[1] ^ 2 + E.vb[2] ^ 2 + E.vb[3] ^ 2)
    E.wing = clamp(E.p * V * (w.A + w.B * clamp(-E.vb[3] / V, -0.35, 0.35)), -m * 11, m * 25)
    out[6] = out[6] + E.wing / m
  end
  return out
end

-- ---------------------------------------------------------------- control allocation ---
-- smallest weighted error  sum w (B u - want)^2 + eps (u - pref)^2  inside the limits; active-set method, starts from the last answer
function H.solve(ch, n, want, w, Q)
  local HH, g, u, W, eps = Q.H, Q.g, Q.u, Q.W, C.eps
  for i = 1, n do
    local Bi = ch[i].B; local r = HH[i] or {}; HH[i] = r
    local b1, b2, b3, b4, b5, b6 = Bi[1] * w[1], Bi[2] * w[2], Bi[3] * w[3], Bi[4] * w[4], Bi[5] * w[5], Bi[6] * w[6]
    for j = 1, i do local Bj = ch[j].B; local s = b1 * Bj[1] + b2 * Bj[2] + b3 * Bj[3] + b4 * Bj[4] + b5 * Bj[5] + b6 * Bj[6]; r[j] = s; if j < i then HH[j][i] = s end end
    r[i] = r[i] + eps
    local c = ch[i]
    g[i] = b1 * want[1] + b2 * want[2] + b3 * want[3] + b4 * want[4] + b5 * want[5] + b6 * want[6] + eps * c.pref
    local v = clamp(u[i] or c.pref, c.lo, c.hi); u[i] = v
    W[i] = (c.hi - c.lo < 1e-9) and 2 or (v <= c.lo and W[i] == -1 and -1) or (v >= c.hi and W[i] == 1 and 1) or 0
  end
  local L, y, f = Q.L, Q.y, Q.f
  for _ = 1, 2 * n + 4 do
    local m = 0
    for i = 1, n do if W[i] == 0 then m = m + 1; f[m] = i end end
    for a = 1, m do      -- Cholesky of the free part
      local i = f[a]; local La = L[a] or {}; L[a] = La; local Hi = HH[i]
      local s = g[i]; for j = 1, n do if W[j] ~= 0 then s = s - Hi[j] * u[j] end end
      for b = 1, a do local Lb = L[b]; local q = Hi[f[b]]; for k = 1, b - 1 do q = q - La[k] * Lb[k] end
        if b == a then La[a] = sqrt(max(q, 1e-12)) else La[b] = q / Lb[b] end end
      for k = 1, a - 1 do s = s - La[k] * y[k] end; y[a] = s / La[a]
    end
    for a = m, 1, -1 do local s = y[a]; for k = a + 1, m do s = s - L[k][a] * y[k] end; y[a] = s / L[a][a] end
    local st, hit = 1, nil
    for a = 1, m do local i = f[a]; local c = ch[i]; local d = y[a] - u[i]
      if y[a] > c.hi + 1e-9 then local q = (c.hi - u[i]) / d; if q < st then st, hit = q, i end
      elseif y[a] < c.lo - 1e-9 then local q = (c.lo - u[i]) / d; if q < st then st, hit = q, i end end end
    for a = 1, m do local i = f[a]; u[i] = u[i] + (y[a] - u[i]) * st end
    if hit then local c = ch[hit]; if abs(u[hit] - c.hi) < abs(u[hit] - c.lo) then W[hit] = 1; u[hit] = c.hi else W[hit] = -1; u[hit] = c.lo end
    else
      local worst, wi = 1e-7, nil
      for i = 1, n do if W[i] == 1 or W[i] == -1 then local s = -g[i]; local Hi = HH[i]; for j = 1, n do s = s + Hi[j] * u[j] end
        s = s * W[i]; if s > worst then worst, wi = s, i end end end
      if not wi then break end
      W[wi] = 0
    end
  end
  return u
end
local function newQ() return { H = {}, g = {}, u = {}, W = {}, L = {}, y = {}, f = {} } end
-- weights: every axis is measured against what the craft can do about it, then attitude before height before turning before sideways
function H.weights(ch, n, w, r)      -- r: the known abilities (an axis nobody can turn is left alone)
  for a = 1, 6 do
    local s = 0; for i = 1, n do local c = ch[i]; s = s + abs(c.B[a]) * (c.hi - c.lo) end
    s = s * 0.5; w[a] = 0
    if r then s = max(s, 0.5 * r.span[a]) end
    if a == 4 and X.ship then s = min(s, 1.5) end      -- (a propeller far too strong for its ship, a little off the middle: pushing must not look free, or it is used for turning)
    if s > (a <= 3 and 0.004 or 0.02) then w[a] = 1 / (s * s) end
  end
  if X.hang then for a = 1, 2 do if X.hang[a] then w[a] = 0 end end end
  if r and not X.spin then if r.roll < 0.03 then w[1] = 0 end; if r.pitch < 0.03 then w[2] = 0 end; if r.yaw < 0.002 then w[3] = 0 end end
  local kR = r and X.spin and 50 * C.wR or C.wR; local ks = r and X.spin and 1000 or 1      -- (spinning, a push to the side goes round with the craft: nozzles that hold it level by pushing carry it about, 3 m/s in still air)
  w[1], w[2], w[3], w[4], w[5], w[6] = w[1] * kR, w[2] * kR, w[3] * (r and X.spin and 20 * C.wY or r and X.noYaw and (X.noYaw == "lost" and 0.05 or 0.5) or C.wY), w[4] * C.wH * ks, w[5] * C.wH * ks, w[6] * C.wZ
  return w
end

-- ---------------------------------------------------------------- what can this craft do? ---
-- hover trim, spare thrust and authority about every axis, at air pressure p with the engines as they are now
function H.caps(p, sure, room, brief, th)      -- brief: only lift, trim, roll and pitch. th: with the nose up by th (rad)
  local sth, cth = sin(th or 0), cos(th or 0); local E = { sure = sure, noroom = not room, p = p, vf = 0, vb = { 0, 0, 0 }, ub = { sth, 0, cth }, f = {}, slow = 0 }
  local ch, Q, w, ps = {}, newQ(), {}, {}
  local old, r, n, g = {}, {}, 0, S.grav; local gx, gz = g * sth, g * cth
  for _, o in ipairs(A) do E.f[o] = 0.5; for _, t in ipairs(o.tl) do old[t] = t.s; t.s = clamp(th and t.sched and (t.ax[2] >= 0 and th or -th) or 0, t.lo, t.hi) end end
  local want, got = {}, {}
  local function try(tab, keep)      -- best answer to this wish, and how far it is off
    for a = 1, 6 do want[a] = (tab[a] or 0) - ps[a] end
    H.solve(ch, n, want, w, Q)
    for a = 1, 6 do local s = 0; for i = 1, n do s = s + ch[i].B[a] * Q.u[i] end; got[a] = s + ps[a] end
    if keep then for i = 1, n do local c = ch[i]; if not c.t then E.f[c.o] = Q.u[i] end end end
    return got
  end
  X.hang = nil; if X.ship or X.levelOnly then      -- which axes can the lifting engines level by themselves? The others hang like a pendulum
    n = H.columns(E, ch); local m, a1 = { 0, 0, 0 }, { 0, 0 }      -- only what is left when the lift stays the same: one more here, one less there
    for q = 1, 2 do for i = 1, n do local c = ch[i]; if not c.t and abs(c.o.d[3]) > 0.7 then local g = c.hi - c.lo; if q == 1 then m[1] = m[1] + c.B[1] * g; m[2] = m[2] + c.B[2] * g; m[3] = m[3] + c.B[6] * g
      elseif abs(m[3]) > 1e-6 then for a = 1, 2 do a1[a] = a1[a] + abs(c.B[a] - m[a] / m[3] * c.B[6]) * g * 0.3 end end end end end
    X.hang = { a1[1] < 0.15, a1[2] < 0.15 } end
  H.passive(E, ps); r.gas = ps[6] / g
  if #SLOW > 0 then      -- burners carry what the gas does not, the propellers trim
    local z0 = ps[6]; E.slow = 1; H.passive(E, ps); local z1 = ps[6]; r.slowTW = z1 / g
    E.slow = clamp((g - z0) / max(z1 - z0, 1e-6), 0, 1); H.passive(E, ps); r.slow = E.slow
  end
  for _ = 1, 3 do n = H.columns(E, ch); H.weights(ch, n, w); Q.W = {}; try({ 0, 0, 0, gx, 0, gz }, true) end
  r.trim = { got[1], got[2], got[3], got[4], got[5], got[6] }; r.u = {}
  for i = 1, n do if not ch[i].t then r.u[ch[i].o.id] = Q.u[i] end end
  local span = {}; for a = 1, 6 do local s = 0; for i = 1, n do s = s + abs(ch[i].B[a]) * (ch[i].hi - ch[i].lo) * 0.5 end; span[a] = s end
  r.span = span
  local pd = X.ship or X.levelOnly
  local function clean(skip) for a = 1, 3 do if a ~= skip and w[a] > 0 and abs(got[a] - r.trim[a]) > max(0.03 * span[a], 0.01) then return false end end
    return skip ~= 3 or not pd or abs(got[4]) < 0.03 end      -- turning must not cost push
  local function reach(a, sg, hiV)      -- how much of axis a is there while the others stay as they are
    local lo, hi = 0, hiV; local base = a <= 3 and r.trim[a] or 0
    for _ = 1, 9 do local mid = (lo + hi) / 2; local tab = { r.trim[1], r.trim[2], r.trim[3], gx, 0, gz }; tab[a] = (a == 6 and 0 or base) + sg * mid; if th and a == 6 then tab[4], tab[6] = mid * sth, mid * cth end
      Q.W = {}; try(tab); local up = got[4] * sth + got[6] * cth; local d = a == 6 and up or (got[a] - base) * sg
      if clean(a) and d > 0.9 * mid and (a == 6 or up > 0.93 * min(g, r.trim[4] * sth + r.trim[6] * cth)) then lo = mid else hi = mid end end
    return lo
  end
  r.TW = reach(6, 1, 6 * g) / g; if r.TW < 0.02 then r.TW = ps[6] / g end
  r.TW = max(r.TW, r.slowTW or 0)
  if brief then r.roll = min(reach(1, 1, 5), reach(1, -1, 5)); r.pitch = min(reach(2, 1, 5), reach(2, -1, 5)); r.yaw = (r.roll < 0.3 or r.pitch < 0.3) and min(reach(3, 1, 5), reach(3, -1, 5)) or 0; for _, o in ipairs(A) do for _, t in ipairs(o.tl) do t.s = old[t] end end; return r end
  try({ r.trim[1], r.trim[2], r.trim[3], 0, 0, 0 }); r.zlo = got[6] / g      -- the least lift it can have (an airship with too much gas cannot come down)
  r.roll = min(reach(1, 1, 30), reach(1, -1, 30)); r.pitch = min(reach(2, 1, 30), reach(2, -1, 30))
  r.zw = 9; for a = 1, 2 do local y = (a == 1 and r.roll or r.pitch) * 0.5; if y > 0.01 then      -- turning by a sideways push below the centre of mass first drives it the wrong way: how fast (rad/s) may it want to be sideways?
    local tab = { r.trim[1], r.trim[2], r.trim[3], 0, 0, g }; tab[a] = tab[a] + y; Q.W = {}; try(tab); local p1 = got[6 - a]; tab[a] = tab[a] - 2 * y; Q.W = {}; try(tab); local s = (p1 - got[6 - a]) / (2 * y) * (a == 1 and 1 or -1); if s > 0 then r.zw = min(r.zw, sqrt(g / s)) end end end
  local y1, y2 = reach(3, 1, 20), reach(3, -1, 20); if min(y1, y2) < 0.02 and X.caps and (X.caps.yaw or 0) > 0.02 then y1, y2 = reach(3, 1, 0.08), reach(3, -1, 0.08) end; r.yaw = min(y1, y2); do local y = r.yaw * 0.5; if y > 0.01 then Q.W = {}; try({ r.trim[1], r.trim[2], r.trim[3] + y, 0, 0, g }); local a = got[5]; Q.W = {}; try({ r.trim[1], r.trim[2], r.trim[3] - y, 0, 0, g }); r.piv = (a - got[5]) / (2 * y) end end
  r.oneWay = max(y1, y2) > 0.05 and r.yaw < 0.012
  r.fwd, r.back = reach(4, 1, 8), reach(4, -1, 8); r.left, r.right = reach(5, 1, 8), reach(5, -1, 8)
  if X.ship and r.yaw >= 0.012 and max(r.left, r.right) < 0.012 * abs(r.piv or 0) then r.left, r.right = 0, 0 end      -- (engines at the nose or tail alone: what looks like a push to the side is only the turning that the check lets pass)
  local sc, up = 0, 0
  for _, o in ipairs(A) do
    for _, t in ipairs(o.tl) do t.s = old[t]; if t.sched and abs(t.ax[2]) > 0.7 then sc = sc + (E.f[o] or 0) * (o.F or 0) / S.mass; r.sched = t end end
    if o.F and o.health > 0.05 then up = up + (1 - max(o.mn, 0)) * abs(o.G[6]) * o.F / 2 end
  end
  r.zUp = up      -- what the fast engines can do up and down
  if r.sched then local t = r.sched; r.fwd = max(r.fwd, 0.25 * sc); r.back = max(r.back, sc * sin(clamp(t.ax[2] >= 0 and -t.lo or t.hi, 0, 0.2))) end
  -- lift that points up in the world and sits above the centre of mass holds the craft upright like a pendulum
  local pend = 0; for _, s in ipairs(X.stat) do pend = pend + s.f * p ^ s.pexp * s.pos[3] end
  for _, o in ipairs(SLOW) do pend = pend + o.max * p ^ o.pexp * (E.slow or 0) * o.pos[3] end
  local lx, ly, sF = 0, 0, 0
  for _, o in ipairs(A) do local function one(q, u) local F = (q.F or 0) * u * (q.d or q.dir)[3]; if q.level then pend = pend + F * q.pos[3] end; sF = sF + F; lx = lx + F * q.pos[1]; ly = ly + F * q.pos[2] end
    if o.F and o.dir[3] > 0.3 then local u = E.f[o] or 0; one(o, u); for _, q in ipairs(o.slaves) do one(q.o, u) end end end
  r.pend = pend / (S.mass * g)      -- metres of pendulum
  if sF > 0 then r.lx, r.ly = lx / sF, ly / sF end
  local cx, cy, cF = 0, 0, 0; for _, o in ipairs(A) do if o.F and o.health > 0.05 and o.dir[3] > 0.3 then cx = cx + o.F * o.pos[1]; cy = cy + o.F * o.pos[2]; cF = cF + o.F end end; r.cF = cF; if cF > 0 then r.cx, r.cy = cx / cF, cy / cF end      -- where the lift sits with all engines alike
  if pd and r.pend > 0 then      -- engines far below or above the centre of mass (and of the drag) tip a hanging craft over: no more push than 12 degrees of lean
    local dp = craft.drag and craft.drag.pos and vec(craft.drag.pos)[3] - X.dcom[3] or 0
    local function cut(ax) local F, z = 0, 0; for i = 1, n do local c = ch[i]; if not c.t then local b = abs(c.B[ax]) * (c.hi - c.lo); F = F + b; z = z + b * c.o.pos[3] end end; if F <= 0 then return 99 end; z = z / F; r[ax] = z; return g * r.pend * sin(rad(12)) / max(abs(z), abs(dp - z), 0.05) end
    local c4, c5 = cut(4), cut(5); if not X.hang[2] then c4 = 99 end; if not X.hang[1] then c5 = 99 end; r.leanCut = r.fwd > 1.5 * c4 and r.fwd > 0.1; r.fwd, r.back, r.left, r.right = min(r.fwd, c4), min(r.back, c4), min(r.left, c5), min(r.right, c5)
  end
  return r
end
-- plain words: can it fly, and if not, why not. Refuses only what is hopeless even if thrust and mass in the file are wrong by a fifth each;
-- the rest is decided by the run-up on the ground (full power, does it lift?).
function H.spare(p)      -- engines so strong that their smallest step throws the airship about stay off while the others can do it
  X.spare = nil; if not X.ship then return end
  local r = H.caps(p or S.press, true); local L = {}
  local function enough() local q = H.caps(p or S.press, true); local side = q.fwd > 0.1 and q.back > 0.1 and q.yaw > 0.05 and 1 or 0
    return q.TW >= min(r.TW, 1.3) and q.yaw >= min(r.yaw, 0.12) and q.fwd >= min(r.fwd, 1) and q.back >= min(r.back, 1) and max(q.left, q.right) + side >= min(max(r.left, r.right), 0.1) and q.roll >= min(r.roll, 0.1) and q.pitch >= min(r.pitch, 0.1) end
  for _, o in ipairs(A) do if o.F and o.steps > 0 and o.mn >= 0 and o.health > 0 and o.F / o.steps / S.mass > 0.2 then L[#L + 1] = o end end
  for _, k in ipairs({ 4, 2 }) do local n = 0; for _, o in ipairs(L) do if abs(o.dir[1]) > 0.7 == (k == 4) then o.health = 0; n = n + 1 end end      -- first all that push the same way, together
    if n > 0 and not enough() then for _, o in ipairs(L) do if abs(o.dir[1]) > 0.7 == (k == 4) then o.health = 1 end end end end
  for _, o in ipairs(L) do if o.health > 0 then o.health = 0; if not enough() then o.health = 1 end end; if o.health == 0 then X.spare = X.spare or {}; X.spare[#X.spare + 1] = o end end
end
local function hopeless(c, m)      -- nothing holds it level any more
  local t, sp = c.trim, c.span; return abs(t[1]) > 0.1 * sp[1] + 0.05 or abs(t[2]) > 0.1 * sp[2] + 0.05 or not X.lvRoll and c.roll < (m or 0.05) or not X.lvPitch and c.pitch < (m or 0.05) or c.TW < 1.03      -- (rotors on a hinge hold that axis level even when nothing else can)
end
function H.spinPlan(a1, a2, yaw)      -- how to balance about one axis (a1, a2) while the spin builds up: the best answer (least squares over time, worked out backwards) for every spin rate
  local J, h = X.J, 0.05; local Ja, Jb, Jz = J[1][1] * a1 * a1 + J[2][2] * a2 * a2, J[1][1] * a2 * a2 + J[2][2] * a1 * a1, J[3][3]
  local P, K = {}, {}; for i = 1, 5 do P[i] = {}; for j = 1, 5 do P[i][j] = i == j and 1 or 0 end end
  local n = 0; local w = C.spin; local lag = X.G.Ta
  while w > 0 or n < 120 do n = n + 1; if n > 120 then w = max(w - 0.8 * yaw * h, 0) end
    local M = { { 1, w * h, h, 0, 0 }, { -w * h, 1, 0, h, 0 }, { 0, 0, 1, (Jb - Jz) / Ja * w * h, h }, { 0, 0, (Jz - Ja) / Jb * w * h, 1, 0 }, { 0, 0, 0, 0, 1 - h / lag } }; local b = h / lag      -- lean a, lean b, turn a, turn b, engine
    local V = {}; for i = 1, 5 do V[i] = {}; for j = 1, 5 do local q = 0; for k = 1, 5 do q = q + P[i][k] * M[k][j] end; V[i][j] = q end end
    local s = C.sR + b * b * P[5][5]; local g = {}; for j = 1, 5 do g[j] = b * V[5][j] / s end
    local N = {}; for i = 1, 5 do N[i] = {}; for j = 1, 5 do local q = i == j and (i <= 2 and C.sQ or i <= 4 and 1 or 0) or 0; for k = 1, 5 do q = q + M[k][i] * V[k][j] end; N[i][j] = q - g[i] * g[j] * s end end; P = N
    K[floor(w * 10 + 0.5)] = g
  end
  local last = K[floor(C.spin * 10 + 0.5)]; for i = floor(C.spin * 10 + 0.5), 0, -1 do K[i] = K[i] or last; last = K[i] end
  return { a1, a2, K }
end
function H.plan()      -- on the ground: what if one lift engine dies? Often the one opposite has to be switched off as well, then the rest can hold it level (worked out now, there is no time for it when it happens)
  X.noSpare = nil; X.lowCtl = nil; local L = {}; for _, o in ipairs(A) do o.plan = nil; o.cut = nil; o.spin = nil; o.nose = nil; if o.dir[3] > 0.5 and not o.surf and o.health > 0.05 then L[#L + 1] = o end end
  if X.ship or #L == 0 or #L > 8 then return end
  local hang = X.hang; if X.levelOnly or X.lvRoll or X.lvPitch or #L == 1 then      -- it hangs under its rotors: only the lift counts
    for _, o in ipairs(L) do o.health = 0; if #L == 1 or H.caps(S.press, true, nil, true).TW < 1.03 then X.noSpare = X.noSpare or {}; X.noSpare[#X.noSpare + 1] = tostring(o.id) end; o.health = 1 end
    if not X.levelOnly and #L > 2 then for _, o in ipairs(L) do if abs(o.pos[X.lvRoll and 1 or 2]) > 0.5 then      -- rotors on a hinge: with the one opposite switched off the pushers hold the rest level evenly to both sides. Left on it pushes one way only, and the craft wanders off with every swing
      o.health = 0; local c = H.caps(S.press, true, nil, true); local q, qd = nil, 0; for _, e in ipairs(L) do local d = o.pos[1] * e.pos[1] + o.pos[2] * e.pos[2]; if d < qd - 0.01 then q, qd = e, d end end
      if q and abs(c.trim[4]) + abs(c.trim[5]) > 0.5 then q.cut = true; local c2 = H.caps(S.press, true, nil, true); q.cut = nil; if c2.TW > 1.2 and H.hold(c2) > 0.8 and H.hold(c2) > 0.8 * H.hold(c) then o.plan = q end end; o.health = 1 end end end
    X.hang = hang; return end
  for _, o in ipairs(L) do
    o.health = 0; local c = H.caps(S.press, true, nil, true); local ok = not hopeless(c, 0.3); o.fm = min(c.roll, c.pitch); local q, qd = nil, 0
    for _, e in ipairs(L) do local d = o.pos[1] * e.pos[1] + o.pos[2] * e.pos[2]; if d < qd - 0.01 then q, qd = e, d end end
    local side = abs(c.trim[4]) + abs(c.trim[5]); if q and (not ok or min(c.roll, c.pitch) < 0.7 or side > 0.5) then q.cut = true; local c2 = H.caps(S.press, true, nil, true); q.cut = nil
      if not hopeless(c2, 0.3) and (not ok or min(c2.roll, c2.pitch) > min(c.roll, c.pitch) - 0.05 or min(c2.roll, c2.pitch) > 0.7 and abs(c2.trim[4]) + abs(c2.trim[5]) < side) then ok = true; o.plan = q; o.fm = min(c2.roll, c2.pitch)
      elseif not ok and #L == 4 and c2.yaw > 0.2 and c2.TW > 0.8 and abs(c2.trim[1]) + abs(c2.trim[2]) < 0.15 then      -- two engines level it about one axis only: spinning slowly it can use that one for both
        local a1, a2 = 0, 0; for _, e in ipairs(L) do if e ~= o and e ~= q then a1, a2 = e.G[1] * e.F - a1, e.G[2] * e.F - a2 end end
        local m = sqrt(a1 * a1 + a2 * a2); if m > 1 then o.plan = q; o.spin = H.spinPlan(a1 / m, a2 / m, c2.yaw); ok = c2.TW > 1.05 and c2.yaw > 1.2 end end end
    if not ok then local sw; for _, e in ipairs(L) do for _, t in ipairs(e.tl) do sw = sw or e.health > 0.05 and t.sched end end; local be = 2      -- engines that swivel far: hanging nose up (or down) their pull may still go through the centre of mass
      if sw then local x = 0; for _, e in ipairs(L) do x = x + e.pos[1] * e.max * e.health end; for i = (x > 0 and 1 or -11), (x > 0 and 11 or -1) do do local c3 = H.caps(S.press, true, nil, true, i * 0.1); local e = abs(c3.trim[4] - S.grav * sin(i * 0.1)) + abs(c3.trim[5]); if not hopeless(c3) and e < be then be = e; o.nose = i * 0.1; ok = c3.TW > 1.05 end end end end end
    if not ok then X.noSpare = X.noSpare or {}; X.noSpare[#X.noSpare + 1] = tostring(o.id)
    elseif o.spin or o.fm < 0.55 then X.lowCtl = X.lowCtl or {}; X.lowCtl[#X.lowCtl + 1] = tostring(o.id) end      -- in the real game 0.40 tipped over and crashed, 0.75 stayed level (2026-12-23)
    o.health = 1
  end
  X.hang = hang
end
function H.check(p)
  if M.phase == "PARKED" then X.gndY = S.y end
  local r = H.caps(p or S.press, true)
  for _, o in ipairs(A) do if o.room then local gr = X.hang; r.jet = H.caps(p or S.press, true, true).TW; X.jetTW = r.jet; X.hang = gr; break end end
  local why, warn = nil, {}
  local slack = K.tuned and 1.12 or 1.5
  local ship, TW = X.ship, r.TW
  local t, sp = r.trim, r.span
  X.pendulum = r.pend > 0.15 and (ship or X.levelOnly)
  local function off(a) return abs(t[a]) > max(0.12 * sp[a], 0.05) end
  X.sideE = false; for _, o in ipairs(A) do if o.dir and abs(o.dir[2]) > 0.7 and not o.surf then X.sideE = true end end
  if H.bad then why = "NOT CONNECTED: " .. table.concat(H.bad, ", ") .. ". Check their wires and modems"
  elseif #A + #SLOW == 0 then why = "NO ENGINES IN THE CRAFT FILE"
  elseif TW * slack < 1 and (r.cF or 0) > S.mass * S.grav and min(r.roll, r.pitch) < 0.06 and not (X.sideE or X.levelOnly or X.lvRoll) then      -- strong enough all together, but not in balance
    local cx, cy = r.cx, r.cy; local p = abs(cx) >= abs(cy)
    why = fmt("%s HEAVY: the centre of mass is %.1f blocks %s the lift, more than the engines can balance", p and (cx < 0 and "NOSE" or "TAIL") or cy > 0 and "RIGHT SIDE" or "LEFT SIDE", p and abs(cx) or abs(cy), p and (cx < 0 and "ahead of" or "behind") or "off")
    if max(abs(cx), abs(cy)) <= 1 then why = fmt("CANNOT HOLD ITSELF LEVEL: nothing on board can %s it. Give the engines on both sides separate controls", r.roll < r.pitch and "roll" or "pitch") end
  elseif TW * slack < 1 and r.u and (r.cF or 0) > S.mass * S.grav then why = "IT WOULD SPIN: the side propeller runs together with the rotor, so nothing can hold the nose. Give it its own motor or a gearshift"
  elseif TW * slack < 1 then why = fmt("TOO HEAVY: the engines lift only %d %% of its weight here. Remove weight or add lift", floor(TW * 100))
  elseif X.pendulum then      -- it hangs under its lift: leaning = offset / height of the lift
    local gx, gy = 0, 0; for _, L in ipairs({ X.stat, SLOW }) do for _, o in ipairs(L) do local F = (o.f0 or 0); F = o.slow and o.max * S.press ^ o.pexp * (r.slow or 0) or o.f; gx = gx + F * o.pos[1]; gy = gy + F * o.pos[2] end end
    if not ship then gx, gy = (r.lx or 0) * S.mass * S.grav, (r.ly or 0) * S.mass * S.grav end
    local lp, lr = deg(atan2(gx / (S.mass * S.grav), r.pend)), deg(atan2(gy / (S.mass * S.grav), r.pend))
    if abs(lp) > 15 and r.pitch < 0.03 or abs(lr) > 15 and r.roll < 0.03 then why = fmt("%s HEAVY: it would hang %d degrees crooked. Move weight or lift", abs(lp) > abs(lr) and (lp < 0 and "NOSE" or "TAIL") or (lr > 0 and "RIGHT SIDE" or "LEFT SIDE"), round(max(abs(lp), abs(lr))))
    elseif max(abs(lp), abs(lr)) > 5 then warn[#warn + 1] = fmt("HANGS %d DEGREES CROOKED", round(max(abs(lp), abs(lr)))) end
  elseif r.roll < 0.06 or r.pitch < 0.06 or off(1) or off(2) then
    local lx, ly = r.lx or 0, r.ly or 0; local cx, cy = r.cx or 0, r.cy or 0
    if (off(1) or off(2)) and abs(lx) + abs(ly) > 0.25 then
      if off(2) and abs(t[2]) * sp[1] >= abs(t[1]) * sp[2] or abs(ly) < 0.1 then why = fmt("%s HEAVY: the centre of mass is %.1f blocks %s the lift, more than the engines can balance", lx < 0 and "NOSE" or "TAIL", abs(lx), lx < 0 and "ahead of" or "behind")
      else why = fmt("%s SIDE HEAVY: the centre of mass is %.1f blocks off the lift, more than the engines can balance", ly > 0 and "RIGHT" or "LEFT", abs(ly)) end
    elseif abs(cx) > 1 and r.pitch < 0.06 and abs(cx) >= abs(cy) then why = fmt("%s HEAVY: the centre of mass is %.1f blocks %s the lift, more than the engines can balance", cx < 0 and "NOSE" or "TAIL", abs(cx), cx < 0 and "ahead of" or "behind")
    elseif abs(cy) > 1 and r.roll < 0.06 then why = fmt("%s SIDE HEAVY: the centre of mass is %.1f blocks off the lift, more than the engines can balance", cy > 0 and "RIGHT" or "LEFT", abs(cy))
    else why = fmt("CANNOT HOLD ITSELF LEVEL: nothing on board can %s it. Give the engines on both sides separate controls", r.roll < r.pitch and "roll" or "pitch") end
  end
  if not why and r.jet and r.jet < 1.03 then why = fmt("THE JETS NEED FREE ROOM BELOW: standing here they give only %d %% of the lift it needs. Longer landing gear or stronger jets", floor(r.jet * 100)) end
  if not why and abs(t[3]) > max(0.35 * sp[3], 0.12) then why = "IT WOULD SPIN: nothing balances the turning force of the rotor. Add a side propeller or a second rotor that turns the other way" end
  local side = max(r.left, r.right)
  if not why and (craft.gyro or X.levelOnly) and not ship and max(r.fwd, side) < 0.12 then why = "CANNOT TRAVEL: " .. (craft.gyro and "the gyroscope" or "the self-levelling rotor") .. " keeps it upright, so it cannot lean to move. Add propellers that push forward" end
  if not why and craft.gyro and not X.pendulum then warn[#warn + 1] = "THE GYROSCOPE FIGHTS THE COMPUTER: IT MOVES WITHOUT LEANING" end
  if not why and TW < 1.15 and not ship then warn[#warn + 1] = fmt("LITTLE SPARE THRUST (%d %%): THE RUN-UP DECIDES", floor(TW * 100 - 100)) end
  if not why and ship and r.zlo > 1.02 then why = "TOO MUCH GAS: it would rise and never come down. Add weight or remove lift" end
  if r.yaw < 0.012 then r.noYaw = true
    if (ship or X.levelOnly or X.lvRoll) and side < 0.05 then why = why or r.oneWay and "IT ONLY TURNS ONE WAY: let the side propeller run backwards too (or add a second one that pushes the other way)" or "CANNOT STEER: no way to turn or to move sideways. Add a side propeller at the nose or tail"
    else warn[#warn + 1] = "CANNOT TURN: IT FLIES IN ANY DIRECTION WITHOUT TURNING" end
  elseif r.yaw < 0.08 then warn[#warn + 1] = "TURNS SLOWLY" end
  if ship and max(r.fwd, r.back, side) < 0.01 then warn[#warn + 1] = "NO DRIVE: IT ONLY GOES UP AND DOWN" end
  if r.leanCut then warn[#warn + 1] = "ENGINES FAR FROM THE CENTRE OF MASS: ONLY GENTLE PUSH, OR IT TIPS OVER" end
  if X.noSpare then local n = 0; for _, o in ipairs(A) do if o.dir[3] > 0.5 and not o.surf then n = n + 1 end end
    warn[#warn + 1] = "NO SPARE LIFT: IF " .. (#X.noSpare >= n and (n > 1 and "ONE LIFT ENGINE" or "THE LIFT ENGINE") or table.concat(X.noSpare, " OR "):upper()) .. " FAILS IT CRASHES" end
  if not why and not ship and not X.levelOnly and not X.pendulum and not craft.gyro then local w = min(r.roll, r.pitch)      -- in the simulator such a helicopter never settled when the server paused twice a second
    if w < 0.35 then warn[#warn + 1] = fmt("WEAK %s CONTROL: SHAKY WHEN THE SERVER LAGS", r.pitch < r.roll and "PITCH" or "ROLL") end end
  if X.lowCtl and not X.noSpare then warn[#warn + 1] = "IF A LIFT ENGINE FAILS IT MAY TIP OVER: SIX ENGINES, OR HANG THE NOZZLES LOWER" end
  r.ok = why == nil; r.why = why; r.warn = warn; H.chk = r
  return r
end

-- ---------------------------------------------------------------- gains from the craft's own numbers ---
function H.hold(r) return min(X.lvRoll and 9 or r.roll, X.lvPitch and 9 or r.pitch) end      -- how strongly it can level itself (an axis that rotors on a hinge level by themselves does not count)
function H.tune()
  local r = X.caps; X.weak = X.anyDead and H.hold(r) < 1.2 and not X.pendulum; local sw = false; for _, o in ipairs(A) do if #o.tl > 0 and o.dir[3] > 0.5 and o.health > 0.05 then sw = true end end
  X.weakN = X.weak and sw and (r.zw or 9) < 9; X.push2 = X.anyDead and not sw and not X.pendulum and (r.zw or 9) < 4      -- (push2: only the pushers still hold the nose up or down. They cannot also drive it: it flies by leaning, and gently)
  X.crip = X.weak or X.push2
  local function lag(row)      -- how slow are the engines that matter for this axis
    local s, k = 0, 0
    for i = 1, X.nc or 0 do local c = X.ch[i]; local b = abs(c.B[row]) * (c.hi - c.lo); local t = c.o.tau0 * K.tauK
      if c.t then t = max(c.t.tau * (K.tauT or 1), 0.075 / max(c.t.rate, 0.05)) end
      s = s + b * max(0.02 + X.hold, t / 3); k = k + b end
    return k > 0 and s / k or 0.3
  end
  X.hold = X.hold or 0.05; local base = 0.6 * max(C.delay, K.tuned and 0 or 0.15 * exp(-(X.sure or 0) / 1.2)) + 1.0 * X.hold      -- the very first seconds in the air: nobody knows yet how late it answers, so gently
  local Ta = max(lag(1), lag(2)) + base; local Ty = lag(3) + base; local Tz = lag(6) + base
  local G = X.G or {}; X.G = G
  G.Ta, G.Tz, G.Ty = Ta, Tz, Ty
  G.kr = 1 / (2 * Ta); G.ka = G.kr / 2; G.kv = 1 / (2 / G.ka + 1.5 * (X.ahead or 0.1))
  G.kvm = nil; if min(r.roll, r.pitch) < 1.2 and not X.ship and not X.levelOnly and not X.lvRoll and not X.lvPitch and min(r.fwd, r.back, r.left, r.right) < 0.6 then G.kvm = 1 / (C.kL * sqrt(0.12 / (0.45 * max(min(r.roll, r.pitch), 0.02)))); G.kv = min(G.kv, G.kvm) end      -- (a craft of 100 m needs seconds for every lean however quick its engines are: it circled round the pad)
  G.kp = G.kv / 2.4
  G.kry = min(1 / (2 * Ty), max(0.3, r.yaw / 0.06)); G.kay = G.kry / 2.5
  G.kvz = 1 / (2.2 * Tz); G.kpz = G.kvz / 2.5
  G.ob = clamp(1.0 / Ta, 0.8, 5); G.oby = clamp(0.8 / Ty, 0.5, 3); G.obl = clamp(G.ka, 0.25, 1.2); G.obz = clamp(G.kvz, 0.3, 2)
  G.kvd = nil
  if max(r.fwd, r.left) > 0.12 or X.ship or X.levelOnly then      -- sideways force without leaning
    local Tf = max(lag(4), lag(5)) + base + (r.sched and 0.5 or 0); G.kvd = min(1 / (2.5 * Tf), X.ship and 0.35 or 0.6)
    if X.pendulum then G.wn = sqrt(S.mass * S.grav * r.pend / max(X.J[1][1], X.J[2][2])); G.kvd = min(G.kvd, 0.35 * G.wn) end      -- slower than it swings
  end
  if G.kvd and not X.ship and (X.levelOnly or X.lvRoll) and r.left < 0.05 then G.kvd = min(G.kvd, 1 / (1.2 * 2 * sqrt(1.57 / (0.6 * max(r.yaw, 0.01))))) end      -- it must turn before it can push: not faster than it turns
  if X.weak then G.kv = min(G.kv, X.spin and 0.2 or C.wkv * r.zw); G.kp = G.kv / 3; G.kvd = nil end      -- balances on what is left: moves gently
  if X.push2 then G.kv = min(G.kv, C.wkv * r.zw); G.kp = G.kv / 3; G.kvd = nil end
  G.slowOnly = #SLOW > 0 and r.zUp < 0.15
  if G.slowOnly then local Ts = 1.3 + base; G.kvz = 1 / (2.4 * Ts); G.kpz = G.kvz / 3; G.obz = 0.25 end
end
function H.recap(full)      -- limits for the way ahead
  if full then X.caps = H.caps(S.press, nil, nil, nil, X.nose); X.capP = S.press; if X.nose then local r = X.caps; r.fwd, r.back, r.left, r.right = 0, 0, 0, 0 end end
  local r = X.caps; local g = S.grav; local TW = r.TW
  X.pendulum = r.pend > 0.15 and (X.ship or X.levelOnly)
  X.tiltMax = min(X.lim.tilt, math.acos(clamp(1.05 / max(TW, 1.06), 0.7, 1)) + 0.03, 1.2 * max(min(r.roll, r.pitch), 0.05))
  if X.ship or X.levelOnly or craft.gyro then X.tiltMax = 0 elseif X.anyDead and H.hold(r) < 1.2 then X.tiltMax = X.spin and 0.12 or min(X.tiltMax, min(C.wtilt * H.hold(r), 0.2) + (abs(r.trim[4]) + abs(r.trim[5])) / g) end; if X.push2 and not X.weak then X.tiltMax = min(X.tiltMax, C.p2t + (abs(r.trim[4]) + abs(r.trim[5])) / g) end
  local q, qt = 1e-6, 0; for _, o in ipairs(A) do local f = o.G and abs(o.G[6]) * (o.F or 0) or 0; q = q + f; qt = qt + f * o.tau0 end; X.zTau = qt / q * K.tauK      -- how late the lift follows
  X.up = clamp((TW - 1) * g * 0.5, 0.15, 3); if #SLOW > 0 then X.up = r.zUp > 0.15 and clamp(0.5 * r.zUp, 0.05, 1.5) or 0.12 end
  if X.wing then local w = X.wing; X.alMax = rad(w.alMax or 8); X.Vs = S.mass * g / (S.press * (w.A + w.B * sin(X.alMax)))
    X.winged = X.Vs < 0.85 * X.lim.speed and r.fwd > 0.3; X.vc = X.lim.speed
    if not X.limV and r.fwd > 0.3 then      -- nobody gave a speed: the one that suits the wing. Much faster and it lifts more than the weight even with the nose down: the lift engines idle and only the pusher is left to hold the nose
      local v = min(1.6 * X.Vs, S.mass * g / (S.press * max(w.A - 0.06 * w.B, 0.3 * w.A)), 0.7 * r.fwd / ((craft.drag or {}).f and craft.drag.f * S.press / S.mass + 0.09 or 0.12))
      X.winged = v > 1.2 * X.Vs and v < 25; if X.winged then X.vc = v end end end
  H.tune()
end
function H.ceiling()      -- the height where 8 % spare lift is left
  if not X.airP then return nil end
  local p0 = S.press; local y = S.y
  while y < 600 do local TW = 0
    if #SLOW > 0 or X.stat[1] then local q = H.caps(max(X.airP(y), 0.01)); TW = q.TW else TW = X.caps.TW * (X.airP(y) / p0) ^ (A[1] and A[1].pexp or 1) end
    if TW < C.minTW then break end; y = y + 10 end
  return y
end

-- ---------------------------------------------------------------- reading the world ---
local raw = {}
H.raw = raw
function H.reads(fns)
  fns[#fns + 1] = function() raw.pose = sublevel.getLogicalPose() end
  fns[#fns + 1] = function() raw.vel = sublevel.getLinearVelocity() end
  fns[#fns + 1] = function() local ok, w = pcall(sublevel.getAngularVelocity); raw.om = ok and w or nil end
  if S.n % 20 == 0 then fns[#fns + 1] = function() local ok, p = pcall(aerodynamics.getAirPressure, S.x, S.y, S.z); if ok and tonumber(p) then S.press = max(p, 0.02) end end end
  if S.n % 200 == 199 then fns[#fns + 1] = H.readMass end
end
function H.step(t)      -- the time that passed for the aircraft since the last reading
  local dt = X.tPrev and t - X.tPrev or 0.05; X.tPrev = t; H.paceTick(t); return clamp(dt, 0.01, 0.6)
end
-- real seconds in a second of the game, the mean of the last minute or so (FR.paceTick in fms.lua does the same): only for times that a person reads
function H.paceTick(t)
  local P, r = H.pc, os.epoch("utc") / 1000; if not P then H.pc = { r = r, t = t, R = 0, G = 0 }; return end
  local dr, dg = r - P.r, t - P.t; if dg <= 0 and dr >= 0 and dr <= 10 then return end
  P.r, P.t = r, t; if dr < 0 or dr > 10 or dg <= 0 then return end
  local k = exp(-dr / 60); P.R, P.G = P.R * k + dr, P.G * k + dg; if P.G >= 3 then local f = P.R / P.G; H.pcF = abs(f - 1) < 0.04 and 1 or clamp(f, 0.05, 50) end
end
function H.rt(s) return s and (C.gt and s or s * (H.pcF or 1)) end
function H.update()
  local P, v = raw.pose, raw.vel; if not P or not v then return false end
  local p, q = P.position, P.orientation
  local w, x, y, z = q.a or q.w, q.v and q.v.x or q.x, q.v and q.v.y or q.y, q.v and q.v.z or q.z
  local t = H.clock(); local dt = H.step(t)
  S.dt = dt; S.t = S.t + dt; S.n = S.n + 1; S.clk = t
  X.hold = (X.hold or 0.05) + (min(dt, 0.4) - (X.hold or 0.05)) * (1 - exp(-dt / 8)); X.dtM = (X.dtM or 0.05) + (dt - (X.dtM or 0.05)) * 0.02      -- how long a command stays on, seen from the aircraft (lost frames count by their length), and the plain mean of the frames
  X.dtS = (X.dtS or 0.05) + (dt - (X.dtS or 0.05)) * (1 - exp(-dt / 4))      -- how coarse time is, over the last seconds: one long pause must not make it sluggish for a minute
  S.x, S.y, S.z, S.vx, S.vy, S.vz = p.x, p.y, p.z, v.x, v.y, v.z
  local function qr(a)
    local cx, cy, cz = y * a[3] - z * a[2], z * a[1] - x * a[3], x * a[2] - y * a[1]
    return { a[1] + 2 * (w * cx + y * cz - z * cy), a[2] + 2 * (w * cy + z * cx - x * cz), a[3] + 2 * (w * cz + x * cy - y * cx) }
  end
  local F, L, U = qr(X.fwd), qr(X.left), qr({ 0, 1, 0 })
  S.F, S.L, S.U = F, L, U
  S.hdg = deg(atan2(F[1], -F[3])) % 360; S.pitch = deg(math.asin(clamp(F[2], -1, 1))); S.roll = deg(atan2(L[2], U[2]))
  S.tilt = deg(math.acos(clamp(U[2], -1, 1)))
  -- turn rates: from the attitude itself, and from the game; the game's own value is used in the frame of reference that agrees
  local om = X.om or { 0, 0, 0 }
  if X.q then
    local w1, x1, y1, z1 = X.q[1], -X.q[2], -X.q[3], -X.q[4]
    local rw = w1 * w - x1 * x - y1 * y - z1 * z
    local rx, ry, rz = w1 * x + x1 * w + y1 * z - z1 * y, w1 * y - x1 * z + y1 * w + z1 * x, w1 * z + x1 * y - y1 * x + z1 * w
    local k = (rw < 0 and -2 or 2) / dt; rx, ry, rz = rx * k, ry * k, rz * k
    local fw, lf = X.fwd, X.left
    om = { rx * fw[1] + rz * fw[3], rx * lf[1] + rz * lf[3], ry }
    if raw.om then
      local o = raw.om
      local a = { o.x * F[1] + o.y * F[2] + o.z * F[3], o.x * L[1] + o.y * L[2] + o.z * L[3], o.x * U[1] + o.y * U[2] + o.z * U[3] }
      local b = { o.x * fw[1] + o.z * fw[3], o.x * lf[1] + o.z * lf[3], o.y }
      local mag = abs(om[1]) + abs(om[2]) + abs(om[3])
      if mag > 0.06 then
        local ea, eb = 0, 0; for i = 1, 3 do ea = ea + abs(a[i] - om[i]); eb = eb + abs(b[i] - om[i]) end
        X.ea = (X.ea or 0) * 0.98 + ea / mag; X.eb = (X.eb or 0) * 0.98 + eb / mag; X.en = (X.en or 0) * 0.98 + 1
      end
      local ea, eb, en = X.ea or 0, X.eb or 0, X.en or 0
      if o.x == 0 and o.y == 0 and o.z == 0 then om = om      -- the server rounds slow turning down to nothing: take it from the attitude
      elseif en > 8 and min(ea, eb) / en < 0.5 then om = ea <= eb and a or b; X.src = ea <= eb and "world" or "body" else X.src = "attitude" end
    end
  end
  X.q = { w, x, y, z }; X.om = om
  S.p, S.q, S.r = deg(om[1]), -deg(om[2]), -deg(om[3])
  S.gs = sqrt(v.x * v.x + v.z * v.z); S.V = sqrt(S.gs ^ 2 + v.y * v.y); S.vs = v.y
  S.trk = S.gs > 0.5 and deg(atan2(v.x, -v.z)) % 360 or S.hdg
  S.vb = { v.x * F[1] + v.y * F[2] + v.z * F[3], v.x * L[1] + v.y * L[2] + v.z * L[3], v.x * U[1] + v.y * U[2] + v.z * U[3] }
  return true
end

-- ---------------------------------------------------------------- the model runs along: forces, disturbance, prediction ---
local function stepAct(o, u, h)      -- returns the mean force share during h
  local f0 = o.fs
  if o.gas then      -- hot air: fast near the target, slow far away (the mod's own law)
    local n = clamp(round(h * 20), 1, 5); local f = f0; for _ = 1, n do local d = min(u, o.cap) - f; f = f + d / 180 * (1 + 5 / (1 + 3 * (d / (0.05 * o.cap)) ^ 2)) * h * 20 / n end
    o.fs = f; return (f0 + f) / 2
  end
  local tau = o.tau0 * (o.slow and 1 or K.tauK); local e = exp(-h / tau); o.fs = u + (f0 - u) * e
  return u + (f0 - u) * tau / h * (1 - e)
end
local function stepTilt(t, u, h) local d = (u - t.ss) * (1 - exp(-h / (t.tau * (K.tauT or 1)))); t.ss = clamp(t.ss + clamp(d, -t.rate * h, t.rate * h), t.lo, t.hi) end
-- run the engine models over [a, b] with the commands in the order they were sent. A command leaves at the start of the next frame (late, when the server loses frames) and works C.delay - 0.05 later
function H.runModel(a, b, shafts)
  local q = X.hist; local tt = a; local D = C.delay - 0.05
  for i = 1, #A do local o = A[i]; o.sum = 0; for j = 1, #o.tl do o.tl[j].sum = 0 end end; for i = 1, #SLOW do SLOW[i].sum = 0 end
  local i = 1; while q[i + 1] and q[i + 1].t + D <= tt + 1e-6 do i = i + 1 end
  while tt < b - 1e-6 do
    local c = q[i]; local e = q[i + 1] and min(q[i + 1].t + D, b) or b
    local h = e - tt; if h > 1e-6 then
      for k = 1, #A do local o = A[k]; o.sum = o.sum + stepAct(o, c and c.u[k] or 0, h) * h; for j = 1, #o.tl do local t = o.tl[j]; local s0 = t.ss; stepTilt(t, c and c.s[k][j] or 0, h); t.sum = t.sum + (s0 + t.ss) / 2 * h end end
      for k = 1, #SLOW do local o = SLOW[k]; o.sum = o.sum + stepAct(o, c and c.w[k] or 0, h) * h end
      if shafts then for k = 1, #SH do local s = SH[k]; s.f = s.f + ((c and c.sh and c.sh[k] or 0) - s.f) * (1 - exp(-h / s.tau)) end end
    end
    tt = e; i = i + 1
  end
  local h = max(b - a, 1e-6); for k = 1, #A do local o = A[k]; o.mean = o.sum / h; for j = 1, #o.tl do o.tl[j].mean = o.tl[j].sum / h end end; for k = 1, #SLOW do SLOW[k].mean = SLOW[k].sum / h end
end
function H.modelAcc(E, out)      -- the six accelerations the model expects now
  H.passive(E, out)
  for i = 1, #A do local o = A[i]; if o.G and o.health > 0.05 then local F = o.F * o.mean; local G = o.G; for a = 1, 6 do out[a] = out[a] + G[a] * F end
    for _, w in ipairs(o.slaves) do local q = w.o; local F2 = q.F * o.mean; for a = 1, 6 do out[a] = out[a] + q.G[a] * F2 end end end end
  return out
end
-- how late does a command really arrive? For every delay from 0.05 to 0.6 s a small observer runs along that expects the engines to answer that late;
-- the one that predicts the turning best is right. Works all the time, from the first moment in the air (relays, routers, long shafts, old readings: together they make 0.05 to 0.5 s)
local ND = 12
function H.lagWatch(a, gy)
  local W = X.lw; if not W then W = { t = {}, I = { {}, {}, {} }, s = { 0, 0, 0 }, w = {}, d = {}, J = {}, T = 0 }; for j = 1, ND + 1 do W.w[j] = { X.om[1], X.om[2], X.om[3] }; W.d[j] = { X.d[1], X.d[2], X.d[3] }; W.J[j] = 0 end; X.lw = W end
  local dt, om, sp = S.dt, X.om, X.caps.span; local c = X.hist[#X.hist - 1]; local pas, inc = X.lp or {}, X.li or {}; X.lp, X.li = pas, inc
  for i = 1, 3 do pas[i] = a[i] + gy[i]; inc[i] = 0 end
  for k = 1, #A do local o = A[k]; local u = c and c.u[k] or 0; local tau = o.tau0 * K.tauK; local z0 = o.z or o.f; local e = exp(-dt / tau); o.z = u + (z0 - u) * e; local m = u + (z0 - u) * tau / dt * (1 - e)
    if o.G and o.health > 0.05 then for i = 1, 3 do local g = o.G[i] * o.F; for _, w in ipairs(o.slaves) do g = g + w.o.G[i] * w.o.F end; inc[i] = inc[i] + g * m; pas[i] = pas[i] - g * o.mean end end end
  for i = 1, X.nc do local q = X.ch[i]; local t = q.t; if t then local u = c and c.s[q.k] and c.s[q.k][q.j] or t.s; local z0 = t.z or t.s; t.z = clamp(z0 + clamp((u - z0) * (1 - exp(-dt / (t.tau * (K.tauT or 1)))), -t.rate * dt, t.rate * dt), t.lo, t.hi); local m = (z0 + t.z) / 2 - t.s; for a1 = 1, 3 do inc[a1] = inc[a1] + q.B[a1] * m end end end
  local n = #W.t; if X.ground or dt > 0.45 then X.lw = nil; for k = 1, #A do A[k].z = nil; for _, t in ipairs(A[k].tl) do t.z = nil end end; return end
  W.t[n + 1] = S.t; for i = 1, 3 do W.s[i] = W.s[i] + inc[i] * dt; W.I[i][n + 1] = W.s[i] end; n = n + 1
  if n > 16 then table.remove(W.t, 1); for i = 1, 3 do table.remove(W.I[i], 1) end; n = 16 end
  W.T = W.T + dt; if n < 3 then return end
  local wt, b = X.lwt or {}, exp(-3 * dt); X.lwt = wt; for i = 1, 3 do wt[i] = (i < 3 and X.hang and X.hang[i] or X.push) and 0 or 1 / max(sp[i], 0.05) ^ 2 end; if sp[3] < 0.15 or X.noYaw then wt[3] = 0 end
  local fg = exp(-dt / 6); W.N = (W.N or 0) * fg + (wt[1] > 0 and 1 or 0) + (wt[2] > 0 and 1 or 0) + (wt[3] > 0 and 1 or 0)
  local function at(I, t) local k = n; while k > 1 and W.t[k] > t do k = k - 1 end; if k == n then return I[n] end; local t0, t1 = W.t[k], W.t[k + 1]; return t < t0 and I[1] or I[k] + (I[k + 1] - I[k]) * (t - t0) / (t1 - t0) end
  for j = 1, ND + 1 do local J, w, d = 0, W.w[j], W.d[j]      -- (the last one expects nothing from the engines at all: whoever is not much better than that one knows nothing)
    for i = 1, 3 do if wt[i] > 0 then local D = j > ND and 0 or at(W.I[i], S.t - (j - 1) * 0.05) - at(W.I[i], S.t - dt - (j - 1) * 0.05); local p = w[i] + D + dt * (pas[i] + d[i]); local e = om[i] - p; w[i] = p + (1 - b * b) * e; d[i] = d[i] + (1 - b) ^ 2 / dt * e; if W.T > 0.3 then J = J + e * e * wt[i] end end end
    W.J[j] = W.J[j] * fg + J end
  if S.n % 5 == 0 and W.T > 0.6 then local bj = 1; for j = 2, ND do if W.J[j] < W.J[bj] then bj = j end end
    local J = W.J; local x = bj; if bj > 1 and bj < ND then local q = J[bj - 1] - 2 * J[bj] + J[bj + 1]; if q > 0 then x = bj + clamp(0.5 * (J[bj - 1] - J[bj + 1]) / q, -0.5, 0.5) end end
    local cj = clamp(C.delay * 20, 1, ND); local lo = min(floor(cj), ND - 1); local Jc = J[lo] + (J[lo + 1] - J[lo]) * (cj - lo)
    W.best, W.gain = x * 0.05, (Jc / max(J[bj], 1e-12) - 1) * W.N / 2      -- gain: how much more likely the best one is than the one in use (logarithm)
    W.fit = 1 - J[bj] / max(J[ND + 1], 1e-12); if W.fit > 0.5 and W.T > 1 then X.sure = (X.sure or 0) + 5 * dt end; if W.gain > 5 and W.fit > 0.5 then C.delay = C.delay + (x * 0.05 - C.delay) * clamp(W.gain * 0.02, 0.05, 0.4) end end
end
function H.observe()
  local dt = S.dt
  local E = X.E or {}; X.E = E
  E.p, E.vb, E.vf, E.ub, E.om = S.press, S.vb, S.vb[1], { S.F[2], S.L[2], S.U[2] }, X.om
  local function begin(L) for i = 1, #L do local o = L[i]; o.fs = o.f; for j = 1, #o.tl do o.tl[j].ss = o.tl[j].s end end end
  -- 1. forces between the last reading and this one
  local hq = X.hist[#X.hist]; if hq then hq.t = S.t end      -- it was sent just now, together with this reading
  begin(A); begin(SLOW); H.runModel(S.t - dt, S.t, true)
  for i = 1, #A do local o = A[i]; o.f = o.fs; for j = 1, #o.tl do o.tl[j].s = o.tl[j].ss end end; for i = 1, #SLOW do SLOW[i].f = SLOW[i].fs end
  X.nc = H.columns(E, X.ch)
  local a = H.modelAcc(E, X.am)
  -- 2. what is left over is the disturbance (wind, wrong numbers, a dead engine)
  local F, L, U, om = S.F, S.L, S.U, X.om
  local G, hold = X.G, X.ground
  local wh, d, ad = X.wh, X.d, X.ad
  local J = X.J; local j1, j2, j3 = J[1][1], J[2][2], J[3][3]
  local gy = X.gy; gy[1], gy[2], gy[3] = (j2 - j3) * om[2] * om[3] / j1, (j3 - j1) * om[1] * om[3] / j2, (j1 - j2) * om[1] * om[2] / j3
  H.lagWatch(a, gy)
  local bf = exp(-((X.pendulum or M.phase == "TUNE") and 7 or 15) * dt); local kf = 1 - bf; for i = 1, #A do local o = A[i]; local m1 = o.m1 or o.f; m1 = m1 + (o.f - m1) * kf; o.m1 = m1; o.m2 = (o.m2 or m1) + (m1 - (o.m2 or m1)) * kf end      -- the engines' force, as late as the watch sees it
  local f1, f2 = 1 - bf * bf, (1 - bf) ^ 2 / dt
  for i = 1, 3 do
    local bo = exp(-(i == 3 and G.oby or G.ob) * dt)
    local pr = wh[i] + dt * (a[i] + d[i] + gy[i]); local e = om[i] - pr
    wh[i] = pr + (1 - bo * bo) * e
    if hold then d[i] = 0; wh[i] = om[i]; X.wf[i] = om[i]; X.df[i] = 0
    else d[i] = d[i] + (1 - bo) ^ 2 / dt * e
      local p2 = X.wf[i] + dt * (a[i] + X.df[i] + gy[i]); local e2 = om[i] - p2; X.wf[i] = p2 + f1 * e2; X.df[i] = X.df[i] + f2 * e2 end
  end
  for i = 1, 3 do
    local vv = i == 1 and S.vx or i == 2 and S.vy or S.vz
    local aw = a[4] * F[i] + a[5] * L[i] + a[6] * U[i] - (i == 2 and S.grav or 0)
    local bo = exp(-(i == 2 and G.obz or G.obl) * dt)
    local pr = X.vh[i] + dt * (aw + ad[i]); local e = vv - pr
    X.vh[i] = pr + (1 - bo * bo) * e
    if hold then ad[i] = 0; X.vh[i] = vv; X.vf[i] = vv; X.af[i] = 0
    else ad[i] = ad[i] + (1 - bo) ^ 2 / dt * e
      local p2 = X.vf[i] + dt * (aw + X.af[i]); local e2 = vv - p2; X.vf[i] = p2 + f1 * e2; X.af[i] = X.af[i] + f2 * e2 end
  end
  -- 3. look ahead to the moment the next command starts to work
  local ahead = C.delay - 0.05 + clamp(X.dtM, 0.05, 0.12); X.ahead = ahead
  begin(A); begin(SLOW); H.runModel(S.t, S.t + ahead)
  for i = 1, #A do local o = A[i]; o.fp = o.fs; for j = 1, #o.tl do o.tl[j].sp = o.tl[j].ss end end
  for i = 1, #SLOW do SLOW[i].fp = SLOW[i].fs end
  a = H.modelAcc(E, X.am2); local sw = false
  for i = 1, X.nc do local c = X.ch[i]; local t = c.t; if t then sw = true; local q = t.mean - t.s; for b = 1, 6 do a[b] = a[b] + c.B[b] * q end end end      -- the swivels turn on during that time
  local wp = X.wp; for i = 1, 3 do wp[i] = wh[i] + ahead * (a[i] + d[i] + gy[i]) end
  local vp = X.vp or {}; X.vp = vp; do local h = ahead / 2; local ux, uy, uz = U[1] + h * (om[2] * F[1] - om[1] * L[1]), U[2] + h * (om[2] * F[2] - om[1] * L[2]), U[3] + h * (om[2] * F[3] - om[1] * L[3])      -- the speed then: leaning as it will be half way
    for i = 1, 3 do local u = i == 1 and ux or i == 2 and uy or uz; vp[i] = (i == 1 and S.vx or i == 2 and S.vy or S.vz) + (hold and 0 or ahead * (a[4] * F[i] + a[5] * L[i] + a[6] * u + ad[i] - (i == 2 and S.grav or 0))) end end
  if sw then      -- the next command meets them where they will be then, not where they are now
    for i = 1, #A do for _, t in ipairs(A[i].tl) do t.s, t.sp = t.sp, t.s end end; X.nc = H.columns(E, X.ch); for i = 1, #A do for _, t in ipairs(A[i].tl) do t.s, t.sp = t.sp, t.s end end end
end

-- ---------------------------------------------------------------- output ---
function H.pick(c, u, w, e)      -- the command for one channel: the ideal one (x) and the two steps next to it (a, b)
  local o, t, dt = c.o, c.t, S.dt
  local tau
  if t then
    tau = t.tau * (K.tauT or 1); local x = clamp(t.sp + u * tau / max(tau / 3, min(tau, 0.02 + X.hold)), t.lo, t.hi); c.x = x
    if t.steps > 0 then local st = (t.hi - t.lo) / t.steps; local l = floor((x - t.lo) / st + 1e-6); c.a, c.b = t.lo + l * st, min(t.lo + (l + 1) * st, t.hi) else c.a, c.b = x, x end
  else
    tau = o.tau0 * K.tauK
    local x = clamp(o.fp + (u - o.fp) * tau / min(max(0.02 + X.hold, tau / 3), tau), c.lo, c.hi)
    local wait = S.t - o.zT < 0.5      -- Create breaks a shaft that starts, stops or turns round too often (flicker score, 128)
    local s0 = o.lvl == 0 and 0 or (o.lvl < 0 and -1 or 1)
    if o.steps > 0 then
      local sp = o.sh and max(o.sh.f, o.sh.min) or 1
      local sg = x < 0 and -1 or 1; if wait and s0 ~= 0 and sg ~= s0 then sg = s0; x = 0 end
      local l = curveInv(o.curve, min(abs(x) / sp, 1)) * o.steps; local la = min(floor(l + 1e-6), o.steps); local lb = min(la + 1, o.steps)
      if o.cut or (X.over or o.idle == 0 or o.idle0) and c.lo == 0 and u * o.steps < 0.5 and (s0 == 0 or not wait) then la, lb = 0, 0 elseif la == 0 and (s0 ~= 0 and wait or o.mn >= 0) and not o.surf then la = 1; lb = max(lb, 1) elseif s0 == 0 and wait and not o.surf then la, lb = 0, 0 end
      c.la, c.lb = la * sg, lb * sg
      c.a, c.b = curveF(o.curve, la / o.steps) * sg * sp, curveF(o.curve, lb / o.steps) * sg * sp
    else
      if o.mn < 0 and not o.surf and not o.unsure then local y = x; if abs(x) < 0.004 then y = s0 < 0 and -0.004 or 0.004 end; if wait and s0 ~= 0 and x * s0 < 0 then y = 0.004 * s0 end; c.a = y else c.a = x end
      c.b, c.la, c.lb = c.a, c.a, c.a
    end
    c.x = x
  end
  c.first = abs(c.x - c.a) <= abs(c.b - c.x)
  c.g = dt / max(tau, dt)      -- how much of a step turns into force before the next frame
  local v = ((c.first and c.a or c.b) - c.x) * c.g; local B = c.B
  for a = 1, 6 do e[a] = e[a] + B[a] * v end
end
function H.output()      -- X.Q.u = the ideal answer
  local ch, n, u, e, w, dt = X.ch, X.nc, X.Q.u, X.qe, X.w, S.dt
  for a = 1, 6 do e[a] = e[a] * 0.92 end
  -- shared shafts first: turn as fast as the busiest rotor needs, with some room; quickly up, slowly down
  for k = 1, #SH do local s = SH[k]; local m = s.min
    for i = 1, n do local c = ch[i]; if not c.t and c.o.sh == s then m = max(m, abs(u[i]) * 1.25) end end
    if M.phase == "TAKEOFF" and not X.lift then m = max(m, min(1, 1.2 * X.ramp / S.grav)) end
    s.want = clamp((s.want or m) + clamp(m - (s.want or m), -0.15 * dt, 1.5 * dt), s.min, 1)
    s.cmd = s.steps > 0 and math.ceil(s.want * s.steps - 0.3) / s.steps or s.want
  end
  -- the nearest steps, chosen so that the errors of all engines cancel now and over time
  for i = 1, n do H.pick(ch[i], u[i], w, e) end
  local P = X.push      -- the direction test: this engine moves although the allocation knows nothing of it
  if P and P.o then for i = 1, n do local c = ch[i]; if c.o == P.o and not c.t then c.a = P.a * P.s; c.b, c.la, c.lb = c.a, c.a, c.a end end end
  for _ = 1, 2 do for i = 1, n do
    local c = ch[i]; if c.a ~= c.b then
      local dv = (c.first and (c.b - c.a) or (c.a - c.b)) * c.g; local B = c.B
      local g1, g2 = 0, 0; for a = 1, 6 do local b = B[a] * dv; g1 = g1 + w[a] * e[a] * b; g2 = g2 + w[a] * b * b end
      if 2 * g1 + g2 < -1e-9 then c.first = not c.first; for a = 1, 6 do e[a] = e[a] + B[a] * dv end end
    end
  end end
  for a = 1, 6 do local lm = 0; for i = 1, n do local c = ch[i]; lm = lm + abs(c.B[a] * (c.b - c.a)) end; e[a] = clamp(e[a], -lm, lm) end
  for i = 1, n do
    local c = ch[i]; local o, t = c.o, c.t
    if t then t.cmd = c.first and c.a or c.b else
      o.cmd = c.first and c.a or c.b; local l = c.first and c.la or c.lb
      if (l == 0) ~= (o.lvl == 0) or l * o.lvl < 0 then o.zT = S.t end
      o.lvl = l
    end
  end
  H.commit()
end
function H.commit(zero)      -- hand the commands over (only what changed), and remember them for the model
  local h = { t = S.t, u = {}, s = {}, w = {}, sh = {} }; local P = X.push
  for k = 1, #A do local o = A[k]; if zero or X.offA or o.health <= 0.05 then o.cmd = 0; o.lvl = 0 end
    h.u[k] = P and P.o == o and 0 or o.cmd; local s = {}; h.s[k] = s; for j = 1, #o.tl do s[j] = o.tl[j].cmd end end
  for k = 1, #SLOW do local o = SLOW[k]; if zero then o.cmd = 0 end; h.w[k] = o.cmd end
  for k = 1, #SH do if zero then SH[k].cmd = 0; SH[k].want = nil end; h.sh[k] = SH[k].cmd end
  local q = X.hist; q[#q + 1] = h; while q[2] and q[2].t + max(C.delay, 0.1) + 0.15 < S.t - 0.01 do table.remove(q, 1) end
  local re = S.n % 100 == 0      -- everything again now and then: a relay that was rebuilt or missed a call
  local pend = X.pending
  local function put(s, v) if s and s.put and (re or not s.last or abs(s.last - v) > 1e-3) then s.last = v; pend[#pend + 1] = function() pcall(s.put, v) end end end
  for k = 1, #A do local o = A[k]; local v
    if o.steps > 0 then v = o.lvl / o.steps else v = o.cmd / ((o.sh and max(o.sh.f, o.sh.min)) or 1); v = v < 0 and -curveInv(o.curve, -v) or curveInv(o.curve, v) end
    v = v * o.sg
    if o.neg then put(o.out, max(v, 0)); put(o.neg, max(-v, 0)) elseif o.mn < 0 then put(o.out, clamp((v - o.mn) / (1 - o.mn), 0, 1)) else put(o.out, v) end
    for _, t in ipairs(o.tl) do put(t.out, (t.cmd - t.lo) / max(t.hi - t.lo, 1e-6)) end
    if o.vec and o.tl[2] then local a, b = o.tl[1], o.tl[2]; local va, vb = a.cmd / a.hi, b.cmd / b.hi; local s = o.vec
      if P and P.v then va, vb = P.k == 1 and P.s * 0.25 or 0, P.k == 2 and P.s * 0.25 or 0 end
      if re or s.a ~= va or s.b ~= vb then s.a, s.b = va, vb; pend[#pend + 1] = function() pcall(s.put2, va, vb) end end end
  end
  for k = 1, #SLOW do local o = SLOW[k]; put(o.out, o.cmd) end
  for k = 1, #SH do put(SH[k].out, SH[k].cmd) end
end

-- ---------------------------------------------------------------- control: position -> speed -> lean -> turn rate -> allocation ---
local function sq(e, k, a)      -- as fast as it can still stop
  local s, m = e < 0 and -1 or 1, abs(e); if a <= 0 then return 0 end
  local l = a / (k * k); if m < l then return e * k end
  return s * sqrt(2 * a * (m - l / 2))
end
H.sq = sq
function H.slowLift(T, steady)      -- burners take the steady share of the weight
  local E, G = X.E, X.G
  local base, tot = 0, 0; for _, q in ipairs(X.stat) do base = base + min(q.f, q.pexp == 0 and S.mass * S.grav or 1e9) * E.p ^ q.pexp end
  for _, o in ipairs(SLOW) do tot = tot + o.max * E.p ^ o.pexp * o.health end
  if G.slowOnly then steady = steady + (X.drag[3] * E.p / S.mass + 0.09) * T.vy end
  local x = clamp((steady * S.mass - base) / max(tot, 1e-6), 0, 1); X.slowX = x
  local h = 0.5; local have = 0; for _, o in ipairs(SLOW) do have = have + o.fp * o.max * E.p ^ o.pexp * o.health end
  local lim = 0.01 * tot; X.slowI = clamp((X.slowI or 0) + (x * tot - have) * S.dt * 0.5, -lim, lim)      -- what the coarse steps left out comes back later
  local err = -x * tot - X.slowI      -- which step brings the lift closest to what is wanted, a second from now? (the gas follows a small step fast and a big one slowly)
  for _, o in ipairs(SLOW) do o.F1 = o.max * E.p ^ o.pexp * o.health; o.fs = o.fp; stepAct(o, o.cmd, 2 * h); err = err + o.fs * o.F1; o.e1 = o.fs end
  local m1, m2, arm = 0, 0, 1; for _, L in ipairs({ X.stat, SLOW }) do for _, o in ipairs(L) do local F = o.F1 and o.e1 * o.F1 or min(o.f, o.pexp == 0 and S.mass * S.grav or 1e9) * E.p ^ o.pexp; m1 = m1 + F * o.pos[1]; m2 = m2 + F * o.pos[2]; if o.F1 then arm = max(arm, abs(o.pos[1]), abs(o.pos[2])) end end end      -- several burners also keep the hull level
  for i, o in ipairs(SLOW) do
    if o.steps <= 0 then o.cmd = clamp(o.fp + (x - o.fp) * 3, 0, 1)
    elseif S.t >= (o.lt or 0) then
      o.lt = S.t + h * (o.lt and 1 or i / #SLOW)
      local rest = err - o.e1 * o.F1; local r1, r2 = m1 - o.e1 * o.F1 * o.pos[1], m2 - o.e1 * o.F1 * o.pos[2]; local best, bl, bf
      for l = 0, o.steps do o.fs = o.fp; stepAct(o, l / o.steps, 2 * h); local F = o.fs * o.F1; local e = abs(rest + F) + (#SLOW > 1 and (abs(r1 + F * o.pos[1]) + abs(r2 + F * o.pos[2])) * 0.4 / arm or 0) + abs(l / o.steps - o.cmd) * 0.002 * o.F1; if not best or e < best then best, bl, bf = e, l, o.fs end end
      o.cmd = bl / o.steps; err = rest + bf * o.F1; o.e1 = bf; m1, m2 = r1 + bf * o.F1 * o.pos[1], r2 + bf * o.F1 * o.pos[2]
    end
  end
end
function H.lean(T, fzW, fx, fz, wb, ff, fl)      -- the attitude for the force that direct thrust cannot give
  local g = S.grav; local zc = max(fzW, (0.35 + 0.65 * wb) * g); local tm = math.tan(X.tiltMax)
  local pitchT, rollT = -math.atan(clamp(ff / zc, -tm, tm)), -math.atan(clamp(fl / zc, -tm, tm))      -- nose up +, right side down +   (rad)
  if X.wing and S.vb[1] > 0.2 * X.Vs and not X.whirl then
    local need = clamp(fzW, 0.5 * g, 1.7 * g) * S.mass; local V = max(S.vb[1], 1); local w = X.wing
    local al = clamp((need / (S.press * V) - w.A) / w.B, -0.15, X.alMax); local ga = clamp(S.vy / max(S.V, 1), -0.2, 0.2)
    local b = clamp((S.vb[1] - 0.2 * X.Vs) / (0.4 * X.Vs), 0, 1); pitchT = pitchT * (1 - b) + (al + ga) * b
  end
  if T.lvl then return X.gp, X.gr end
  if X.att0 and S.t - X.att0 < 1.5 then local b = (S.t - X.att0) / 1.5; pitchT = X.gp * (1 - b) + pitchT * b; rollT = X.gr * (1 - b) + rollT * b end
  return pitchT, rollT
end
function H.spinLean(pT, rT, fx, fz)      -- turning round and round it does not lean as it is told: the air it moves through pushes back, 50 degrees beside the wanted direction and to a third of it (it circled for minutes and never got to the place). So: a bit more, slowly, until it does
  local Z, U = X.spin, S.U; local uf, ul = -sin(pT), -sin(rT); local x, z = uf * fx + ul * fz, uf * fz - ul * fx; local a, b = Z.ix or 0, Z.iz or 0
  if abs(X.om[3]) > 0.8 * C.spin and M.phase == "AIR" and not X.gate then local k = C.spKi * S.dt; a, b = a + k * (x - U[1]), b + k * (z - U[3]); local n = sqrt(a * a + b * b); if n > C.spI then a, b = a * C.spI / n, b * C.spI / n end; Z.ix, Z.iz = a, b end
  x, z = x + a, z + b
  return -math.asin(clamp(x * fx + z * fz, -0.9, 0.9)), -math.asin(clamp(x * fz - z * fx, -0.9, 0.9))
end
function H.damp(df, dl)      -- a hanging craft swings like a pendulum: the engines' push, a little more and a little less, takes the swinging out
  local r, G, wp, J, m = X.caps, X.G, X.wp, X.J, S.mass
  local lp = X.wlp; if not lp then lp = { 0, 0 }; X.wlp = lp end; local k = 1 - exp(-S.dt * (G.wn or 1) / 3)      -- a slow steady turning is no swinging
  for a = 1, 2 do lp[a] = lp[a] + (wp[a] - lp[a]) * k end
  local function add(z, w, j, lim, h) if not h or not z or abs(z) < 0.2 then return 0 end; local kd = 0.7 * min(1, sqrt(m * z * z / j)); return clamp(kd * G.wn * w * j / (m * z), -0.35 * lim, 0.35 * lim) end      -- a big hull with engines close to its centre: gently, or the pushing itself moves it about
  return df + add(r[4], lp[2] - wp[2], J[2][2], min(r.fwd, r.back), X.hang and X.hang[2]), dl + add(r[5], wp[1] - lp[1], J[1][1], min(r.left, r.right), X.hang and X.hang[1])
end
function H.attitude(T, pitchT, rollT, fx, fz, yawF)      -- wanted turn accelerations
  local G, r, wp, d, want = X.G, X.caps, X.wp, X.d, X.want
  local F, L, U = S.F, S.L, S.U
  local cp, sp, cr, sr = cos(pitchT), sin(pitchT), cos(rollT), sin(rollT)
  local uf, ul, uu = -sp * cr, -sr, cp * cr
  local bx, by, bz = uf * fx + ul * fz, uu, uf * fz - ul * fx      -- wanted up-vector in the world
  local zf, zl, zu = bx * F[1] + by * F[2] + bz * F[3], bx * L[1] + by * L[2] + bz * L[3], bx * U[1] + by * U[2] + bz * U[3]
  local s = sqrt(zf * zf + zl * zl); local k = s > 1e-6 and atan2(s, zu) / s or 1
  local la = X.ahead; local ex, ey = -zl * k - la * (X.om[1] + wp[1]) / 2, zf * k - la * (X.om[2] + wp[2]) / 2
  if abs(wp[3]) > 0.5 and not X.spin then local c, n = cos(wp[3] * G.Ta), sin(wp[3] * G.Ta); ex, ey = ex * c + ey * n, ey * c - ex * n end      -- spinning: aim at where the axes will be
  local aR, aP = 0.75 * max(r.roll, 0.02), 0.75 * max(r.pitch, 0.02); local wr = rad(70)
  do
    want[1] = clamp(G.kr * (clamp(sq(ex, G.ka, aR * 0.6), -wr, wr) - wp[1]), -4 * aR, 4 * aR) - d[1]
    want[2] = clamp(G.kr * (clamp(sq(ey, G.ka, aP * 0.6), -wr, wr) - wp[2]), -4 * aP, 4 * aP) - d[2]
    if abs(wp[3]) > 0.3 then local J = X.J; want[1] = want[1] - (J[2][2] - J[3][3]) / J[1][1] * wp[2] * wp[3]; want[2] = want[2] - (J[3][3] - J[1][1]) / J[2][2] * wp[1] * wp[3] end      -- turning round, a roll becomes a pitch by itself
    if X.hang then for a = 1, 2 do if X.hang[a] then want[a] = 0 end end end
    if X.spin then local Z = X.spin; local a1, a2 = Z[1], Z[2]; local q = Z[3][min(floor(abs(wp[3]) * 10 + 0.5), floor(C.spin * 10 + 0.5))]; local s = wp[3] < 0 and -1 or 1; if abs(wp[3]) < 0.1 then s = Z.s end
      local u = q[1] * (ex * a1 + ey * a2) + s * q[2] * (ey * a1 - ex * a2) - q[3] * (wp[1] * a1 + wp[2] * a2) - s * q[4] * (wp[2] * a1 - wp[1] * a2) - d[1] * a1 - d[2] * a2; want[1], want[2] = u * a1, u * a2 end
  end
  local yaw, wy = 0, X.lim.yaw
  if T.hdg then yaw = clamp(sq(-rad(angDiff(T.hdg, S.hdg)) - X.ahead * wp[3], G.kay, 0.6 * max(r.yaw, 0.002)), -wy, wy) end
  want[3] = X.spin and G.kry * (X.spin.s * C.spin - wp[3]) - d[3] or X.noYaw and -0.3 * wp[3] or G.kry * (clamp(yaw + yawF, -wy, wy) - wp[3]) - d[3]
  if X.ship and not X.noYaw then local m = max(r.yaw, 0.002) * 0.9; want[3] = clamp(want[3], -m, m) end
end
function H.wingborne(ch, n, wb, pa)      -- the wing carries: idling lift engines may stop, and the pusher only pushes as hard as the speed asks (it is no elevator)
  local want, m = X.want, S.mass; local idle = 0
  for i = 1, n do local c = ch[i]; local o = c.o; if not c.t and o.dir[3] > 0.7 and o.mn >= 0 then idle = idle + o.idle * c.B[6] end end
  local rl = M.rw and M.mode == "RWY" and M.leg == "FINAL"      -- (over a runway also slower: idling engines and the wing together would carry it along above the ground)
  if wb < 0.4 and not rl or want[6] > pa[6] + 1.5 * idle + 0.3 then X.over = nil elseif (wb > 0.8 or rl) and want[6] < pa[6] + idle then X.over = true end
  if wb < 0.4 and not (rl and X.over) then return end
  local push, pm = max(want[4] - pa[4], 0) + 0.3, 0
  for i = 1, n do local c = ch[i]; local o = c.o
    if not c.t and not o.surf then
      if o.dir[3] > 0.7 and o.mn >= 0 and X.over and c.lo > 0 then c.lo = 0; c.pref = 0
      elseif o.dir[1] > 0.7 and #o.tl == 0 then pm = pm + c.B[4]; c.hi = clamp(push / max(c.B[4], 1e-3), c.lo, c.hi); if X.go then c.lo = max(c.lo, 0.8 * c.hi) end end end end      -- (X.go, set by pp_vert.lua on the way to the wings: these engines push and do nothing else. Holding the nose with them, thrust went from all to nothing and back, and it never got fast enough)
  X.pmax = pm; if X.over then want[6] = max(want[6], pa[6]) end
end
function H.control(T)
  -- T: vx, vz (wanted ground speed, m/s east / south), vy (climb), hdg (deg or nil), ramp (takeoff: lift), lvl (stay as you stand), slow (share of the weight for the burners)
  local G, r, g = X.G, X.caps, S.grav
  local F, L, U, ad, want, E = S.F, S.L, S.U, X.ad, X.want, X.E
  local hf = max(sqrt(F[1] ^ 2 + F[3] ^ 2), 1e-3); local fx, fz = F[1] / hf, F[3] / hf      -- level forward; left = (fz, -fx)
  local ship = X.ship; local wb = X.wing and clamp((S.vb[1] - 0.35 * X.Vs) / (0.45 * X.Vs), 0, 1) or 0; X.whirl = X.anyDead and abs(X.om[3]) > 0.5; if X.whirl then wb = 0 end; S.wb = wb      -- (turning round and round it flies forwards, sideways and backwards in turn: that is no wing)
  X.tvy = T.vy
  local vp = X.vp; local az = clamp(G.kvz * (T.vy - vp[2]), -0.45 * g, 0.6 * g)
  if #SLOW > 0 then local la = max(r.zUp, G.slowOnly and 0.3 or 0.03) + 0.05; az = clamp(az, -la * 2, la * 2) end
  local fzW = g + az - ad[2]
  -- sideways
  local kv = G.kvd and ((ship or X.levelOnly) and G.kvd or max(G.kv, min(G.kvd, 2 * G.kv))) or G.kv; if G.kvm then kv = min(kv, G.kvm) end
  X.kvN = kv; local ax, ay = kv * (T.vx - vp[1]), kv * (T.vz - vp[3])
  local vi = X.vi; if not vi then vi = { 0, 0 }; X.vi = vi end      -- stands beside the pad and the small push it asks for does not come (nozzles that never rest, late readings): ask for more, slowly
  if S.gs < 0.45 and T.vx * T.vx + T.vz * T.vz > 0.4 and M.phase == "AIR" then X.stT = (X.stT or 0) + S.dt elseif S.gs > 0.8 then X.stT = 0; if S.gs > 1.5 then X.stuck = nil end end      -- wants to move but has stood still for a while: something small holds it that the estimate does not see
  if (X.stT or 0) > 8 and not ship and not X.levelOnly then X.stuck = true end
  if (X.winged or X.stuck) and (M.mode == "GOTO" or M.mode == "HOLD") and not X.weak and not X.ground and M.phase ~= "TAKEOFF" and S.gs < 0.6 and abs(T.vx) + abs(T.vz) < 2 then local k = 0.15 * kv * S.dt; vi[1] = clamp(vi[1] + k * (T.vx - S.vx), -0.5, 0.5); vi[2] = clamp(vi[2] + k * (T.vz - S.vz), -0.5, 0.5)
  else local k = exp(-S.dt / 3); vi[1] = vi[1] * k; vi[2] = vi[2] * k end
  ax, ay = ax + vi[1], ay + vi[2]
  local am = g * math.tan(X.tiltMax) + max(r.fwd, r.left) * 0.8; if ship or X.levelOnly then am = max(r.fwd, r.back, r.left, 0.05) end
  if wb > 0.3 then am = min(am, g * 0.55) end
  local m = sqrt(ax * ax + ay * ay); if m > am then ax, ay = ax * am / m, ay * am / m end
  local wx, wz = ax - ad[1], ay - ad[3]
  local D1, D2 = (X.drag[1] * E.p / S.mass + 0.09) * S.vb[1], (X.drag[2] * E.p / S.mass + 0.09) * S.vb[2]
  if X.spin then D1, D2, X.side[1], X.side[2] = 0, 0, 0, 0 end      -- the air may help to stop it
  local ff, fl = wx * fx + wz * fz + D1, wx * fz - wz * fx + D2      -- forward / left share
  if wb > 0 then ff = ff + wb * g * F[2] end      -- nose down the wing's lift pulls forward, nose up it brakes
  local df = clamp(ff, -0.85 * r.back, (wb > 0 and 0.95 or 0.85) * max(r.fwd, wb > 0 and max(r.sched and 0.6 * g or 0, X.pmax or 0) or 0)); local dl = clamp(fl, -0.85 * r.right, 0.85 * r.left)      -- what needs no leaning
  if not ship and not X.levelOnly then if X.lvRoll then dl = clamp(fl, -r.right, r.left); fl = dl elseif X.lvPitch then df = clamp(ff, -r.back, r.fwd); ff = df end; if r.fwd < 0.12 then df = 0 end; if r.left < 0.12 then dl = 0 end end
  if X.weak or X.push2 then df, dl = 0, 0 end
  if X.levelOnly or ship then df, dl = clamp(df, -r.back, r.fwd), clamp(dl, -r.right, r.left) end
  local pT, rT = H.lean(T, fzW, fx, fz, wb, wb > 0.5 and 0 or ff - df - X.side[1], fl - dl - X.side[2]); if X.lvRoll then rT = 0 elseif X.lvPitch then pT = 0 end
  if X.nose then pT = pT + X.nose elseif X.spin then pT, rT = H.spinLean(pT, rT, fx, fz) end
  S.pitchT, S.rollT = deg(pT), deg(rT)
  H.attitude(T, pT, rT, fx, fz, wb > 0.2 and wb * clamp((ax * fz - ay * fx) / max(S.vb[1], 5), -0.5, 0.5) or 0)
  -- forces in body axes: up is what holds the height at this lean
  if X.pendulum then df, dl = H.damp(df, dl) end
  if X.pendulum then df, dl = df + (T.ramp or fzW) * F[2], dl + (T.ramp or fzW) * L[2] end      -- its lift stays upright while the hull swings: seen from the hull it leans
  want[4], want[5], want[6] = df, dl, T.ramp or (fzW - df * F[2] - dl * L[2]) / max(U[2], 0.5)
  if X.weak and (X.boost or 0) > 0 then want[6] = want[6] * (1 + X.boost * clamp(r.TW - 1.1, 0, 1.5) * C.wboost * clamp(-0.5 - S.vy, 0, 1)) end      -- only while it sinks: it must come down
  if X.spin and S.t - (X.spin.t0 or S.t) < 1.6 and abs(X.om[3]) < 0.7 * C.spin and S.y - (M.y0 or S.y) > 18 then want[6] = want[6] * C.spk end      -- it cannot hold one axis until it turns fast enough: high enough up it takes the thrust back meanwhile, because every bit of it tips the craft further
  if X.nose then want[4], want[5], want[6] = fzW * F[2], fzW * L[2], fzW * U[2] end
  if U[2] < 0.35 and not T.ramp then want[6] = max(want[6], 0) * clamp(U[2] / 0.35, 0, 1) end
  if X.noYaw == "lost" and U[2] < 0.6 then for a = 1, 6 do want[a] = a < 6 and 0 or min(0, want[6]) end end      -- on its side or upside down: no thrust that only pushes it down
  S.fz = want[6]; S.df = df
  if #SLOW > 0 then H.slowLift(T, T.slow and T.slow * g or T.ramp or (G.slowOnly and fzW or g - ad[2] + clamp(az, -0.15, 0.15))) end
  local pa = H.passive(E, X.pa); pa[4], pa[5] = pa[4] + D1, pa[5] + D2      -- sideways drag is in the wish already
  -- tilting engines follow the direction of the force that is asked of them
  if r.sched then for i = 1, #A do local o = A[i]; for _, t in ipairs(o.tl) do if t.sched then
    local a = atan2(clamp(df, -0.12 * g, 3 * g), max(want[6] - pa[6], 0.02 * g)); if wb < 0.02 then a = clamp(a, -0.15, 0.35) end
    t.want = clamp(t.ax[2] >= 0 and a or -a, t.lo, t.hi) end end end end
  local ch, n = X.ch, X.nc
  if X.wing then H.wingborne(ch, n, wb, pa) end
  for i = 1, n do local c = ch[i]; if c.t then c.pref = clamp((c.t.want or 0) - c.t.sp, c.lo, c.hi) end end
  local w = H.weights(ch, n, X.w, r); local rl = M.rw and M.mode == "RWY" and M.leg == "ROLL" and M.phase == "AIR"; if rl or (M.rw and M.phase == "TAKEOFF" or M.phase == "TAXI") and X.ground then local k = clamp((X.ramp / S.grav - 0.5) / 0.3, 0.03, 1); w[1], w[2] = k * w[1], k * w[2] end      -- rolling: the wheels hold it level, the engines need not
  local wn = X.wn; for a = 1, 6 do wn[a] = want[a] - pa[a] end
  if X.qn ~= n then X.Q = newQ(); X.qn = n end
  H.solve(ch, n, wn, w, X.Q)
  local got = X.got; for a = 1, 6 do local v = pa[a]; for i = 1, n do v = v + ch[i].B[a] * X.Q.u[i] end; got[a] = v end
  S.short = want[6] - got[6]
  if X.weak and not X.spin then local q = max(abs(want[1] - got[1]) / r.roll, abs(want[2] - got[2]) / r.pitch); X.boost = clamp((X.boost or 0) + clamp((q > 0.1 and min(q, 1) or 0) - (X.boost or 0), -2 * S.dt, 6 * S.dt), 0, 1) end      -- more thrust gives the nozzles more to turn it with
  local kl = 1 - exp(-S.dt * (X.weak and 0.15 or 1.5)); for a = 1, 2 do local e = clamp(got[a + 3] - want[a + 3], -1.5, 1.5); X.side[a] = X.side[a] + ((X.pendulum and 0 or e) - X.side[a]) * kl end      -- side push nobody asked for (a tail rotor): lean against it
  H.output()
end

-- ---------------------------------------------------------------- a dead engine ---
function H.failWatch()
  if C.noEng or X.ground or M.phase == "TUNE" or #A < 2 or S.t < (X.fwT or 0) then return end
  local dt = min(S.t - (X.fwL or S.t - S.dt), 0.25); X.fwL = S.t      -- after a pause of the watch the first frame counts as one frame
  if X.rolled and M.mode == "RWY" and M.leg == "OUT" and abs(S.roll) > 12 then X.rolled = nil; X.ovT = nil; X.over = nil; X.dslow = { K.d0[1], K.d0[2], K.d0[3], 0, 0, 0 }; X.rv = 0 end      -- (nobody asked for that: a lift engine is missing while the others help the wings)
  if X.over then X.ovT = S.t end; if X.ovT then local q = 0; for i = 1, #A do local o = A[i]; if o.dir[3] > 0.7 and o.cmd > q then q = o.cmd end end; X.ovQ = q > 0.8 and (X.ovQ or 0) + dt or max((X.ovQ or 0) - dt, 0)
    if X.ovQ == 0 then X.ovA = nil elseif X.ovQ >= 0.6 and not X.ovA then X.ovA = true; X.dslow = { 0, 0, 0, 0, 0, 0 }; X.rv = 0; X.fwT = 0 end end      -- one of them at full power all the time: something is wrong after all
  if X.ovT and (X.ovQ or 0) < 0.6 and S.t - X.ovT < ((S.wb or 0) > 0.3 and 10 or 1.5) then X.dslow = nil; X.fwT = S.t + 0.5; return end      -- the wing carries, the lift engines stand still
  if X.rolled and (S.wb or 0) < 0.3 then X.rolled = nil; X.dslow = { K.d0[1], K.d0[2], K.d0[3], 0, 0, 0 }; X.rv = 0 end      -- (it took off on its wheels: this is the first time the lift engines carry it. One that stopped before would count as normal)
  local ds = X.dslow or { 0, 0, 0, 0, 0, 0, new = true }; X.dslow = ds
  local af, F, L, U, sp = X.af, S.F, S.L, S.U, X.caps.span
  local now = { X.df[1], X.df[2], X.df[3], af[1] * F[1] + af[2] * F[2] + af[3] * F[3], af[1] * L[1] + af[2] * L[2] + af[3] * L[3], af[1] * U[1] + af[2] * U[2] + af[3] * U[3] }
  if ds.new then ds.new = nil; ds.n = 0; for a = 1, 6 do ds[a] = now[a] end end
  if ds.n and not X.prob then ds.n = ds.n + 1; for a = 1, 6 do ds[a] = ds[a] + (now[a] - ds[a]) / ds.n end; if ds.n < 12 then return end; ds.n = nil end      -- what is normal: the mean of a dozen frames, not one that happened to be odd
  local pb = X.prob; if pb and pb.o.health > 0 then X.prob = nil; pb = nil end
  if pb then      -- the suspect is off for a moment: if it was dead nothing has changed, and the model fits again
    local e = S.t - pb.t - pb.wait; if e > 0 then local l, c = 0, pb.c; for a = 1, 6 do l = l + (now[a] - pb.ds[a]) * pb.sc[a] * c[a] end; pb.s = pb.s + l / pb.cc; pb.n = pb.n + 1 end
    if e > 0.8 then X.prob = nil; X.dslow = nil; X.fwT = S.t + 1.5
      if pb.s / pb.n > 0.5 then pb.o.health = 1; if pb.o.plan then pb.o.plan.cut = nil end; X.spin = nil; X.nose = nil; pb.o.okT = S.t + 30; X.qn = nil; H.recap(true) else H.lostSay(pb.o) end end
    return end
  local rr, r = 0, {}
  local sc = { 1 / max(sp[1], 0.05), 1 / max(sp[2], 0.05), 0.5 / max(sp[3], 0.05), 0, 0, 1 / S.grav }
  local need = 0.22; if X.pendulum then if X.hang[1] then sc[1] = 0 end; if X.hang[2] then sc[2] = 0 end; sc[4], sc[5] = 0.5 / max(X.caps.fwd, 0.1), 0.5 / max(X.caps.left, X.caps.fwd, 0.1); need = 1.0 end      -- it hangs safely: take the time to be sure
  if X.wing and (S.wb or 0) < 0.3 and S.vy < -1.5 then need = 1.2 end      -- (straight down, engines nearly idle: the wing is a plate in the wind, and a gust looked like a dead engine: 1 flight in 20 crashed for that. An engine that is really dead hardly matters there)
  for a = 1, 6 do r[a] = (now[a] - ds[a]) * sc[a]; rr = rr + r[a] * r[a] end
  local best, be = nil, 1
  local V = X.rv or rr; X.rv = V + (rr - V) * (1 - exp(-dt / 8))      -- how restless it is anyway (gusts): a failure has to stand out
  if rr > max(X.pendulum and 0.02 or 0.004, (need > 0.5 and 4 or 7) * V) then for i = 1, #A do local o = A[i]
    if o.health > 0.05 and not o.surf and abs(o.m2) > 0.05 and S.t > (o.okT or 0) then
      local cc, cr = 0, 0; local c = {}
      for a = 1, 6 do local v = o.G[a] * o.F * o.m2; for _, w in ipairs(o.slaves) do v = v + w.o.G[a] * w.o.F * o.m2 end; c[a] = -v * sc[a]; cc = cc + c[a] * c[a]; cr = cr + c[a] * r[a] end
      local l = cr / max(cc, 1e-9); local e = 0; for a = 1, 6 do e = e + (r[a] - l * c[a]) ^ 2 end; e = sqrt(e / rr)
      if l > 0.55 and l < 1.7 and e < (o == X.fc and be + 0.03 or X.fc == best and be - 0.03 or be) then best, be = o, e; X.fcc = { c = c, cc = max(cc, 1e-9) } end      -- (two rotors on one mast look the same: stay with one of them, or the count starts anew every time)
    end end end
  if best and be < (X.winged and 0.3 or 0.42) then
    if X.fc ~= best then X.fc, X.fct, X.fcn = best, 0, 0 end
    X.fct = X.fct + dt; X.fcn = X.fcn + 1
    if rr < 25 * V or be > 0.25 or (S.wb or 0) > 0.3 then need = max(need, 0.5) end      -- (in gusts, turning back hard at full speed: 9 false alarms in 80 flights without this. A real failure mostly stands out 40 times)
    if X.fct > (not best.plan and need or min(need, need > 0.22 and need or X.wing and 0.16 or 0.08)) and X.fcn >= 3 then local q = X.fcc; local tw = H.twins(best, sc); if tw then return H.lostTwin(tw) end; H.lost(best, { o = best, t = S.t, wait = 0.5 + 3 * best.tau0 * K.tauK, ds = ds, sc = sc, c = q.c, cc = q.cc, s = 0, n = 0 }) end
  else X.fc = nil; local k = 1 - exp(-dt / 2.5); for a = 1, 6 do ds[a] = ds[a] + (now[a] - ds[a]) * k end end
end
-- The pilot may switch this watch off (TUNE, or engcheck off). In flight it then also forgets what it believed until now: all engines are used again, and it hovers.
function H.engForget()
  local em = M.phase == "EMERG"; X.fc, X.dslow, X.fd, X.fadeOn = nil, nil, nil, nil
  if not (X.anyDead or em) then X.prob = nil; return end
  for _, o in ipairs(A) do o.health = 1; if o.plan then o.plan.cut = nil end end
  X.prob, X.spare, X.anyDead, H.deadList, X.spin, X.nose, X.qn, X.noYaw = nil, nil, nil, nil, nil, nil, nil, nil
  H.recap(true); if X.caps.yaw < 0.012 then X.noYaw = "weak" end
  if em then M.phase = "AIR"; X.tdN = 0 end
  if M.phase == "AIR" then H.holdHere(); M.route.on = nil; M.em = nil end
end
function H.twins(o, sc)      -- engines that do exactly the same as this one (coaxial rotors): nobody can tell which of them is dead, and it does not matter
  if #o.tl > 0 then return nil end; local L = { o }; local n = 0; for a = 1, 6 do n = n + (o.G[a] * o.F * sc[a]) ^ 2 end
  for i = 1, #A do local q = A[i]; if q ~= o and q.health > 0.05 and #q.tl == 0 and q.G and q.dir[3] > 0.7 then local d = 0; for a = 1, 6 do d = d + ((q.G[a] * q.F - o.G[a] * o.F) * sc[a]) ^ 2 end; if d < 0.01 * n then L[#L + 1] = q end end end
  return #L > 1 and L or nil
end
function H.lostTwin(L)      -- each of them counts for less, all go on running
  X.anyDead = true; local n = {}; for _, q in ipairs(L) do q.health = q.health * (#L - 1) / #L; q.okT = S.t + 5; n[#n + 1] = tostring(q.id) end
  X.fwT = S.t + 1.5; X.fc = nil; X.dslow = nil; X.qn = nil; H.recap(true)
  if X.caps.TW < 1.03 then M.phase = "EMERG"; M.emT = S.t end
  H.lostSay({ id = table.concat(n, "/") })
end
function H.lost(o, trial)
  for _, q in ipairs(X.spare or {}) do q.health = 1 end; X.spare = nil
  X.anyDead = true; o.health = 0; o.cmd = 0; X.qn = nil; if o.plan and o.plan.health > 0.05 then o.plan.cut = true end
  X.nose = o.nose; if X.dslow then for i = 1, 3 do X.d[i] = X.dslow[i] end end; X.fwT = S.t + 1.2; X.fc = nil; X.dslow = nil
  H.recap(true)
  local c = X.caps; local t, sp = c.trim, c.span; local bad = hopeless(c); X.spin = nil; if o.spin then bad = false; X.spin = o.spin; X.spin.t0 = S.t; for _, q in ipairs(A) do q.zT = -9 end; X.spin.s = X.om[3] < 0 and -1 or 1; H.recap() end
  if X.pendulum then bad = false end
  if bad then X.noYaw = "lost" elseif abs(t[3]) > 0.15 * sp[3] + 0.03 or c.yaw < 0.012 then X.noYaw = "weak" end
  if bad or c.TW < 1.03 then M.phase = "EMERG"; M.emT = S.t; H.lostSay(o)
  elseif trial then X.prob = trial; X.fwT = 0; trial.ds = { unpk(trial.ds) } else H.lostSay(o) end
end
function H.lostSay(o)
  H.deadList = H.deadList or {}; H.deadList[#H.deadList + 1] = tostring(o.id)
  if M.phase == "EMERG" then msg("ENGINE " .. o.id .. " FAILED: FORCED LANDING")
  else msg("ENGINE " .. o.id .. " FAILED: LAND SOON"); if M.phase == "AIR" or M.phase == "TAKEOFF" then M.phase = "AIR"; H.landNearest() end end
end

-- ---------------------------------------------------------------- guidance ---
function H.lineY() if HM.id and C.terr and HM.try(HM.trip) then return HM.try(HM.floor) end; local l = C.terr and (C.terr + C.terrMargin); return l and M.cap and min(l, M.cap) or l end      -- (M.cap: OVERRIDE, lower than the line because it cannot fly that high)
function H.cruiseY()      -- height for the way: over the terrain line, or what the pilot chose, or 25 above the start
  local q = HM.id and HM.try(HM.trip); if q and not q.none then return max(q.cy, C.cruise or -1e9) end
  local l = H.lineY(); if l then return C.cruise and max(l, C.cruise) or l end
  local s = M.y0 or S.y; if not C.cruise then return s + (X.ship and 30 or 25) end
  return H.low(max(C.cruise, X.ground and s + 4 or min(s + 4, S.y)), 4)      -- (a height typed wrong, or meant for another place: it never goes down below the start for that)
end
function H.ground()      -- how high the centre of mass is when it stands on the ground here, if the ground is known: the start or a pad within 40 m, the highest of them
  local y = nil; if M.x0 and M.y0 and (M.x0 - S.x) ^ 2 + (M.z0 - S.z) ^ 2 < 1600 then y = M.y0 end
  for _, p in pairs(H.pads) do if p.y and (p.x - S.x) ^ 2 + (p.z - S.z) ^ 2 < 1600 then y = max(y or -1e9, p.y + X.gear) end end
  return y
end
function H.under()      -- where it would stand if it came down here (the pad it is landing on counts first: it may lie lower or higher than the start), nil = nobody knows
  local l = M.mode == "GOTO" and M.land; if X.ground or M.phase == "TAKEOFF" then return M.y0 end
  if l and M.tx and (M.tx - S.x) ^ 2 + (M.tz - S.z) ^ 2 < 1600 then local y = l.y or l.guess; if l.unknown then return M.y0 end; return y and y + X.gear end      -- (unknown: the guess is only the highest mountain)
  return H.ground()
end
function H.low(y, m) local g = H.ground(); return g and max(y, g + m) or y end
function H.holdHere(y) M.mode = "HOLD"; M.hx, M.hz = S.x + S.vx * 1.2, S.z + S.vz * 1.2; M.hy = H.low(y or S.y + clamp(S.vy, -3, 3) * 0.8, 2.5); M.hh = S.hdg; M.land = nil end
function H.goTo(x, z, land, y, name)
  if name == "HERE" and land and land.free and X.anyDead and HM.id then local a, b, d = HM.try(HM.flat, x, z, X.crip and 130 or 400); if a and d > 5 then x, z = a, b end end      -- (not on a steep slope, if the map knows something flatter close by)
  M.mode = "GOTO"; M.apt = nil; M.tx, M.tz, M.land, M.ty, M.tname = x, z, land, y, name; M.leg = "CLIMB"; M.cx, M.cz = S.x + S.vx, S.z + S.vz; M.cy = H.cruiseY(); M.hh = S.hdg; X.legT = nil; X.gate = nil
  if HM.id or HM.loading then HM.p, HM.hold, HM.weak, HM.hx, M.via, M.em, M.round, HM.upT = nil, nil, nil, nil, nil, nil, nil, nil; if HM.job == "plan" or HM.job == "watch" then HM.job, HM.co = nil, nil end; M.cy = land and land.free and S.y or H.cruiseY() end
  M.legD = sqrt((x - S.x) ^ 2 + (z - S.z) ^ 2)
end
function H.nearest()
  local b, bd = nil, 1e9; for n, p in pairs(H.pads) do local d = sqrt((p.x - S.x) ^ 2 + (p.z - S.z) ^ 2); if d < bd then b, bd = n, d end end
  return b, bd
end
function H.landAt(name) local p, n, a = H.place(name); if not p then return "NO PAD " .. tostring(name) end; H.goTo(p.x, p.z, { y = p.y, hdg = p.hdg }, nil, n); M.apt = a; msg("LANDING AT " .. n) end
function H.repick()      -- on the way to an airport: the pad it wanted is taken by now, another one is free
  if not (M.apt and M.mode == "GOTO" and M.land and M.leg == "CRUISE" and not M.em) or sqrt((M.tx - S.x) ^ 2 + (M.tz - S.z) ^ 2) > 500 then return end; local p = H.pads[M.tname]; if not p or not H.taken(p) then return end
  local q, n = H.place(M.apt); if q and n ~= M.tname and not H.taken(q) then local a, on, i, cy = M.apt, M.route.on, M.idx, M.cy; H.goTo(q.x, q.z, { y = q.y, hdg = q.hdg }, nil, n); M.apt, M.route.on, M.idx = a, on, i; M.cy = max(M.cy, cy or -1e9); msg(p and "PAD TAKEN: LANDING AT " .. n) end end
function H.landNearest()
  if M.mode == "GOTO" and M.land and (M.leg == "DESCEND" or not X.crip and sqrt((M.tx - S.x) ^ 2 + (M.tz - S.z) ^ 2) < 60) then return end
  M.route.on = nil; if HM.id and HM.try(HM.near) then return end
  local n, d = H.nearest(); if n and d < (X.crip and 60 or 1500) then H.landAt(n) else H.goTo(S.x, S.z, { free = true }, nil, "HERE") end
end
local function toward(x, z, vmax, amax)      -- wanted ground speed towards a point, able to stop there
  local dx, dz = x - S.x, z - S.z; local d = sqrt(dx * dx + dz * dz); if d < 1e-3 then return 0, 0, 0 end
  local turns = not X.ship and (X.levelOnly or X.lvRoll) and X.caps.left < 0.05; local kp = X.G.kvd and min(max(X.G.kvd / 2.2 * (turns and 2.2 / 6 or 1), min(X.G.kvd / 2.2, turns and 0.05 or 0)), 0.3) or X.G.kp      -- one that must turn before it can push goes for the point calmly, or it circles it for minutes (seen in the game)
  if X.ship then kp = min(kp, 0.12) elseif X.G.kvm then kp = min(kp, X.G.kvm / 2.4) end
  local v = min(sq(d, kp, amax), vmax); return v * dx / d, v * dz / d, d
end
local function climbTo(y, up, dn)
  local a = X.up * 0.6; local v = sq(y - S.y, X.G.kpz, y > S.y and min(a, 1.5) or a); return clamp(v, -(dn or X.lim.sink), up or X.lim.climb)
end
H.toward, H.climbTo = toward, climbTo
function H.steer(T, head, vx, vz)      -- which way the nose points
  if X.noYaw or X.weak then T.hdg = nil; return end
  local sp = sqrt(vx * vx + vz * vz)
  if (X.ship or X.levelOnly or X.lvRoll) and X.caps.left < 0.05 then      -- no side thrust: turn towards the force that is needed (that also points it into the wind), then drive
    local k = X.G.kvd or 0.2; local c = X.drag[1] * S.press / S.mass + 0.09; local wx, wz = k * (vx - S.vx) - X.ad[1] + c * S.vx, k * (vz - S.vz) - X.ad[3] + c * S.vz
    if c > 0.12 then wx, wz = c * vx - X.ad[1], c * vz - X.ad[3] end      -- a big hull in thick air: where it points it goes, sideways it stops by itself. Nose along the wanted way through the air
    local q = 1 - exp(-S.dt / (X.ship and 0.7 or c > 0.12 and 4 or 0.5)); X.sx, X.sz = (X.sx or 0) + (wx - (X.sx or 0)) * q, (X.sz or 0) + (wz - (X.sz or 0)) * q; wx, wz = X.sx, X.sz
    if sqrt(wx * wx + wz * wz) > clamp(0.12 * X.caps.fwd, 0.006, X.ship and 0.05 or 0.05) then local h = deg(atan2(wx, -wz)) % 360
      if X.caps.back > 0.3 * X.caps.fwd and abs(angDiff(h, S.hdg)) > (X.rev and 80 or 100) and (sp < 2.5 or X.caps.back > 0.6 * X.caps.fwd and M.leg ~= "CLIMB") then X.rev = true;  h = (h + 180) % 360 else X.rev = nil end; X.sh = h end
    local pv = X.caps.piv or 0; local tx, tz = M.mode == "GOTO" and M.tx or M.hx, M.mode == "GOTO" and M.tz or M.hz
    if abs(pv) > 5 and tx and M.mode ~= "CIRCLE" then      -- its side engines also push it sideways: close to the goal that is how it moves sideways, a turn on the spot would only carry it away
      local dx, dz = tx - S.x, tz - S.z; local h = max(sqrt(S.F[1] ^ 2 + S.F[3] ^ 2), 0.1); local e = (dx * S.F[3] - dz * S.F[1]) / h
      if dx * dx + dz * dz < (2.5 * pv) ^ 2 then X.sh = nil; X.rev = nil; T.hdg = (S.hdg - deg(clamp(e / (1.5 * pv), -0.6, 0.6))) % 360; return end end
    T.hdg = X.sh or S.hdg; return
  end
  if (X.ship or X.winged and (S.vb[1] > 0.3 * X.Vs or sp > 0.4 * X.Vs)) and sp > 2 then T.hdg = deg(atan2(vx, -vz)) % 360; return end
  T.hdg = head
end
function H.feel(T)      -- flown down by hand onto ground nobody knows the height of: it is told to sink, does not, and something carries it. That is the ground (it hopped about on its legs until it tipped)
  if S.vy < -0.25 or T.vy >= 0 or not X.adR then X.adR = (X.adR or X.ad[2]) + (X.ad[2] - (X.adR or X.ad[2])) * (1 - exp(-S.dt / 2)) end
  if T.vy < -0.3 and abs(S.vy) < 0.18 and S.gs < 2.5 and (S.wb or 0) < 0.2 and X.ad[2] - X.adR > 0.03 * S.grav then X.fgN = (X.fgN or 0) + S.dt else X.fgN = 0 end
  if X.fgN > 0.1 then T.vx, T.vz = 0, 0 end      -- (legs on the ground: no leaning any more)
  if X.fgN > 0.6 and not HM.try(HM.above, 3) then X.fgN = 0; H.touchdown(); return true end
end
-- MANUAL for an airship: the same keys, but it answers late. So the speed and the direction that are set stay close to what it really does, and letting go sets them to where it can stop.
-- Without engines that push sideways it keeps its nose while it hovers and holds its place only ahead and back: a nose that turns by itself is no help next to a dock
function H.manShip(T, vmax, amax)
  local s, dt, r = M.man, S.dt, X.caps; local fx, fz = S.F[1], S.F[3]; local h0 = max(sqrt(fx * fx + fz * fz), 0.1); fx, fz = fx / h0, fz / h0
  local top, vf = max(X.vc or 0, X.lim.speed), S.vx * fx + S.vz * fz; local lead = clamp(1.3 * r.fwd / (X.G.kvd or 0.3), 1, 5)
  if s.v ~= 0 then local up = s.v > 0; if up == (s.sp < vf) then s.sp = vf end      -- (at once, not only when the set speed has come down to the real one)
    s.vt = (s.vt or 0) + dt; s.sp = s.sp + s.v * (s.vt < 1.2 and 0.5 or max(0.6 * (up and r.fwd or r.back), 0.8)) * dt; s.sp = clamp(s.sp, vf - lead, vf + lead)      -- (a short touch: a little; held: all it has)
  else s.vt = nil; if abs(s.sp) < 0.3 then s.sp = 0 end end
  s.sp = clamp(s.sp, r.back > 0.01 and -3 or 0, top)
  s.yr = (s.yr or 0) + (rad(angDiff(S.hdg, s.h0 or S.hdg)) / dt - (s.yr or 0)) * (1 - exp(-dt / 0.3)); s.h0 = S.hdg      -- how fast it turns
  if X.noYaw then T.hdg = nil; s.hd = S.hdg
  elseif s.r ~= 0 then local w = X.lim.yaw; if abs(vf) < 2 and abs(r.piv or 0) > 5 then w = min(w, 2 / abs(r.piv)) end      -- (engines at the tail alone push it sideways while it turns)
    s.hd = (S.hdg + clamp(angDiff(s.hd + s.r * deg(w) * dt, S.hdg), -30, 30)) % 360; s.rt = s.r; T.hdg = s.hd
  else if s.rt then s.rt = nil; local q = s.yr; s.hd = (S.hdg + deg(q * abs(q) / (1.8 * max(r.yaw, 0.01)) + q * 0.4)) % 360 end; T.hdg = s.hd end
  local a = rad(s.hd)
  if s.sp ~= 0 then M.hx, M.hz = nil, nil; T.vx, T.vz = s.sp * sin(a), -s.sp * cos(a)
  elseif abs(vf) > 0.5 and not M.hx then T.vx, T.vz = 0, 0
  else if not M.hx then M.hx, M.hz = S.x + S.vx * 1.2, S.z + S.vz * 1.2 end
    if r.left < 0.05 then local e = (M.hx - S.x) * fx + (M.hz - S.z) * fz; M.hx, M.hz = S.x + e * fx, S.z + e * fz end; T.vx, T.vz = toward(M.hx, M.hz, min(vmax, 5), amax) end
  if s.u ~= 0 then M.hy = nil; T.vy = s.u * (s.u > 0 and X.lim.climb or X.lim.sink) else M.hy = M.hy or S.y + S.vy * 1.9; T.vy = climbTo(M.hy) end
  local g = H.ground(); local h = g and S.y - g
  if h and h < 6 then T.vy = max(T.vy, -0.4 - 0.25 * max(h, 0)); if h < 3 and abs(vf) < 6 then local k = clamp((h - 0.5) / 2.5, 0, 1); T.vx, T.vz = T.vx * k, T.vz * k; if s.u >= 0 and k < 1 and abs(s.sp) > 0.4 then T.vy = max(T.vy, 0.8); M.hy = nil end end end
  if (h and h < 8 or not h and M.y0 and S.y < M.y0 + 10) and T.vy < 0 then T.vy = max(T.vy, S.tilt > 3 and -0.3 or -0.8) end      -- (a long ship swings after a fast descent: not down onto its nose)
  if h and h < 0.15 and s.u < 0 and abs(S.vy) < 0.18 and S.gs < 2.5 then X.tdN = (X.tdN or 0) + dt; if X.tdN > 0.4 then H.touchdown(); return end else X.tdN = 0 end
  if not h and S.tilt < 4 then H.feel(T) end
end
-- MANUAL: the pilot asks for climb, turn and speed, from hovering to flying on the wings, and the computer moves engines, nozzles and surfaces (as in an F-35B). Let go and it keeps
-- height, direction and speed. M.man: u (climb +), r (turn right +), v (faster +), each -1..1; sp = the speed that is set, hd = the direction
function H.manual(T, vmax, amax)
  if X.ship then return H.manShip(T, vmax, amax) end
  local s, dt = M.man, S.dt; local fx, fz = S.F[1], S.F[3]; local h0 = max(sqrt(fx * fx + fz * fz), 0.1); fx, fz = fx / h0, fz / h0
  local top = max(X.vc or 0, X.lim.speed); if X.winged then top = X.vc end; local vf = S.vx * fx + S.vz * fz
  if s.v ~= 0 then s.sp = s.sp + s.v * max(0.6 * amax, 0.8) * dt * (abs(s.sp) < 3 and 0.7 or 1); s.sp = clamp(s.sp, vf - 4, vf + 5) elseif abs(s.sp) < 0.4 then s.sp = 0 end
  s.sp = clamp(s.sp, X.caps.back > 0.2 and -3 or 0, top)
  local v = s.sp; local V = max(abs(vf), abs(v)); local fast = clamp((V - 3) / 5, 0, 1)
  local wr = X.lim.yaw * 0.6; if V > 3 then wr = min(wr, S.grav * math.tan(clamp(X.tiltMax, 0.1, 0.6)) * 0.8 / V) end      -- on the spot as fast as it turns, fast as tight as its bank carries it
  if X.noYaw then T.hdg = nil; s.hd = S.hdg else
    if s.r ~= 0 then s.hd = S.hdg + clamp(angDiff(s.hd + s.r * deg(wr) * dt, S.hdg), -30, 30) end; s.hd = s.hd % 360; T.hdg = s.hd end
  local a = rad(s.hd)
  if s.sp == 0 and abs(vf) < 4 then if not M.hx then M.hx, M.hz = S.x + S.vx * 1.2, S.z + S.vz * 1.2 end; T.vx, T.vz = toward(M.hx, M.hz, min(vmax, 8), amax)
  else M.hx, M.hz = nil, nil; T.vx, T.vz = v * sin(a), -v * cos(a) end
  if s.u ~= 0 then M.hy = nil; T.vy = s.u * (s.u > 0 and X.lim.climb or X.lim.sink) * (0.6 + 0.4 * fast) else M.hy = M.hy or S.y + S.vy * 0.8; T.vy = climbTo(M.hy) end
  local g = H.ground(); local h = g and S.y - g
  if h and h < 3 and V < 6 then local k = clamp((h - 0.5) / 2.5, 0, 1); T.vx, T.vz = T.vx * k, T.vz * k; T.vy = max(T.vy, -0.4 - 0.5 * max(h, 0)); if s.u >= 0 and k < 1 and abs(v) > 0.5 then T.vy = max(T.vy, 0.8); M.hy = nil end end
  if not h and M.y0 and S.y < M.y0 + 8 and T.vy < 0 and V < 6 then T.vy = max(T.vy, -1.2) end
  if h and h < 0.15 and s.u < 0 and abs(S.vy) < 0.18 and S.gs < 2.5 then X.tdN = (X.tdN or 0) + dt; if X.tdN > 0.4 then H.touchdown(); return end else X.tdN = 0 end
  if not h then H.feel(T) end
end
-- the keys: S climb, W sink (like pulling and pushing), A D turn, R F faster and slower, SPACE stop. H.held: which are down, from the computer's keyboard or the Linked Typewriter
H.held = {}; H.MKEY = { s = true, w = true, a = true, d = true, r = true, f = true, space = true }
function H.keyIn()
  local k = H.held; local t = H.tw or k; local function on(n) return k[n] or t[n] end; local function two(a, b) return (on(a) and 1 or 0) - (on(b) and 1 or 0) end
  local u, r, v = two("s", "w"), two("d", "a"), two("r", "f"); local any = u ~= 0 or r ~= 0 or v ~= 0 or on("space")
  if M.phase == "AIR" and M.mode == "MAN" then local s = M.man; if any or s.key then s.key = any; s.u, s.r, s.v = u, r, on("space") and X.ship and 0 or on("space") and (s.sp > 0.3 and -1 or s.sp < -0.3 and 1 or 0) or v; if X.ship and on("space") then s.sp = 0 end end; X.tkT = 0; return end
  local tk = H.tw and (H.tw.s or H.tw.w or H.tw.a or H.tw.d) and not (H.tw.s and H.tw.w) and not X.anyDead and not X.weak      -- from the seat: a key held for half a second takes it from the autopilot
  if tk and M.phase == "AIR" and M.mode ~= "STICK" then X.tkT = (X.tkT or 0) + S.dt; if X.tkT > 0.5 then X.tkT = 0; M.manG = true; H.manOn() end else X.tkT = 0 end
end
function H.keyLoop()      -- the Linked Typewriter on board, through the peripheral router (craft.txt: typewriter = its place seen from there)
  local p = H.craft.typewriter; if not p then while true do sleep(3600) end end
  local w; while true do
    if not w then local ok, q = pcall(function() return H.PR and H.PR.wrap(p[1], p[2], p[3]) end); w = ok and type(q) == "table" and q.getPressedKeyCodes and q or nil; if not w then H.tw = nil; sleep(5) end end
    if w then local ok, c = pcall(w.getPressedKeyCodes); if ok and type(c) == "table" then local o = {}; for _, v in pairs(c) do local n = keys.getName(v); if n and H.MKEY[n] then o[n] = true end end; H.tw = o
        if next(o) then H.touchT = os.epoch("utc") / 1000 end
        if M.phase == "PARKED" and M.manG and o.s then H.cmd("man 1 0 0"); sleep(1) end
      else w = nil; H.tw = nil end; sleep(M.phase == "PARKED" and 0.25 or 0.05) end end
end
function H.manOn()      -- MANUAL on in the air: from the speed and the direction it has now; the trip waits
  if M.mode == "MAN" then return end
  M.mtrip = nil; if M.mode == "GOTO" and M.tx and M.tname ~= "HERE" then M.mtrip = { x = M.tx, z = M.tz, land = M.land, ty = M.ty, name = M.tname, on = M.route.on, idx = M.idx } end
  local v = S.gs; local fast = v > 4; M.route.on = nil; M.land = nil; X.gate = nil; X.fgN = 0; M.hx, M.hz, M.hy = nil, nil, S.y
  M.man = { u = 0, r = 0, v = 0, sp = fast and v or 0, hd = fast and deg(atan2(S.vx, -S.vz)) % 360 or S.hdg }; if fast and abs(angDiff(M.man.hd, S.hdg)) > 60 then M.man.sp = 0; M.man.hd = S.hdg end
  M.mode = "MAN"; msg("YOU ARE FLYING")
end
function H.manOff()      -- and off: on with the trip, or it stays here
  local q = M.mtrip; M.mtrip = nil; if M.mode ~= "MAN" then return end
  if q then H.goTo(q.x, q.z, q.land, q.ty, q.name); if q.on then M.route.on = true; M.idx = q.idx end; msg("MANUAL OFF: ON WITH THE TRIP") else H.holdHere(); msg("MANUAL OFF: HOVER") end
end
function H.stick(T, vmax, amax)
  local s = M.stick; local v = min(X.lim.speed, 8); local fx, fz = S.F[1], S.F[3]; local h = max(sqrt(fx * fx + fz * fz), 0.1); fx, fz = fx / h, fz / h
  local f, r = s.f * v, s.r * v
  if abs(f) + abs(r) > 0.05 then M.hx, M.hz = nil, nil; T.vx, T.vz = f * fx - r * fz, f * fz + r * fx
  else if not M.hx then M.hx, M.hz = S.x + S.vx * 1.2, S.z + S.vz * 1.2 end; T.vx, T.vz = toward(M.hx, M.hz, vmax, amax) end
  if abs(s.u) > 0.05 then M.hy = nil; T.vy = s.u * (s.u > 0 and X.lim.climb or X.lim.sink) * 0.6 else M.hy = M.hy or S.y + S.vy * 0.8; T.vy = climbTo(M.hy) end
  local g = H.ground(); local h = g and S.y - g      -- close to the ground: up first, then away; down slowly, and it may land that way
  if h and h < 3 then local k = clamp((h - 0.5) / 2.5, 0, 1); T.vx, T.vz = T.vx * k, T.vz * k; T.vy = max(T.vy, -0.4 - 0.5 * max(h, 0)); if s.u >= 0 and k < 1 and abs(f) + abs(r) > 0.05 then T.vy = max(T.vy, 0.8); M.hy = nil end end
  if not h and M.y0 and S.y < M.y0 + 8 and T.vy < 0 then T.vy = max(T.vy, -1.2); T.vx, T.vz = T.vx * 0.5, T.vz * 0.5 end      -- as low as the start and nobody knows the ground here: careful
  if h and h < 0.15 and s.u < 0 and abs(S.vy) < 0.18 then X.tdN = (X.tdN or 0) + S.dt; if X.tdN > 0.4 then H.touchdown() end else X.tdN = 0 end
  if not h and H.feel(T) then return end
  if abs(s.y) > 0.05 then M.hh = nil; X.yawT = S.hdg + clamp(angDiff((X.yawT or S.hdg) + s.y * deg(X.lim.yaw) * 0.6 * S.dt, S.hdg), -25, 25); T.hdg = X.yawT % 360
  else M.hh = M.hh or (X.yawT or S.hdg) % 360; X.yawT = nil; T.hdg = M.hh end
end
function H.descend(T, d, vmax, amax)      -- straight down onto the pad
  T.vx, T.vz = toward(M.tx, M.tz, min(vmax, 5), amax); H.steer(T, M.hh, T.vx, T.vz); if X.push2 then X.p2h = X.p2h or S.hdg; T.hdg = X.p2h end      -- (no turning after every little push: that only stirs it up)
  if X.crip and (X.dsT or 0) > 12 and not X.gate and not M.land.free and X.dsX == M.tx then M.land = { free = true, guess = M.land.y or M.land.guess }; M.tx, M.tz = S.x, S.z end      -- crippled: beside the pad is better than waiting for calm that does not come
  local ld = M.land; local yG = ld.y and ld.y + X.gear      -- height of the centre of mass when it stands there
  local h = yG and S.y - yG or 99
  local z = craft.size or {}; local sz = clamp(0.025 * max(z.length or 0, z.span or 0), 1.4, X.ship and 1.5 or 2.2)      -- a ship of 90 m stands well two metres beside the middle
  X.dsT = X.dsT and X.dsX == M.tx and X.dsZ == M.tz and X.dsT + (X.gate and 0 or S.dt) or 0; X.dsX, X.dsZ = M.tx, M.tz; local pt = clamp((X.dsT - 8) / 30, 0, 1)      -- gusts, a slow server: it does not get calmer by waiting. After 8 s it asks for a little less, after 38 s for what is still safe
  local hi = clamp((h - 4) / 4, 0, 1); local dl = sz + 0.6 * pt + hi * (1.1 + 0.06 * clamp(h - 8, 0, 30) + pt); local ok = d < dl and S.gs < 0.7 + 0.6 * pt + 0.8 * hi and S.tilt < 14 + 6 * pt
  local vd; local a = clamp(X.up * 0.5, 0.02, 1.2)
  local dip = min(0.6 * (abs(S.F[2]) * (z.length or 0) + abs(S.L[2]) * (z.span or 0)), 5)      -- a long hull that hangs crooked touches with its low end first
  if yG then if X.jetTW then a = clamp((X.jetTW - 1.02) * 0.4 * S.grav, 0.25, a) end; vd = min(X.lim.sink, 0.55 + max(sqrt(2 * a * max(h - 1.5 - dip - 8 * (X.hold - 0.05) + min(S.vy, 0) * (0.3 * X.zTau + X.ahead), 0)) - a / X.G.kvz, 0));      -- (a / kvz: so much does it lag behind a speed that gets less and less; jets have less and less to give near the ground)
    if h < 1.8 + dip then vd = 0.45 end; if X.pendulum and X.gate and h < 2.5 then T.vx, T.vz = 0, 0; X.ghd = X.ghd or S.hdg; if T.hdg then T.hdg = X.ghd end else X.ghd = nil end;      -- (and the nose stays where it is: with its legs on the ground one walked 5 m away, turning after every little force)
    if X.ship then vd = min(vd, 0.35 + h * X.G.kpz * 0.6) end
  else vd = X.fadeOn and ld.guess and min(X.lim.sink, max((S.y - ld.guess - X.gear) * 0.3, 1.2)) or (ld.guess and S.y - ld.guess - X.gear > 12) and min(X.lim.sink, 3) or 1; vd = min(vd, 0.6 + 12 * X.up); if HM.id and not ld.said and not X.fadeOn then vd = HM.try(HM.sink, vd) or vd end end
  if X.noYaw == "lost" then ok = true end
  if ld.free then      -- any place will do: it does not hunt for one point, it comes down where it is, only not while it is moving or leaning much
    if ok or X.gate then X.frT = nil else X.frT = X.frT or S.t; local w = S.t - X.frT
      if w > 6 and (not X.crip or w < 15) then M.tx, M.tz = S.x + S.vx, S.z + S.vz; if S.gs < min(0.7 + (w - 6) * 0.04, 1.8) and S.tilt < min(14 + (w - 6) * 0.5, 28) then ok = true end
      elseif X.crip and w > 15 then X.wkOk = true end end
    if X.crip and (X.wkOk and S.tilt < 28 or X.nose) and S.gs < (S.y - (ld.y or ld.guess or M.y0 or S.y) > 15 and 9 or 3.5) then M.tx, M.tz = S.x + S.vx, S.z + S.vz; ok = true end      -- crippled: it gets no calmer than this. High up it may circle while it sinks
  end
  if ok or X.gate and h < 1.2 + pt and (h > 0.6 and d < sz + 0.5 + 0.6 * pt) or h < 0.5 then X.gate = true; X.wT = nil; T.vy = -vd; if h < 1.0 then local q = X.anyDead and 0.35 or clamp(0.35 + (d - 1) * 0.6, 0.35, 1); T.vx, T.vz = T.vx * q, T.vz * q end      -- (a gust just above the ground carried it 3 m away: it had already let go)
 
  else X.gate = nil; T.vy = (h < 4 and d > sz + 0.8 + pt) and 0.6 or 0; X.wT = X.wT or S.t; if S.t - X.wT > 45 and h < 8 then X.wT = S.t; T.vy = 1 end end
  -- crippled, legs on the ground, and bouncing: it is told to sink and on average it does not. It took that for flying, leaned to get back to the pad
  -- and ran over the ground, faster and faster (5 m/s in the simulator)
  X.vyA = (X.vyA or S.vy) + (S.vy - (X.vyA or S.vy)) * (1 - exp(-S.dt / 0.4)); local hg = (ld.y or ld.guess) and S.y - (ld.y or ld.guess) - X.gear or 99
  if X.anyDead and hg < 0.6 and hg > -1.5 then      -- so low there is no going back: down, and no more leaning for the pad
    T.vy = -0.45; T.vx, T.vz = 0, 0; if X.vyA > -0.2 or hg < 0.12 then X.tdB = (X.tdB or 0) + S.dt; if X.tdB > 0.25 or hg < 0.12 then X.tdB = nil; H.touchdown(); return end end
  else X.tdB = nil end
  if X.crip and not yG and not ld.guess then      -- crippled, over ground of unknown height: it sank steadily, and now it does not any more although it is still told to. That is the ground (it bounced and ran over the grass until it tipped)
    if T.vy < -0.4 and abs(X.vyA - T.vy) < 0.3 then X.snT = (X.snT or 0) + S.dt elseif T.vy >= 0 then X.snT = 0 end
    X.stN = (X.snT or 0) > 1.5 and T.vy < -0.4 and S.vy > (X.spin and max(T.vy + 0.5, -0.3) or T.vy + 0.6) and (X.stN or 0) + S.dt or 0
    if X.stN > (X.spin and 0.8 or S.vy > T.vy + 0.85 and 0.12 or 0.3) and not HM.try(HM.above, 3) then X.snT, X.stN = 0, 0; H.touchdown(); return end end
  -- turning round and round it turns evenly (in the air less than 0.1 rad/s up and down, gusts too). The first leg on the ground takes at least 0.13 off at once: down, before it runs over the ground
  if X.spin then local w = abs(X.om[3]); X.spA = (X.spA or 0) + (w - (X.spA or 0)) * (1 - exp(-S.dt)); if X.spA > 0.85 * C.spin and X.spA - w > 0.12 and T.vy <= 0 and not HM.try(HM.above, 3) then X.spA = nil; H.touchdown(); return end else X.spA = nil end
  if S.vy < -0.25 or T.vy >= 0 or not X.adR then X.adR = (X.adR or X.ad[2]) + (X.ad[2] - (X.adR or X.ad[2])) * (1 - exp(-S.dt / 2)) end
  -- touchdown: it does not sink any more although it was told to
  if abs(S.vy) < 0.18 and T.vy < 0 and (h < 0.08 or X.ad[2] - (X.adR or 0) > 0.03 * S.grav) and (h < 0.9 + 0.045 * max(max(z.length or 0, z.span or 0) - 12, 0) or not yG) then X.tdN = (X.tdN or 0) + S.dt else X.tdN = 0 end
  if X.tdN > (not yG and 0.6 or h < 0.9 and 0.25 or 1) and not (X.crip and not yG and HM.try(HM.above, 3)) then H.touchdown() end      -- (a craft of 60 m stands with one leg on a bump: the middle is still a metre or two up)
end
function H.travel(T, vmax, amax)
  local dx, dz = M.tx - S.x, M.tz - S.z; local d = sqrt(dx * dx + dz * dz); local line = H.lineY(); if HM.id then line = HM.try(HM.floor) end
  if (HM.id or HM.loading) and M.leg ~= "DESCEND" and HM.try(HM.wait, T) then return end
  local pg = (M.via and HM.left() or d) + abs((M.leg == "DESCEND" and M.land and M.land.y or M.cy) - S.y) + (M.leg == "CLIMB" and 1e5 or M.leg == "CRUISE" and 5e4 or 0); if M.pgX ~= M.tx or M.pgZ ~= M.tz or pg < (M.pg or 1e9) - 2 then M.pg, M.pgT, M.pgX, M.pgZ = pg, S.t, M.tx, M.tz end
  if S.t - (M.pgT or S.t) > 120 and not (M.land and M.land.free) then M.pgT = S.t; M.route.on = nil; H.goTo(S.x, S.z, { free = true }, nil, "HERE"); M.leg = "DESCEND"; msg("NO PROGRESS: LANDING HERE"); return end
  if M.leg == "DESCEND" then return H.descend(T, d, vmax, amax) end
  -- full power and it climbs no more: this is as high as it goes. High enough and over the terrain line: travel here, a little lower. Otherwise land
  if (M.leg == "CLIMB" or M.leg == "CRUISE") and M.cy > S.y + 2 and abs(S.vy) < 0.4 and (S.short or 0) > 0.03 * S.grav and not X.ship and not (X.wing and S.wb > 0.1) then X.cT = (X.cT or 0) + S.dt else X.cT = 0 end
  if X.cT > 8 then X.cT = 0; local top = S.y - 2; if HM.id then X.topY = top end; if S.y > (M.y0 or -1e9) + 10 and (not line or top > line) then M.cy = top; msg(fmt("AS HIGH AS IT GOES: Y %d", floor(top)))
    elseif HM.id and not X.anyDead and HM.try(HM.goes) then HM.p = nil; HM.hold = true; HM.weak = S.y <= (M.y0 or -1e9) + 10; return      -- (the map may know a way round for this height)
    else M.route.on = nil; H.goTo(S.x, S.z, { free = true, guess = M.y0 and M.y0 - X.gear }, nil, "HERE"); M.leg = "DESCEND"; M.weak = true; msg("TOO HEAVY TO CLIMB ANY HIGHER: LANDING HERE. Remove weight or add lift"); return end end
  if M.leg == "CLIMB" then      -- straight up first
    T.vx, T.vz = toward(M.cx, M.cz, vmax, amax); T.vy = climbTo(M.cy); if M.via then dx, dz = M.via[1].x - S.x, M.via[1].z - S.z end; H.steer(T, d > 15 and deg(atan2(dx, -dz)) % 360 or M.hh, T.vx, T.vz)
    local ready = S.y > M.cy - 2.5 or (not line or S.y > line) and S.y > M.cy - 25 and S.y > (M.y0 or -1e9) + 12
    if d < 4 and M.land then ready = true end
    if ready and not X.legT then X.legT = S.t end
    if ready and (d < 15 or not T.hdg or X.ship or abs(angDiff(T.hdg, S.hdg)) < 25 or S.t - X.legT > 20) then M.leg = "CRUISE"; X.legT = nil end
    return
  end
  if M.via then HM.try(HM.bend, T, vmax, amax, line); return end
  local last = not M.route.on or M.idx >= #M.route or M.land or M.rw
  T.vx, T.vz = toward(M.tx, M.tz, vmax, amax)
  if not last and d > 0.1 then local v = min(vmax, max(sqrt(T.vx ^ 2 + T.vz ^ 2), 0.5 * vmax)); T.vx, T.vz = v * dx / d, v * dz / d end
  T.vy = climbTo(H.low(M.cy, 4), nil, line and S.y < line and 0 or nil)
  if d > 12 then M.hh = deg(atan2(dx, -dz)) % 360 end; H.steer(T, M.hh, T.vx, T.vz)
  if X.winged and S.vb[1] > 0.35 * X.Vs and S.y < M.cy - 7 and S.vy < -1.5 and not (X.abortT and S.t - X.abortT < 40) then X.abortT = S.t; msg("TRANSITION ABORTED: BACK TO HOVER") end      -- sinking away between hovering and flying: the wing does not carry
  if not last and d < max(4, S.gs * S.gs / (2.4 * amax)) then return H.nextWp() end
  X.near = d < 15 and (X.near or 0) + S.dt or 0; local wd = clamp((X.near - 12) / 20, 0, 1)      -- a restless hover (gusts, a slow server) does not wait for ever: the last metres are flown on the way down
  X.wkT = X.crip and (X.wkT or 0) + S.dt or 0; if X.crip and M.land and (d < (X.spin and 12 or clamp(2.5 + (X.wkT - 15) * 0.4, 2.5, 12)) and d > 2 and S.gs < 1 or X.nose and S.gs < 3) then M.land = { free = true, guess = d < 40 and (M.land.y or M.land.guess) or nil }; M.tx, M.tz = S.x, S.z; d = 0 end      -- balances on two engines: down beside the pad is better than a long hunt for its middle
  if X.crip and HM.id and M.land and (X.flN or 0) < 3 and d > 25 and (X.wkT > 12 and S.gs < 5 and d > 70 or X.wkT > 45) then X.flN = (X.flN or 0) + 1      -- caught again it is somewhere else than where the engine died (it flew 27 m/s): the flat place nearest to here, now
    local a, b, e = HM.try(HM.flat, S.x + S.vx, S.z + S.vz, 100); if a and e < d - 15 then M.land = { free = true }; M.tx, M.tz = a, b; X.wkT = 0; d = e end end
  if X.crip and M.land and X.wkT > (M.land.free and 80 or 45) then X.wkT = 0; M.land = { free = true, guess = d < 40 and (M.land.y or M.land.guess) or nil }; M.tx, M.tz = S.x, S.z; M.leg = "DESCEND"; return end      -- long enough: it cannot get there or not stand still there, so down here
  if d < (X.ship and 2.5 or 1.5) + 3 * wd and S.gs < 0.9 + 1.6 * wd and not X.wait then      -- (wait: hoverlink.lua, somebody else is on the pad)
    if M.land then M.leg = "DESCEND"; if M.land.hdg and not X.ship then M.hh = M.land.hdg end
    else H.holdHere(M.ty or M.cy); M.hx, M.hz = M.tx, M.tz; M.route.on = nil; msg("ARRIVED" .. (M.tname and " AT " .. M.tname or "")) end
  end
end
-- ---------------------------------------------------------------- runways ---
-- A VTOL with wings and wheels can roll: wings and engines carry it together, so it gets away with more weight than it can hover with, and needs less power. A runway is a pad with a
-- length: x z = the end where the landing begins, hdg = the way it lies, len in metres.   M.rw = the one in use, u = metres past its beginning, e = metres right of its middle
function H.rwGmax() if not X.wing then return 15 end; return clamp(floor(deg(math.atan(0.6 * X.lim.sink / max(H.vRoll(0.8), 3)))), 3, 15) end      -- the steepest it can follow at its landing speed without sinking too fast (above 15 degrees the air from below lifts the wing: it did not get down any more)
function H.rwG(q) local g = q.gs or 6; if not H.ov("glide") then g = min(g, H.rwGmax()) end; return math.tan(rad(clamp(g, 2, 45))) end
function H.pusher() local f = 0; for _, o in ipairs(A) do if o.dir and o.dir[1] > 0.7 and #o.tl == 0 and not o.surf and o.health > 0.5 then f = f + o.F * S.press ^ (o.pexp or 1) end end; return f * K.kF / S.mass end      -- m/s2 from the engines that only push
function H.wingLow()      -- does the wing carry it near the ground? High up the air can be too thin for that
  if X.winged or not (X.wing and X.limV and X.caps.fwd > 0.3) then return X.winged end; local ok, p = pcall(function() return X.airP(M.rw and M.rw.y or M.y0 or S.y) end); return ok and p and X.Vs * S.press / max(p, 0.02) < 0.85 * X.lim.speed or false end
function H.rolls() return H.wingLow() and (craft.wheels or 0) >= 3 and H.pusher() > 0.8 and not X.noYaw and not X.anyDead end      -- (rotors that swivel all the way hover well and hardly push while they lift)
function H.rwAt(q) local a = rad(q.hdg); local dx, dz = S.x - q.x, S.z - q.z; return dx * sin(a) - dz * cos(a), dx * cos(a) + dz * sin(a) end
function H.vRoll(k, tw)      -- the speed at which wings (nose 6 degrees up) and engines carry it together; k: how much of the engines' lift is counted on
  local w = X.wing; local lift = S.press * (w.A + w.B * sin(min(X.alMax, rad(6)))); local miss = 1 - k * min(tw or X.caps.TW, 1.5)
  return max(1.15 * miss * S.mass * S.grav / max(lift, 1e-6), 0.3 * X.Vs, 5) end
function H.rwNeed(q)      -- metres it rolls to take off, and to land
  local v, t = H.vRoll(0.9, X.jetTW), H.vRoll(0.8); local a = max(0.42 * H.pusher(), 0.3); return v * v / (2 * a) + 15, t * t / (2 * max(0.5 * X.caps.back, 0.7)) + 25 end
function H.rwWay(T, q, v, e, k)      -- along the middle of the runway: T.vx vz at the speed v
  local a = rad(q.hdg); local c = clamp(-k * e, -0.35 * max(v, 3), 0.35 * max(v, 3)); T.vx, T.vz = v * sin(a) + c * cos(a), -v * cos(a) + c * sin(a); return c end
function H.rollOut(T)      -- the takeoff roll
  local q = M.rw; local u, e = H.rwAt(q); local v = S.vb[1]; local vr = M.vr; T.lvl = true
  X.gp, X.gr = X.park[1], X.park[2]; if v > 0.9 * vr then X.gp = X.gp + rad(6) * clamp((v - 0.9 * vr) / (0.1 * vr), 0, 1) end
  local c = H.rwWay(T, q, v + 6, e, 0.4); T.hdg = (q.hdg + deg(atan2(c, max(v, 4)))) % 360
  if v >= 0.9 * vr then M.rot = true end
  X.ramp = not M.rot and min(X.ramp + 0.2 * S.grav * S.dt, 0.3 * S.grav) or min(X.ramp + 0.6 * S.grav * S.dt, 1.5 * S.grav); T.ramp = X.ramp
  if S.y > M.y0 + 0.25 and S.vy > 0.05 then
    X.lift = true; X.att0 = S.t; X.fwT = S.t + 3; for i = 1, 3 do X.d[i] = K.d0[i]; X.wh[i] = X.om[i]; X.wf[i] = X.om[i] end; X.vh = { S.vx, S.vy, S.vz }; X.vf = { S.vx, S.vy, S.vz }; X.dslow = nil; X.ground = false; H.recap(true)
    M.phase = "AIR"; M.mode = "RWY"; M.leg = "OUT"; M.hy = M.y0 + 25; X.rolled = K.tuned or nil; msg("AIRBORNE"); return end
  local left = q.len - u; if not M.rwStop and not M.rot and left < v * v / (2 * max(0.5 * X.caps.back, 0.7)) + 8 then M.rwStop = true; msg("RUNWAY TOO SHORT: STOPPING") end
  local w = X.rwV; if not w or w.r ~= q or S.t < w.t then w = { r = q, v = v, t = S.t, s = S.t }; X.rwV = w end; if v > w.v + 0.4 then w.v = v; w.t = S.t end      -- it has to get faster all the time
  if S.t - w.t > 3 and S.t - w.s > 6 and not M.rwStop and not M.rot then M.rwStop = "off"; msg("NO THRUST: STOPPING") end
  if abs(e) > 12 and not M.rwStop then M.rwStop = true; msg("BESIDE THE RUNWAY: STOPPING") end
  if M.rwStop then if M.rwStop == "off" or S.gs < 5 or X.caps.back < 0.3 then X.offA = true end; T.vx, T.vz = 0, 0; T.hdg = q.hdg; X.gp = X.park[1]; X.ramp = min(X.ramp, 0.15 * S.grav); T.ramp = X.ramp; if S.gs < 0.7 then H.refuse(M.msg or "STOPPED"); M.rwStop = nil end end
end
function H.rwA() return 0.65 * S.grav * math.tan(clamp(X.tiltMax, 0.1, 0.6)) end      -- how hard it turns, m/s2
function H.rwR(v) return v * v / H.rwA() + 1.5 * v end      -- how wide it turns
function H.rwFrom()      -- the end of the glide path: how far before the runway it comes in, at which height
  local q = M.rw; local cy = max(H.cruiseY(), q.y + X.gear + 20); local v = min(X.vc, max(1.15 * X.Vs, 8)); local G = H.rwG(q); local vg = max(0.6 * X.lim.sink / G, H.vRoll(0.8)); if X.caps.TW > 1.2 then v = min(v, sqrt(vg * vg + 420)) end; return clamp((cy - q.y - X.gear) / G + max(v * v - vg * vg, 0) / 0.7 + 2 * v, 6 * v, 4000) + H.rwR(v), cy, v end
function H.rwPt(u, e) local q = M.rw; local a = rad(q.hdg); return q.x + u * sin(a) + e * cos(a), q.z - u * cos(a) + e * sin(a) end
function H.rwJoin(q)      -- where it joins the way in: past the runway on one side, round, and in. Sets M.rw -> x, z, metres to fly, why not
  M.rw = q; X.rwOn = nil; local u, e = H.rwAt(q); local d, cy, v = H.rwFrom(); M.sd = e >= 0 and 1 or -1; local wide = 2 * H.rwR(v); local x, z = H.rwPt(-d, M.sd * wide)
  if u < -d and abs(e) < 0.6 * -u then x, z = H.rwPt(-d, 0); M.sd = 0 end      -- it comes from the right side already
  return x, z, sqrt((x - S.x) ^ 2 + (z - S.z) ^ 2) + d, HM.id and HM.try(H.rwHill, x, z, d, cy) or nil, cy, wide end
function H.landRw(q, keep)      -- a landing on the wheels on the runway q. keep: it is a stop of the route
  local on = keep and M.route.on or nil; local x, z, _, bad, cy, wide = H.rwJoin(q); M.hy = cy; M.route.on = nil; M.land = nil; M.apt = nil; X.gate = nil
  if bad and not q.force then M.rw = nil; if M.mode == "RWY" or keep then H.holdHere(max(S.y, cy)) end; msg(bad); return bad end
  M.jx, M.jz = x, z
  if sqrt((x - S.x) ^ 2 + (z - S.z) ^ 2) > max(8 * wide, 1500) and X.caps.TW > 1.08 then H.goTo(x, z, nil, nil, q.name) else M.mode = "RWY"; M.leg = "JOIN" end; M.route.on = on; msg("LANDING ON RUNWAY " .. q.name) end
function H.rwHill(x, z, d, cy)      -- is there a hill or a no-fly zone on the way round and down?
  local W = HM.half() + 12; local low = cy - X.gear - 8
  local function high(ax, az, bx, bz, t) local g = HM.way(ax, az, bx, bz, W); return g > t and g < 1e9 end
  local ox, oz = H.rwPt(-d, 0); local wide = 1.1 * H.rwR(min(X.vc, max(1.15 * X.Vs, 8))); local px, pz = H.rwPt(-d - wide, M.sd * wide)
  if high(S.x, S.z, x, z, low) or high(x, z, px, pz, low) or high(px, pz, ox, oz, low) then return "A HILL IS IN THE WAY ROUND: SET A HIGHER CRUISE HEIGHT" end
  for i = 1, 8 do local a, b = d * (i - 1) / 8 + 20, d * i / 8 + 20; local ax, az = H.rwPt(-a, 0); local bx, bz = H.rwPt(-b, 0); if high(ax, az, bx, bz, M.rw.y + a * H.rwG(M.rw) - 3) then return "A HILL IS IN THE WAY OF THE GLIDE PATH: STEEPER, OR FROM THE OTHER SIDE" end end
  for _, l in ipairs({ { S.x, S.z, x, z }, { x, z, px, pz }, { px, pz, ox, oz }, { ox, oz, M.rw.x, M.rw.z } }) do local L = HM.zWay(l[1], l[2], l[3], l[4], W); if L[1] then return "NO-FLY ZONE " .. tostring(L[1]) .. " IS IN THE WAY" end end
end
-- ---------------------------------------------------------------- airports ---
-- An airport is all places whose names begin alike: CITY/P1, CITY/P2 (pads), CITY/09, CITY/18L (runways, called after the lower of their two numbers). A runway works from both ends;
-- one = 1 or 2: only the way it is saved, or only the other way
function H.apt(n) return tostring(n):match("^([^/]+)/") end
function H.aptL(a, rw) local L = {}; for n, p in pairs(H.pads) do if (H.apt(n) == a or n == a) and (rw == nil or rw == (p.len ~= nil)) then L[#L + 1] = n end end; table.sort(L); return L end
function H.num(h) local n = round(h / 10) % 36; return n == 0 and 36 or n end
function H.opp(r) local d, s = tostring(r):match("^(%d%d)([LCR]?)$"); if d then return fmt("%02d%s", (tonumber(d) + 17) % 36 + 1, ({ L = "R", R = "L" })[s] or s) end end
function H.rwEnd(n, k)      -- one end of the runway n as something to use: k = 1 as saved, 2 = from the other side
  local p = H.pads[n]; local a, r = n:match("^([^/]+)/(.+)$"); local o = r and H.opp(r); local q = { x = p.x, z = p.z, y = p.y, hdg = p.hdg, len = p.len, gs = p.gs, key = n, k = k, name = n }
  if k == 2 then local h = rad(p.hdg); q.x, q.z, q.hdg = p.x + p.len * sin(h), p.z - p.len * cos(h), (p.hdg + 180) % 360; q.name = o and a .. "/" .. o or n end; return q end
function H.rwEnds(n, want)      -- the ends that may be used. n: a runway, one end of it (CITY/27) or an airport; want: a number, only the end that is called so
  local L, N = {}, {}; n = tostring(n or ""); if H.pads[n] and H.pads[n].len then N = { n } else local a, r = n:match("^([^/]+)/(.+)$"); local o = r and H.opp(r)
    if o and H.pads[a .. "/" .. o] and H.pads[a .. "/" .. o].len then N = { a .. "/" .. o }; want = r elseif not r then N = H.aptL(n, true) end end
  for _, m in ipairs(N) do local p = H.pads[m]; for k = 1, 2 do local q = H.rwEnd(m, k); if want and (q.name:match("/(.+)$") == want or H.num(q.hdg) == tonumber(want)) or not want and (not p.one or p.one == k) then L[#L + 1] = q end end end
  return L, #N end
function H.rwPick(n, want)      -- the best end of the best runway to land on -> it, or nil and why
  local L, c = H.rwEnds(n, want); if c == 0 then return nil, "NO RUNWAY " .. n elseif #L == 0 then return nil, "NOT THAT WAY ON " .. n end
  local was, wd = M.rw, M.sd; local b, bc, why, no, nc = nil, 1e9, nil, nil, 1e9
  for _, q in ipairs(L) do local _, need = H.rwNeed(q); local _, _, d, bad = H.rwJoin(q)
    if need > q.len * 0.85 then why = why or fmt("RUNWAY TOO SHORT: IT NEEDS %d M", round(need / 0.85)); if need / q.len * 1e5 + d < nc then no, nc = q, need / q.len * 1e5 + d end
    else if bad then why = bad; if d < nc then no, nc = q, d end else if H.link and H.link.onRwy and H.link.onRwy(q) then d = d + 5000 end; if d < bc then b, bc = q, d end end end end
  M.rw, M.sd = was, wd; if not b and no then local e = H.ask("runway", "land" .. n, why); if e then return nil, e end; no.force = true; b = no end; return b, why end      -- (OVERRIDE: the one with the least against it)
function H.taken(p) return H.link and H.link.busy and H.link.ready() and H.link.busy(p.x, p.z, p.y or S.y - X.gear, true) or nil end      -- somebody stands on that pad or goes there
function H.place(n)      -- a place, or the nearest free pad of an airport -> it, its name, the airport
  n = tostring(n or ""); if H.pads[n] then return H.pads[n], n end
  local L = H.aptL(n, false); if #L == 0 then L = H.aptL(n) end; local b, bc
  for _, m in ipairs(L) do local p = H.pads[m]; local d = sqrt((p.x - S.x) ^ 2 + (p.z - S.z) ^ 2) + (H.taken(p) and 1e6 or 0); if not bc or d < bc then b, bc = m, d end end
  if b then return H.pads[b], b, n end end
function H.rwNames(a)      -- the runways of an airport get the names they have at a real one: by direction, side by side with L, C and R from left to right as seen on the way in
  local G, used, new, old = {}, {}, {}, {}; for _, n in ipairs(H.aptL(a, true)) do if H.apt(n) then local p = H.pads[n]; local k = H.num(p.hdg); G[k] = G[k] or {}; G[k][#G[k] + 1] = { n = n, p = p }; used[k] = true end end
  for k, L in pairs(G) do local h = rad(L[1].p.hdg); table.sort(L, function(u, v) return u.p.x * cos(h) + u.p.z * sin(h) < v.p.x * cos(h) + v.p.z * sin(h) end)
    local c = math.ceil(#L / 3); local N = { k }; for d = 1, 17 do for _, m in ipairs({ k - d, k + d }) do if #N < c and m >= 1 and m <= 18 and not used[m] then N[#N + 1] = m; used[m] = true end end end; table.sort(N)
    local i = 0; for j, m in ipairs(N) do local z = floor(#L / #N) + (j <= #L % #N and 1 or 0); for f = 1, z do i = i + 1; new[L[i].n] = fmt("%s/%02d%s", a, m, z == 1 and "" or z == 2 and (f == 1 and "L" or "R") or f == 1 and "L" or f == z and "R" or z == 3 and "C" or tostring(f)) end end end
  for n in pairs(new) do old[n] = H.pads[n]; H.pads[n] = nil end; for n, m in pairs(new) do H.pads[m] = old[n] end
  for _, w in ipairs(M.route) do if new[w.name] then w.name = new[w.name] end end; if M.rw and new[M.rw.key] then local q = H.rwEnd(new[M.rw.key], M.rw.k); if M.tname == M.rw.name then M.tname = q.name end; M.rw = q end; H.saveCfg(); return new end
function H.aptAdd(a, len)      -- one more pad or runway where it stands -> its name
  local p = { x = S.x, z = S.z, y = S.y - X.gear, hdg = S.hdg, len = len }
  if not len then local i = 1; while H.pads[a .. "/P" .. i] do i = i + 1 end; H.pads[a .. "/P" .. i] = p; H.saveCfg(); return a .. "/P" .. i end
  if H.num(p.hdg) > 18 then local h = rad(p.hdg); p.x, p.z, p.hdg = p.x + len * sin(h), p.z - len * cos(h), (p.hdg + 180) % 360 end; H.pads[a .. "/NEW"] = p; return H.rwNames(a)[a .. "/NEW"] end
-- ---------------------------------------------------------------- stops of a route ---
function H.leg(i)      -- fly to the point i of the route
  local w = M.route[i]; if not w then return "NO WAYPOINT " .. tostring(i) end; M.idx = i; M.route.on = true
  if w.roll then local q, e = H.rwPick(w.name); if q and not H.rolls() then q, e = nil, "IT CANNOT ROLL" end; if not q then M.route.on = nil; H.holdHere(); return e end; M.rwN = nil; return H.landRw(q, true) end
  if w.land then local p, n, a = H.place(w.name); H.goTo(p and p.x or w.x, p and p.z or w.z, p and { y = p.y, hdg = p.hdg } or w.land, nil, n or w.name); M.apt = a else H.goTo(w.x, w.z, nil, nil, w.name) end; M.route.on = true end
function H.goOn(i)      -- parked at a stop: on to the point i, straight up, or on its wheels when it is too heavy for that
  local c = "route " .. i; H.plan(); local r = H.check(); if r.ok then return H.takeoff(nil, c) end
  local n = H.rolls() and H.rwUnder(); if n then return H.toRoll(n, c) end; return r.why end
function H.staying()      -- while it is parked: the wait at a stop, and what comes after a taxi
  if M.after and S.t > M.afterT then local c = M.after; M.after = nil; return H.auto(c) end
  local q = M.stay; if not q or S.t < q.t then return end; if M.manG then M.stay = nil; msg("NOT FLYING ON: MANUAL IS ON"); return end
  local Q = H.link and H.link.Q; local was = Q and Q.order; if Q then Q.order = Q.order or "ROUTE" end; local g = H.gate and H.gate(); local e      -- (nobody is asked: it waits until the air is free)
  if g and (q.n or 0) < 120 then q.n = (q.n or 0) + 1; q.t = S.t + 5; if M.msg ~= g then msg(g) end else M.stay = nil; e = g or H.goOn(q.i) end
  if Q then Q.order = was end; if type(e) == "string" and M.phase == "PARKED" then msg("NOT FLYING ON: " .. e) end end
-- ---------------------------------------------------------------- taxiing ---
-- On its wheels over the ground in straight lines: it turns on the spot, the lift engines take most of its weight off the wheels meanwhile. It sees no houses
function H.rwUnder() local b, bd; for n, p in pairs(H.pads) do if p.len then local u, e = H.rwAt(p); if u > -15 and u < p.len + 15 and abs(e) < 12 and (not bd or abs(e) < bd) then b, bd = n, abs(e) end end end; return b end      -- the runway it stands on
function H.startTaxi(g, after, name)      -- g = { x, z, hdg }: there, and then turned that way
  if M.phase ~= "PARKED" then return "ONLY ON THE GROUND" end; if not H.rolls() then return "IT CANNOT ROLL: THAT NEEDS WHEELS, ENOUGH WING AND ENGINES THAT PUSH" end; if not K.tuned then return "FIRST FLIGHT FIRST: IT DOES NOT KNOW ITS ENGINES YET" end
  local d = sqrt((g.x - S.x) ^ 2 + (g.z - S.z) ^ 2); if d > 2000 then return "TOO FAR TO TAXI" end; if g.y and abs(g.y + X.gear - S.y) > 6 then return "TAXI: IT IS NOT AS HIGH THERE AS HERE" end
  H.readMass(); M.refused = nil; M.done = nil; M.stay = nil; M.after = nil; X.anyDead = nil; H.deadList = nil; for _, o in ipairs(A) do o.health = 1 end; H.plan(); H.recap(true)
  X.gp, X.gr = rad(S.pitch), rad(S.roll); X.park = { X.gp, X.gr }; X.lift = nil; X.ramp = 0; X.qe = { 0, 0, 0, 0, 0, 0 }; X.gate = nil; M.mode = "HOLD"; M.rw = nil; M.y0 = S.y
  local L, w = {}, H.link; w = g.rw and w and w.onRwy and w.onRwy(g.rw); if w then return w .. " IS ON THE RUNWAY" end
  M.tx1 = { x = g.x, z = g.z, hdg = g.hdg, after = after, name = name, n = 0, y = S.y, pd = 1e9, pe = 1e9, pt = S.t }; M.phase = "TAXI"; msg("TAXIING" .. (name and " TO " .. name or "")); H.saveState() end
function H.taxiEnd(s, bad) if bad then return H.refuse(s) end; M.done = s; M.phase = "SETTLE"; M.setT = S.t; X.fz0 = min(X.got[6], S.grav); msg(s) end
function H.taxi(T)
  local g = M.tx1; if not g then return H.taxiEnd("TAXI STOPPED", true) end; local k = min(0.75, 0.85 * X.caps.TW); local ac = 0.9 * k ^ 1.5
  T.lvl = true; X.gp, X.gr = X.park[1], X.park[2]; X.ramp = min(X.ramp + 0.25 * S.grav * S.dt, k * S.grav); T.ramp = X.ramp
  local dx, dz = g.x - S.x, g.z - S.z; local d = sqrt(dx * dx + dz * dz); if d < 2 or g.near and d > g.near + 1 then g.at = true end; if d < 12 then g.near = min(g.near or 99, d) end
  local eh = angDiff(g.at and (g.hdg or S.hdg) or deg(atan2(dx, -dz)), S.hdg); local turn = abs(eh) > 25; if turn and S.gs < 0.6 then g.near = nil end
  local v = (g.at or turn) and 0 or min(k > 0.5 and 6 or 4, sqrt(2 * ac * d) + 0.3); local a = rad(S.hdg); T.vx, T.vz = v * sin(a), -v * cos(a); T.hdg = (S.hdg + clamp(eh, -40, 40)) % 360
  if X.ramp < 0.9 * k * S.grav then T.vx, T.vz, T.hdg = 0, 0, S.hdg; g.pt = S.t end      -- light on its wheels first
  if d < g.pd - 1 or abs(eh) < g.pe - 3 or g.at and S.gs > 0.5 then g.pd, g.pe, g.pt = d, abs(eh), S.t elseif S.t - g.pt > 12 then g.pd, g.pe = d, abs(eh); g.st = (g.st or 0) + 1; g.pt = S.t; if g.st > 1 then return H.taxiEnd("TAXI: IT DOES NOT GET ANY FURTHER", true) end end
  if max(abs(S.pitch - deg(X.park[1])), abs(S.roll - deg(X.park[2]))) > 12 then return H.taxiEnd("TAXI: THE GROUND IS TOO STEEP", true) end; if abs(S.y - g.y) > 8 then return H.taxiEnd("TAXI: UP OR DOWN TOO FAR", true) end
  if g.at and S.gs < 0.5 and (abs(eh) < 4 or not g.hdg) then
    if d > 4 and g.n < 4 then g.n = g.n + 1; g.at, g.near = nil, nil; g.pd, g.pe, g.pt = 1e9, 1e9, S.t return end      -- (rolled past it: back)
    if d > 8 then return H.taxiEnd(fmt("TAXI: MISSED IT BY %d M", round(d)), true) end; M.after = g.after; H.taxiEnd("TAXI DONE") end end
function H.lineUp(n, any)      -- where it lines up on the runway n (or airport) for a takeoff -> the end, metres past its beginning to stand at, true: it stands right already; or nil and why
  local L, c = H.rwEnds(n); if c == 0 then return nil, "NO RUNWAY " .. n end; local b, bc, bu, why
  for _, q in ipairs(L) do local u, e = H.rwAt(q); local need = any and 0 or H.rwNeed(q); local df = abs(angDiff(S.hdg, q.hdg)); local on = u > -10 and u < q.len and abs(e) < 8
    if on and df < 12 and q.len - u >= need then return q, u, true end
    if q.len < need then why = why or fmt("RUNWAY TOO SHORT: IT NEEDS %d M", round(need)) else local at = on and q.len - u > 1.15 * need and max(u, 2) or 2; local x, z = q.x + at * sin(rad(q.hdg)), q.z - at * cos(rad(q.hdg)); local d = sqrt((x - S.x) ^ 2 + (z - S.z) ^ 2) + df / 4
      if not bc or d < bc then b, bc, bu = q, d, at end end end
  if not b and not any and H.ov("runway") then local e = H.ask("runway", "rto", why); if e then return nil, e end; return H.lineUp(n, true) end      -- (OVERRIDE)
  return b, b and bu or why end
function H.toRoll(n, after)      -- to the beginning of the runway if it is not there yet, and off
  local q, u, ok = H.lineUp(n); if not q then return u end; local w = H.link and H.link.onRwy and H.link.onRwy(q); if w then return w .. " IS ON THE RUNWAY" end
  if ok then return H.takeoff(nil, after, q) end
  local a = rad(q.hdg); return H.startTaxi({ x = q.x + u * sin(a), z = q.z - u * cos(a), y = q.y, hdg = q.hdg, rw = q }, "rwy " .. q.key .. " takeoff" .. (after and " " .. after or ""), "RUNWAY " .. q.name) end
function H.rwTurn()      -- on the way there from far away: close enough to join?
  local q = M.rw; if M.tname ~= q.name or M.leg ~= "CRUISE" then return end
  if sqrt((M.tx - S.x) ^ 2 + (M.tz - S.z) ^ 2) < max(S.gs * S.gs / 1.2, 3 * S.gs) + 60 then M.mode = "RWY"; M.leg = "JOIN"; X.gate = nil end end
function H.rwTo(T, v, tr)      -- fly the track tr at the speed v; on the wings it goes round in a turn, it never flies a part of it backwards
  if S.gs > 0.4 * X.Vs then local now = deg(atan2(S.vx, -S.vz)); local df = angDiff(tr, now); if abs(df) > 150 and M.sd ~= 0 and M.leg == "FINAL" then df = M.sd * abs(df) end; local lead = deg(math.asin(clamp(H.rwA() / ((X.kvN or 0.3) * max(v, 3)), 0.08, 0.7))); tr = now + clamp(df, -lead, lead) end
  T.vx, T.vz = v * sin(rad(tr)), -v * cos(rad(tr)); T.hdg = tr % 360 end
function H.runway(T, vmax, amax)
  local q = M.rw; if not q then return H.holdHere() end
  local u, e = H.rwAt(q); local V = S.gs
  if M.leg == "OUT" then      -- away from the runway, climbing, until the wings carry it
    local c = H.rwWay(T, q, min(max(V + 5, 1.1 * M.vr), vmax), e, 0.15); T.hdg = (q.hdg + deg(atan2(c, max(V, 5)))) % 360; T.vy = min(climbTo(M.hy), V < 0.9 * X.Vs and 1.2 or 9)
    if not K.tuned then if S.y > M.y0 + 14 then M.rw = nil; H.holdHere(M.y0 + max(C.tuneH, 12)); M.phase = "TAKEOFF"; X.toT, X.toY = S.t, S.y; msg("NOW THE TEST MOVEMENTS") end; return end      -- its first flight: measured in the air
    if S.y > M.y0 + 15 and (V > 1.05 * X.Vs or X.caps.TW > 1.1 and S.y > M.hy - 3) then local f = M.next; M.next = nil; M.rw = nil; if f then H.auto(f) end
      if M.mode == "RWY" and M.leg == "OUT" then if X.caps.TW > 1.08 then H.holdHere(M.hy) else M.mode = "VEL"; M.vh, M.vsel = q.hdg, 1.25 * X.Vs end end end
    return end
  if M.leg == "JOIN" then
    local d, cy, v = H.rwFrom(); local dx, dz = M.jx - S.x, M.jz - S.z; local l = sqrt(dx * dx + dz * dz); H.rwTo(T, l < 6 * V and v or vmax, deg(atan2(dx, -dz))); T.vy = climbTo(cy); M.hy = cy
    if l < (M.sd == 0 and 2 * V or V) + 15 or u < -d and l < H.rwR(max(V, 5)) then M.leg = "FINAL"; msg("TURNING ONTO THE FINAL") end; return end
  local vt = H.vRoll(0.8); local aim = min(0.12 * q.len, 40); local d = aim - u; local h = S.y - q.y - X.gear
  if M.leg == "ROLL" then
    T.lvl = true; X.gp, X.gr = X.gp + clamp(X.rwP - X.gp, -0.1 * S.dt, 0.1 * S.dt), 0; X.ramp = max(X.ramp - 0.5 * S.grav * S.dt, 0); T.ramp = X.ramp
    H.rwWay(T, q, 0, e, 0); T.hdg = (q.hdg - clamp(2 * e, -10, 10) * clamp((V - 2) / 4, 0, 1)) % 360; if X.ramp <= 0 and (V < max(0.5 * vt, 5) or X.caps.back < 0.3 or X.got[4] > 0) then X.rwOff = true end; if X.rwOff then X.offA = true end; X.rwT = (X.rwT or 0) + S.dt
    if V < 0.8 or V < 1.5 and X.rwT > 6 or X.rwT > 40 then M.rw = nil; H.touchdown() end; return end
  local G = H.rwG(q); local yT = h - max(d, 0) * G; local off = angDiff(q.hdg, deg(atan2(S.vx, -S.vz))); local on = abs(e) < max(8, 0.12 * d) and abs(off) < 30
  if d > 60 and not on and not (X.rwOn == q) then      -- still turning in: level, not below the glide path
    local _, cy, v = H.rwFrom(); local w = clamp(e / (0.7 * H.rwR(max(V, 5))), -1, 1); H.rwTo(T, v, q.hdg - deg(w)); T.vy = clamp(climbTo(min(M.hy or cy, cy)), -2, 2); return end
  if X.rwOn ~= q then X.rwOn = q; msg("ON FINAL") end
  local v = min(vmax, sqrt(vt * vt + 2 * 0.45 * max(d - 25, 0)) + 0.5); if d < 60 then v = min(v, vt + 1) end; local vg = max(0.6 * X.lim.sink / G, vt); v = max(min(v, sqrt(vg * vg + 0.7 * max(d - h / G - 2 * V, 0))), min(d < 60 and vt + 1 or vt, v))      -- (the steeper, the slower, and that before it starts down)
  local c = H.rwWay(T, q, v, e, 0.12); T.hdg = (q.hdg + deg(atan2(c, max(V, 5)))) % 360
  if d > 0 and h > 3 then T.vy = clamp(-V * G - 0.35 * yT, -min(X.lim.sink, 0.5 + 0.45 * h), h < 0.5 * d * G and h < 15 and 1.5 or yT < -2 and clamp(climbTo(M.hy or S.y), -1, 0.5) or 0) else T.vy = -clamp(0.25 + 0.3 * h, 0.35, 1) end
  if abs(e) > max(6, 0.2 * d) and d < 250 or h > 6 and u > 0.35 * q.len or u > 0.6 * q.len or d < 60 and V > 1.5 * vt + 3 then      -- not good: round again
    M.rwN = (M.rwN or 0) + 1; if M.rwN < 3 then H.landRw(q, true); msg("GOING AROUND") elseif X.caps.TW > 1.08 then M.rw = nil; H.holdHere(max(S.y, q.y + 20)); M.route.on = nil; msg("RUNWAY MISSED TWICE: HOVER") else M.rwN = 0; H.landRw(q, true) end; return end
  if d < 300 and d > 20 and S.n % 10 == 0 then local w = H.link and H.link.onRwy and H.link.onRwy(q); if w then H.landRw(q, true); msg("GOING AROUND: " .. w .. " IS ON THE RUNWAY"); return end end
  if h < 0.35 and abs(S.vy) < 0.3 then X.tdN = (X.tdN or 0) + S.dt else X.tdN = 0 end
  if X.tdN > 0.15 then X.tdN = 0; M.leg = "ROLL"; X.rwOff = nil; X.rwP = 0; X.rwT = 0; X.gp, X.gr = rad(S.pitch), 0; X.ramp = min(X.got[6] or S.grav, S.grav); M.rwN = nil; msg("TOUCHDOWN: ROLLING") end
end
function H.guide(T)
  local vmax, r = X.vc or X.lim.speed, X.caps; local amax = 0.45 * S.grav * math.tan(X.tiltMax) + 0.3 * min(r.fwd, max(r.back, 0.3 * r.fwd))
  if X.ship or X.levelOnly then amax = max(0.4 * r.back, 0.01, ((craft.drag or {}).f or 0) / S.mass * S.press * 0.5) end
  if X.winged and not (M.mode == "GOTO" and M.leg == "CRUISE" and (M.legD or 0) > 80) and M.mode ~= "VEL" and M.mode ~= "CIRCLE" and M.mode ~= "MAN" and M.mode ~= "RWY" then vmax = min(vmax, 10) end
  if X.abortT and S.t - X.abortT < 40 then vmax = min(vmax, 0.3 * X.Vs) end
  if M.mode == "MAN" and M.man then return H.manual(T, vmax, amax) end
  if M.mode == "RWY" then return H.runway(T, vmax, amax) end
  if M.vsel then vmax = min(vmax, M.vsel) end
  if M.rw then H.rwTurn(); if M.mode == "RWY" then return H.runway(T, X.vc or vmax, amax) end; if M.mode ~= "GOTO" or M.tname ~= M.rw.name then M.rw = nil end end
  if M.mode == "GOTO" then H.travel(T, vmax, amax)
    if H.avoid then local ok, e = pcall(H.avoid, T, vmax, amax); if not ok then H.avoid = nil; msg("TRAFFIC RULE OFF: " .. tostring(e)) end end      -- (hoverlink.lua: keeps clear of the others; an error there never stops the controls)
    if HM.id then HM.try(HM.guard, T, vmax, amax) end
    return end
  if M.mode == "STICK" then return H.stick(T, vmax, amax) end
  if M.mode == "VEL" then
    local g = H.ground(); local h = rad(M.vh or S.hdg); local v = (M.vsel or 0) * (g and clamp((S.y - g - 0.5) / 2.5, 0, 1) or 1); T.vx, T.vz = v * sin(h), -v * cos(h); T.vy = climbTo(M.hy or S.y); H.steer(T, M.vh, T.vx, T.vz); return
  end
  if M.mode == "CIRCLE" then
    local dx, dz = S.x - M.tx, S.z - M.tz; local d = max(sqrt(dx * dx + dz * dz), 0.1); local v = min(M.cv or 6, vmax, sqrt(0.6 * amax * M.R) + 0.5)
    local e = clamp((M.R - d) * 0.2, -v, v); local tv = sqrt(max(v * v - e * e, 0.04 * v * v))
    T.vx, T.vz = dx / d * e - dz / d * tv, dz / d * e + dx / d * tv; T.vy = climbTo(M.hy); H.steer(T, deg(atan2(-dx, dz)) % 360, T.vx, T.vz); if HM.id and S.y < M.hy - 3 then HM.try(HM.guard, T, vmax, amax) end; return      -- (not yet as high as it has to be)
  end
  T.vx, T.vz = toward(M.hx or S.x, M.hz or S.z, min(vmax, 8), amax); T.vy = climbTo(M.hy or S.y); H.steer(T, M.hh or S.hdg, T.vx, T.vz)
end
function H.nextWp() M.idx = M.idx + 1; local w = M.route[M.idx]; if not w then return end; if w.roll then return H.leg(M.idx) end
  local p, n, a; if w.land then p, n, a = H.place(w.name) end; M.apt = a
  M.tx, M.tz, M.tname, M.land, M.ty = p and p.x or w.x, p and p.z or w.z, n or w.name, p and { y = p.y, hdg = p.hdg } or w.land, nil; M.legD = sqrt((w.x - S.x) ^ 2 + (w.z - S.z) ^ 2); if w.y then M.cy = max(w.y, H.lineY() or -1e9) end; M.leg = "CRUISE"; H.saveState() end
function H.touchdown()
  M.td = { x = S.x, z = S.z, tilt = S.tilt }; M.phase = "SETTLE"; M.setT = S.t; X.fz0 = X.got[6] or S.grav; msg("TOUCHDOWN")
end

-- ---------------------------------------------------------------- the terrain map ---
-- /heights.dat, made by the desktop program (the same file the plane version uses): lines "PPH1 cell x0 z0 w h bytes name", each followed by runs of 2 bytes (value, how
-- often), row by row from the north-west; the ground there is at most 2 * value - 64 high, 0 = nobody knows. With it a trip is flown as high as the land under its own way asks
-- for, goes round what is too high, and stops in front of a hill. Without the file nothing in here does anything. All searching is done in slices, N looks per frame
HM.CL, HM.LEAST, HM.NEAR, HM.N = 35, 25, 18, 1500      -- metres over the highest ground on the way: wanted (25 + trees and houses of 10 m, which are not in the map); at least (close to its ceiling); in front of a hill it stops when it has less than this
H.HM = HM
function HM.use(n) HM.n = (HM.n or 0) - n; if HM.n <= 0 and HM.co and coroutine.running() == HM.co then coroutine.yield() end end
function HM.off() HM.id, HM.m, HM.map, HM.job, HM.co, HM.pend, HM.p, HM.done, HM.loading, M.via = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil end
function HM.fault(e)      -- an error in here never stops the flight: from now on as without a map
  local z, m = #HM.zA > 0, HM.map; HM.off(); HM.zA = {}; HM.bad = "FAULT"; HM.err = tostring(e); msg((z and (m and "TERRAIN MAP AND " or "") .. "NO-FLY ZONES OFF, THERE IS A FAULT: " or "TERRAIN MAP OFF, IT HAS A FAULT: ") .. (HM.blind() and "HOVERING" or "WATCH THE HILLS")) end
function HM.blind()      -- in the middle of a trip and no map any more: straight up to the terrain line. On a way round something, and no line that helps: true, it stays where it is
  if not (M.phase == "AIR" and M.mode == "GOTO" and M.leg ~= "DESCEND") or M.em or M.land and M.land.free then return end
  local l = C.terr and C.terr + C.terrMargin; local ce = l and S.y < l and H.ceiling(); if M.round and (M.round == "zone" or not l or ce and l > ce) then M.route.on = nil; H.holdHere(); return true end
  M.cy = max(M.cy or S.y, H.cruiseY()); if l and S.y < l then M.leg = "CLIMB"; M.cx, M.cz = S.x + S.vx * 1.2, S.z + S.vz * 1.2; X.legT = nil end end
function HM.try(f, ...) local ok, a, b, c = pcall(f, ...); if ok then return a, b, c end; HM.fault(a) end
function HM.read(s)      -- the text of the file -> the maps in it
  local L, i, sum, whole = {}, 1, 0, true
  while i <= #s and #L < 40 do
    local e = s:find("\n", i, true); local c, x, z, w, h, n, nm; if e and e - i < 200 then c, x, z, w, h, n, nm = s:sub(i, e - 1):match("^PPH1 (%d+) (%-?%d+) (%-?%d+) (%d+) (%d+) (%d+) ?(.*)$") end
    if not c then whole = false; break end
    c, x, z, w, h, n = tonumber(c), tonumber(x), tonumber(z), tonumber(w), tonumber(h), tonumber(n); sum = sum + w * h
    if c < 8 or c > 4096 or w * h < 1 or w * h > 400000 or sum > 1500000 or e + n > #s then whole = false; break end      -- (cut off or damaged: what came before it counts)
    local D, t, k = {}, {}, 0; for j = e + 1, e + n - 1, 2 do local v, q = s:byte(j, j + 1); t[#t + 1] = string.char(v):rep(q); k = k + q; if k > w * h then break end; if #t > 400 then D[#D + 1] = table.concat(t); t = {}; HM.use(400) end end
    D[#D + 1] = table.concat(t); if k == w * h then L[#L + 1] = { c = c, x = x, z = z, w = w, h = h, d = table.concat(D), name = nm } else whole = false end
    i = e + n + 1
  end
  return L, whole
end
function HM.start(name, fn)      -- one job at a time
  HM.job = name; HM.co = coroutine.create(fn) end
function HM.load(s, dropped)      -- (dropped: onto the screen just now)
  local m, bad = HM.map, HM.bad; HM.off(); HM.bad = nil; HM.loading = S.t or 0
  HM.start("load", function() local L, whole = HM.read(s); HM.loading = nil
    if #L == 0 and m then HM.map, HM.bad = m, bad; HM.sync(); msg("THAT TERRAIN MAP CANNOT BE READ: THE OLD ONE STAYS"); return end
    if #L == 0 then HM.sync(); HM.bad = "DAMAGED"; msg("THE TERRAIN MAP CANNOT BE READ: MAKE IT AGAIN. " .. (HM.blind() and "HOVERING" or "FLYING WITHOUT IT")); return end
    if dropped then if fs.exists("/heights.dat") then fs.delete("/heights.dat") end; local f = fs.open("/heights.dat", "wb"); if f then f.write(s); f.close() end end
    HM.map = L; HM.sync(); HM.bad = not whole and "PART" or nil
    if not whole then msg("THE TERRAIN MAP IS DAMAGED: ONLY A PART OF IT COUNTS") else msg("TERRAIN MAP LOADED" .. (L[1].name ~= "" and ": " .. L[1].name:sub(1, 20) or "")) end end)
end
function HM.boot() HM.zLoad(); local f = fs.exists("/heights.dat") and fs.open("/heights.dat", "rb"); if not f then return end; local s = f.readAll() or ""; f.close(); HM.load(s) end
function H.newMap(s)      -- the file, dragged onto the screen (hoverui.lua) -> what to say
  if tostring(s):sub(1, 5) ~= "PPH1 " then return "THAT IS NOT A TERRAIN MAP (heights.dat)" end
  local free = tonumber(fs.getFreeSpace and fs.getFreeSpace("/")) or 1e9; if fs.exists("/heights.dat") then free = free + fs.getSize("/heights.dat") end
  if free - #s < 15000 then return "NO ROOM ON THE DISK FOR THE TERRAIN MAP" end
  HM.load(s, true) end
function HM.v(x, z, no)      -- the value at a place (no: not from this map)
  for _, m in ipairs(HM.m) do if m ~= no then local i, k = floor((x - m.x) / m.c), floor((z - m.z) / m.c)
    if i >= 0 and k >= 0 and i < m.w and k < m.h then local v = m.d:byte(k * m.w + i + 1); if v > 0 then return v end end end end
  return 0
end
function HM.box(x, z, r)      -- as HM.gnd, and no-fly zones count like ground as high as they reach (HM.zL: the name, if one is higher than the ground)
  local t, u, n = HM.gnd(x, z, r); HM.zL = nil; if HM.zA[1] then local h, nm = HM.zOver(x, z, r); if h and h > t then HM.zL = nm; return h, u, n end end; return t, u, n end
function HM.gnd(x, z, r)      -- highest ground in the square of 2 r around a place (-1e9: nobody knows), how many cells are unknown, how many there are
  if not HM.map then HM.use(1); return -1e9, 1, 1 end
  local m; for _, q in ipairs(HM.m) do if x >= q.x and z >= q.z and x < q.x + q.c * q.w and z < q.z + q.c * q.h and HM.v(x, z) > 0 then m = q; break end end
  m = m or HM.m[1]; local c, w, h, d = m.c, m.w, m.h, m.d; local i0, i1, k0, k1 = floor((x - r - m.x) / c), floor((x + r - m.x) / c), floor((z - r - m.z) / c), floor((z + r - m.z) / c)
  local top, un, n = 0, 0, (i1 - i0 + 1) * (k1 - k0 + 1)
  for k = k0, k1 do local row = k >= 0 and k < h and k * w + 1; for i = i0, i1 do
    local v = row and i >= 0 and i < w and d:byte(row + i) or 0; if v == 0 then v = HM.v(m.x + (i + 0.5) * c, m.z + (k + 0.5) * c, m) end
    if v == 0 then un = un + 1 elseif v > top then top = v end end end
  HM.use(n); return top > 0 and 2 * top - 64 or -1e9, un, n
end
function HM.way(ax, az, bx, bz, W, lim, r0)      -- highest ground within W of the line A-B, unknown cells, all cells. lim: ends at the first place higher than that, and says how far it is (r0: what lies this near to A does not count)
  local dx, dz = bx - ax, bz - az; local d = sqrt(dx * dx + dz * dz); local n = max(1, math.ceil(d / W)); local top, un, all = -1e9, 0, 0; local o = not r0 and HM.own
  for i = 0, n do local x, z = ax + dx * i / n, az + dz * i / n; local t, u, a = HM.box(x, z, W); un, all = un + u, all + a
    if o and t > -1e8 and (x - o.x) ^ 2 + (z - o.z) ^ 2 < o.r2 and (t <= o.y or HM.box(x, z, o.r) <= o.ys) then o.top = max(o.top, t < 1e9 and t or (HM.gnd(x, z, W))); t = -9e8 end; if t > top then top = t end
    if lim and t > lim and d * i / n >= (r0 or 0) then return top, un, all, d * i / n end end
  return top, un, all
end
function HM.here(W) HM.own = M.phase == "AIR" and { x = S.x, z = S.z, r2 = (2 * W) ^ 2, y = S.y - X.gear - 10, top = -1e9, r = HM.half() + 6, ys = max(S.y - X.gear - HM.NEAR, min(HM.box(S.x, S.z, HM.half() + 6), S.y - X.gear - 10)) } or nil end      -- in the air: what lies right under it is no obstacle, it is over it already and must get away from there. What lies beside it neither, if the way does not lead there (r, ys: as HM.guard)
function HM.with(t, cap)      -- that hill counts all the same as long as the height for it can be reached -> highest ground, true: it cannot, so it must not go down before it is away from there
  local o = HM.own; if not o or o.top <= t then return t, false end; if o.top + HM.LEAST + X.gear <= cap then return o.top, false end; return t, true end
function HM.half() local z = craft.size or {}; return 0.5 * sqrt((z.length or 8) ^ 2 + (z.span or 8) ^ 2) end      -- from its middle to the furthest corner
function HM.W() return HM.half() + 25 + (X.winged and 15 or 0) end      -- half as wide as the strip it looks at: itself and what wind and bends push it aside
function HM.lift(y) if not X.airP or #SLOW > 0 or X.stat[1] then return nil end; return X.caps.TW * (X.airP(y) / S.press) ^ (A[1] and A[1].pexp or 1) end      -- lift over weight at another height (nil: burners and gas, only H.ceiling can tell)
function HM.cap()      -- the highest it is sent to: 12 % spare lift (in gusts one did not reach the height where 8 % are left)
  if HM.capT and S.t - HM.capT < 5 and S.t >= HM.capT then return min(HM.capY, X.topY or 1e9) end; local c = 1e9
  if HM.lift(S.y) then local y = S.y; while y < 600 and HM.lift(y) >= 1.12 do y = y + 4 end; if y < 600 then c = max(y - 4, S.y) end else c = H.ceiling(); c = c and c < 600 and max(c - 10, S.y) or 1e9 end
  HM.capT, HM.capY = S.t, c; return min(c, X.topY or 1e9) end
function HM.stopD(k) local a = max(X.aB or 1, 0.01); return S.gs * (1 + (X.zTau or 0)) + S.gs * S.gs / (2 * a) * (k or 1) end      -- how far it goes until it stands (X.aB: how hard it brakes, from H.guide)
function HM.trip() local p = HM.p; return p and M.mode == "GOTO" and M.tx and abs(p.tx - M.tx) < 1 and abs(p.tz - M.tz) < 1 and p or nil end      -- the plan for where it is going now
function HM.floor()      -- the lowest height for the way it is on
  local p = HM.trip(); local l = C.terr and C.terr + C.terrMargin; if not p or p.none then return l end; if p.part then return l and max(l, p.lo) or p.lo end; return p.lo end
-- bends round what is higher than lim: the shortest way over a grid (A*), then straightened. At most maxL metres long
function HM.find(ax, az, bx, bz, W, lim, h, maxL, fine, open)      -- (open: unknown land is no obstacle)
  local L = sqrt((bx - ax) ^ 2 + (bz - az) ^ 2); local g = fine and clamp(L / 64, 32, 100) or clamp(L / 48, 48, 200); local R = g / 2 + W; local line = open or C.terr and h >= C.terr + C.terrMargin
  local G, F, par, seen, heap, n = {}, {}, {}, {}, {}, 0; local O = 4096
  local function px(k) return ax + (floor(k / 8192) - O) * g, az + (k % 8192 - O) * g end
  local function clear(x1, z1, x2, z2) local _, u, a, at = HM.way(x1, z1, x2, z2, W, lim); return not at and (line or u <= max(0.03 * a, 1)) end
  local function free(k) local s = seen[k]; if s == nil then local x, z = px(k); local t, u, a = HM.box(x, z, R); s = t <= lim and (line or u * 4 <= a); seen[k] = s end; return s end
  local function push(k, f) n = n + 1; local i = n; heap[i] = k; F[k] = f; while i > 1 do local j = floor(i / 2); if F[heap[j]] <= F[heap[i]] then break end; heap[i], heap[j] = heap[j], heap[i]; i = j end end
  local function pop() local k = heap[1]; heap[1] = heap[n]; heap[n] = nil; n = n - 1; local i = 1; while true do local j = 2 * i; if j > n then break end; if j < n and F[heap[j + 1]] < F[heap[j]] then j = j + 1 end; if F[heap[i]] <= F[heap[j]] then break end; heap[i], heap[j] = heap[j], heap[i]; i = j end; return k end
  local s0 = O * 8192 + O; G[s0] = 0; push(s0, L); local shut, last, cnt = {}, nil, 0
  while n > 0 do local k = pop(); if not shut[k] then shut[k] = true; cnt = cnt + 1; HM.use(10); if cnt > (fine and 9000 or 5000) then return nil end
    local x, z = px(k); if (x - bx) ^ 2 + (z - bz) ^ 2 < (2.1 * g) ^ 2 and clear(x, z, bx, bz) then last = k; break end
    for i = -1, 1 do for j = -1, 1 do if i ~= 0 or j ~= 0 then local q = k + i * 8192 + j
      if not shut[q] then local c = G[k] + g * (i ~= 0 and j ~= 0 and 1.4142 or 1); local x2, z2 = px(q); local f = c + sqrt((x2 - bx) ^ 2 + (z2 - bz) ^ 2)
        if f <= maxL and c < (G[q] or 1e9) - 0.01 and (k == s0 and clear(ax, az, x2, z2) or k ~= s0 and free(q)) then G[q] = c; par[q] = k; push(q, f) end end end end end end end
  if not last then return nil end
  local P = { { x = bx, z = bz } }; while last and last ~= s0 do local x, z = px(last); table.insert(P, 1, { x = x, z = z }); last = par[last] end; table.insert(P, 1, { x = ax, z = az })
  local V, i, len = {}, 1, 0
  while i < #P do local a = P[i]; local j = #P; while j > i + 1 and not clear(a.x, a.z, P[j].x, P[j].z) do j = i + floor((j - i) / 2) end
    while j > i + 1 and j < #P and clear(a.x, a.z, P[j + 1].x, P[j + 1].z) do j = j + 1 end
    len = len + sqrt((P[j].x - a.x) ^ 2 + (P[j].z - a.z) ^ 2); if j < #P then V[#V + 1] = P[j] end; i = j end
  return #V <= 10 and V or nil, len
end
function HM.pull(V, ax, az, bx, bz, W, lim, open)      -- the grid of HM.find is coarse: every bend as close to the straight way as it goes -> the new length
  if #V == 0 then return end; local function clear(p, q) local _, u, a, at = HM.way(p.x, p.z, q.x, q.z, W, lim); return not at and (open or u <= max(0.03 * a, 1)) end
  local A, B = { x = ax, z = az }, { x = bx, z = bz }
  for r = 1, 4 do for i = 1, #V do local a, v, b = V[i - 1] or A, V[i], V[i + 1] or B; local c, d = a, b; if r % 2 == 1 then c, d = A, B end; local dx, dz = d.x - c.x, d.z - c.z; local f = clamp(((v.x - c.x) * dx + (v.z - c.z) * dz) / max(dx * dx + dz * dz, 1), 0, 1); local mx, mz = c.x + dx * f, c.z + dz * f; local lo, hi, best = 0, 1, nil
    for _ = 1, 5 do local k = (lo + hi) / 2; local q = { x = v.x + (mx - v.x) * k, z = v.z + (mz - v.z) * k }; if clear(a, q) and clear(q, b) then lo, best = k, q else hi = k end end; if best then V[i] = best end end end
  local n, a = 0, A; for i = 1, #V + 1 do local q = V[i] or B; n = n + sqrt((q.x - a.x) ^ 2 + (q.z - a.z) ^ 2); a = q end; return n end
function HM.pace(h) local v = max(min(X.vc or X.lim.speed, M.vsel or 1e9), 1); if X.levelOnly and X.airP then local p = X.airP(h); return clamp(0.7 * X.caps.fwd * p / S.press / (0.09 + X.drag[1] * p / S.mass), 1, v) end; local q = HM.lift(h); return v * (q and clamp((q - 1.06) / 0.14, 0.2, 1) or 1) end      -- (close to its ceiling all lift goes into the weight, and it crawls)
-- the way from A to B: straight over everything if that is cheap, else round it. low: not lower than this. -> plan { via, cy, lo } or nil (no way), the height the straight way asks for. first(plan) is called as soon as one is known
function HM.route(ax, az, bx, bz, low, sy, first)
  local W, cap, g = HM.W(), HM.cap(), X.gear; local p = { tx = bx, tz = bz, cap = cap }; HM.here(W); local air = HM.own
  local co = coroutine.running(); local e = HM.zA[1] and co and HM.zAll ~= co and HM.zNo ~= co and HM.zExit(ax, az, bx, bz, W)
  if e then HM.zAll = co; local q = HM.route(e.x, e.z, bx, bz, low, sy); HM.zAll = nil; HM.here(W)      -- it is in a zone: out by the nearest way, and from there round it
    if q then if q.none then q = { tx = bx, tz = bz, cap = cap, part = true, blind = true, lo = -1e9, cy = HM.oldY(low, sy) } end
      local t = HM.with(HM.way(ax, az, e.x, e.z, HM.half() + 12), cap); if t > -1e8 then q.lo = max(q.lo, t + HM.LEAST + g); q.cy = max(q.cy, min(t + HM.CL + g, max(cap, q.lo))) end
      if q.lo <= cap then q.via = q.via or {}; table.insert(q.via, 1, { x = e.x, z = e.z }); q.zone, q.exit, q.force = e.n, true, nil; return q end end end
  local top, un, all = HM.way(ax, az, bx, bz, W); local zn = HM.zA[1] and HM.zWay(ax, az, bx, bz, W)[1]; if un >= all then if not zn then p.none = true; return p end; p.blind = true; low = HM.oldY(low, sy) end      -- nobody knows this land: as without a map
  if S.gs > 3 and M.phase == "AIR" and HM.zAll ~= co then local d = min(HM.stopD(1.2), 2500); top = max(top, (HM.way(ax, az, ax + S.vx / S.gs * d, az + S.vz / S.gs * d, W))) end      -- where it runs out while it brakes
  local stay; top, stay = HM.with(top, cap); if top < -1e8 then top = HM.gnd(ax, az, 1) end; if stay then low = max(low, sy) end
  local hs = top + HM.CL + g; p.lo = top + HM.LEAST + g; p.cy = max(min(hs, max(cap, p.lo)), low)
  if un > 0.03 * all then p.part = true; p.cy = max(p.cy, C.terr and C.terr + C.terrMargin or low) end; if p.blind and p.lo > cap then p.cy = low end
  local ok = p.lo <= cap; if ok and first then first(p) end; if ok and p.part and not zn then return p end; local open = zn and p.part
  local ta, tb = HM.gnd(ax, az, W), HM.gnd(bx, bz, W); local base = min(max(max(ta, tb) + HM.CL + g, low), cap)
  if ok and hs - base < 40 then return p end
  local up, dn = 0.7 * X.lim.climb, 0.8 * X.lim.sink; local L = sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
  local yb = max(tb, -64) + g; local pace = HM.pace
  local function cost(h, len, nb) return len / pace(h) + nb * (X.ship and 25 or 6) + max(h - sy, 0) / up + max(h - yb, 0) / dn end
  local best, bc = ok and p or nil, ok and cost(p.cy, L, 0) or nil
  local function try(h, m, W2) local lim = h - m - g; local W = W2 or W
    local maxL = bc and (bc - cost(h, 0, 1)) * pace(h) * 0.9 or max(3 * L, L + 4000); if maxL < L then return end
    local V, len = HM.find(ax, az, bx, bz, W, lim, h, maxL, W2, open); if not V then return end; if zn then len = HM.pull(V, ax, az, bx, bz, W, lim, open) or len end
    local t, x, z = -1e9, ax, az; for i = 1, #V + 1 do local q = V[i] or { x = bx, z = bz }; t = max(t, (HM.way(x, z, q.x, q.z, W))); x, z = q.x, q.z end; if t > lim + 0.5 then return end; local st; t, st = HM.with(t, cap); if t < -1e8 then t = tb end
    local q = { tx = bx, tz = bz, cap = cap, W = W, via = #V > 0 and V or nil, len = len, lo = t + HM.LEAST + g, cy = max(min(t + HM.CL + g, max(h, t + HM.LEAST + g)), st and max(low, sy) or low), zone = zn, part = open or nil, blind = p.blind }; local c = cost(q.cy, len, #V); if not bc or c < bc - 3 then best, bc = q, c end
  end
  if not ok then if air and L < max(25, 1.5 * HM.half()) then p.force = true; p.cy = max(sy, min(low - 20, cap)); p.lo = p.cy - 1; return p end      -- (it is there already)
    local n2 = HM.half() + 12; if (air and HM.box(bx, bz, n2) or max(HM.box(ax, az, n2), (HM.box(bx, bz, n2)))) + HM.LEAST + g > cap or low > cap + 15 then return nil, p.lo end; if (air and tb or max(ta, tb)) + HM.LEAST + g <= cap then try(cap < 1e8 and cap or p.lo - 10, HM.LEAST) end; if not best then try(cap < 1e8 and cap or p.lo - 10, HM.LEAST, HM.half() + 12) end; if not best then return nil, p.lo end end      -- (second look: narrow valleys)
  local hi = min(best.cy, cap); if zn and base < -1e8 then return best, p.lo end; if hi - base > 25 then try(base, HM.CL); try((base + hi) / 2, HM.CL) end
  return best, p.lo
end
function HM.low(l)      -- not lower on the way than 25 m over the place it leaves and the pad it goes to
  local y = H.ground() or -1e9; local yb = l and (l.y or l.said and l.guess); return max(y, yb and yb + X.gear or -1e9) + 25 end
function HM.take(p)      -- fly by this plan from now on
  local old = M.cy; HM.p = p; M.via = nil; HM.weak = nil; if p.none then return end
  M.round = p.via and (p.zone and "zone" or true) or nil; if p.via then M.via = {}; for i, q in ipairs(p.via) do M.via[i] = q end end
  local y = max(p.cy, C.cruise or -1e9); if M.route.on and M.idx > 1 and M.leg == "CRUISE" then y = max(y, min(old or y, p.cap)) end      -- (on a route it does not go down between two hills)
  M.cy = y; M.pg = nil; H.saveState()
end
function HM.plan(again)      -- the job for a new goal (again: the old plan does not hold any more)
  local tx, tz = M.tx, M.tz; local land = M.land; HM.wT = S.t; local k = HM.done
  local function same() return M.mode == "GOTO" and M.tx == tx and M.tz == tz and M.leg ~= "DESCEND" and M.phase == "AIR" end
  local function say(p) if p.zone and p.via then msg(fmt("%s NO-FLY ZONE %s: Y %d, %d BEND%s", p.exit and "OUT OF" or "GOING ROUND", p.zone, round(M.cy - X.gear), #p.via, #p.via > 1 and "S" or "")) elseif p.via then msg(fmt("GOING ROUND THE MOUNTAINS: Y %d, %d BEND%s", round(M.cy - X.gear), #p.via, #p.via > 1 and "S" or "")) elseif p.part and not p.blind then msg("MAP SHOWS ONLY A PART: " .. (C.terr and "THE TERRAIN LINE COUNTS" or "WATCH THE HILLS")) end end
  if HM.zA[1] and not again then local o = HM.zOk; HM.zOk = nil; if o and S.t - o.t < 300 and abs(o.x - tx) < 1 and abs(o.z - tz) < 1 then HM.zPass(o.n) end
    local L = land and HM.zGoal(tx, tz); if L and #L > 0 then return HM.none(nil, L) end end
  if k and not again then for _, q in ipairs(k) do if q.p.via and abs(q.p.tx - tx) < 1 and abs(q.p.tz - tz) < 1 and (q.x - S.x) ^ 2 + (q.z - S.z) ^ 2 < 900 and q.p.cap <= HM.cap() + 5 and not select(4, HM.way(S.x, S.z, q.p.via[1].x, q.p.via[1].z, HM.W(), q.p.cy - HM.LEAST - X.gear)) then HM.take(q.p); say(q.p); return end end end      -- (found before the takeoff)
  local x0, z0 = S.x, S.z; local p1
  local p, need = HM.route(x0, z0, tx, tz, HM.low(land), S.y, not again and function(p) if same() then p1 = p; HM.take(p) end end or nil); if not same() then return end
  if not p then local zn = HM.zBlock(x0, z0, tx, tz, HM.low(land), S.y); if not same() then return end; return HM.none(need, zn) end
  if p == p1 then say(p) elseif not p1 or M.leg == "CLIMB" or (S.x - x0) ^ 2 + (S.z - z0) ^ 2 < 900 then if p.none or not p1 or not HM.trip() or not HM.trip().force then HM.take(p); say(p); if again and not p.via then msg(fmt("%s AHEAD: CLIMBING TO Y %d", HM.map and "HIGHER GROUND" or "NO-FLY ZONE", round(M.cy - X.gear))) end end end
end
function HM.none(need, zn)      -- in the air, and there is no way (zn: because of these no-fly zones)
  if zn then HM.zOk = { n = zn, x = M.tx, z = M.tz, t = S.t }; M.via = nil; M.route.on = nil; H.holdHere(); msg("NO WAY ROUND NO-FLY ZONE " .. table.concat(zn, ", ") .. ": HOVERING. AGAIN = GO"); return end
  local top = HM.cap(); if not HM.upT and top < 1e8 and S.y < top - 6 and not (HM.weak or X.anyDead or X.lowDone) and M.mode == "GOTO" and HM.gnd(S.x, S.z, 2 * HM.W()) > S.y - X.gear - (H.ground() and 0 or 10) then      -- higher ground right beside it: from as high as it can get there may be one
    HM.upT = S.t; HM.p = { tx = M.tx, tz = M.tz, cap = top, cy = top, lo = top, up = true }; M.via = nil; M.leg = "CLIMB"; M.cx, M.cz = S.x + S.vx * 1.2, S.z + S.vz * 1.2; M.cy = top; M.pg = nil; X.legT = nil; msg(fmt("NO WAY FROM DOWN HERE: CLIMBING TO Y %d", round(top - X.gear))); return end
  M.via = nil; M.route.on = nil; if X.anyDead or X.lowDone then HM.weak = nil; H.goTo(S.x, S.z, { free = true }, nil, "HERE"); M.em = true; M.cy = S.y; msg("NO WAY OVER OR ROUND THE MOUNTAINS: LANDING HERE"); return end      -- (an engine is dead or the fuel low: it must not hang there)
  if HM.weak then HM.weak = nil; H.goTo(S.x, S.z, { free = true, guess = M.y0 and M.y0 - X.gear }, nil, "HERE"); M.leg = "DESCEND"; M.weak = true; msg("TOO HEAVY TO CLIMB ANY HIGHER: LANDING HERE. Remove weight or add lift"); return end
  H.holdHere(); msg("NO WAY OVER OR ROUND THE HILLS: PICK ANOTHER PLACE") end
function HM.watch()      -- the job every three seconds: the rest of the way, from where it is now
  local p = HM.trip(); if not p or p.none then return end; if p.up then if S.y > p.cy - 4 or M.leg ~= "CLIMB" or S.t - HM.upT > 90 then HM.plan(true) end; return end
  local W, x, z, top = max((p.W or HM.W()) * 0.7, HM.half() + 8), S.x, S.z, -1e9; local V = M.via or {}; local cy = M.cy; HM.here(W)
  if S.gs > 3 then local d = min(HM.stopD(), 2500, sqrt((M.tx - x) ^ 2 + (M.tz - z) ^ 2)); top = HM.way(x, z, x + S.vx / S.gs * d, z + S.vz / S.gs * d, W) end
  for i = 1, #V + 1 do local q = V[i] or { x = M.tx, z = M.tz }; top = max(top, (HM.way(x, z, q.x, q.z, W))); x, z = q.x, q.z end
  top = HM.with(top, HM.cap()); if HM.trip() ~= p or M.leg == "DESCEND" or M.phase ~= "AIR" or p.force then return end
  local lo = top + HM.LEAST + X.gear; p.lo = lo
  if lo > cy + 0.5 then local cap = HM.cap()
    if lo > cy + 12 or lo > cap then return HM.plan(true)      -- (over it or round it, whatever is quicker from here; HM.guard stops it before the hill if this takes long)
    else p.cy = max(p.cy, min(top + HM.CL + X.gear, cap)); M.cy = max(M.cy, p.cy); msg(fmt("HIGHER GROUND AHEAD: CLIMBING TO Y %d", round(M.cy - X.gear))) end end
end
function HM.home()      -- how high the land is on the way to the nearest pad: climbing there takes fuel (H.lowFuel). Zones do not count then
  HM.zNo = coroutine.running()
  local n, d = H.nearest(); HM.homeY = nil; if n and d < 20000 then local q = H.pads[n]; local t = HM.way(S.x, S.z, q.x, q.z, HM.W()); HM.homeY = t > -1e8 and t + HM.LEAST + X.gear or nil end; HM.zNo = nil; HM.fuel() end
function HM.fuel()      -- the fuel does not last to where it is going: down while the engines still run (at the nearest pad it reaches, else here)
  local p, f = HM.trip(), S.fuel; if not (p and M.land and f and f.endur) or M.land.free or M.em or M.phase ~= "AIR" or M.leg == "DESCEND" then HM.dry = nil; return end
  local d, x, z = 0, S.x, S.z; for i = 1, (M.via and #M.via or 0) + 1 do local q = M.via and M.via[i] or { x = M.tx, z = M.tz }; d = d + sqrt((q.x - x) ^ 2 + (q.z - z) ^ 2); x, z = q.x, q.z end
  local y = HM.gnd(M.tx, M.tz, 1); local t = d / max(HM.pace(M.cy) * 0.9, S.gs, 1) + max(M.cy - S.y, 0) / max(0.7 * X.lim.climb, 0.3) + max(M.cy - max(y, -64), 0) / max(0.8 * X.lim.sink, 0.3) + 35
  if f.endur >= t * (M.leg == "CLIMB" and 0.85 or 1) then HM.dry = nil elseif not HM.dry then HM.dry = true else HM.dry = nil; X.lowDone = true; HM.short = S.t; H.landNearest(); msg("THE FUEL DOES NOT LAST THAT FAR: LANDING NEARER") end
end
function HM.goals(s)      -- the places a command goes to, for the look before the takeoff
  local w = {}; for x in tostring(s or ""):gmatch("%S+") do w[#w + 1] = x end; local c = (w[1] or ""):lower(); local L = {}
  if c == "goto" or c == "landat" then L[1] = { x = tonumber(w[2]), z = tonumber(w[3]), y = c == "landat" and tonumber(w[4]) or nil, land = c == "landat" }; if not L[1].x or not L[1].z then L[1] = nil end
  elseif c == "home" or c == "land" and w[2] then local q = H.place(c == "home" and "HOME" or w[2]:upper()); if q then L[1] = { x = q.x, z = q.z, y = q.y, land = true } end
  elseif c == "route" then for i = tonumber(w[2]) or 1, #M.route do local q = M.route[i]; L[#L + 1] = { x = q.x, z = q.z, y = q.land and q.land.y, land = q.land and true }; if q.land or q.roll then break end end end      -- (up to the first landing)
  return L
end
function HM.before(h, nxt)      -- before the takeoff -> true: the map knows the way, the terrain line does not count; text: why not; "wait": it looks for a way round first; nil: as without a map
  local L = HM.goals(nxt); if #L == 0 then local t, u = HM.gnd(S.x, S.z, HM.W()); return t > -1e8 and u == 0 or nil end
  local x, z, W, cap, bad = S.x, S.z, HM.W(), HM.cap(), false; local key = tostring(nxt); for _, q in ipairs(L) do key = key .. fmt("|%.0f %.0f %.0f", q.x, q.z, q.y or -999) end
  local d = HM.done; if d and d.key == key and S.t - d.t < 120 and (d.new or abs(d.cap - cap) < 3 and (d.x - x) ^ 2 + (d.z - z) ^ 2 < 100) then if d.zn and not d.new then HM.done = nil; HM.zPass(d.zn); return HM.before(h, nxt) end; d.new = nil; if d.bad then return d.bad elseif d.old then return nil end; return true end      -- (the same places, from here, with the same load)
  local old, zn; for _, q in ipairs(L) do local t, u, a = HM.way(x, z, q.x, q.z, W); local un = t < -1e8 or u > 0.03 * a; if t > -1e8 and t + HM.LEAST + X.gear > cap then bad = true; old = old or un and HM.zA[1] ~= nil elseif un then if not HM.zA[1] then return nil end; old = true end
    if HM.zA[1] then zn = zn or HM.zWay(x, z, q.x, q.z, W)[1]; if q.land and #HM.zGoal(q.x, q.z) > 0 then bad = true end end; x, z = q.x, q.z end
  if not bad then if old then return nil end; return true end
  HM.pend = { h = h, nxt = nxt }; msg(zn and "LOOKING FOR A WAY ROUND NO-FLY ZONE " .. zn or "LOOKING FOR A WAY ROUND THE MOUNTAINS")
  HM.start("before", function() local x, z, D = S.x, S.z, { key = key, x = S.x, z = S.z, cap = cap, new = true, old = old, t = S.t }; local low = S.y + 25
    for _, q in ipairs(L) do local low = max(low, q.y and q.y + X.gear + 25 or -1e9); local g = q.land and HM.zGoal(q.x, q.z); if g and #g == 0 then g = nil end; local p, need; if not g then p, need = HM.route(x, z, q.x, q.z, low, S.y) end
      if not p then D.zn = g or HM.zBlock(x, z, q.x, q.z, low, S.y); if D.zn then D.bad = (g and "THAT PLACE IS IN NO-FLY ZONE " or "NO WAY ROUND NO-FLY ZONE ") .. table.concat(D.zn, ", ") .. ". AGAIN = GO"; break end end
      if not p then D.bad = fmt("MOUNTAINS IN THE WAY: it can hover up to Y %d, the way over them asks for Y %d, and there is no way round", cap, need); break end
      D[#D + 1] = { x = x, z = z, p = p }; x, z = q.x, q.z; low = -1e9 end
    D.t = S.t; HM.done = D; HM.go = true end)
  return "wait"
end
function HM.near()      -- H.landNearest with a map: engine lost or fuel low. It does not climb for a pad: the nearest one it reaches at this height, else down here. -> true: done
  local L = {}; for n, q in pairs(H.pads) do local d = sqrt((q.x - S.x) ^ 2 + (q.z - S.z) ^ 2); if d < (X.crip and 60 or 1500) then L[#L + 1] = { n = n, d = d, q = q } end end; table.sort(L, function(a, b) return a.d < b.d end)
  for i = 1, min(#L, 4) do local e = L[i]; local t, u, a = HM.way(S.x, S.z, e.q.x, e.q.z, HM.half() + 12); if t < -1e8 or u > 0.03 * a then if i == 1 then return nil end      -- (unknown land: as without a map)
    else local f = S.fuel; local y = max(t, e.q.y or -1e9) + HM.NEAR + X.gear; local ok = (y <= S.y or e.d < 30) and not (f and f.endur and e.d > 60 and e.d / max(HM.pace(S.y) * 0.9, 1) + max(S.y - max(t, -64), 0) / max(0.8 * X.lim.sink, 0.3) + 35 > f.endur)
      if not ok and not X.anyDead and HM.short ~= S.t and f and f.endur and y < HM.cap() and f.endur > e.d / max(0.6 * X.lim.speed, 1) + 60 + 1.5 * (y - S.y) / max(0.7 * X.lim.climb, 0.3) then H.landAt(e.n); return true end      -- (enough fuel to climb over it: a trip like any other)
      if ok then H.landAt(e.n); M.em = true; M.cy = S.y; return true end end end
  if #L > 0 and X.anyDead then msg("HILLS BEFORE THE NEAREST PAD: LANDING HERE") end
  H.goTo(S.x, S.z, { free = true }, nil, "HERE"); M.em = true; M.cy = S.y; return true
end
function HM.emWatch()      -- a hill in the way of an emergency landing after all: down before it
  if M.land and M.land.free or M.leg == "DESCEND" or not M.tx then return end; local t, _, _, at = HM.way(S.x, S.z, M.tx, M.tz, HM.half() + 8, max(S.y, M.cy) - 12 - X.gear, HM.half() + 20)
  if at and M.em and M.mode == "GOTO" and M.phase == "AIR" then H.goTo(S.x + S.vx, S.z + S.vz, { free = true }, nil, "HERE"); M.em = true; M.cy = S.y; msg("HILL IN THE WAY: LANDING HERE") end end
-- ---------------------------------------------------------------- no-fly zones ---
-- /zones.txt, the same file and the same command as the plane version: circles or areas with corners, up to a height or without a limit. For the search above they are ground as high as
-- they reach, so it goes round them, over the low ones, and stops in front. They do not count with a dead engine or no fuel, for one it is in already (until it is out), and for one the
-- pilot sent it through (the same order twice: this flight only). They need no terrain map
HM.zL0, HM.zA, HM.zSkip = {}, {}, {}
function HM.sync()      -- what there is now, a map or zones or both
  HM.m = HM.map or { { c = 32, x = 0, z = 0, w = 0, h = 0, d = "", name = "" } }; if HM.map or HM.zA[1] then HM.id = (HM.id0 or 0) + 1; HM.id0 = HM.id else HM.id = nil end end
function HM.goes() local p = HM.trip(); return p and not p.none and not p.blind end
function HM.oldY(low, sy) return max(low, C.terr and C.terr + C.terrMargin or -1e9, C.cruise or not C.terr and (M.y0 and M.y0 + (X.ship and 30 or 25) or sy) or -1e9) end      -- as high as without a map
function HM.zIn(a, x, z)
  if x < a.x0 or x > a.x1 or z < a.z0 or z > a.z1 then return false end; if a.r2 then return (x - a.x) ^ 2 + (z - a.z) ^ 2 <= a.r2 end
  local P, i = a.p, false; local q = P[#P]; for _, w in ipairs(P) do if (w[2] > z) ~= (q[2] > z) and x < (q[1] - w[1]) * (z - w[2]) / (q[2] - w[2]) + w[1] then i = not i end; q = w end; return i end
function HM.zHits(a, x, z, r)      -- does it touch the square of 2 r around a place
  if x + r < a.x0 or x - r > a.x1 or z + r < a.z0 or z - r > a.z1 then return false end
  if a.r2 then return max(abs(x - a.x) - r, 0) ^ 2 + max(abs(z - a.z) - r, 0) ^ 2 <= a.r2 end
  HM.use(floor(#a.p / 2)); if HM.zIn(a, x, z) then return true end; local q = a.p[#a.p]
  for _, w in ipairs(a.p) do local t0, t1 = 0, 1
    for k = 1, 2 do local o = (k == 1 and x or z); local s, d = q[k] - o, w[k] - q[k]; if d == 0 then if abs(s) > r then t0 = 2 end else local u, v = (-r - s) / d, (r - s) / d; if u > v then u, v = v, u end; t0, t1 = max(t0, u), min(t1, v) end end
    if t0 <= t1 then return true end; q = w end
  return false end
function HM.zOver(x, z, r, all)      -- the highest zone that touches that square, and its name (all: also those it is in; of one right beside it only the zone itself counts, without a margin)
  if X.anyDead or X.lowDone or M.em and M.phase == "AIR" then return end; local co = (HM.zNo or HM.zAll) and (coroutine.running() or "main"); if co and HM.zNo == co then return end; all = all or co and HM.zAll == co
  local h, n; for _, a in ipairs(HM.zA) do if not a.skip and (all or not a.out) and a.h > (h or -1e9) and HM.zHits(a, x, z, not all and a.near and min(r, 2) or r) then h, n = a.h, a.n end end; return h, n end
function HM.zWay(ax, az, bx, bz, W)      -- the names of the zones on a straight way
  local L, had = {}, {}; if X.anyDead or X.lowDone or M.em and M.phase == "AIR" then return L end; local co = coroutine.running() or "main"; if HM.zNo == co then return L end
  local d = sqrt((bx - ax) ^ 2 + (bz - az) ^ 2); local n = max(1, math.ceil(d / W))
  for _, a in ipairs(HM.zA) do if not a.skip and (HM.zAll == co or not a.out) and min(ax, bx) - W <= a.x1 and max(ax, bx) + W >= a.x0 and min(az, bz) - W <= a.z1 and max(az, bz) + W >= a.z0 then
    for i = 0, n do HM.use(1); if HM.zHits(a, ax + (bx - ax) * i / n, az + (bz - az) * i / n, a.near and HM.zAll ~= co and 2 or W) then L[#L + 1] = { a.n, i }; break end end end end
  table.sort(L, function(p, q) return p[2] < q[2] end); for i, q in ipairs(L) do L[i] = q[1] end; return L end
function HM.zGoal(x, z) local L = {}; if X.anyDead or X.lowDone then return L end; for _, a in ipairs(HM.zA) do if not a.skip and not a.out and HM.zIn(a, x, z) then L[#L + 1] = a.n end end; return L end      -- zones over a place to land: it would have to go down into them
function HM.zRing(r)      -- the highest zone on the ring it circles on, or on the way to it -> name, height
  if not HM.zA[1] then return end; local n = max(8, math.ceil(6.3 * M.R / r)); local h, nm; local function at(x, z) local t, q = HM.zOver(x, z, r); if t and t > (h or -1e9) then h, nm = t, q end end
  for i = 1, n do local w = i / n * 2 * pi; at(M.tx + M.R * cos(w), M.tz + M.R * sin(w)) end
  local dx, dz = S.x - M.tx, S.z - M.tz; local d = max(sqrt(dx * dx + dz * dz), 0.1); local e = M.R / d; local l = abs(d - M.R); local k = min(math.ceil(l / r), 400); for i = 1, k do local f = 1 + (e - 1) * i / k; at(M.tx + dx * f, M.tz + dz * f) end
  return nm, h end
function HM.zEdge(a, st, f)      -- f(x, z) along the edge, a place every st metres
  if a.r2 then local r = sqrt(a.r2); local n = max(12, math.ceil(6.3 * r / st)); for i = 0, n - 1 do local w = i / n * 2 * pi; f(a.x + r * sin(w), a.z - r * cos(w)) end; return end
  local q = a.p[#a.p]; for _, w in ipairs(a.p) do local dx, dz = w[1] - q[1], w[2] - q[2]; local n = max(1, math.ceil(sqrt(dx * dx + dz * dz) / st)); for i = 0, n - 1 do f(q[1] + dx * i / n, q[2] + dz * i / n) end; q = w end end
function HM.zExit(ax, az, bx, bz, W)      -- in a zone, and the straight way stays in it for long: the place outside that is nearest
  if X.anyDead or X.lowDone or M.em and M.phase == "AIR" then return end; local a; for _, q in ipairs(HM.zA) do if (q.out or q.near) and not q.skip and HM.zHits(q, ax, az, HM.half() + 14) and not HM.zIn(q, bx, bz) then a = q; break end end; if not a then return end
  local b, ex, ez = 1e9, nil, nil; HM.zEdge(a, max(5, max(a.x1 - a.x0, a.z1 - a.z0) / 300), function(x, z) local d = sqrt((x - ax) ^ 2 + (z - az) ^ 2); if d < b then b, ex, ez = d, x, z end end); HM.use(300)
  local L = sqrt((bx - ax) ^ 2 + (bz - az) ^ 2); local st = max(10, L / 500); local on = 0; while on < L and HM.zIn(a, ax + (bx - ax) * on / L, az + (bz - az) * on / L) do on = on + st end; local f = min(2.5 * W / max(L, 0.1), 1)
  if on == 0 and not HM.zHits(a, ax + (bx - ax) * f, az + (bz - az) * f, W) or on > 0 and on < 1.3 * b + 100 then return end
  local q = on == 0 and not HM.zIn(a, ax, az) and -1 or 1; local ux, uz = q * (ex - ax) / max(b, 0.01), q * (ez - az) / max(b, 0.01); if b < 1 then local mx, mz = ex - (a.x0 + a.x1) / 2, ez - (a.z0 + a.z1) / 2; local m = max(sqrt(mx * mx + mz * mz), 0.01); ux, uz = mx / m, mz / m end
  for k = 1, 8 do local x, z = ex + ux * (W * 1.5 * k + 10), ez + uz * (W * 1.5 * k + 10); if not HM.zOver(x, z, W, true) then return { x = x, z = z, n = a.n } end end end
function HM.zBlock(ax, az, bx, bz, low, sy)      -- there is no way: is it because of zones? -> their names
  if not HM.zA[1] then return end; local G = {}; for _, a in ipairs(HM.zA) do if not a.skip and not a.out and a.h + HM.LEAST + X.gear > HM.cap() and HM.zHits(a, bx, bz, HM.half() + 12) then G[#G + 1] = a.n end end; if #G > 0 then return G end      -- (the place itself is in them, or right beside)
  HM.zNo = coroutine.running(); local p = HM.route(ax, az, bx, bz, low, sy); HM.zNo = nil; if not p then return end
  local L, had, x, z = {}, {}, ax, az; for i = 1, (p.via and #p.via or 0) + 1 do local q = p.via and p.via[i] or { x = bx, z = bz }; for _, n in ipairs(HM.zWay(x, z, q.x, q.z, HM.W())) do if not had[n] then had[n] = true; L[#L + 1] = n end end; x, z = q.x, q.z end
  return #L > 0 and L or nil end
function HM.zPass(L)      -- the pilot said it twice
  for _, n in ipairs(L) do HM.zSkip[n] = true end; for _, a in ipairs(HM.zA) do a.skip = HM.zSkip[a.n] end; msg("FLIES THROUGH NO-FLY ZONE " .. table.concat(L, ", ") .. " THIS TIME") end
function HM.zTick(air)
  HM.zT = true; HM.zNow = nil; if air then HM.zAir = true elseif M.phase == "PARKED" and HM.zAir then HM.zAir = nil; HM.zSkip = {}; for _, a in ipairs(HM.zA) do a.skip = nil end end
  for _, a in ipairs(HM.zA) do local i = S.y - X.gear < a.h and HM.zIn(a, S.x, S.z) or nil; if i ~= a.out then a.out = i; if air and not a.skip then msg((i and "IN" or "OUT OF") .. " NO-FLY ZONE " .. a.n) end end; if i then HM.zNow = a.n end; a.near = HM.zClose(a) end end
function HM.zClose(a) return S.y - X.gear < a.h and HM.zHits(a, S.x, S.z, HM.half() + 14) or nil end
function HM.zUse()      -- after every change
  local A = {}; for _, q in ipairs(HM.zL0) do if not q.off then local a = { n = q.n, h = q.top or 1e10, skip = HM.zSkip[q.n] }
    if q.p then a.p = q.p; a.x0, a.x1, a.z0, a.z1 = 1e9, -1e9, 1e9, -1e9; for _, w in ipairs(q.p) do a.x0, a.x1, a.z0, a.z1 = min(a.x0, w[1]), max(a.x1, w[1]), min(a.z0, w[2]), max(a.z1, w[2]) end
    else a.x, a.z, a.r2 = q.x, q.z, q.r * q.r; a.x0, a.x1, a.z0, a.z1 = q.x - q.r, q.x + q.r, q.z - q.r, q.z + q.r end
    A[#A + 1] = a; if S.x then a.out = S.y - X.gear < a.h and HM.zIn(a, S.x, S.z) or nil; a.near = HM.zClose(a) end end end
  HM.zA = A; HM.zT = nil; HM.zNow = nil; HM.sync(); HM.done = nil; if HM.bad == "FAULT" and not HM.map then HM.bad = nil end
  if M.phase == "AIR" and M.mode == "GOTO" and M.leg ~= "DESCEND" and not M.em and not (M.land and M.land.free) then HM.p, HM.hx = nil, nil; if HM.job == "plan" or HM.job == "watch" then HM.job, HM.co = nil, nil end end end      -- (the way is looked for anew)
function HM.zLoad()
  local ok = fs.exists("/zones.txt") or fs.exists("/zones.txt.bak"); if not ok then return end; local t = H.load("/zones.txt"); if not t then msg("THE NO-FLY ZONES CANNOT BE READ (zones.txt)"); return end
  local L = {}; for _, q in ipairs(t) do local g = type(q) == "table" and type(q.n) == "string"; if g and type(q.p) == "table" then g = #q.p >= 3; for _, w in ipairs(q.p) do g = g and type(w) == "table" and tonumber(w[1]) and tonumber(w[2]) end else g = g and tonumber(q.x) and tonumber(q.z) and tonumber(q.r) end
    if g then q.top = tonumber(q.top); L[#L + 1] = q else msg("A NO-FLY ZONE IS DAMAGED AND DOES NOT COUNT") end end
  HM.zL0 = L; if #L > 0 then HM.zUse() end end
function HM.zSave() local ok = H.save("/zones.txt", HM.zL0); HM.zUse(); if not ok then msg("NO ROOM ON THE DISK FOR THE ZONES") end end
function HM.zFind(n) for i, q in ipairs(HM.zL0) do if q.n == n then return q, i end end end
function HM.zPut(q, old)      -- puts a zone in, or a changed one in place of the old -> what to say, true if it was taken
  q.n = tostring(q.n or ""):upper():gsub("[^%w]", ""):sub(1, 8); if q.n == "" then local i = 1; while HM.zFind("NF" .. i) do i = i + 1 end; q.n = "NF" .. i end; local cross
  if q.p then local n = #q.p; if n < 3 then return "A ZONE NEEDS 3 CORNERS OR MORE" elseif n > 40 then return "NOT MORE THAN 40 CORNERS" end
    local x0, x1, z0, z1, A = 1e9, -1e9, 1e9, -1e9, 0; local v = q.p[n]; for _, w in ipairs(q.p) do w[1], w[2] = round(w[1]), round(w[2]); A = A + v[1] * w[2] - w[1] * v[2]; v = w; x0, x1, z0, z1 = min(x0, w[1]), max(x1, w[1]), min(z0, w[2]), max(z1, w[2]) end
    local function sd(a, b, c) return (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1]) end
    for i = 1, n - 2 do for k = i + 2, n do if not (i == 1 and k == n) then local a, b, c, d = q.p[i], q.p[i + 1], q.p[k], q.p[k % n + 1]; if sd(a, b, c) * sd(a, b, d) < 0 and sd(c, d, a) * sd(c, d, b) < 0 then cross = true end end end end
    if abs(A) < 5000 then return "THESE CORNERS ENCLOSE NOTHING" elseif max(x1 - x0, z1 - z0) > 60000 then return "A ZONE IS AT MOST 60 km WIDE" end; q.x, q.z, q.r = nil, nil, nil
  else if not (tonumber(q.x) and tonumber(q.z) and tonumber(q.r)) then return "ZONE: NAME X Z RADIUS" end; q.x, q.z, q.r = round(q.x), round(q.z), clamp(round(q.r), 10, 30000) end
  if q.top then q.top = clamp(round(q.top), -60, 2000) end; local _, i = HM.zFind(old or q.n); local _, j = HM.zFind(q.n); if j and j ~= i then return "THERE IS A ZONE " .. q.n .. " ALREADY" end; if not i and #HM.zL0 >= 40 then return "40 ZONES ARE THE MOST" end
  HM.zL0[i or #HM.zL0 + 1] = q; HM.zSkip[q.n] = nil; HM.zSave(); if cross then return "ZONE " .. q.n .. ": ITS SIDES CROSS, SO IT HAS HOLES. TAP THE CORNERS IN ORDER ROUND IT", true end
  local t = "ZONE " .. q.n .. " SAVED" .. (q.top and ": UP TO Y " .. q.top or ": ANY HEIGHT"); for _, a in ipairs(HM.zA) do if a.n == q.n and a.out then t = t .. ". YOU ARE IN IT" end end; return t, true end
function HM.zCmd(a)      -- zone NAME X Z R [TOP] | NAME corner X Z | NAME top Y|any | NAME r N | NAME on|off|del | clear | (nothing: the list) -> what to say, true if it did it
  local n = (a[2] or ""):upper():gsub("[^%w]", ""):sub(1, 8); local k = (a[3] or ""):lower()
  if n == "" or n == "LIST" then local L = {}; for _, q in ipairs(HM.zL0) do L[#L + 1] = q.n .. (q.off and " OFF" or "") end; return #L == 0 and "NO ZONES. TYPE zone NAME X Z RADIUS" or "ZONES: " .. table.concat(L, ", "), true end
  if n == "CLEAR" then if #HM.zL0 == 0 then return "NO ZONES" end; HM.zL0, HM.zD = {}, nil; HM.zSave(); return "ALL ZONES DELETED", true end
  local q, i = HM.zFind(n); if tonumber(a[3]) then return HM.zPut({ n = n, x = tonumber(a[3]), z = tonumber(a[4]), r = tonumber(a[5]), top = tonumber(a[6]) }) end
  if k == "corner" and tonumber(a[4]) and tonumber(a[5]) then local D = HM.zD; if D and #D.p >= 3 and not D.no and not (q and q.p and #q.p == #D.p) then D = nil end      -- (that zone is gone or was changed since)
    if not D or D.n ~= n then D = { n = n, p = {}, top = q and q.top }; for _, v in ipairs(q and q.p or {}) do D.p[#D.p + 1] = { v[1], v[2] } end; HM.zD = D end
    if #D.p >= 40 then return "NOT MORE THAN 40 CORNERS" end; D.p[#D.p + 1] = { round(tonumber(a[4])), round(tonumber(a[5])) }; if #D.p < 3 then return n .. ": CORNER " .. #D.p .. ", THE NEXT ONE", true end
    local c = {}; for _, v in ipairs(D.p) do c[#c + 1] = { v[1], v[2] } end; local t, ok = HM.zPut({ n = n, p = c, top = D.top, off = q and q.off }); D.no = not ok or nil; return t, ok end      -- (no: refused, three corners in a line for instance: they are kept for the next one)
  if not q then return "NO ZONE " .. n end
  if k == "del" then table.remove(HM.zL0, i); HM.zSkip[n], HM.zD = nil, nil; HM.zSave(); return "ZONE " .. n .. " DELETED", true end
  if k == "off" or k == "on" then q.off = k == "off" or nil; HM.zSkip[n] = nil; HM.zSave(); return "ZONE " .. n .. (q.off and " IS OFF" or " IS ON"), true end
  if k == "top" then local v = tonumber(a[4]); if not v and a[4] ~= "any" then return "zone " .. n .. " top Y, OR top any" end; q.top = v; return HM.zPut(q) end
  if k == "r" and tonumber(a[4]) and q.r then q.r = tonumber(a[4]); return HM.zPut(q) end
  return "ZONE " .. n .. (q.r and fmt(": %d %d R %d", q.x, q.z, q.r) or ": " .. #q.p .. " CORNERS") .. (q.top and " UP TO Y " .. q.top or "") .. (q.off and " OFF" or ""), true end
function HM.tick()      -- once per frame, after everything else
  local air = M.phase == "AIR"; local free = M.land and M.land.free
  if HM.zA[1] and (S.n % 10 == 0 or not HM.zT) then HM.zTick(air) end
  if HM.id and not HM.pend then
    if air and M.mode == "CIRCLE" and HM.rg ~= HM.id then local e = HM.ring(); if e then msg(e) end end      -- (the map came later than the circle)
    if air and M.mode == "GOTO" and M.leg ~= "DESCEND" and not free then
      if M.em then if not HM.job and S.t - (HM.wT or 0) > 2 then HM.wT = S.t; HM.start("em", HM.emWatch) end
      elseif not HM.trip() then if HM.job ~= "plan" or HM.jx ~= M.tx or HM.jz ~= M.tz then HM.jx, HM.jz = M.tx, M.tz; HM.start("plan", HM.plan) end
      elseif not HM.job and S.t - (HM.wT or 0) > 3 then HM.wT = S.t; HM.start("watch", HM.watch) end
    elseif HM.job == "plan" or HM.job == "watch" then HM.job, HM.co = nil, nil end
    if S.n % 10 == 0 then HM.hill = nil; if air and M.mode ~= "GOTO" and S.gs > 2 then local r = HM.half() + 6; local l = min(HM.stopD(1.5) + 5 * S.gs + r, 1500); local _, _, _, at = HM.way(S.x, S.z, S.x + S.vx / S.gs * l, S.z + S.vz / S.gs * l, r, S.y + min(S.vy, 0) * 3 - X.gear - 5, 0); HM.hill = at and true or nil; HM.hillZ = at and HM.zL end end      -- by hand it only warns: the pilot flies
    if air and not HM.job and S.fuel and S.fuel.endur and S.t - (HM.hT or 0) > 5 then HM.hT = S.t; HM.start("home", HM.home) end
  end
  if HM.co then HM.n = HM.N; local co = HM.co; local ok, e = coroutine.resume(co); if not ok then error(e, 0) end; if HM.co == co and coroutine.status(co) == "dead" then HM.job, HM.co = nil, nil end end
  if HM.go then HM.go = nil; local q = HM.pend; HM.pend = nil; if q and M.phase == "PARKED" then local e = H.takeoff(q.h, q.nxt); if type(e) == "string" and e ~= M.msg then msg(e) end end end
end
function HM.wait(T)      -- no plan yet: stand still and keep the height (a second or two). true: H.travel is done
  if M.em or M.land and M.land.free or HM.trip() or not (HM.id or HM.loading) or M.phase ~= "AIR" then HM.hold, HM.hx = nil, nil; return end
  if M.leg == "CRUISE" and M.route.on and M.idx > 1 and not HM.hold and not HM.loading then return end      -- (from one waypoint to the next it goes on: HM.guard looks ahead)
  if not HM.hx then HM.hx, HM.hz = S.x + S.vx * 1.2, S.z + S.vz * 1.2; if M.leg == "CLIMB" and M.cx then HM.hx, HM.hz = M.cx, M.cz end end
  T.vx, T.vz = toward(HM.hx, HM.hz, min(X.lim.speed, 10), X.aB or 1); T.vy = 0; H.steer(T, M.hh or S.hdg, T.vx, T.vz); M.pgT = S.t; return true
end
function HM.bend(T, vmax, amax, line)      -- to the next bend: there it is slow enough to turn within the strip that was looked at
  local q = M.via[1]; local dx, dz = q.x - S.x, q.z - S.z; local d = sqrt(dx * dx + dz * dz); local vb = min(vmax, max(sqrt(amax * 16), 1))
  T.vx, T.vz = toward(q.x, q.z, vmax, amax); if d > 0.1 then local v = min(vmax, max(sqrt(T.vx ^ 2 + T.vz ^ 2), vb)); T.vx, T.vz = v * dx / d, v * dz / d end
  T.vy = climbTo(H.low(M.cy, 4), nil, line and S.y < line and 0 or nil); if d > 12 then M.hh = deg(atan2(dx, -dz)) % 360 end; H.steer(T, M.hh, T.vx, T.vz)
  HM.bT = d < 25 and (HM.bT or 0) + S.dt or 0      -- (one that cannot hit the point does not circle round it for ever)
  if d < 8 or d < 20 and S.gs < 1.5 * vb or HM.bT > 25 then HM.bT = 0; table.remove(M.via, 1); if #M.via == 0 then M.via, M.round = nil, nil end; M.pg = nil; M.legD = sqrt((M.tx - S.x) ^ 2 + (M.tz - S.z) ^ 2) end
end
function HM.left() local x, z, d = S.x, S.z, 0; for _, q in ipairs(M.via) do d = d + sqrt((q.x - x) ^ 2 + (q.z - z) ^ 2); x, z = q.x, q.z end; return d + sqrt((M.tx - x) ^ 2 + (M.tz - z) ^ 2) end      -- metres to go, bends included
function HM.guard(T, vmax, amax)      -- never faster towards a hill than it can stop before it
  X.aB = amax; local p = HM.trip(); if M.mode == "GOTO" and (M.leg == "DESCEND" or M.em or M.land and M.land.free or p and p.force) then HM.near1 = nil; return end
  local sag = p and not p.none and not p.blind and M.leg == "CRUISE" and M.cy and not X.winged and S.vy < 1 and clamp(1 - (M.cy - S.y - 3) / 8, 0.35, 1) or 1; HM.sag = (HM.sag or 1) + (sag - (HM.sag or 1)) * 0.03; if HM.sag < 0.98 then T.vx, T.vz = T.vx * HM.sag, T.vz * HM.sag end      -- (tilting costs lift: near its highest height it sinks when it goes fast. Height first)
  local v = sqrt(T.vx ^ 2 + T.vz ^ 2); local r = HM.half() + 6
  if S.n % 5 == 0 or HM.gu == nil then local y = S.y + min(S.vy, 0) * 2 - HM.NEAR - X.gear; y = max(y, min(HM.box(S.x, S.z, r), S.y - 10 - X.gear)); local l = min(HM.stopD(1.3) + 60 + 2 * r, 2500)
    HM.gu, HM.gv = 1e9, 1e9
    if v > 0.3 then local _, _, _, at = HM.way(S.x, S.z, S.x + T.vx / v * l, S.z + T.vz / v * l, r, y, r + 1); HM.gu = at or 1e9; HM.nearZ = at and HM.zL end
    if S.gs > 2 then local _, _, _, at = HM.way(S.x, S.z, S.x + S.vx / S.gs * l, S.z + S.vz / S.gs * l, r, y, r + 1); HM.gv = at or 1e9; HM.nearZ = at and HM.zL or HM.nearZ end end
  HM.near1 = nil
  if HM.gu < 1e8 and v > 0.05 then local e = max(HM.gu - r - 12, 0); local a, b = toward(S.x + T.vx / v * e, S.z + T.vz / v * e, vmax, amax); if a * a + b * b < v * v then T.vx, T.vz = a, b; HM.near1 = true; T.vy = max(T.vy, 0) end end
  if HM.gv < 1e8 and HM.stopD() > HM.gv - r - 12 then T.vx, T.vz = 0, 0; HM.near1 = true; T.vy = max(T.vy, 0) end
end
function HM.sink(vd)      -- landing where nobody gave the height of the ground: fast down to 25 m over what the map says (the highest ground of the cell), from there carefully as without a map
  local t, u = HM.gnd(S.x, S.z, HM.half()); if u > 0 or t < -1e8 or H.ground() then return vd end; local h = S.y - X.gear - t
  if h <= 25 then local g = M.land.guess; return g and not M.land.unknown and abs(t - g) < 8 and vd or min(vd, 1) end; if X.crip then return vd end; local a = clamp(X.up * 0.5, 0.02, 1.2)
  return max(1, min(X.lim.sink, X.anyDead and 3 or 1e9, 0.6 + 12 * X.up, 1 + max(sqrt(2 * a * (h - 25)) - a / X.G.kvz, 0)))
end
function HM.flat(x0, z0, R)      -- an engine is lost and it must come down somewhere here: the flattest place nearby (a slope of 1 : 2 is worth 140 m of way), over ground it clears at this height -> x, z, how far
  local m = HM.map and HM.map[1]; if not m then return end; local c = max(m.c, R / 10, 4); local n = floor(R / c); local best, bx, bz = nil, x0, z0; local r = HM.half() + 1; local lim = S.y - X.gear - 8
  local function rough(x, z) local t, u = HM.box(x, z, 0.1); if u > 0 or t < -1e8 or t > lim then return end; local w = max(c, r); local q = 0
    for i = 0, 3 do local a, b = HM.box(x + (i == 0 and w or i == 1 and -w or 0), z + (i == 2 and w or i == 3 and -w or 0), 0.1); if b > 0 or a < -1e8 then return end; q = max(q, abs(a - t)) end; return max(q - 2, 0) / w end
  local L = {}; for i = -n, n do for k = -n, n do local x, z = x0 + i * c, z0 + k * c; local d = sqrt((x - S.x) ^ 2 + (z - S.z) ^ 2); if d <= R then local q = rough(x, z); if q then L[#L + 1] = { x = x, z = z, d = d, s = d + 400 * max(q - 0.12, 0) } end end end end
  table.sort(L, function(a, b) return a.s < b.s end)
  for i = 1, min(#L, 6) do local e = L[i]; local t, u = HM.way(S.x, S.z, e.x, e.z, HM.half() + 4); if u == 0 and t > -1e8 and t <= lim then return e.x, e.z, e.d end end
end
function HM.above(m) if not HM.id then return false end; local t, u = HM.gnd(S.x, S.z, HM.half() + 1); return u == 0 and t > -1e8 and S.y - X.gear > t + m end      -- the map says: the ground is more than m further down (its heights are the highest of each cell)
function HM.ring()      -- CIRCLE: as high as the ground under the ring and on the way to it asks for. -> text: it cannot
  HM.rg = HM.id; HM.own = nil; local r = max(25, HM.half() + 12); local zn, zt = HM.zRing(r); if zt and zt + HM.LEAST + X.gear > max(HM.cap(), S.y) then H.holdHere(); return "NO-FLY ZONE " .. zn .. " IS TOO CLOSE: HOVERING" end; if zt then M.hy = max(M.hy or S.y, zt + HM.LEAST + X.gear) end
  local t, u = HM.gnd(M.tx, M.tz, M.R + r); local t2, u2 = -1e9, 1; HM.zNo = coroutine.running() or "main"; if (M.tx - S.x) ^ 2 + (M.tz - S.z) ^ 2 < 4e8 then t2, u2 = HM.way(S.x, S.z, M.tx, M.tz, r) end; HM.zNo = nil; t = max(t, t2); if t < -1e8 then return end
  local y = t + HM.LEAST + X.gear; if y > max(HM.cap(), S.y) then H.holdHere(); return "THE HILLS THERE ARE TOO HIGH FOR IT: HOVERING" end
  M.hy = max(S.y, y, (u + u2 > 0 or zt) and M.hy or -1e9) end
function HM.stay(y)      -- ALT while it hovers: not lower than 25 m over the ground of the map, or not lower than now -> height, nil = nobody knows
  local c = M.mode == "CIRCLE"; local r = HM.half() + 12; local zt; if c then zt = select(2, HM.zRing(max(25, r))) else zt = HM.zA[1] and HM.zOver(S.x, S.z, r) end; if zt and zt < 1e9 then return max(y, min(M.hy or S.y, zt + HM.LEAST + X.gear)) end
  local t, u = HM.gnd(c and M.tx or S.x, c and M.tz or S.z, c and M.R + max(25, r) or r); if u > 0 or t < -1e8 or not c and H.ground() then return nil end; return max(y, min(M.hy or S.y, t + HM.LEAST + X.gear)) end
function HM.say()      -- one line for the screen
  if HM.bad == "DAMAGED" then return "TERRAIN MAP: UNREADABLE", true elseif HM.bad == "FAULT" then return "TERRAIN MAP: OFF (FAULT)", true elseif HM.loading then return "TERRAIN MAP: READING" elseif not HM.id then return nil end
  if HM.zNow and M.phase == "AIR" then return "IN NO-FLY ZONE " .. HM.zNow, true end; if HM.hill and HM.hillZ or HM.near1 and HM.nearZ then return "NO-FLY ZONE AHEAD", true end
  if HM.pend then return "MAP: LOOKING FOR A WAY" end
  if HM.hill then return "MAP: HILL AHEAD, CLIMB", true end
  local p = HM.trip(); if p and M.phase == "AIR" and not M.em and M.leg ~= "DESCEND" and not p.none and (HM.map or p.via) then local y = round((M.cy or p.cy) - X.gear)
    if HM.near1 then return "MAP: HILL AHEAD", true end; if M.via and M.round == "zone" and p.zone then return fmt("Y%d, ROUND ZONE %s", y, p.zone) end; if M.via then return fmt("MAP: Y%d, GOES ROUND", y) end; if p.part then return "MAP: ONLY A PART KNOWN", true end; return fmt("MAP: SAFE HEIGHT Y%d", y) end
  if not HM.map then return nil end
  if HM.sT ~= floor((S.x or 0) / 16) .. "," .. floor((S.z or 0) / 16) then HM.sT = floor((S.x or 0) / 16) .. "," .. floor((S.z or 0) / 16); HM.sU = HM.v(S.x, S.z) == 0 end
  if HM.sU then return "MAP: THIS LAND UNKNOWN", true end; return HM.bad == "PART" and "TERRAIN MAP: A PART" or "TERRAIN MAP: LOADED", HM.bad == "PART"
end

-- ---------------------------------------------------------------- the first flight teaches ---
-- small test movements at 3 m: how strongly and how late does it really answer, about every axis
function H.tuneStart() M.phase = "TUNE"; M.hx, M.hz, M.hy, M.hh = S.x, S.z, max(S.y, (M.y0 or S.y) + C.tuneH), S.hdg; X.tn = { ax = 0, t0 = S.t }; msg("FIRST FLIGHT: TEST MOVEMENTS") end
local BANK = {}; for d = -2, 2 do for _, t in ipairs({ 0.5, 0.75, 1, 1.4, 2 }) do BANK[#BANK + 1] = { d, t } end end
function H.tuneBank(n, ax, e)      -- 25 guesses for the delay (around the one the watch has found) and the slowness of the engines or swivels run side by side
  local q = X.hist; local sg = {}      -- which command worked how long during the last frame, for every guess of the delay
  for j = -2, 2 do local D = (max(n.dc + j, 1) - 1) * 0.05; local L = {}; sg[j] = L; local tt = S.t - S.dt; local i = 1; while q[i + 1] and q[i + 1].t + D <= tt + 1e-6 do i = i + 1 end
    while tt < S.t - 1e-6 do local e = q[i + 1] and min(q[i + 1].t + D, S.t) or S.t; if e - tt > 1e-6 then L[#L + 1] = { q[i], e - tt } end; tt = e; i = i + 1 end end
  local y = (X.om[ax] - n.w0) / S.dt - X.gy[ax] - X.pa[ax]; n.w0 = X.om[ax]
  local af = exp(-S.dt / 0.12); n.fy = n.fy * af + y * (1 - af)
  for j = 1, #BANK do local R = n.R[j]; local s = 0
    for _, g in ipairs(sg[BANK[j][1]]) do local c, h = g[1], g[2]; local p = h / S.dt
      for k = 1, #A do local o = A[k]; local tau = o.tau0 * (n.sw and K.tauK or BANK[j][2]); local u = c and c.u[k] or 0; local b = exp(-h / tau); local f0 = R.f[k]; R.f[k] = u + (f0 - u) * b
        if o.G and o.health > 0.05 then local mean = (u + (f0 - u) * tau / h * (1 - b)) * p; s = s + o.G[ax] * o.F * mean; for _, w in ipairs(o.slaves) do s = s + w.o.G[ax] * w.o.F * mean end end end
      for i = 1, X.nc do local ch = X.ch[i]; local t = ch.t; if t then local z0 = R.s[i] or t.s; local u = c and c.s[ch.k] and c.s[ch.k][ch.j] or t.s; local z = clamp(z0 + clamp((u - z0) * (1 - exp(-h / (t.tau * BANK[j][2]))), -t.rate * h, t.rate * h), t.lo, t.hi); R.s[i] = z; s = s + ch.B[ax] * ((z0 + z) / 2 - t.sp) * p end end end
    R.fx = R.fx * af + s * (1 - af)
    if e > 0.3 then R.n = R.n + 1; R.x = R.x + R.fx; R.y = R.y + n.fy; R.xx = R.xx + R.fx ^ 2; R.xy = R.xy + R.fx * n.fy; R.yy = R.yy + n.fy ^ 2 end
  end
end
-- which way does it push? A short push forth and back with each engine whose direction nobody has seen yet, and the movement compared with what it should be
function H.unsureList()
  local L = {}; for _, o in ipairs(A) do if o.unsure and o.health > 0 then L[#L + 1] = { o = o } end end
  local v = {}; for _, o in ipairs(A) do if o.vunsure and not o.voff then v[#v + 1] = o end end
  if v[1] then L[#L + 1] = { v = v, k = 1 }; L[#L + 1] = { v = v, k = 2 } end      -- all vector nozzles of a craft are mounted alike: together, one axis after the other
  return L
end
function H.signTick(n)      -- true while it is still at it
  local q = n.sig; local c = q.L[q.k]; if not c then if not q.done then q.done = true; n.t0 = S.t; H.recap(true); if X.caps.yaw >= 0.012 then X.noYaw = nil; M.hh = S.hdg end end; X.push = nil; return false end
  if not c.t0 then c.w = (c.w or 0) + S.dt; if S.gs > 0.8 and c.w < 8 then X.push = nil; return true end; c.t0 = S.t; c.s = { 0, 0, 0, 0, 0, 0 }; c.b = nil end
  local tau = c.o and c.o.tau0 or 0.22; local a = 0.35 + 1.2 * tau; local e = S.t - c.t0
  local sg = e < a and 1 or e < 3 * a and -1 or e < 4 * a and 1 or 0
  local g = c.o and c.o.G; X.push = sg ~= 0 and { a = g and clamp(min(0.5 / max(abs(g[3]) * c.o.F, 1e-3), 1.2 / max((abs(g[4]) + abs(g[5])) * c.o.F, 1e-3)), 0.06, 0.4), o = c.o, v = c.v, k = c.k, s = sg } or nil
  local af, F, L = X.af, S.F, S.L; local now = { X.df[1], X.df[2], X.df[3], af[1] * F[1] + af[2] * F[2] + af[3] * F[3], af[1] * L[1] + af[2] * L[2] + af[3] * L[3] }
  local lag = tau + 0.3; local e2 = e - lag; local s2 = e2 < 0 and 0 or e2 < a and 1 or e2 < 3 * a and -1 or e2 < 4 * a and 1 or 0      -- what came of it comes later
  for i = 1, 5 do c.s[i] = c.s[i] + now[i] * s2 * S.dt end
  if e < 4 * a + lag + 0.5 then return true end
  if c.o then local o = c.o; local r = X.caps.span; local cr = o.G[3] * o.F * c.s[3] / max(r[3], 0.05) ^ 2 + (o.G[4] * c.s[4] + o.G[5] * c.s[5]) * o.F / max(r[4], r[5], 0.1) ^ 2
    o.sg = cr < 0 and -1 or 1; o.unsure = nil; K.sg = K.sg or {}; K.sg[tostring(o.id)] = o.sg; if cr < 0 then msg(o.id .. " PUSHES THE OTHER WAY: NOTED") end
  else local f, l = c.s[4], c.s[5]; n.vlog = (n.vlog or "") .. fmt("%d:%.2f,%.2f ", c.k, f, l)
    local d, w = max(abs(f), abs(l)), min(abs(f), abs(l)); if (d < 2 * w or d < 0.35) and (c.try or 1) < 4 then c.try = (c.try or 1) + 1; c.t0 = nil; return true end      -- not clear: once more
    if d < 1.4 * w or d < 0.2 then H.nozzlesOff("NOT CLEAR WHICH WAY THE NOZZLES PUSH"); q.k = #q.L + 1; return true end
    if abs(f) > abs(l) then f, l = f > 0 and 1 or -1, 0 else f, l = 0, l > 0 and 1 or -1 end      -- the side the jet pushed to
    K.vax = K.vax or {}; K.vax[c.k] = { f, l }; H.setVax(c.k == 2) end
  q.k = q.k + 1; return true
end
function H.nozzlesOff(why)      -- nobody knows which way they push: they stay straight, it flies by leaning
  K.vax = nil; for _, o in ipairs(A) do if o.vec then o.vunsure = true; o.voff = true end end
  K.tauK = 1; K.tauT = nil; K.delay = nil; C.delay = 0.1; X.lw = nil; for i = 1, 3 do K.eta[i] = 1; K.d0[i] = 0 end      -- what was learned with the wrong directions is wrong too
  H.recap(true); if X.caps.yaw < 0.012 then X.noYaw = "weak" end; X.fwT = S.t + 8; X.dslow = nil; X.prob = nil; for a = 1, 3 do X.d[a], X.ad[a] = 0, 0 end; msg(why .. ": THEY STAY STRAIGHT") end
function H.runaway()      -- it was told to stay at a place and flies away from it, faster and faster: something pushes the wrong way
  if M.phase == "AIR" or M.phase == "TUNE" then X.spT = abs(X.om[3]) > max(2.5 * X.lim.yaw, 1.5) and (X.spT or 0) + S.dt or 0      -- turning far faster than anybody asked for
    if X.spT > 0.5 then X.inj = nil; X.tn = nil; M.phase = "AIR"; H.nozzlesOff("IT SPINS"); H.holdHere(); return end end
  if X.tn and X.tn.sig and not X.tn.sig.done or not (M.mode == "HOLD" or M.mode == "GOTO" and M.leg ~= "CRUISE") or M.phase ~= "AIR" and M.phase ~= "TUNE" then X.raT = 0; X.raV = nil; return end
  local x, z = M.hx, M.hz; if M.mode == "GOTO" then if M.leg == "CLIMB" then x, z = M.cx, M.cz else x, z = M.tx, M.tz end end; if not x then return end
  local dx, dz = S.x - x, S.z - z; local d = sqrt(dx * dx + dz * dz)
  local v0 = X.raV or S.gs; X.raV = v0 + (S.gs - v0) * (1 - exp(-S.dt / 0.7)); local brk = S.gs < v0 - 0.15      -- (it gets slower: that is braking after a new place was given in fast flight, not a wrong direction)
  if d > 5 and S.gs > 1.5 and not brk and (dx * S.vx + dz * S.vz) / d > 0.6 * S.gs then X.raT = (X.raT or 0) + S.dt else X.raT = max(0, (X.raT or 0) - S.dt) end
  if X.raT > 2.5 then X.raT = 0; if K.vax then X.inj = nil; X.tn = nil; if M.phase == "TUNE" then M.phase = "AIR" end; H.nozzlesOff("FLYING AWAY"); H.holdHere() end end
end
function H.setVax(done)      -- the nozzle axes as they were found
  for _, o in ipairs(A) do if o.vec then for k = 1, 2 do local v = K.vax and K.vax[k]; if v then o.tl[k].ax = cross(o.dir, { v[1], v[2], 0 }) end end; if done then o.vunsure = nil end end end
end
function H.tuneTick(T)
  local n = X.tn; local G, r = X.G, X.caps
  M.mode = "HOLD"; H.guide(T); X.inj = nil
  if n.ax == 0 then
    if n.sig and H.signTick(n) then return end
    local calm = S.V < 0.35 and S.tilt < 4 and abs(S.p) + abs(S.q) < 5
    if not n.sig and S.t - n.t0 > 2.5 and (calm or S.t - n.t0 > 6) then n.sig = { k = 1, L = H.unsureList() }; return end
    if n.sig and (S.t - n.t0 > 4 and calm or S.t - n.t0 > 14) then n.d0 = { X.d[1], X.d[2], X.d[3] }; n.ax = 1; n.t0 = S.t; n.new = true end
    return
  end
  if n.ax > 3 then return H.tuneEnd() end
  local ax = n.ax; local cap = ({ r.roll, r.pitch, r.yaw })[ax]
  local bt, ba = 0, 0; for i = 1, X.nc do local c = X.ch[i]; local b = abs(c.B[ax]) * (c.hi - c.lo); ba = ba + b; if c.t then bt = bt + b end end      -- an axis moved by swivelling is left as it is in the file
  if ax == 3 and (X.noYaw or cap < 0.03) or ax < 3 and (X.hang and X.hang[ax] or cap < 0.05) then n.ax = ax + 1; n.new = true; n.t0 = S.t; return end
  local ts = clamp(2.2 * (ax == 3 and G.Ty or G.Ta), 0.25, 1.2); local e = S.t - n.t0
  if n.new then n.new = nil; n.R = {}; for j = 1, #BANK do n.R[j] = { x = 0, y = 0, xx = 0, xy = 0, yy = 0, n = 0, fx = 0, f = {}, s = {} }; for k = 1, #A do n.R[j].f[k] = A[k].f end end; n.w0 = X.om[ax]; n.fy = 0; n.dc = clamp(round(C.delay * 20), 1, 11); n.sw = bt > 0.5 * ba end
  local amp = min(0.45 * cap, ax == 3 and 0.35 or 0.5 * rad(6) / (ts * ts))
  local sg = ({ 1, -1, -1, 1, 1, -1, -1, 1 })[floor(e / ts) + 1]
  if sg then X.inj = { ax, sg * amp } end
  H.tuneBank(n, ax, e)
  if e > 8 * ts + 0.8 then
    local b, bj, bs = 0, nil, 1
    for j = 1, #BANK do local R = n.R[j]; local sxx, sxy, syy = R.xx - R.x ^ 2 / R.n, R.xy - R.x * R.y / R.n, R.yy - R.y ^ 2 / R.n; local r2 = sxy * sxy / max(sxx * syy, 1e-12); if r2 > b then b, bj, bs = r2, j, sxy / max(sxx, 1e-12) end end
    n.res = n.res or {}; n.res[ax] = { r2 = b, tau = bj and BANK[bj][2], d = bj and max(n.dc + BANK[bj][1], 1) * 0.05, k = bs, sw = n.sw }
    n.ax = ax + 1; n.t0 = S.t; n.new = true
  end
end
function H.tuneEnd()
  local n = X.tn; local ts, tw, td, ss, sw = 0, 0, 0, 0, 0
  for ax, q in pairs(n.res or {}) do if q.r2 > 0.6 and q.k > 0.3 and q.k < 3 then local sure = clamp((q.r2 - 0.5) / 0.4, 0, 1); K.eta[ax] = clamp(K.eta[ax] * q.k ^ sure, 0.5, 2); if ax < 3 then td = td + q.d * q.r2; if q.sw then ss = ss + math.log(q.tau) * q.r2 * sure; sw = sw + q.r2 else ts = ts + math.log(q.tau) * q.r2 * sure; tw = tw + q.r2 end end end end
  if tw > 0 then K.tauK = clamp(exp(ts / tw), 0.4, 2.5) end; if sw > 0 then K.tauT = clamp(exp(ss / sw), 0.5, 2) end
  if tw + sw > 0 then C.delay = td / (tw + sw) end; K.delay = C.delay; X.lw = nil
  for i = 1, 3 do K.d0[i] = n.d0 and n.d0[i] or 0 end
  K.tuned = true; K.ck = 1; M.again = nil; K.mass = S.mass; H.tuneRes = n.res; X.tn = nil; X.inj = nil
  H.save("/hover_tune.txt", K); H.recap(true)
  M.phase = "AIR"; msg("TEST MOVEMENTS DONE"); H.after()
end
function H.after() local f = M.next; M.next = nil; H.holdHere(max((M.y0 or S.y) + (M.toH or 8), S.y)); M.hx, M.hz, M.hh = M.x0 or S.x, M.z0 or S.z, M.h0 or S.hdg; if f then H.auto(f) end; H.saveState() end

-- ---------------------------------------------------------------- one frame ---
function H.saveState()
  H.save("/hover_state.txt", { phase = M.phase, mode = M.mode, tx = M.tx, tz = M.tz, land = M.land, ty = M.ty, tname = M.tname, leg = M.leg, cx = M.cx, cz = M.cz, cy = M.cy, hx = M.hx, hz = M.hz, hy = M.hy, hh = M.hh, y0 = M.y0, x0 = M.x0, z0 = M.z0,
    route = M.route, on = M.route.on, idx = M.idx, vh = M.vh, vsel = M.vsel, R = M.R, cv = M.cv, gy = X.gy0, next = M.next, em = M.em, cap = M.cap, rw = M.rw, round = M.round, legD = M.legD, d = { X.d[1], X.d[2], X.d[3] }, kF = K.kF, dead = H.deadList })
end
-- the supply that all engines share (steam, rotation, fuel) gets weaker and weaker: the same setting lifts less and less. Then it comes down as long as it still can. A dip or a step down
-- that stays is none of its business: it flies on with what there is
function H.fading()
  if C.noEng or #A == 0 or #SLOW > 0 or X.anyDead or X.lowDone or X.fadeOn or S.tilt > 20 then X.fd = nil; return end
  local w, own, k = X.E.wing ~= 0, (S.fz or 0) - X.pa[6], nil
  if w then      -- carried by its wings: the push forwards counts as well. Not while it gets faster (an error in the drag would look the same)
    X.fdV = (X.fdV or S.V) + (S.V - (X.fdV or S.V)) * (1 - exp(-0.25 / 4)); if S.V > X.fdV + 1.2 or S.V < 15 or M.leg ~= "CRUISE" then X.fd = nil; return end      -- (slow on its wings a wind of 3 m/s changes the lift by more than any loss that could be seen)
    own = max(X.got[6] - X.pa[6], 0); local g = X.got[4]; local q = g * g + own * own; if q < (0.25 * S.grav) ^ 2 then return end; k = (g * X.ad[1] + own * X.ad[2]) / q
  else X.fdV = nil; if X.wing then X.fd = nil; return end; if own < 0.2 * S.grav then return end; k = X.ad[2] / own end
  local P, f = K.kF * clamp(1 + k, 0.2, 2), X.fd; if not f or S.t - f.t > 2 or f.w ~= w then f = { P = P, top = P, t = S.t, w = w, L = {}, V = S.V }; X.fd = f end
  -- only in steady flight: air that streams past it up, down or faster than a moment ago shifts the reading by as much as a real loss
  if X.T.vy > 1.2 or X.T.vy < -1.2 or S.vy > 1.5 or not w and abs(S.V - f.V) > 3 then f.L = {}; f.P = nil; f.V = S.V; f.t = S.t; f.n = 0; if X.wing then f.top = 0 end; return end; f.P = f.P or P
  local dt = S.t - f.t; f.t = S.t; f.P = f.P + (P - f.P) * (1 - exp(-dt / (w and 2 or 0.8))); local s0 = f.L[1]; f.top = max(s0 and S.t - s0.t > 3 and f.P or min(f.P, f.top), f.top - max(f.top - f.P, 0) * dt / 90)      -- (the best counts from the third steady second on: levelling off after a climb read 10 % too much, and the normal flight behind it looked like a loss)
  local L = f.L; if not L[1] or S.t - L[#L].t >= 0.5 then L[#L + 1] = { t = S.t, P = f.P }; while S.t - L[1].t > (w and 10 or 6) do table.remove(L, 1) end end
  if #L < 9 or S.t - L[1].t < (w and 9 or 5) then return end
  local rate = (L[1].P - f.P) / (S.t - L[1].t); local a, b = L[floor(#L / 3) + 1], L[floor(2 * #L / 3) + 1]      -- lost per second, and in each third of the last six: a step has settled by then, a wobble has turned back
  local low = min((L[1].P - a.P) / (a.t - L[1].t), (a.P - b.P) / (b.t - a.t), (b.P - f.P) / max(S.t - b.t, 0.1))
  local tw = X.caps.TW * f.P / K.kF; f.tw = tw; if f.P > (w and 0.82 or 0.88) * f.top or rate < 0.002 * f.top or low < 0.55 * rate then f.n = 0; return end
  local left = max(tw - 1.08, 0) / (tw * rate / f.P); f.left = left; local g = H.fadeGround(S.x, S.z); local need = 8 + max(S.y - X.gear - g, 0) / 2.5 + S.gs / 2
  if left > 1.3 * need + 8 then f.n = 0; return end; f.n = (f.n or 0) + dt; if f.n < 0.7 then return end
  X.fadeOn = true; X.lowDone = true; M.route.on = nil; local n, d = H.nearest(); local t = n and d / max(0.6 * X.lim.speed, 1) + need
  if M.mode == "GOTO" and M.land and M.leg == "DESCEND" then msg("POWER IS FADING: LANDING")
  elseif n and t < 0.6 * left then H.landAt(n); M.em = true; M.cy = max(S.y, (H.pads[n].y or g) + X.gear + 15); msg("POWER IS FADING: LANDING AT " .. n)
  else local a = X.wing and S.gs > 15 and S.gs / 5 or min(1 + S.gs / 8, 3); local x, z = S.x + S.vx * a, S.z + S.vz * a; H.goTo(x, z, { free = true, guess = H.fadeGround(x, z) }, nil, "HERE"); M.em = true; M.cy = S.y; M.leg = "DESCEND"; msg("POWER IS FADING: LANDING HERE") end
end
function H.fadeGround(x, z) local t = HM.map and HM.try(HM.gnd, x, z, HM.half()); if t and t > -1e8 then return t end; return (M.y0 or S.y - 20) - X.gear end
function H.lowFuel()
  local f = S.fuel; if not f or not f.endur or X.lowDone then return end
  local n, d = H.nearest(); local need = n and d / max(0.6 * X.lim.speed, 1) + 90 or 60
  if HM.id and HM.homeY then need = need + max(HM.homeY - S.y, 0) / max(0.5 * X.lim.climb, 0.3) end
  if f.endur < need * 1.3 then X.lowDone = true; msg("LOW FUEL: LANDING"); if not (M.mode == "GOTO" and M.land) then H.landNearest() end end
end
function H.refuse(s) M.phase = "SETTLE"; M.setT = S.t; X.fz0 = min(X.got[6], S.grav); M.refused = s; msg(s) end
function H.runUp(T)      -- more and more lift until it lets go of the ground
  X.gp, X.gr = rad(S.pitch), rad(S.roll)
  X.ramp = X.ramp + 0.3 * S.grav * S.dt; if #SLOW > 0 and X.ramp > 1.05 * S.grav then X.ramp = min(X.ramp - 0.27 * S.grav * S.dt, 1.6 * S.grav) end
  T.ramp = min(X.ramp, 1.9 * S.grav); T.lvl = true
  if S.y > M.y0 + 0.12 and S.vy > 0.04 or S.y > M.y0 + 0.4 then
    X.lift = true; X.att0 = S.t; X.gp, X.gr = X.park[1], X.park[2]
    local f = 0; for _, o in ipairs(A) do f = f + (o.G and o.G[6] * o.F * o.f or 0); for _, w in ipairs(o.slaves) do f = f + w.o.G[6] * w.o.F * o.f end end
    if #SLOW == 0 and f > 0.3 * S.grav then K.kF = clamp(K.kF * clamp((S.grav - X.pa[6]) / f, 0.6, 1.6), 0.5, 2) end      -- that much was needed: now the thrust is known
    for i = 1, 3 do X.d[i] = K.d0[i]; X.wh[i] = X.om[i]; X.wf[i] = X.om[i] end; X.vh = { S.vx, S.vy, S.vz }; X.vf = { S.vx, S.vy, S.vz }
    X.fwT = S.t + 3; X.dslow = nil; X.ground = false; H.recap(true)
    M.hx, M.hz, M.hh, M.h0 = S.x, S.z, S.hdg, S.hdg
    if X.caps.TW < C.minTW and H.ov("takeoff") then msg("LITTLE THRUST TO SPARE: STAY LOW") elseif X.caps.TW < C.minTW then H.refuse("TOO HEAVY: it lifts, but with no thrust to spare. Remove weight") end
    return
  end
  local full = #SLOW > 0 and S.t - M.toT > 90 or #SLOW == 0 and (X.ramp > 1.02 * S.grav and S.short > 0.04 * S.grav or X.ramp > 1.95 * S.grav)
  if full then X.shortT = (X.shortT or 0) + S.dt; if X.shortT > 2 + 3 * (A[1] and A[1].tau0 or 0) then local sw = X.caps.TW > 1.1; if sw then sw = false; for _, o in ipairs(A) do if o.steps == 1 and o.dir[3] > 0.7 then sw = true end end end      -- enough lift, but only on and off: some stay off for the balance
    if sw then H.refuse("ONLY ON AND OFF: the lift engines know nothing between. Give each one its own speed controller") else H.refuse("TOO HEAVY: full power does not lift it. Remove weight or add lift") end end end
  if max(abs(S.pitch - deg(X.park[1])), abs(S.roll - deg(X.park[2]))) > 12 then H.refuse("TIPS OVER: weight and lift are not in line. Check the centre of mass") end
end
function H.settle(T)      -- power off softly
  local x = (S.t - M.setT) / (M.refused and 2.5 or X.anyDead and 0.3 or 1.2); T.ramp = max(X.fz0 * (1 - x), 0); T.lvl = true; X.gp, X.gr = rad(S.pitch), rad(S.roll)
  if x < 0.1 then X.setY = S.y elseif S.y < (X.setY or S.y) - 1.2 and S.vy < -1 and not M.refused then local mn = M.mode == "MAN"; M.phase = "AIR"; H.holdHere(S.y); M.route.on = nil; X.d = { 0, 0, 0 }; X.ad = { 0, 0, 0 }; msg("NOT ON THE GROUND: HOVER"); if mn then H.manOn() end; return end
  if #SLOW > 0 then T.slow = max(1 - 0.3 * x, 0) end
  X.offA = x >= 1      -- on the ground nothing may push any more: with a dead engine the levelling pushed it 74 m over the grass (in the real game)
  if (x >= 1 and S.V < 0.5 and (#SLOW == 0 or x > 3)) or x > 8 then
    local i = M.route.on and not (M.refused or M.weak or M.em or X.anyDead or X.lowDone or X.fadeOn) and (M.idx or 0) + 1; M.stay = i and M.route[i] and { i = i, t = S.t + (C.wait or 30) } or nil; M.apt = nil; M.tx1 = nil; M.afterT = S.t + 1
    M.phase = "PARKED"; H.commit(true); M.mode = "HOLD"; M.land = nil; M.route.on = nil; X.gate = nil; X.tdN = 0; X.lift = nil; X.noYaw = nil; X.gy0 = S.y
    msg(M.refused or M.done or "LANDED"); M.done = nil; H.saveState(); H.save("/hover_tune.txt", K); return true
  end
end
function H.learn(ph)      -- the thrust scale is learned on the way: what the height control has to add all the time belongs into the numbers
  if #A == 0 or #SLOW > 0 or X.E.wing ~= 0 or S.tilt > 15 or X.gate and M.land and M.land.y and S.y - M.land.y - X.gear < 0.8 or not (ph == "AIR" or ph == "TUNE" or ph == "TAKEOFF" and S.y > M.y0 + 0.6) then return end
  local own = (S.fz or 0) - X.pa[6]; if own < 0.2 * S.grav then return end
  local k = clamp(X.ad[2] / own, -0.5, 0.5) * (1 - exp(-S.dt / 5)); local k1 = clamp(K.kF * (1 + k), 0.5, 2); local q = k1 / K.kF; K.kF = k1; X.ad[2] = X.ad[2] - own * (q - 1); X.caps.TW = X.caps.TW * q
end
function H.frame()
  if not H.update() then return end
  local T = X.T; T.vx, T.vz, T.vy, T.hdg, T.ramp, T.lvl, T.slow = 0, 0, 0, nil, nil, nil, nil
  local ph = M.phase; X.offA = nil
  X.gndY = H.under(); if X.gndY and X.gndY > S.y + 1 then X.gndY = S.y end      -- lower than the ground it believed in: the belief is wrong, not the jets without air
  X.ground = ph == "PARKED" or ph == "TAXI" or ph == "SETTLE" or (ph == "TAKEOFF" and not X.lift)
  S.onGround = X.ground
  if ph == "PARKED" then X.gy0 = S.y; M.y0 = S.y end
  H.observe()
  if S.n % 40 == 0 and abs(S.press - X.capP) > 0.04 then H.recap(true) elseif S.n % 20 == 0 then H.tune() end
  if ph == "PARKED" then H.commit(true); if M.stay or M.after then H.staying() end; return end
  X.push = nil
  X.overT = S.tilt > 65 and S.V < 1.5 and ph ~= "SETTLE" and (X.overT or 0) + S.dt or 0; if X.overT > 1.5 then M.phase = "SETTLE"; H.refuse("TIPPED OVER: ENGINES OFF"); M.setT = S.t - 3; ph = "SETTLE" end
  X.lieT = S.tilt > 65 and ph ~= "SETTLE" and (X.lieT or 0) + S.dt or 0      -- on its side for seconds, also when it moves: its engines drive it over the ground (seen in the game: a helicopter slid 100 m through the grass)
  if X.lieT > 4 then M.phase = "SETTLE"; H.refuse("ON ITS SIDE: ENGINES OFF"); M.setT = S.t - 3; ph = "SETTLE"; X.lieT = 0 end
  if ph == "TAKEOFF" and M.rw and not X.lift then H.rollOut(T)
  elseif ph == "TAXI" then H.taxi(T)
  elseif ph == "TAKEOFF" and not X.lift then H.runUp(T)
  elseif ph == "TAKEOFF" then
    local top = M.y0 + (K.tuned and not M.again and M.toH or C.tuneH)
    M.mode = "HOLD"; M.hy = top; H.guide(T); T.vy = max(climbTo(top), S.y < M.y0 + 1 and min(0.8, X.up * 2) or 0)
    if S.tilt > 28 + deg(X.gp0 or 0) and S.y < M.y0 + 1.2 then H.refuse("TIPS OVER: weight and lift are not in line. Check the centre of mass") end
    X.toT = S.y > (X.toY or -1e9) + 0.3 and S.t or (X.ship or #SLOW > 0 or (S.short or 0) < 0.02 * S.grav) and S.t or X.toT or S.t; X.toY = max(X.toY or -1e9, S.y)
    if S.t - X.toT > 20 then M.phase = "AIR"; H.goTo(S.x, S.z, { free = true, guess = M.y0 - X.gear }, nil, "HERE"); M.leg = "DESCEND"; M.weak = true; msg("TOO HEAVY TO CLIMB ANY HIGHER: LANDING HERE. Remove weight or add lift")
    elseif S.y > top - 0.5 and abs(S.vy) < 0.8 then if K.tuned and not M.again then M.phase = "AIR"; H.after() else      -- at rest first: it began while still sliding at 3 to 5 m/s, measured wrong or drifted away
        X.calm = (sqrt(S.vx ^ 2 + S.vz ^ 2) < 0.8 and S.tilt < 6) and (X.calm or 0) + S.dt or 0; X.calmT = X.calmT or S.t
        if X.calm > 0.6 or S.t - X.calmT > 12 or X.ship or S.V < 2 and S.tilt < 10 then X.calm, X.calmT = nil, nil; H.tuneStart() end end end
  elseif ph == "TUNE" then H.tuneTick(T)
    if M.phase == "TUNE" and (S.tilt > 25 or sqrt((S.x - M.hx) ^ 2 + (S.z - M.hz) ^ 2) > 15) then X.inj = nil; X.tn = nil; local v = K.vax ~= nil
      if (not v or S.V < 3.5 and S.tilt < 20) and not M.tuneTry and M.x0 then M.tuneTry = true; M.phase = "TAKEOFF"; M.hx, M.hz, M.hh = M.x0, M.z0, M.h0 or S.hdg; X.toT, X.toY = S.t, S.y; msg("DRIFTED AWAY: TEST MOVEMENTS ONCE MORE"); return end      -- back to where it took off and again
      M.phase = "AIR"; M.again = nil; H.after(); if v then H.nozzlesOff("DRIFTED AWAY IN THE TEST MOVEMENTS") else msg("TEST MOVEMENTS STOPPED: LANDING") end; H.holdHere()
      if M.tuneTry and M.x0 then M.route.on = nil; H.goTo(M.x0, M.z0, { free = true, guess = M.y0 - X.gear }, nil, "HERE"); M.leg = "CRUISE"; M.cy = S.y end end      -- it hovered low in the gusts for minutes until it hit the ground
  elseif ph == "AIR" then H.keyIn(); H.guide(T); if S.n % 20 == 7 then H.lowFuel() end; if M.apt and S.n % 40 == 13 then H.repick() end; if S.n % 5 == 2 then H.fading() end
  elseif ph == "EMERG" then      -- not enough left to hover: keep it as level as it goes and come down as slowly as it goes
    local h = M.y0 and S.y - M.y0 or 99; T.vy = -min(clamp(1.5 + max(h - 4, 0) * 0.12, 1.5, 4), 1.3 + sqrt(max(X.caps.TW - 1.05, 0) * S.grav * max(h - 3, 0)))      -- (not faster than what is left can stop: a coaxial helicopter on one rotor came down from 60 m at 4 m/s and could not brake)
    if abs(S.vy) < 0.25 and S.t - M.emT > 1.5 and X.ad[2] > 0 then X.tdN = (X.tdN or 0) + S.dt else X.tdN = 0 end
    X.vyA = (X.vyA or S.vy) + (S.vy - (X.vyA or S.vy)) * (1 - exp(-S.dt / 0.4)); if X.vyA < -0.8 then X.emS = true end; X.emN = X.emS and X.vyA > -0.3 and X.ad[2] > 0 and (X.emN or 0) + S.dt or 0      -- (bouncing on its legs it is not still for a moment, but on average it sinks no more)
    if X.tdN > 0.8 or X.emN > 0.6 then X.emN = 0; H.touchdown() end
  elseif ph == "SETTLE" then if H.settle(T) then return end end
  H.failWatch()
  if K.vax and not X.anyDead then H.runaway() end
  H.learn(ph)
  if X.inj then local a = X.inj[1]; local dd = X.d; local keep = dd[a]; dd[a] = keep - X.inj[2]; H.control(T); dd[a] = keep else H.control(T) end
  if S.n % 40 == 0 then H.saveState() end
end

-- ---------------------------------------------------------------- commands ---
-- Measured before 3.5.18, by the real clock: the test movements once more, but only with somebody on board (the remote and the tower are not kept waiting for it)
function H.old() return K.tuned and not K.ck or false end
function H.takeoff(h, nxt, rw)      -- rw: a runway to roll on
  if M.phase ~= "PARKED" then return "ALREADY FLYING" end
  local g = H.gate and H.gate(); if g then return g end      -- (hoverlink.lua: somebody lands or takes off right here)
  H.readMass(); M.refused = nil; M.done = nil; M.stay = nil; M.after = nil; M.weak = nil; X.fd, X.fadeOn = nil, nil; H.deadList = nil; X.anyDead = nil; X.flN = nil; X.wkOk = nil; X.wkT = 0; X.rolled = nil; X.rwV = nil; X.spin = nil; X.nose = nil; X.stuck = nil; X.stT = 0; for _, o in ipairs(A) do o.health = 1 end; X.noYaw = nil; X.lowDone = nil; X.abortT = nil; H.spare()
  H.plan(); local r = H.check(); local roll = rw and H.rolls(); if rw and not roll then return "IT CANNOT ROLL: THAT NEEDS WHEELS, ENOUGH WING AND ENGINES THAT PUSH" end
  if roll and not K.tuned and (r.ok or X.caps.TW < 1.15) then return "FIRST FLIGHT: STRAIGHT UP, SO IT CAN MEASURE" end
  if not r.ok and not (roll and (tostring(r.why):find("^TOO HEAVY") or tostring(r.why):find("^THE JETS NEED")) and X.caps.TW > 0.4) then local w = r.why; if H.rolls() and K.tuned and (tostring(w):find("^TOO HEAVY") or tostring(w):find("^THE JETS NEED")) then w = w .. ", or use a runway" end; if not H.bad and #A + #SLOW > 0 then w = H.ask("takeoff", "tko", w) end; if w then msg(w); M.refused = w; return w end end
  H.recap(true); X.noYaw = X.caps.yaw < 0.012 and "weak" or nil
  X.topY = nil; local hm = HM.id and HM.try(HM.before, h, nxt); if hm == "wait" then return elseif type(hm) == "string" then M.refused = hm; return hm end
  M.cap = nil; local l = not hm and H.lineY(); local ce = l and H.ceiling(); if ce and l > ce then local e = H.ask("height", "thin", fmt("AIR TOO THIN: it can hover up to Y %d, the terrain line asks for Y %d", ce, l)); if e then M.refused = e; return e end; M.cap = ce - 5 end
  M.x0, M.z0, M.y0, M.h0 = S.x, S.z, S.y, S.hdg; M.toH = max(h or 8, 4); M.again = H.old() and os.epoch("utc") / 1000 - (H.touchT or -99) < 30 or nil; M.next = nxt; M.phase = "TAKEOFF"; M.toT = S.t; X.lift = nil; X.ramp = 0; X.shortT = 0; X.qn = nil; X.qe = { 0, 0, 0, 0, 0, 0 }; X.gate = nil; X.tdN = 0; X.toT = nil; X.toY = nil; X.cT = 0
  X.gp, X.gr = rad(S.pitch), rad(S.roll); X.park = { X.gp, X.gr }; X.gp0 = max(abs(X.gp), abs(X.gr)); X.att0 = nil; M.hh = S.hdg; X.sh = S.hdg; M.mode = "HOLD"; S.short = 0
  M.rw = nil; M.rwStop = nil; M.rot = nil; if rw then M.rw = rw; M.vr = H.vRoll(0.9, X.jetTW); local u, e = H.rwAt(rw); local need = H.rwNeed(rw)
    local no = abs(angDiff(S.hdg, rw.hdg)) > 12 and "TURN THE NOSE ALONG THE RUNWAY FIRST" or (abs(e) > 8 or u < -10) and "NOT ON THE RUNWAY" or rw.len - u < need and H.ask("runway", "rto", fmt("RUNWAY TOO SHORT: IT NEEDS %d M, %d ARE LEFT", round(need), round(rw.len - u)))
    if no then M.phase = "PARKED"; M.rw = nil; M.next = nil; msg(no); return no end end
  if not H.pads.HOME then H.pads.HOME = { x = S.x, z = S.z, y = S.y - X.gear, hdg = S.hdg }; H.saveCfg() end
  msg(r.warn[1] or "TAKEOFF"); H.saveState()
end
local CMD = {}
H.CMD = CMD
local function air() if M.phase == "TUNE" then X.inj = nil; X.tn = nil; M.phase = "AIR"; H.holdHere(); M.next = nil; msg("TEST MOVEMENTS STOPPED") end; return M.phase == "AIR" end
local function orFirst(s, f)      -- on the ground: take off first, then do it
  if M.phase == "PARKED" then return H.takeoff(nil, s) end
  if M.phase == "TAKEOFF" or M.phase == "TUNE" then M.next = s; return "AFTER THE TAKEOFF" end
  if M.phase == "AIR" then return f() end
  return "NOT NOW"
end
function CMD.takeoff(w) return H.takeoff(tonumber(w[2])) end
function CMD.rwy(w)      -- rwy NAME save LENGTH (here, along the nose) | rwy CITY add LENGTH | rwy NAME takeoff [then] | rwy NAME land [27] | rwy NAME slope 8 | rwy NAME way both, 09 or 27
  local n = (w[2] or ""):upper(); local p = H.pads[n]
  if w[3] == "save" or w[3] == "add" then local l = tonumber(w[4]); if n == "" or not l or l < 30 or l > 5000 then return "RWY NAME SAVE LENGTH" end; if M.phase ~= "PARKED" then return "STAND AT ITS BEGINNING FIRST" end
    if w[3] == "add" then n = H.aptAdd(H.apt(n) or n, l) else H.pads[n] = { x = S.x, z = S.z, y = S.y - X.gear, hdg = S.hdg, len = l }; H.saveCfg() end; msg("RUNWAY " .. n .. " SAVED"); return end
  if w[3] == "slope" or w[3] == "way" then if not (p and p.len) then return "NO RUNWAY " .. n end
    if w[3] == "way" then local L = H.rwEnds(n, w[4] and w[4]:upper()); p.one = w[4] ~= "both" and L[1] and L[1].k or nil; H.saveCfg(); return end
    local g = tonumber(w[4]); local top = H.ov("glide") and 45 or H.rwGmax(); if g and (g < 2 or g > top) then return fmt("GLIDESLOPE 2 TO %d DEGREES", top) end; if g and g > H.rwGmax() then local e = H.ask("glide", "gs" .. n, fmt("GLIDESLOPE: SAFE IS UP TO %d DEGREES", H.rwGmax())); if e then return e end end; p.gs = g; H.saveCfg(); return end
  if w[3] == "takeoff" then local f = table.concat(w, " ", 4); f = f ~= "" and f or nil; local L, c = H.rwEnds(n); if c == 0 then return "NO RUNWAY " .. n end; local b, bc      -- the end it stands at, nose along it
    for _, q in ipairs(L) do local u, e = H.rwAt(q); local d = abs(angDiff(S.hdg, q.hdg)) + abs(e) + max(-u, u - q.len, 0); if not bc or d < bc then b, bc = q, d end end; return H.takeoff(nil, f, b) end
  if w[3] == "land" then if not air() then return "NOT FLYING" end; if not H.rolls() then return "IT CANNOT ROLL: THAT NEEDS WHEELS, ENOUGH WING AND ENGINES THAT PUSH" end
    local q, e = H.rwPick(n, w[4] and w[4]:upper()); if not q then return e end; M.rwN = nil; return H.landRw(q) end
  return "RWY NAME SAVE, TAKEOFF OR LAND" end
function CMD.taxi(w)      -- taxi NAME: to a pad, the free pad of an airport, or the beginning of a runway | taxi NAME takeoff [then] | taxi X Z
  local x, z = tonumber(w[2]), tonumber(w[3]); if x and z then return H.startTaxi({ x = x, z = z }) end; local n = (w[2] or ""):upper(); if n == "" then return "TAXI NAME" end
  if w[3] == "takeoff" then local f = table.concat(w, " ", 4); return H.toRoll(n, f ~= "" and f or nil) end
  local p = H.pads[n]; if p and p.len or not p and #H.aptL(n, false) == 0 then local q, u, ok = H.lineUp(n); if not q then return u end; if ok then return "IT STANDS READY ALREADY" end; local a = rad(q.hdg); return H.startTaxi({ x = q.x + u * sin(a), z = q.z - u * cos(a), y = q.y, hdg = q.hdg, rw = q }, nil, "RUNWAY " .. q.name) end
  local q, m = H.place(n); return H.startTaxi({ x = q.x, z = q.z, y = q.y, hdg = q.hdg }, nil, m) end
function CMD.stay(w)      -- at a stop of the route: stay go | stay off | stay 30 (seconds at each stop)
  local v = tonumber(w[2]); if v then C.wait = clamp(v, 5, 3600); H.saveCfg(); if M.stay then M.stay.t = S.t + C.wait end; return end
  if w[2] == "off" then if M.stay then M.stay = nil; msg("STAYS HERE") end elseif M.stay then M.stay.t = S.t else return "NO STOP" end end
function CMD.hover() if M.phase == "TAXI" then return H.CMD.abort() end; if air() then H.holdHere(); M.route.on = nil; msg("HOVER") end end
CMD.hold = CMD.hover; CMD.stop = CMD.hover
CMD["goto"] = function(w, s) local x, z = tonumber(w[2]), tonumber(w[3]); if not x or not z then return "GOTO X Z" end
  return orFirst(s, function() M.route.on = nil; H.goTo(x, z, nil, tonumber(w[4])); msg(fmt("GOING TO %d %d", x, z)) end) end
function CMD.land(w, s) local n = w[2] and w[2]:upper()
  if n then if not H.place(n) then return "NO PAD " .. n end; return orFirst(s, function() M.route.on = nil; H.landAt(n) end) end
  if not air() then return "NOT FLYING" end
  M.route.on = nil; local near, d = H.nearest(); if near and d < 6 then return H.landAt(near) end
  H.goTo(S.x + S.vx, S.z + S.vz, { free = true, guess = M.y0 and M.y0 - X.gear }, nil, "HERE"); M.leg = "CRUISE"; M.cy = S.y; msg("LANDING HERE") end
function CMD.landat(w, s) local x, z, y = tonumber(w[2]), tonumber(w[3]), tonumber(w[4]); if not x or not z then return "LANDAT X Z" end      -- landat x z [ground height, about] [name]: any place, it feels for the ground there
  return orFirst(s, function() M.route.on = nil; H.goTo(x, z, { guess = y or C.terr, unknown = not y or nil, said = HM.id and y and true or nil }, nil, w[5]);      -- (no height: at least down to the highest mountain it need not feel its way)
    if y then M.cy = max(M.cy, y + X.gear + 25) end; msg("LANDING AT " .. (w[5] or fmt("%d %d", x, z))) end) end
function CMD.home(w, s) return CMD.land({ "land", "HOME" }, "land HOME") end
function CMD.abort() X.gate = nil; if M.phase == "TAXI" then return H.taxiEnd("TAXI STOPPED") end; if M.phase == "PARKED" and (M.stay or M.after) then M.stay, M.after = nil, nil; msg("STAYS HERE"); return end
  if M.phase == "TAKEOFF" and not X.lift then M.phase = "SETTLE"; M.setT = S.t; X.fz0 = min(X.got[6], S.grav); msg("TAKEOFF ABORTED"); return end
  if air() and M.mode == "RWY" and M.rw and X.caps.TW < 1.08 then if M.leg ~= "OUT" then M.hy = S.y; return H.landRw(M.rw, true) end; return "IT CANNOT HOVER: IT CLIMBS OUT FIRST" end      -- (too heavy to stop in the air)
  if air() then local up = M.leg == "DESCEND" and M.mode == "GOTO" and max(S.y + 10, min(M.cy or S.y, S.y + 25)) or S.y; H.holdHere(up); M.route.on = nil; msg("GO AROUND") end end
CMD.goaround = CMD.abort
function CMD.circle(w) if not air() then return "NOT FLYING" end; M.route.on = nil; M.mode = "CIRCLE"; M.tx, M.tz = tonumber(w[4]) or S.x, tonumber(w[5]) or S.z; M.R = clamp(tonumber(w[2]) or 30, 8, 500); M.cv = tonumber(w[3]) or 6; M.hy = max(S.y, H.lineY() or S.y)
  HM.rg = nil; local e = HM.id and HM.try(HM.ring); if e then return e end; msg("CIRCLE") end
function CMD.hdg(w) local h = tonumber(w[2]); if not h then return "HDG 0-359" end; if not air() then return "NOT FLYING" end; if X.noYaw then return "IT CANNOT TURN" end
  if M.mode == "VEL" then M.vh = h % 360 else if M.mode ~= "HOLD" then H.holdHere() end; M.hh = h % 360 end end
function CMD.spd(w) local v = tonumber(w[2]); if not v then M.vsel = nil; return end; M.vsel = clamp(v, 0, max(X.lim.speed, X.vc or 0))
  if air() and w[3] == "go" and M.mode ~= "VEL" then M.vh = tonumber(w[4]) or M.hh or S.hdg; M.hy = S.y; M.mode = "VEL"; M.route.on = nil end end
function CMD.alt(w) local y = tonumber(w[2]); if not y then C.cruise = nil; H.saveCfg(); return end
  if H.ov("height") and not w[3] and air() and M.mode ~= "GOTO" then local q = HM.id and HM.try(HM.stay, y); local l0 = not q and H.lineY()
    if q and q > y or l0 and y < l0 or not H.ground() and M.y0 and y < M.y0 + 4 or H.low(y, 4) > y then local e = H.ask("height", "alt", "LOWER THAN IS SAFE HERE"); if e then return e end; w[3] = "force"; w.low = 1 end end
  local l = H.lineY(); if HM.id then if M.phase == "PARKED" then if HM.map then l = nil end elseif M.phase == "AIR" and M.mode == "GOTO" then l = HM.try(HM.floor) elseif M.phase == "AIR" and w[3] ~= "force" then local q = HM.try(HM.stay, y); if q then l = nil; if q > y then y = q; msg(HM.map and "KEPT CLEAR OF THE GROUND ON THE MAP" or "KEPT ABOVE THE NO-FLY ZONE") end end end end
  if l and y < l and w[3] ~= "force" then y = l; msg(HM.id and HM.try(HM.trip) and "KEPT ABOVE THE HILLS ON THE WAY" or "KEPT ABOVE THE TERRAIN LINE") end
  if air() and not H.ground() and M.y0 and y < M.y0 + 4 and w[3] ~= "force" then return "THAT IS AS LOW AS THE START: ONLY WITH FORCE" end
  local lo = M.phase == "PARKED" and not l and max(y, S.y + 4) or H.low(y, w.low or 4); if (M.phase == "PARKED" or air()) and lo > y then y = lo; msg("KEPT CLEAR OF THE GROUND") end
  if air() and M.mode ~= "GOTO" then M.hy = y else C.cruise = y; H.saveCfg(); if air() then M.cy = y; if w[3] == "force" and HM.id and HM.try(HM.trip) then HM.p.force = true end end end end
function CMD.man(w)      -- man on | man off | man u r v (climb, turn right, faster: -1..1)
  if w[2] == "off" then M.manG = nil; H.manOff(); return end
  if (w[2] == "spd" or w[2] == "turn" or w[2] == "up") and tonumber(w[3]) and M.mode == "MAN" then local s, n = M.man, tonumber(w[3])      -- by taps: a bit faster, a few degrees round, a few metres up
    if w[2] == "spd" then if X.ship and n < 0 and s.sp > 0 then s.sp = min(s.sp, max(S.gs, 1.2)) end; s.sp = s.sp + n; if n > 0 and s.sp < 1.5 or n < 0 and s.sp < 1.5 and s.sp > -1 then s.sp = n > 0 and 2 or 0 end elseif w[2] == "turn" then s.hd = (s.hd + n) % 360 else M.hy = H.low((M.hy or S.y) + n, 2.5) end; return end
  if w[2] == "on" then if X.anyDead or X.weak then return "NOT WITH A FAILED ENGINE" end
    M.manG = true; if air() then H.manOn() elseif M.phase == "PARKED" then msg("MANUAL ON: HOLD S TO TAKE OFF") end; return end
  local u, r, v = tonumber(w[2]), tonumber(w[3]), tonumber(w[4]); if not u then return "MAN ON OR OFF" end
  if M.phase == "PARKED" and M.manG and u > 0 then if not K.tuned then return "FIRST FLIGHT: TAP TAKE OFF" end; return H.takeoff(5, "man on") end
  if M.mode ~= "MAN" then return "MANUAL IS OFF" end; local s = M.man; s.u, s.r, s.v = clamp(u, -1, 1), clamp(r or 0, -1, 1), clamp(v or 0, -1, 1) end
function CMD.stick(w) if w[2] == "on" then if air() then M.route.on = nil; H.holdHere(); M.mode = "STICK"; X.yawT = nil; M.stick = { f = 0, r = 0, u = 0, y = 0 }; msg("STICK") else return "NOT FLYING" end; return end
  if w[2] == "off" then if M.mode == "STICK" then H.holdHere() end; return end
  if M.mode ~= "STICK" then return "STICK IS OFF" end
  local s = M.stick; s.f, s.r, s.u, s.y = clamp(tonumber(w[2]) or 0, -1, 1), clamp(tonumber(w[3]) or 0, -1, 1), clamp(tonumber(w[4]) or 0, -1, 1), clamp(tonumber(w[5]) or 0, -1, 1) end
function CMD.pad(w) local n = (w[3] or ""):upper(); if n == "" then return "PAD NAME" end
  if w[2] == "save" then H.pads[n] = { x = tonumber(w[4]) or S.x, z = tonumber(w[5]) or S.z, y = tonumber(w[6]) or (not w[4] and M.phase == "PARKED" and S.y - X.gear) or nil, hdg = not w[4] and S.hdg or nil }; msg("PAD " .. n .. " SAVED")
  elseif w[2] == "add" then n = H.aptAdd(H.apt(n) or n); msg("PAD " .. n .. " SAVED")
  elseif w[2] == "all" then for _, m in ipairs(H.aptL(n)) do H.pads[m] = nil end; msg("AIRPORT " .. n .. " REMOVED")
  elseif w[2] == "del" then local a = H.apt(n); local rw = H.pads[n] and H.pads[n].len; H.pads[n] = nil; if a and rw then H.rwNames(a) end; msg("PAD " .. n .. " REMOVED") end; H.saveCfg() end
function CMD.wp(w) if w[2] == "clear" then M.route = {}; M.idx = 1 elseif w[2] == "add" then local x, z = tonumber(w[3]), tonumber(w[4]); if not x or not z then return "WP ADD X Z" end; M.route[#M.route + 1] = { x = x, z = z, y = tonumber(w[5]) }
  elseif w[2] == "land" then local n = (w[3] or ""):upper(); local p = H.place(n); if not p then return "NO PAD" end; M.route[#M.route + 1] = { x = p.x, z = p.z, name = n, land = { y = p.y, hdg = p.hdg } }
  elseif w[2] == "roll" then local n = (w[3] or ""):upper(); local q = H.rwEnds(n)[1]; if not q then return "NO RUNWAY" end; M.route[#M.route + 1] = { x = q.x, z = q.z, name = n, roll = true } end end
function CMD.route(w, s) if #M.route == 0 then return "NO WAYPOINTS" end; local i = clamp(tonumber(w[2]) or 1, 1, #M.route); return orFirst(s, function() local e = H.leg(i); if e then return e end; msg("ROUTE") end) end
function CMD.terr(w) if w[2] == "off" then C.terr = nil else local y = tonumber(w[2]); if not y then return "TERR Y" end; C.terr = y end; if tonumber(w[3]) then C.terrMargin = tonumber(w[3]) end; H.saveCfg(); if air() and M.mode == "GOTO" then M.cy = H.cruiseY() end end
function CMD.map(w)      -- map off: forget the terrain map
  if w[2] ~= "off" then return "MAP OFF" end; if M.phase ~= "PARKED" then return "ONLY ON THE GROUND" end; HM.off(); HM.sync(); HM.bad = nil; if fs.exists("/heights.dat") then fs.delete("/heights.dat") end; msg("TERRAIN MAP FORGOTTEN") end
function CMD.zone(w) local t, ok = HM.zCmd(w); if not ok then return t end; msg(t) end
function CMD.tune() if M.phase == "PARKED" then K.tuned = nil; msg("TEST MOVEMENTS AT THE NEXT TAKEOFF") elseif air() and M.mode == "HOLD" then H.tuneStart() else return "HOVER FIRST" end end
function CMD.check() if M.phase == "PARKED" then H.plan() end; local r = H.check(); msg(r.why or r.warn[1] or "READY FOR TAKEOFF"); return r.why end
-- Override as on a plane: one switch, and topics that are FREE or SAFE. On and FREE: what it refuses becomes a warning, the same order again does it, and values may leave the safe range
H.OV = { { "takeoff", "TAKEOFF REFUSED" }, { "runway", "RUNWAY REFUSED" }, { "speed", "SPEED" }, { "climb", "CLIMB, SINK" }, { "tilt", "TILT" }, { "height", "HEIGHT" }, { "glide", "GLIDESLOPE" } }
H.SAFE = { speed = { 1, 60 }, climb = { 0.5, 15 }, sink = { 0.5, 8 }, tilt = { 5, 35 } }
H.LIM = { speed = { 1, 200 }, climb = { 0.5, 40 }, sink = { 0.5, 20 }, tilt = { 5, 60 } }
function H.ovOf(k) return k == "sink" and "climb" or k end
function H.ov(k) return C.ov and C.ov.on and not (C.ov.safe and C.ov.safe[k]) or false end
function H.ask(k, key, s)      -- may it do what it normally refuses? -> nil: yes, or what to say. By hand: said once, the same again within 20 s goes
  if not H.ov(k) or H.far and H.far() then return s end      -- (never by radio)
  if not X.hand then msg("OVERRIDE: " .. s); return end
  local q, t = X.askQ, os.epoch("utc") / 1000; if q and q.k == key and t - q.t < q.d then q.t, q.d = t, 30; return end
  X.askQ = { k = key, t = t, d = 20 }; return s .. ". AGAIN = GO" end
function H.auto(s) local h = X.hand; X.hand = nil; X.auto = true; local ok, e = pcall(H.cmd, s); X.auto = nil; X.hand = h; if not ok then error(e, 0) end; return e end      -- an order that was given before and goes on by itself: nobody is asked again
function H.ovTidy()      -- what is not free goes back into the safe range
  for n, r in pairs(H.SAFE) do local v = C.lim[n]; if v and not H.ov(H.ovOf(n)) and (v < r[1] or v > r[2]) then H.setLim(n, clamp(v, r[1], r[2])) end end
  if not H.ov("glide") then local g = H.rwGmax(); for _, p in pairs(H.pads) do if p.gs and p.gs > g then p.gs = g end end end end
function CMD.override(w)      -- override on | off | all | none | TOPIC on, off
  local k, v = tostring(w[2] or ""):lower(), w[3]; local o = { on = C.ov and C.ov.on, safe = {} }; for n in pairs(C.ov and C.ov.safe or {}) do o.safe[n] = true end; local ok, L = nil, {}
  for i, q in ipairs(H.OV) do L[i] = q[1]:upper(); ok = ok or q[1] == k end
  if k == "on" or k == "off" then o.on = k == "on" or nil elseif k == "all" or k == "none" then for _, q in ipairs(H.OV) do o.safe[q[1]] = k == "none" or nil end
  elseif ok and (v == "on" or v == "off") then o.safe[k] = v == "off" or nil else return "OVERRIDE ON, OFF, ALL, NONE OR A TOPIC WITH ON, OFF: " .. table.concat(L, ", ") end
  if not next(o.safe) then o.safe = nil end; C.ov = (o.on or o.safe) and o or nil; X.askQ = nil; H.ovTidy(); H.saveCfg()
  msg(ok and k:upper() .. (o.safe and o.safe[k] and ": STAYS SAFE" or o.on and ": FREE, YOU ARE RESPONSIBLE" or ": FREE WHEN OVERRIDE IS ON") or o.on and "OVERRIDE ON: YOU ARE RESPONSIBLE" or "OVERRIDE OFF") end
function H.setLim(k, v) C.lim[k] = v; local L = X.lim; if k == "tilt" then L.tilt = rad(v) elseif k == "yawRate" then L.yaw = rad(v) else L[k] = v end; H.recap() end
function CMD.limit(w) local v, k = tonumber(w[3]), w[2]; if not k or not v then return end; local q = H.SAFE[k]
  if q and (v < q[1] or v > q[2]) then local e = H.ask(H.ovOf(k), "lim" .. k, fmt("%s: SAFE IS %g TO %g", k:upper(), q[1], q[2])); if e then return e end; v = clamp(v, H.LIM[k][1], H.LIM[k][2]) end
  H.setLim(k, v); H.saveCfg() end
function CMD.engcheck(w)
  if w[2] == "off" then C.noEng = true; H.saveCfg(); H.engForget(); msg("ENGINE CHECK OFF: A STOPPED ENGINE IS NOT NOTICED")
  elseif w[2] == "on" then if C.noEng then C.noEng = nil; X.dslow, X.fc = nil, nil; X.fwT = S.t + 1.5 end; H.saveCfg(); msg("ENGINE CHECK ON")
  else return "ENGINE CHECK: " .. (C.noEng and "OFF" or "ON") end end
function CMD.times(w) if w[2] == "real" or w[2] == "game" then C.gt = w[2] == "game" or nil; H.saveCfg() end; msg("TIMES ARE " .. (C.gt and "GAME" or "REAL") .. " TIME") end
function CMD.forget() if M.phase ~= "PARKED" then return "ONLY ON THE GROUND" end; K.kF, K.tauK, K.tauT, K.tuned, K.sg, K.vax, K.delay = 1, 1, nil, nil, nil, nil, nil; C.delay = 0.1; for _, o in ipairs(A) do o.sg = 1; o.unsure = o.src.unsure; o.vunsure = o.src.vector and o.src.vector.unsure end; for i = 1, 3 do K.eta[i] = 1; K.d0[i] = 0 end; H.save("/hover_tune.txt", K); H.recap(true); msg("LEARNED VALUES FORGOTTEN") end
function H.cmd(s)
  local w = {}; for x in tostring(s):gmatch("%S+") do w[#w + 1] = x end
  if HM.pend and w[1] ~= "check" then HM.pend, HM.job, HM.co = nil, nil, nil end
  local f = w[1] and CMD[w[1]:lower()]; if not f then return "UNKNOWN: " .. tostring(w[1]) end
  local h = X.hand; X.hand = not X.auto or nil; local ok, e = pcall(f, w, s); X.hand = h; if not ok then error(e, 0) end; if type(e) == "string" and e ~= M.msg then msg(e) end
  if M.phase ~= "PARKED" then H.saveState() end
  return e
end

-- ---------------------------------------------------------------- start, also in the middle of a flight ---
function H.resume(r)      -- the computer came back while flying: go on with what was being done
  for _, k in ipairs({ "tx", "tz", "land", "ty", "tname", "leg", "cx", "cz", "cy", "hx", "hz", "hy", "hh", "y0", "x0", "z0", "idx", "vh", "vsel", "R", "cv", "next", "em", "cap", "round", "legD" }) do M[k] = r[k] end
  M.mode = r.mode or "HOLD"; M.route = r.route or {}; M.route.on = r.on; M.idx = M.idx or 1; K.kF = r.kF or K.kF; X.gy0 = r.gy
  if C.noEng then r.dead = nil end
  M.phase = r.phase == "EMERG" and not C.noEng and "EMERG" or "AIR"; M.emT = S.t; X.lift = true
  for i = 1, 3 do X.d[i] = r.d and tonumber(r.d[i]) or 0; X.wh[i] = X.om and X.om[i] or 0; X.wf[i] = X.wh[i] end
  for _, id in ipairs(r.dead or {}) do for _, o in ipairs(A) do if tostring(o.id) == id then o.health = 0; H.deadList = r.dead end end end
  H.recap(true); if X.caps.yaw < 0.012 then X.noYaw = "weak" end
  -- the engines run on as they were set (or at hover power if nobody can say)
  local u = X.caps.u or {}; local h = { t = S.t - 1, u = {}, s = {}, w = {}, sh = {} }
  for k, o in ipairs(A) do local v = u[o.id] or 0
    if o.was then v = o.mn < 0 and not o.neg and o.mn + (1 - o.mn) * o.was or o.was; v = v < 0 and -curveF(o.curve, -v) or curveF(o.curve, v) end
    o.f = v; o.cmd = v; o.lvl = v == 0 and 0 or max(round(abs(v) * max(o.steps, 1)), 1) * (v < 0 and -1 or 1); h.u[k] = v; h.s[k] = {}; for j, t in ipairs(o.tl) do h.s[k][j] = t.s end end
  for k, o in ipairs(SLOW) do o.f = X.caps.slow or 0.5; o.cmd = o.was or o.f; h.w[k] = o.cmd end; for k, s in ipairs(SH) do s.f = 0.8; h.sh[k] = 0.8 end
  X.hist = { h }; X.vh = { S.vx, S.vy, S.vz }; X.vf = { S.vx, S.vy, S.vz }; X.fwT = S.t + 4; X.gp, X.gr = 0, 0
  if r.phase == "TAKEOFF" or r.phase == "TUNE" or M.mode == "STICK" or M.mode == "MAN" or M.mode == "HOLD" and not M.hx then local nx = M.next; H.holdHere(max(S.y, (M.y0 or S.y - 5) + 5)); if nx then H.auto(nx) end end
  if M.mode == "RWY" then if r.rw and M.leg ~= "OUT" and M.leg ~= "ROLL" and S.y > (r.rw.y or 0) + X.gear + 12 then H.landRw(r.rw, true) else H.holdHere(max(S.y, (M.y0 or S.y - 5) + 5)) end end
  msg("COMPUTER RESTARTED: FLYING ON")
end
function H.craftSig(c)      -- a rebuilt aircraft must not fly with what the old one learned
  local t = { fmt("%.0f", c.mass or 0) }
  local function add(l) for _, a in ipairs(l or {}) do local q = vec(a.pos or {}); t[#t + 1] = fmt("%s:%.1f:%.1f:%.1f:%.0f", tostring(a.id), q[1] or 0, q[2] or 0, q[3] or 0, a.max or a.force or 0) end end
  add(c.act); if c.lift then add(c.lift.burn); add(c.lift.parts) end
  local n = 7; for ch in table.concat(t, "|"):gmatch(".") do n = (n * 31 + ch:byte()) % 2147483647 end; return n
end
function H.boot()
  C.lim = {}
  local cf = H.load("/hover_cfg.txt", {}); for _, k in ipairs({ "terr", "terrMargin", "gt", "lim", "cruise", "noEng", "log", "tank", "mon", "ov", "wait" }) do if cf[k] ~= nil then C[k] = cf[k] end end; H.pads = cf.pads or {}
  H.PR = peripheral.find and peripheral.find("peripheral_router"); H.RR = peripheral.find and peripheral.find("redstone_router")
  local c = H.load("/craft.txt"); if not c then error("no /craft.txt: run the setup first", 0) end
  if c.format and c.format > 1 then error("/craft.txt is newer than this program", 0) end
  H.setup(c)
  local kt, sig = H.load("/hover_tune.txt", {}), H.craftSig(c)
  if kt.sig == sig then for k, v in pairs(kt) do K[k] = v end elseif kt.tuned then X.rebuilt = true end
  K.sig = sig
  for _, o in ipairs(A) do local g = K.sg and K.sg[tostring(o.id)]; if g then o.sg = g; o.unsure = nil end end
  C.delay = K.delay or C.delay
  if K.vax and K.vax[2] then H.setVax(true) end
  if K.mass and abs(K.mass - (c.mass or K.mass)) > 0.35 * K.mass then K.tuned = nil end
  for _, k in ipairs({ "ch", "hist", "pending", "T", "am", "am2", "pa", "wn", "want", "got", "w", "wp", "vp", "qe", "wh", "d", "ad", "vh", "wf", "df", "vf", "af", "gy" }) do X[k] = {} end
  for a = 1, 6 do for _, k in ipairs({ "pa", "am", "am2", "got", "qe" }) do X[k][a] = 0 end end
  for a = 1, 3 do for _, k in ipairs({ "vp", "wp", "wh", "d", "ad", "vh", "wf", "df", "vf", "af", "gy" }) do X[k][a] = 0 end end
  X.Q = newQ(); X.side = { 0, 0 }
  pcall(function() local g = aerodynamics.getGravity(); if type(g) == "table" then g = abs(g.y or 11) end; if tonumber(g) and g ~= 0 then S.grav = abs(g) end end)
  local fns = {}; H.reads(fns); fns[#fns + 1] = H.readMass
  local function was(o) if o.out and o.out.get then fns[#fns + 1] = function() local ok, v = pcall(o.out.get); if ok then o.was = tonumber(v) end end end end
  for _, o in ipairs(A) do was(o) end; for _, o in ipairs(SLOW) do was(o) end
  parallel.waitForAll(unpk(fns))
  pcall(function() local P = raw.pose.position; S.press = max(aerodynamics.getAirPressure(P.x, P.y, P.z) or 1, 0.02) end)
  pcall(function()      -- the server's own air curve, for the ceiling
    local pts = aerodynamics.getRaw().pressureFunction.getPoints(); table.sort(pts, function(a, b) return a.altitude < b.altitude end)
    X.airP = function(y) for i = #pts, 1, -1 do local a = pts[i]; if y >= a.altitude then local b = pts[i + 1]; if not b then return a.value end; return a.value + (b.value - a.value) * (y - a.altitude) / (b.altitude - a.altitude) end end return pts[1].value end end)
  if not H.update() then error("no position from CC:Sable: is the computer on the aircraft?", 0) end
  X.caps = H.caps(S.press); X.capP = S.press; X.nc = H.columns({ p = S.press, vf = 0, vb = { 0, 0, 0 }, ub = { 0, 0, 1 } }, X.ch); H.recap()
  local r = H.load("/hover_state.txt")
  local on = X.stat[1] and true or false; for _, l in ipairs({ A, SLOW }) do for _, o in ipairs(l) do if not o.was or abs(o.was) > 0.02 then on = true end end end      -- does an engine still run (or gas carry it)?
  local flying = r and r.phase and r.phase ~= "PARKED" and r.phase ~= "SETTLE" and r.phase ~= "TAXI" and (S.V > 0.6 or not r.gy or S.y > r.gy + 0.8 or on and (S.y < r.gy - 0.8 or r.x0 and r.z0 and (S.x - r.x0) ^ 2 + (S.z - r.z0) ^ 2 > 25))      -- (hovering quite still at the height of the hill it had taken off from, with the valley below, it took itself for parked and fell)
  if flying or S.V > 3 and not (r and r.phase == "TAXI" and S.V < 9) then H.resume(r or {}) else M.phase = "PARKED"; msg(X.rebuilt and "AIRCRAFT CHANGED: TEST MOVEMENTS AT THE NEXT TAKEOFF" or "Protopilot hover " .. VERSION .. " ready") end
  M.booted = true; HM.try(HM.boot)
end
function H.frame0() for _ = 1, 2 do H.update() end end      -- (pp_vert.lua: it has been standing by, its last look is old)
function H.wake() X.hist = X.hist or {}; X.ramp = 0; X.fd, X.fadeOn = nil, nil; H.deadList = nil; X.anyDead = nil; X.crip, X.weak, X.abortT = nil, nil, nil end
function H.tick()      -- one round: read everything, hand over the last commands, think
  local fns = {}; H.reads(fns)
  local p = X.pending; X.pending = {}; for i = 1, #p do fns[#fns + 1] = p[i] end
  parallel.waitForAll(unpk(fns))
  local ok, e = pcall(H.frame); if not ok then H.errs = (H.errs or 0) + 1; H.lastErr = e; msg("CTRL ERR " .. tostring(e)) end
  if HM.co or HM.id then HM.try(HM.tick) end
end
function H.controlLoop() if not M.booted then H.boot() end; while true do H.tick() end end
-- Tanks that fill up in flight (a pump, a hose, a tank nobody named): a level that dips and comes back, or stays, is no fuel that runs out. hi = the level it came down from, fall = the deepest dip
-- that was filled up again. f.ok: nothing speaks for a shortage now (FR.fuelFed in fms.lua does the same)
function H.fed(f, sum, t)
  local r = sum - f.lo; if sum < f.lo then f.tF = t end      -- (tF: when it last went down)
  if r > max(0.002 * f.hi, 0) then f.fed = true end
  if sum >= f.hi - 0.1 * (f.hi - f.lo) then if f.fed then f.fall = max(f.fall or 0, f.hi - f.lo) end; if sum >= f.hi or r > 0 then f.hi, f.lo = sum, sum end else f.lo = min(f.lo, sum) end
  f.ok = t - f.tF > 120 or f.fed and (sum - f.lo > 0.002 * f.hi or f.hi - sum <= min(1.5 * max(f.fall or 0, 0.1 * f.hi), 0.6 * f.hi)) or not f.fed and sum > 0.5 * f.hi and t - f.t0 < 120      -- (the last: a first climb with small tanks on a pump)
  if t - f.tF > 120 then f.burn = nil end
end
function H.fuelIn(sum, cap)      -- a new reading: what all tanks hold, what fits in
  local t = S.t; local f = S.fuel or {}; S.fuel = f; f.amount = sum; f.frac = cap > 0 and sum / cap or nil
  if M.phase == "PARKED" or not f.hi then f.hi, f.lo, f.t0, f.tF, f.last, f.lt = sum, sum, t, t, sum, t; f.fall, f.fed, f.burn, f.endur, f.ok = nil, nil, nil, nil, nil; return end
  if t - f.lt > 20 then local b = (f.last - sum) / (t - f.lt); if b > 0 then f.burn = f.burn and f.burn * 0.6 + b * 0.4 or b end; f.last, f.lt = sum, t end
  H.fed(f, sum, t); f.endur = not f.ok and f.burn and f.burn > 0 and sum / f.burn or nil
end
-- Other programs may tell how much fuel there is; whoever is told nothing assumes that there is enough (the same as FR.fuelTell and what follows it in fms.lua: a report = { amount, capacity, burn, minutes })
H.FCH = 7710; local function now() return os.epoch("utc") / 1000 end
function H.fuelTell(r)      -- -> true, or false and what is wrong with it
  if r == nil or r == false then H.ft = nil; return true end
  if type(r) ~= "table" then return false, "NOT A TABLE" end
  local v = {}; for _, k in ipairs({ "amount", "capacity", "burn", "minutes" }) do local x = r[k]
    if x ~= nil and not (k == "minutes" and x == math.huge and r.amount) then if type(x) ~= "number" or x ~= x or x < 0 or x == math.huge then return false, k:upper() .. " IS NO NUMBER" end; v[k] = x end end
  if not v.amount and not v.minutes then return false, "NO AMOUNT, NO MINUTES" end
  H.ft = { t = now(), k = v.amount and "a" or "s", a = v.minutes == 0 and 0 or v.amount or v.minutes * 60, cap = v.amount and v.capacity or 0, end_ = v.minutes and v.minutes * 60, b = v.burn and v.burn > 0 and v.burn or nil }; return true
end
function H.fuelGet(r, who) local ok, e = H.fuelTell(r); if not ok and H.fuelE ~= e then H.fuelE = e; msg("FUEL REPORT NOT UNDERSTOOD: " .. e) elseif ok then H.fuelE = nil; H.fuelW = r and who or nil end end
function H.fuelTold() local q = H.ft; if q and (now() - q.t > 30 or now() < q.t - 5) then H.ft = nil; q = nil end; return q end
function H.fuelKey() local q = H.fuelTold(); return q and q.k or C.tank and "own" or nil end
function H.fuelStep()      -- the report that counts now, put into S.fuel; -> true when the own reading is wanted
  local q, k = H.fuelTold(), H.fuelKey()
  if k ~= H.fuelK then if H.fuelK and H.fuelK ~= "own" and not k and M.phase ~= "PARKED" then msg("THE FUEL PROGRAM IS SILENT: ASSUMING ENOUGH") end; H.fuelK = k; S.fuel = nil end
  if not q then return k == "own" end
  H.fuelIn(q.a, q.cap); local f = S.fuel
  if q.end_ then f.endur = q.end_ elseif q.b then f.told = f.told and f.told + (q.b - f.told) * 0.05 or q.b; f.endur = q.a / f.told end      -- (every 2 s: smoothed over 40 s)
end
function CMD.fuel(w)      -- fuel | fuel own on | off
  if w[2] == "own" and (w[3] == "on" or w[3] == "off") then C.tank = w[3] == "on" or nil; H.saveCfg(); msg(C.tank and "IT READS THE TANKS ITSELF" or "TANKS ARE NOT READ: IT ASSUMES THERE IS ENOUGH"); return end
  local f = H.fuelKey() and S.fuel; if not f then return "NO FUEL REPORT: ASSUMING ENOUGH" end
  return "FUEL: " .. (f.frac and floor(f.frac * 100 + 0.5) .. "%" or floor((f.amount or 0) + 0.5)) .. (f.endur and f.endur < 6e5 and fmt(", %d MIN", floor(H.rt(f.endur) / 60)) or "")
end
function H.fuelPrg()      -- /pp_fuel.lua: gives back a function that is asked every 2 s, or is a program with a loop of its own
  local n = 0
  while true do
    if n < 5 and fs.exists("/pp_fuel.lua") then
      local env = setmetatable({ print = function() end, write = function() end }, { __index = _G })
      local ok, m = pcall(function() local f = assert(loadfile("/pp_fuel.lua", nil, env)); return f() end)
      if ok and type(m) == "table" then m = m.fuel end
      while ok and type(m) == "function" do local o2, r = pcall(m); if not o2 then ok, m = false, r; break end; H.fuelGet(r, "FILE"); n = 0; sleep(2) end
      if not ok then if tostring(m):find("Terminated", 1, true) then error(m, 0) end
        n = n + 1; if n == 1 or n == 5 then msg(n == 5 and "FUEL PROGRAM SWITCHED OFF: IT FAILED" or "FUEL PROGRAM FAILED: " .. tostring(m):gsub("^.-:(%d+): ", "LINE %1: "):sub(1, 60)) end
      else n = 5 end
    end
    sleep(10)
  end
end
function H.fuelEv() while true do local _, r = os.pullEvent("pp_fuel"); H.fuelGet(r, "EVENT") end end
function H.fuelNet()      -- another computer, by wire only: by radio anybody could say that the tanks are empty
  while true do local _, side, ch, _, m = os.pullEvent("modem_message")
    if ch == H.FCH and type(m) == "table" and m.pp_fuel ~= nil and (m.to == nil or m.to == os.getComputerID()) then local ok, w = pcall(peripheral.call, side, "isWireless"); if ok and w == false then H.fuelGet(m.pp_fuel, "WIRE") end end end
end
function H.fuelOpen()
  while true do for _, s in ipairs({ "top", "bottom", "left", "right", "front", "back" }) do if peripheral.getType(s) == "modem" then
    pcall(function() if peripheral.call(s, "isWireless") == false and not peripheral.call(s, "isOpen", H.FCH) then peripheral.call(s, "open", H.FCH) end end) end end; sleep(20) end
end
function H.fuelLoop()      -- craft.fuel = { src = { { per, call, arg, cap } } }: contents over time gives the endurance
  while not M.booted do sleep(0.5) end
  local src = {}; for _, s in ipairs(craft.fuel and craft.fuel.src or {}) do local w = type(s.per) == "table" and H.PR and H.PR.wrap(s.per[1], s.per[2], s.per[3]) or type(s.per) == "string" and peripheral.wrap(s.per); if w and w[s.call] then src[#src + 1] = { w = w, s = s } end end
  while true do
    if H.fuelStep() and #src > 0 then
      local sum, cap = 0, 0
      for _, q in ipairs(src) do local ok, v = pcall(q.w[q.s.call], q.s.arg); if ok and type(v) == "table" then local t = 0; for _, e in pairs(v) do t = t + (type(e) == "table" and (e.amount or e.count) or 0) end; v = t end; if ok and tonumber(v) then sum = sum + v; cap = cap + (q.s.cap or 0) end end
      H.fuelIn(sum, cap)
    end
    sleep(2)
  end
end
-- /hover_log.txt: one line per message, and between them where it is (no message): time of day, seconds since the start, phase, place, message; the lines before it go to /hover_log.old
local LOG, OLD = "/hover_log.txt", "/hover_log.old"
local FREE = 40000      -- bytes that stay free for the settings (H.save writes the new file before the old one goes) and for other programs
function H.logRoom()      -- -> how large each of the two log files may get, how much is free
  local function size(p) return fs.exists(p) and fs.getSize(p) or 0 end
  local ok, fr = pcall(function() return tonumber(fs.getFreeSpace("/")) end); if not ok or not fr then return 48000, 1e9 end      -- ("unlimited", or an old version that cannot tell)
  return min(48000, floor((fr + size(LOG) + size(OLD) - FREE) / 2)), fr
end
function H.logSize() local n = 0; for _, p in ipairs({ LOG, OLD }) do pcall(function() if fs.exists(p) then n = n + fs.getSize(p) end end) end; return n end
function H.logClear() for _, p in ipairs({ LOG, OLD }) do pcall(function() if fs.exists(p) then fs.delete(p) end end) end end
function CMD.flightlog(w)      -- flightlog on | off | delete: nothing is recorded unless the pilot switches it on
  if w[2] == "delete" then H.logClear(); H.track = nil; if H.logSize() > 0 then return "COULD NOT DELETE THEM" end; msg("RECORDED FLIGHTS DELETED"); H.newMsgs = 0; return end
  if w[2] == "on" or w[2] == "off" then C.log = w[2] == "on" or nil; H.track = nil; H.saveCfg(); msg(C.log and "FLIGHTS ARE RECORDED" or "FLIGHTS ARE NOT RECORDED"); H.newMsgs = 0; return end
  return fmt("FLIGHT LOG %s, %d KB", C.log and "ON" or "OFF", math.ceil(H.logSize() / 1000))
end
function H.writeLog()
  if not C.log then H.newMsgs = 0; H.track = nil; return end
  local n = min(H.newMsgs or 0, #H.msgs); H.newMsgs = 0
  local t, q = S.t or 0, H.track; local go = false      -- at most once a second, and only when it moved; every 10 seconds in any case
  if M.phase == "PARKED" then H.track = nil
  elseif not q or t < q.t or t - q.t >= 10 or t - q.t >= 1 and (S.x - q.x) ^ 2 + (S.y - q.y) ^ 2 + (S.z - q.z) ^ 2 >= 9 then go = true; H.track = { t = t, x = S.x or 0, y = S.y or 0, z = S.z or 0 } end
  if n == 0 and not go then return end
  local room, free = H.logRoom()
  if room < 2000 then      -- the disk is full of other things: the settings are worth more than the log
    if fs.exists(OLD) then fs.delete(OLD) end; if free < FREE / 4 and fs.exists(LOG) then fs.delete(LOG) end; return end
  if fs.exists(LOG) and fs.getSize(LOG) > room then if fs.exists(OLD) then fs.delete(OLD) end; fs.move(LOG, OLD) end
  local f = fs.open(LOG, "a"); if not f then return end
  local function line(at, s) f.write(fmt("%s;%.1f;%s;%.0f;%.0f;%.0f;%s\n", os.date and os.date("%Y-%m-%d %H:%M:%S") or "", at or 0, tostring(M.phase), S.x or 0, S.y or 0, S.z or 0, s)) end
  pcall(function() for i = #H.msgs - n + 1, #H.msgs do local m = H.msgs[i]; line(m.t, tostring(m.s)) end; if go and n == 0 then line(t, "") end end)
  pcall(f.close)      -- (a file that stays open after an error would block the next one)
end
function H.cmdLoop() while true do pcall(H.writeLog); if fs.exists("/hover_cmd.txt") then local f = fs.open("/hover_cmd.txt", "r"); local s = f.readAll(); f.close(); fs.delete("/hover_cmd.txt"); for l in s:gmatch("[^\n]+") do pcall(H.cmd, l) end end; sleep(0.5) end end
function H.supervise(name, fn)
  return function() while true do local ok, e = pcall(fn)
    if tostring(e):find("Terminated", 1, true) and M.phase == "PARKED" then H.quit = true; return end
    msg(name .. " RESTART: " .. tostring(e)); sleep(0.2) end end
end
function H.run(...)      -- everything at once; more loops (a screen) can be given along
  local L = { H.supervise("CONTROL", H.controlLoop), H.supervise("FUEL", H.fuelLoop), H.supervise("COMMANDS", H.cmdLoop), H.supervise("KEYS", H.keyLoop) }
  for _, f in ipairs({ H.fuelPrg, H.fuelEv, H.fuelNet, H.fuelOpen }) do L[#L + 1] = H.supervise("FUEL REPORT", f) end
  for _, f in ipairs({ ... }) do L[#L + 1] = H.supervise("SCREEN", f) end
  if H.link then L[#L + 1] = H.supervise("RADIO", H.link.run) end
  if H.parts then L[#L + 1] = H.supervise("VOICE", H.parts.run) end
  parallel.waitForAny(unpk(L))
end
H._X = X
_G.HOVER = H      -- for other programs on this computer: HOVER.cmd("takeoff 10"), HOVER.S.y, HOVER.M.phase ...
return H
