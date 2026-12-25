-- Writes the example craft of suite/hover/craft/*.txt (the same text textutils.serialize writes) and makes random ones for the tests.
-- Forces, lags and losses come from the mods' formulas (suite/reports/parts-a.md, parts-b.md); masses, sizes and layouts are examples (guess).
local P = {}
local floor, max, min, sqrt, abs = math.floor, math.max, math.min, math.sqrt, math.abs
local function v(f, r, u) return { f = f, r = r, u = u } end
P.v = v
local cnt = {}
local function name(k) cnt[k] = (cnt[k] or -1) + 1; return k .. "_" .. cnt[k] end
function P.reset() cnt = {} end
-- parts ------------------------------------------------------------------
function P.bearing(id, pos, sails, rpm, o)      -- propeller bearing: F = sails^1.5 * rpm * 0.2 * (1 - v/a) * p, a = sqrt(sails) * rpm * 0.05
  o = o or {}
  local a = { id = id, type = o.level and "aeronautics:gyroscopic_propeller_bearing" or "aeronautics:propeller_bearing", pos = pos, dir = o.dir or v(0, 0, 1), max = sails ^ 1.5 * rpm * 0.2, min = 0, pexp = 1, vdep = 4 * sails,
    tq = 0, tau = -0.05 / math.log(max(1 - 0.4 / sqrt(sails), 0.05)) + 0.02, steps = 0, level = o.level or nil, cone = o.level and 12 or nil, ctl = { per = name("Create_RotationSpeedController"), call = "setTargetSpeed", lo = 0, hi = rpm, unit = "rpm" } }
  return a
end
function P.prop(id, pos, dir, rpm, both)      -- small wooden / andesite propeller: F = rpm * (1 - v / (0.1 rpm)) * p
  return { id = id, type = "aeronautics:wooden_propeller", pos = pos, dir = dir, max = rpm, min = both and -rpm or 0, pexp = 1, vdep = 10, tq = 0, tau = 0.31, steps = 0, ctl = { per = name("Create_RotationSpeedController"), call = "setTargetSpeed", lo = both and -rpm or 0, hi = rpm, unit = "rpm" } }
end
function P.thruster(id, pos, dir, force, vector)      -- createpropulsion thruster: 15 steps, no loss by speed or height, half a second to start
  local n = name(vector and "liquid_vector_thruster" or "thruster")
  local a = { id = id, type = "createpropulsion:" .. (vector and "liquid_vector_thruster" or "thruster"), pos = pos, dir = dir, max = force, min = 0, pexp = 0, vdep = 0, tq = 0, tau = 0.08, steps = 15, spool = 0.5, ctl = { per = n, call = "setPower", lo = 0, hi = 15 } }
  if vector then a.vector = { per = n, call = "setVector" }; a.tilt = { axis = vector[1], from = -30, to = 30, rate = 150, tau = 0.22, steps = 30 }; a.tilt2 = { axis = vector[2], from = -30, to = 30, rate = 150, tau = 0.22, steps = 30 } end
  return a
end
function P.burner(id, pos, gas, n)      -- hot air: 11 * 1.5 * gas * p
  return { id = id, pos = pos, max = 16.5 * gas, pexp = 1, steps = 15, cap = 1, ctl = { per = name("redstone_relay"), side = "top", lo = 0, hi = 15, unit = "redstone" } }
end
function P.surf(id, pos, dir, sails)      -- a sail flap: at most about 20 degrees of deflection, 0.75 per sail and m/s across, times p (wing law)
  return { id = id, type = "flap", surf = true, pos = pos, dir = dir, max = 0.75 * sails * 0.35, min = -0.75 * sails * 0.35, pexp = 1, vdep = 0, tq = 0, tau = 0.25, steps = 15, ctl = { per = name("redstone_relay"), side = "left", lo = 0, hi = 15 }, neg = { per = "redstone_relay_" .. cnt.redstone_relay, side = "right", lo = 0, hi = 15 } }
end
function P.body(c, kx, ky, kz)      -- inertia of a box-like craft (radius of gyration as a share of the size)
  local s, m = c.size, c.mass
  local a, b, h = (kx or 0.29) * s.span, (ky or 0.29) * s.length, (kz or 0.29) * s.height
  c.inertia = { roll = m * (a * a + h * h), pitch = m * (b * b + h * h), yaw = m * (a * a + b * b) }
  c.format = 1; c.com = { x = 100, y = 70, z = 100 }; c.forward = c.forward or "north"
  if not c.drag then local N = m ^ (2 / 3); c.drag = { f = 0.35 * N, r = 0.5 * N, u = 0.6 * N } end
  c.gear = c.gear or c.size.height / 2
  return c
end
-- examples -----------------------------------------------------------------
local B = {}
P.B = B
function B.quad() return P.body({ name = "QUAD", kind = "multi", mass = 260, size = { span = 13, length = 13, height = 4 }, act = {
  P.bearing("fl", v(5, -5, 1), 9, 256), P.bearing("fr", v(5, 5, 1), 9, 256), P.bearing("bl", v(-5, -5, 1), 9, 256), P.bearing("br", v(-5, 5, 1), 9, 256), P.prop("nose", v(5, 0, 0), v(0, 1, 0), 256, true), P.prop("tail", v(-5, 0, 0), v(0, 1, 0), 256, true) } }) end
function B.quad_noyaw() local c = B.quad(); c.name = "QUAD WITHOUT YAW"; c.act[6] = nil; c.act[5] = nil; return c end
function B.hexa() local a = {}; for i = 0, 5 do local w = math.rad(30 + 60 * i); a[#a + 1] = P.bearing("m" .. (i + 1), v(7 * math.cos(w), 7 * math.sin(w), 1), 9, 256) end
  a[#a + 1] = P.prop("nose", v(7, 0, 0), v(0, 1, 0), 256, true); a[#a + 1] = P.prop("tail", v(-7, 0, 0), v(0, 1, 0), 256, true)
  return P.body({ name = "HEXA", kind = "multi", mass = 380, size = { span = 17, length = 17, height = 4 }, act = a }) end
function B.quad_vec() local ax = { v(0, 1, 0), v(1, 0, 0) }      -- four vector thrusters: turns by twisting them
  return P.body({ name = "VECTOR QUAD", kind = "multi", mass = 420, size = { span = 9, length = 11, height = 9 }, gear = 6.5, act = { P.thruster("fl", v(4, -3, -1), v(0, 0, 1), 3960, ax), P.thruster("fr", v(4, 3, -1), v(0, 0, 1), 3960, ax), P.thruster("bl", v(-4, -3, -1), v(0, 0, 1), 3960, ax), P.thruster("br", v(-4, 3, -1), v(0, 0, 1), 3960, ax) } }) end
function B.heli_coax() return P.body({ name = "COAX HELI", kind = "heli", mass = 420, size = { span = 7, length = 13, height = 6 }, act = {
  P.bearing("top", v(0.2, 0, 4), 25, 192, { level = true }), P.bearing("low", v(0.2, 0, 3), 25, 192, { level = true }), P.prop("pushL", v(-2, -3, 0), v(1, 0, 0), 256, true), P.prop("pushR", v(-2, 3, 0), v(1, 0, 0), 256, true), P.prop("sideN", v(5, 0, 0), v(0, 1, 0), 256, true), P.prop("sideT", v(-6, 0, 0), v(0, 1, 0), 256, true) } }) end
function B.heli_tail() return P.body({ name = "TAIL ROTOR HELI", kind = "heli", mass = 170, size = { span = 5, length = 14, height = 5 }, act = {      -- in the style of ari_4_helicopter
  P.bearing("main", v(0.1, 0, 3), 25, 128, { level = true }), P.prop("tail", v(-8, 0, 0.5), v(0, 1, 0), 128, true), P.prop("push", v(-1, 0, 0), v(1, 0, 0), 256, true), P.prop("nose", v(4, 0, 0), v(0, 1, 0), 128, true) } }) end
function B.heli_cyclic() local a = P.bearing("main", v(0, 0, 3), 25, 160)      -- main rotor on two swivel bearings, tail propeller
  a.tilt = { axis = v(0, 1, 0), from = -10, to = 10, rate = 60, tau = 0.15, steps = 15, ctl = { per = name("tilt_adapter"), call = "setTargetAngle", lo = -10, hi = 10, unit = "deg" } }
  a.tilt2 = { axis = v(1, 0, 0), from = -10, to = 10, rate = 60, tau = 0.15, steps = 15, ctl = { per = name("tilt_adapter"), call = "setTargetAngle", lo = -10, hi = 10, unit = "deg" } }
  return P.body({ name = "CYCLIC HELI", kind = "heli", mass = 210, size = { span = 5, length = 14, height = 5 }, act = { a, P.prop("tail", v(-8, 0, 0.5), v(0, 1, 0), 256, true) } }) end
function B.tandem() return P.body({ name = "TANDEM HELI", kind = "heli", mass = 520, size = { span = 6, length = 20, height = 6 }, act = {
  P.bearing("front", v(7, 0, 3), 25, 224, { level = true }), P.bearing("rear", v(-7.5, 0, 4), 25, 224, { level = true }), P.prop("pushL", v(-2, -3, 0), v(1, 0, 0), 256, true), P.prop("pushR", v(-2, 3, 0), v(1, 0, 0), 256, true), P.prop("sideN", v(8, 0, 0), v(0, 1, 0), 256, true), P.prop("sideT", v(-8, 0, 0), v(0, 1, 0), 256, true) } }) end
function B.vtol4() local ax = { v(0, 1, 0), v(1, 0, 0) }
  local c = P.body({ name = "VTOL 4 LIFT ENGINES", kind = "vtol", mass = 560, size = { span = 24, length = 18, height = 10 }, gear = 6.5, limits = { speed = 58, tilt = 18 }, wings = { A = 0.475 * 260, B = 0.75 * 260, area = 260, pos = v(-0.6, 0, 0.5) }, act = {
    P.thruster("fl", v(5, -4, -1), v(0, 0, 1), 5280, ax), P.thruster("fr", v(5, 4, -1), v(0, 0, 1), 5280, ax), P.thruster("bl", v(-5, -4, -1), v(0, 0, 1), 5280, ax), P.thruster("br", v(-5, 4, -1), v(0, 0, 1), 5280, ax),
    P.thruster("push", v(-8, 0, 0), v(1, 0, 0), 3960), P.surf("ailL", v(-1, -10, 0.5), v(0, 0, 1), 8), P.surf("ailR", v(-1, 10, 0.5), v(0, 0, 1), 8), P.surf("elev", v(-9, 0, 1), v(0, 0, 1), 16), P.surf("rud", v(-9, 0, 2), v(0, 1, 0), 10) } }, 0.2)
  c.drag = { f = 38, r = 90, u = 20 }; return c end
function B.tiltrotor()
  local function tr(id, pos) local a = P.bearing(id, pos, 25, 256); a.tilt = { axis = v(0, -1, 0), from = -5, to = 90, rate = 25, tau = 0.2, steps = 0, ctl = { per = name("tilt_adapter"), call = "setTargetAngle", lo = -5, hi = 90, unit = "deg" } }; return a end
  local c = P.body({ name = "TILTROTOR", kind = "vtol", mass = 640, size = { span = 26, length = 18, height = 7 }, gear = 4.5, limits = { speed = 50, tilt = 18 }, wings = { A = 0.475 * 300, B = 0.75 * 300, area = 300, pos = v(-0.7, 0, 0.5) }, act = {
    tr("left", v(1.5, -10, 1)), tr("right", v(1.5, 10, 1)), P.thruster("tail", v(-8, 0, 0), v(0, 0, 1), 3960, { v(0, 1, 0), v(1, 0, 0) }), P.surf("ailL", v(-1, -9, 0.5), v(0, 0, 1), 8), P.surf("ailR", v(-1, 9, 0.5), v(0, 0, 1), 8), P.surf("elev", v(-9, 0, 1), v(0, 0, 1), 16), P.surf("rud", v(-9, 0, 2), v(0, 1, 0), 10) } }, 0.2)
  c.drag = { f = 40, r = 90, u = 20 }; return c end
function B.airship_small() return P.body({ name = "SMALL AIRSHIP", kind = "airship", mass = 600, size = { span = 11, length = 22, height = 14 }, gear = 5, lift = { pos = v(0.2, 0, 5), burn = { P.burner("b1", v(0.2, 0, 5), 550) } }, drag = { f = 0.33 * 420, r = 0.33 * 420, u = 0.33 * 420 },
  act = { P.prop("left", v(-3, -5, -2), v(1, 0, 0), 256, true), P.prop("right", v(-3, 5, -2), v(1, 0, 0), 256, true), P.prop("bow", v(8, 0, -2), v(0, 1, 0), 256, true), P.prop("trim", v(0, 0, -3), v(0, 0, 1), 256, true) } }) end
function B.airship_big() return P.body({ name = "BIG AIRSHIP", kind = "airship", mass = 6100, size = { span = 24, length = 58, height = 26 }, gear = 9, lift = { pos = v(0, 0, 8), burn = { P.burner("b1", v(9, 0, 8), 1800), P.burner("b2", v(-9, 0, 8), 1800), P.burner("b3", v(0, 0, 8), 1800) } }, drag = { f = 0.33 * 3257, r = 0.33 * 3257, u = 0.33 * 3257 },
  act = { P.thruster("left", v(-12, -11, -4), v(1, 0, 0), 9600), P.thruster("right", v(-12, 11, -4), v(1, 0, 0), 9600), P.thruster("revL", v(-10, -11, -4), v(-1, 0, 0), 4800), P.thruster("revR", v(-10, 11, -4), v(-1, 0, 0), 4800) } }) end
function B.copta_transmission()      -- in the style of quad_copta: four rotors on ONE shaft, an analog transmission before each, 9 levitite
  local c = P.body({ name = "ONE-SHAFT QUAD", kind = "multi", mass = 1080, size = { span = 21, length = 21, height = 5 }, act = { P.bearing("fl", v(7, -7, 1), 24, 256), P.bearing("fr", v(7, 7, 1), 24, 256), P.bearing("bl", v(-7, -7, 1), 24, 256), P.bearing("br", v(-7, 7, 1), 24, 256) }, lift = { parts = { { force = 990, pos = v(0, 0, 0), pexp = 0 } } } })
  local cv = { 0 }; for i = 1, 14 do cv[i + 1] = i / 16 end; cv[16] = 1
  c.shafts = { main = { ctl = c.act[1].ctl, tau = 0.1, steps = 0, min = 0.3 } }
  for _, a in ipairs(c.act) do a.shaft = "main"; a.steps = 15; a.curve = cv; a.ctl = { per = name("redstone_relay"), side = "top", lo = 0, hi = 15, inv = true, unit = "redstone" } end
  return c end
function B.copta_coupled()      -- the same without transmissions: all four always turn alike. Cannot be flown, must be refused
  local c = B.copta_transmission(); c.name = "ONE-SHAFT QUAD, NO TRANSMISSIONS"; local s = c.shafts.main.ctl; c.shafts = nil
  for i, a in ipairs(c.act) do a.shaft, a.curve = nil, nil; a.steps = 0; a.ctl = s; if i > 1 then a.follow = { id = "fl", k = 1 } end end
  return c end
-- the four craft that stand in the game (computers 901..904, blocks: suite/craft_nbt.py). Positions: offset from the block (0,0,0) of craft_nbt.py; address = offset seen from the router.
local function real(c, com, at) c.format = 1; c.forward = "north"; c.comOffset = com; c.computerAt = at or v(0, 0, 1); c.drag = c.drag or { f = 0.5, r = 0.5, u = 0.5 }; return c end      -- comOffset: calculated from the block list; exact with computer = { x, y, z } (its block in the plot)
local function via(x, y, z, r) r = r or { -1, 1, 0 }; return { router = { x - r[1], y - r[2], z - r[3] } } end
local function off(x, y, z) return v(-z, x, y) end      -- east, up, south -> forward, right, up with the nose to the north
local function vq(cont) local a = {}
  for i, p in ipairs({ { 4, -1, 0, "right" }, { -4, -1, 0, "left" }, { 0, -1, -4, "nose" }, { 0, -1, 4, "tail" } }) do
    a[i] = { id = p[4], type = "createpropulsion:creative_vector_thruster", pos = off(p[1], p[2], p[3]), dir = v(0, 0, 1), max = 733, min = 0, pexp = 0, vdep = 0, tq = 0, tau = 0.08, steps = 15, spool = 0.5,
      ctl = { per = via(p[1], p[2], p[3]), call = "setPower", lo = 0, hi = 15, unit = "redstone" }, vector = { per = via(p[1], p[2], p[3]), call = "setVector", unsure = true },
      tilt = { axis = v(-1, 0, 0), from = -30, to = 30, rate = 150, tau = 0.22, steps = 30 }, tilt2 = { axis = v(0, -1, 0), from = -30, to = 30, rate = 150, tau = 0.22, steps = 30 } }
    if cont then local q = a[i]; q.init = { { call = "setPower", args = { 3 } } }; q.max = 400; q.steps = 0; q.idle = 0.03; q.ctl = { per = q.ctl.per, call = "setThrustOutput", lo = 0, hi = 2000, unit = "force" } end end      -- power 3 of 15 = a fifth of the output set; not checked in the game
  return real({ name = "PP VECTOR QUAD", kind = "multi", mass = 27.5, inertia = { pitch = 163, yaw = 227, roll = 165 }, size = { span = 9, length = 9, height = 6 }, gear = 4.2, act = a }, v(0, 0, -0.31)) end
function B.pp_vquad() return vq(false) end
function B.pp_vquad_cont() return vq(true) end
local function pmotor(id, m, p, dir, lo, hi, o) local a = { id = id, type = "aeronautics:wooden_propeller", pos = off(p[1], p[2], p[3]), dir = dir, max = 256, min = lo ~= 0 and -256 or 0, pexp = 1, vdep = 10, tq = 0, tau = 0.31, steps = 0, ctl = { per = via(m[1], m[2], m[3], o and o.router), call = "setGeneratedSpeed", lo = lo, hi = hi, unit = "rpm" } }
  for k, q in pairs(o or {}) do if k ~= "router" then a[k] = q end end; return a end
function B.pp_pquad() local a = {}
  for _, p in ipairs({ { 4, 0, "right" }, { -4, 0, "left" }, { 0, -4, "nose" }, { 0, 4, "tail" } }) do a[#a + 1] = pmotor(p[3], { p[1], 1, p[2] }, { p[1], 2, p[2] }, v(0, 0, 1), 0, -256) end      -- negative rpm lifts (measured in the game)
  a[5] = pmotor("sideN", { 0, 1, -2 }, { 1, 1, -2 }, v(0, 1, 0), 256, -256, { unsure = true }); a[6] = pmotor("sideT", { 0, 1, 2 }, { -1, 1, 2 }, v(0, -1, 0), 256, -256, { unsure = true })
  return real({ name = "PP PROPELLER QUAD", kind = "multi", mass = 27.5, inertia = { pitch = 165, yaw = 230, roll = 165 }, size = { span = 9, length = 9, height = 5 }, gear = 3, act = a }, v(0, 0, 0.47)) end
function B.scout_heli() local a = {}
  for _, p in ipairs({ { 1, 0, "right" }, { -1, 0, "left" }, { 0, -1, "nose" }, { 0, 1, "tail" } }) do a[#a + 1] = pmotor(p[3], { p[1], 4, p[2] }, { p[1], 5, p[2] }, v(0, 0, 1), 0, -256, { type = "aeronautics:smart_propeller", level = true, hinge = v(1, 0, 0), cone = 45 }) end
  a[5] = pmotor("engR", { 3, 1, 0 }, { 3, 1, -1 }, v(1, 0, 0), 256, -256, { unsure = true }); a[6] = pmotor("engL", { -3, 1, 0 }, { -3, 1, -1 }, v(1, 0, 0), 256, -256, { unsure = true })
  return real({ name = "SCOUT HELICOPTER", kind = "heli", mass = 28.5, inertia = { pitch = 160, yaw = 98, roll = 196 }, size = { span = 7, length = 7, height = 8 }, gear = 4.1, act = a }, v(0.06, 0, 1.56)) end
function B.pp_airship() local r = { -1, 1, 2 }
  local c = real({ name = "PP AIRSHIP", kind = "airship", mass = 81.25, inertia = { pitch = 2253, yaw = 1746, roll = 1371 }, size = { span = 9, length = 13, height = 11 }, gear = 7, drag = { f = 0.33 * 235, r = 0.33 * 235, u = 0.33 * 235, pos = v(0, 0, 7.3) },
    lift = { pos = v(0, 0, 6.5), burn = { { id = "burner", pos = v(0, 0, 6.5), max = 16.5 * 500, cap = 220 / 500, pexp = 1, steps = 15, ctl = { per = { router = { -1, 0, -3 } }, side = "all", lo = 0, hi = 15, unit = "redstone" } } } },
    act = { pmotor("engR", { 4, 0, 0 }, { 4, 0, -1 }, v(1, 0, 0), 256, -256, { unsure = true, router = r }), pmotor("engL", { -4, 0, 0 }, { -4, 0, -1 }, v(1, 0, 0), 256, -256, { unsure = true, router = r }) } }, v(0, 0, 5.56), v(-2, 0, 1))
  return c end
P.list = { "pp_vquad", "pp_vquad_cont", "pp_pquad", "scout_heli", "pp_airship", "quad", "quad_noyaw", "hexa", "quad_vec", "heli_coax", "heli_tail", "heli_cyclic", "tandem", "vtol4", "tiltrotor", "airship_small", "airship_big", "copta_transmission" }
-- random craft -------------------------------------------------------------
function P.random(R)      -- R(a, b) = random number; gives the craft file and what kind it is
  local k = R(0, 1); local s = 5 * (12 ^ R(0, 1)); local m = R(0.9, 1.9) * s ^ 1.9 * 1.2      -- 5 to 60 blocks long
  local tw = R(0, 1) < 0.2 and R(0.6, 1.1) or R(1.25, 2.4)
  local ec, el = R(-0.06, 0.06) * s, R(-0.05, 0.05) * s; if R(0, 1) < 0.08 then ec = 0.45 * s end      -- the lift does not sit over the centre of mass
  local c = { size = { span = s * R(0.7, 1), length = s, height = max(2, s * R(0.2, 0.35)) }, mass = m, act = {} }
  local arm = 0.42 * s; local need = m * 11 * tw
  local function side(id, f, r, dir, a, both) local t = P.prop(id, v(f, r, R(-0.03, 0.03) * s), dir, 256, both); t.max = a; if both then t.min = -a end; t.vdep = a / 25.6; return t end
  local function rotor(id, pos, F, o) local sails = floor(max(4, (F / 40) ^ (2 / 3))); local t = P.bearing(id, pos, sails, 256, o); local q = F / t.max; t.max = F; t.vdep = t.vdep * q; return t end
  local yawF = R(0.02, 0.4) * m * 11 * 0.15
  if k < 0.6 then      -- multicopter with 3 to 8 rotors, or thrusters
    c.kind = "multi"; local n = floor(R(3, 8.99)); local thr = R(0, 1) < 0.35; local a0 = R(0, 6.28)
    for i = 1, n do local w = a0 + 2 * math.pi * i / n; local pos = v(arm * math.cos(w) + ec, arm * math.sin(w) * c.size.span / s + el, R(-0.05, 0.1) * s)
      c.act[i] = thr and P.thruster("r" .. i, pos, v(0, 0, 1), need / n) or rotor("r" .. i, pos, need / n) end
    if R(0, 1) < 0.7 then c.act[#c.act + 1] = side("nose", 0.45 * s, 0, v(0, 1, 0), yawF, true); c.act[#c.act + 1] = side("tail", -0.45 * s, 0, v(0, 1, 0), yawF, true) end
  elseif k < 0.8 then      -- helicopter with one or two self-levelling rotors
    c.kind = "heli"; local two = R(0, 1) < 0.5; ec, el = ec * 0.3, el * 0.3
    if two then local d = R(0, 1) < 0.5 and 0 or 0.35 * s; c.act[1] = rotor("a", v(ec + d, el, 0.25 * s), need / 2, { level = true }); c.act[2] = rotor("b", v(ec - d, el, 0.3 * s), need / 2, { level = true }) else c.act[1] = rotor("main", v(ec, el, 0.28 * s), need, { level = true }) end
    c.act[#c.act + 1] = side("push", -0.2 * s, 0, v(1, 0, 0), R(0.05, 0.25) * m * 11, true)
    c.act[#c.act + 1] = side("tail", -0.5 * s, 0, v(0, 1, 0), yawF, true); if R(0, 1) < 0.6 then c.act[#c.act + 1] = side("nose", 0.4 * s, 0, v(0, 1, 0), yawF, true) end
  else      -- airship
    c.kind = "airship"; s = max(s, 14); c.size = { span = 0.5 * s, length = s, height = 0.5 * s }; c.gear = 0.2 * s; local env = 1.1 * s ^ 1.8; m = 1.35 * env; c.mass = m; tw = max(tw, 0.6)
    c.lift = { pos = v(ec * 0.4, 0, 0.15 * s), burn = { P.burner("b1", v(ec * 0.4, 0, 0.15 * s), m * 11 * tw / 16.5) } }; c.drag = { f = 0.33 * env, r = 0.33 * env, u = 0.33 * env }
    local th = R(0.03, 0.1) * m * 11
    c.act = { side("left", -0.2 * s, -0.25 * s, v(1, 0, 0), th / 2, true), side("right", -0.2 * s, 0.25 * s, v(1, 0, 0), th / 2, true) }
    if R(0, 1) < 0.5 then c.act[#c.act + 1] = side("bow", 0.4 * s, 0, v(0, 1, 0), th / 3, true) end
    if R(0, 1) < 0.5 then c.act[#c.act + 1] = side("trim", 0, 0, v(0, 0, 1), th / 2, true) end
  end
  for _, q in ipairs(c.act) do if q.spool then c.gear = max(c.gear or 0, c.size.height / 2, R(3, 12)) end end      -- jets need free room below
  c.name = "RANDOM " .. c.kind; P.body(c)
  if R(0, 1) < 0.5 then local h = ({ "north", "south", "east", "west" })[floor(R(1, 4.99))]; c.forward = h end
  return c
end
function P.ser(t, ind)      -- as textutils.serialize writes it
  ind = ind or ""; if type(t) ~= "table" then return type(t) == "string" and string.format("%q", t) or type(t) == "number" and string.format("%.6g", t) or tostring(t) end
  local flat = true; for _, x in pairs(t) do if type(x) == "table" then flat = false end end
  local o, keys = {}, {}; for k in pairs(t) do keys[#keys + 1] = k end; table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local arr = #t > 0
  if arr then for _, x in ipairs(t) do o[#o + 1] = P.ser(x, ind .. "  ") end else for _, k in ipairs(keys) do o[#o + 1] = k .. " = " .. P.ser(t[k], ind .. "  ") end end
  if flat then return "{ " .. table.concat(o, ", ") .. " }" end
  return "{\n" .. ind .. "  " .. table.concat(o, ",\n" .. ind .. "  ") .. "\n" .. ind .. "}"
end
if arg and arg[0] and arg[0]:find("mk") then
  local d = arg[1] or "craft"; local all = {}; for _, n in ipairs(P.list) do all[#all + 1] = n end; all[#all + 1] = "copta_coupled"
  for _, n in ipairs(all) do P.reset(); local f = assert(io.open(d .. "/" .. n .. ".txt", "w")); f:write(P.ser(B[n]()), "\n"); f:close() end
  print(#all .. " craft written to " .. d)
end
return P
