-- A Harrier-like VTOL: wings, flaps and two pushing engines as on a plane, and four swivelling lift engines. The plane simulator flies it with the six-axis physics of
-- suite/hover/sim.lua (vt = its file for the hover part). Places count from the router: forward f = 20 - x, right r = -z, up u = y + 0.5
local V = {}; for k, v in (os.getenv("VT") or ""):gmatch("(%w+)=([%d.]+)") do V[k] = tonumber(v) end      -- VT="mass=700 lift=0.7 wing=1.3 push=0.8": the same aircraft, built differently
local MASS, GEAR = V.mass or 560, 4; local LIFT, WING, PUSH = 4500 * (V.lift or 1), V.wing or 1, V.push or 1
local function at(f, r, u) return { x = 20 - f, y = u - 0.5, z = -r } end
local A = {}
for i, p in ipairs({ { 5, -3 }, { 5, 3 }, { -5, -3 }, { -5, 3 } }) do
  local n = "liquid_vector_thruster_" .. (i - 1); local function tl(f, r) return { axis = { f = f, r = r, u = 0 }, from = -30, to = 30, rate = 150, steps = 30, tau = 0.22 } end
  A[i] = { id = ({ "fl", "fr", "bl", "br" })[i], type = "createpropulsion:liquid_vector_thruster", pos = { f = p[1], r = p[2], u = 1.5 }, dir = { f = 0, r = 0, u = 1 }, max = LIFT, min = 0, pexp = 0, vdep = 0, tq = 0, steps = 15, tau = 0.08, spool = 0.5,
    ctl = { per = n, call = "setPower", lo = 0, hi = 15 }, vector = { per = n, call = "setVector" }, tilt = tl(0, 1), tilt2 = tl(1, 0) }
end
for i, r in ipairs({ -2, 2 }) do local p = at(-8, r, 0.5)
  A[#A + 1] = { id = "push" .. i, type = "createpropulsion:thruster", pos = { f = -8, r = r, u = 0 }, dir = { f = 1, r = 0, u = 0 }, max = 4000 * PUSH, min = 0, pexp = 0, vdep = 0, tq = 0, steps = 15, tau = 0.08, spool = 0.5,
    ctl = { per = { -p.z, math.floor(p.y), p.x }, call = "setPower", lo = 0, hi = 15 } } end
return { P = { mass = MASS, N = 330 * WING, K0 = 330 * WING, thrustMax = 8000 * PUSH, dragK = 20, elEff = 0.34, qDamp = 0.7, Ma = 0.006, alpha0 = 3, ailEff = 0.137, pDamp = 0.8, gearY = 63 + GEAR, tailStrike = 11, gndDrag = 0.05 },
  com = { 1000, 100, 1000 }, fwd = 0, rr = { 0, 0, -1 }, engKN = 4000 * PUSH, reach = { 40 },
  engines = { { 28, 0, 2 }, { 28, 0, -2 } }, keys = { 4, 0, 0 }, wheels = { { 14, -4, 0 }, { 21, -4, 3 }, { 21, -4, -3 } },
  surf = { { 21, 0, 10, face = "south", roll = 1 }, { 21, 0, -10, face = "north", roll = -1 }, { 30, 0, 2, face = "west", pitch = 1 }, { 30, 0, -2, face = "south", pitch = 1 }, { 30, 2, 0, face = "up", yaw = 1 } },
  router = { -20, 0.5, 0 }, size = { span = 24, tipH = 4, tail = 11, tailH = 2.5, nose = 10, noseH = 3 }, inertia = { 19968.7 * MASS / 560, 28161.5 * MASS / 560, 17612 * MASS / 560 },
  -- what the flaps give at full deflection, per m/s and pressure 1: { places, force on each }
  flaps = { tail = { f = -10, r = 0, u = 0.5, B = 60, inc = -4 }, roll = { { f = -1, r = -10, u = 0.5 }, { f = -1, r = 10, u = 0.5 }, F = 2.1 }, pitch = { { f = -10, r = -2, u = 0.5 }, { f = -10, r = 2, u = 0.5 }, F = 6 }, yaw = { { f = -10, r = 0, u = 2 }, F = 5 } },
  vt = { format = 1, kind = "vtol", name = "HARRIER", mass = MASS, forward = "west", com = { x = 1000, y = 100, z = 1000 }, gear = GEAR, inertia = { roll = 17612 * MASS / 560, pitch = 19968.7 * MASS / 560, yaw = 28161.5 * MASS / 560 },
    size = { height = 8, length = 21, span = 24 }, drag = { f = 20, r = 90, u = 20 }, wheels = 3, act = A, wings = { A = 156.75 * WING, B = 247.5 * WING, area = 330 * WING, pos = { f = -0.25, r = 0, u = 0.5 } },
    feet = { { f = 6, r = 0, u = -GEAR, steer = true }, { f = -1, r = -3, u = -GEAR }, { f = -1, r = 3, u = -GEAR }, { f = -11, r = 0, u = -1.5 }, { f = -1, r = -12, u = 0 }, { f = -1, r = 12, u = 0 }, { f = 10, r = 0, u = -1 }, { f = 0, r = 0, u = 4, top = true } } } }
