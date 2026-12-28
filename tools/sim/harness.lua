-- Offline simulator for AeroFMS: runs the real fms.lua against a model of the airliner.
-- usage: lua5.4 harness.lua <fms.lua> <scenario.lua> <sandbox dir>
-- Physics: decoded Sable wing model (lift = p*V*N*(0.475 + 0.75 sin a)), pitch/roll dynamics fitted
-- from flight recordings. Parameters can be perturbed by the scenario (P table) to test robustness.
local FMS_FILE, SCEN_FILE, BOX = arg[1], arg[2], arg[3]
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
math.pow = math.pow or function(a, b) return a ^ b end
unpack = unpack or table.unpack
local rad, deg, sin, cos, sqrt, abs = math.rad, math.deg, math.sin, math.cos, math.sqrt, math.abs
local function clamp(v, a, b) return v < a and a or (v > b and b or v) end

-- ------------------------------------------------------------ parameters
P = {
  mass = 2106.25, g = 11, N = 620, K0 = 540, pExp = 1, thrustMax = 43200 * (tonumber(os.getenv("THRX")) or 3), dragK = 359,
  elEff = 0.0738, qDamp = 0.5, Ma = 0.00642, alpha0 = 5.65,
  ailEff = 0.0289, pDamp = 0.383, actTau = 0.25,
  gearY = 68.86, tailStrike = 4.6, sensorNoise = 0.0, wind = 0,
}
-- PLANE=file: another aircraft (parts, wiring, weights); its profile is made by src/setup.lua, run in here as well
SPEC = os.getenv("PLANE") and dofile(os.getenv("PLANE")) or nil
OLDSIM = (os.getenv("OLDSIM") or "") ~= ""      -- the model as it was before it was compared with the recorded flights
local OWNP = { elEff = P.elEff, Ma = P.Ma, qDamp = P.qDamp }
if SPEC then for k, v in pairs(SPEC.P) do P[k] = v end end
if SPEC then      -- where the main wheels stand, told apart from the nose or tail wheel as setup.lua does it: by the biggest gap, the row nearer the middle
  local ax, W = SPEC.swap and 3 or 1, {}
  for i, w in ipairs(SPEC.wheels) do W[i] = { w = w, f = -(w[ax] + SPEC.router[1]) } end; table.sort(W, function(u, v) return u.f > v.f end)
  local gap, gi = -1, 1; for i = 1, #W - 1 do if W[i].f - W[i + 1].f > gap then gap, gi = W[i].f - W[i + 1].f, i end end
  local tw = abs(W[1].f) < abs(W[gi + 1].f); local mv = tonumber(os.getenv("MAINAFT") or 0)      -- MAINAFT=x: built with the main wheels x blocks further back
  local function row(a, b) local f, y = 0, 0; for i = a, b do f = f + W[i].f / (b - a + 1); y = y + W[i].w[2] / (b - a + 1) end return f, y end
  for i = tw and 1 or gi + 1, tw and gi or #W do W[i].w[ax] = W[i].w[ax] + mv; W[i].f = W[i].f - mv end
  local ff, fy = row(1, gi); local bf, by = row(gi + 1, #W)
  SPEC.gnd = { tw = tw, aft = -(tw and ff or bf), other = tw and bf or ff, nm = tw and gi or #W - gi, no = tw and #W - gi or gi, lean = deg(math.atan(by - fy, ff - bf)) }      -- (the tail wheel is mounted higher than the main wheels: it stands nose up)
end
-- ------------------------------------------------------------ sim state
TURNK = tonumber(os.getenv('TURNK') or '')
SIM = { t = 1000, x = 0, y = 140, z = 0, vx = 0, vy = 0, vz = 0, psi = 0, th = 0, ph = 0, p = 0, q = 0, r = 0,
        el = 0, ail = 0, rud = 0, steer = 0, brake = 0, keys = {}, crashed = false, onGround = false,
        thrLv = { 0, 0 }, maxVsTd = 0, events = {} }
SAG = nil; if os.getenv("SAG") then SAG = {}; for v in os.getenv("SAG"):gmatch("[%d.]+") do SAG[#SAG + 1] = tonumber(v) end end
-- a failed engine (SIM.engDead[i] = true, set by a scenario) or an empty one gives nothing, whatever its power setting
SIM.engDead = {}
if os.getenv("FUEL0") then SIM.fuel, SIM.fuel0, SIM.burn = {}, tonumber(os.getenv("FUEL0")), tonumber(os.getenv("BURN") or 20) end
function SIM.fuelOf(i) return SIM.fuel and (SIM.fuel[i] or SIM.fuel0) or 27000 end
function SIM.engLv(i) return (SIM.engDead[i] or SIM.fuelOf(i) <= 0) and 0 or (SIM.thrLv[i] or 0) * (SIM.supply or 1) end      -- (supply: what all engines share gets weaker, 0..1)
SIM.showH = {}      -- DLAG = seconds the thrust DISPLAY runs behind the real thrust
function SIM.engShow(i)
  local n = math.floor((tonumber(os.getenv("DLAG") or 0)) / 0.05 + 0.5); local h = SIM.showH
  local r = h[#h - n + 1]; if n == 0 or not r then return SIM.engLv(i) end
  return r[i]
end
local function pressure(y)
  local T = { { 63, 1.0 }, { 70, .972 }, { 80, .934 }, { 100, .862 }, { 120, .796 }, { 140, .734 }, { 160, .678 },
              { 180, .626 }, { 200, .578 }, { 250, .473 }, { 300, .306 }, { 400, .1 } }
  if y <= T[1][1] then return 1 end
  for i = 2, #T do if y <= T[i][1] then local a, b = T[i - 1], T[i]; return a[2] + (b[2] - a[2]) * (y - a[1]) / (b[1] - a[1]) end end
  return 0.1
end
-- Propellers: SPEC.engines[i].prop = { F = push standing still at full rpm in air of pressure 1, a = speed at which nothing is left, tau = lag (s), rpm = full rpm,
-- sign = the way round that pushes ahead (1 or -1), ctl = place of the speed controller }. push = F * (rpm share - speed / a) * pressure, never backwards for
-- a propeller that turns ahead; turned backwards it pushes back with all it has. The "level" of such an engine is its share of F times 15, so all
-- the rest (thrust, yaw with an engine out, nose-up of the push) needs no second way. THR of the scenario: P.thrustMax, as for the others.
-- prop.at = the places of the propellers on this control, { {x,y,z}, ... }: then each turns by itself and is a peripheral with the methods of the real one.
-- SIM.propBad["2:1"] = "stop" | "over" | "loose" | "gone" (first propeller of the second control): its shaft stands still, overstressed, taken apart, not there.
SIM.prop, SIM.propBad = {}, {}
local E_ = os.getenv
local function propStep(dt, V, p)
  for i, e in ipairs(SPEC.engines) do local q = e.prop; if q then
    local s = SIM.prop[i] or { set = 0, rpm = 0 }; SIM.prop[i] = s
    if q.at then
      local ax, sum, mom = (SPEC.rr[1] ~= 0) and 1 or 3, 0, 0
      for k, o in ipairs(q.at) do local w = s.each[k]; local bad = SIM.propBad[i .. ":" .. k] or SIM.engDead[i] and "stop"
        w.bad = bad; local want = bad and 0 or s.set; w.rpm = (bad == "loose" or bad == "gone") and 0 or w.rpm + (want - w.rpm) * clamp(dt / (q.tau or 0.5), 0, 1)
        local u, x = w.rpm / (q.rpm or 256) * (q.sign or 1), V / q.a
        local lv = 15 * p * ((u >= 0) and u * clamp(1 - (u > 1e-6 and x / u or 1), 0, 1) or u * clamp(1 + x / -u, 0, 1)) / #q.at
        sum, mom = sum + lv, mom + lv * o[ax] end
      SIM.thrLv[i], s.arm = sum, math.abs(sum) > 1e-6 and mom / sum or e[ax]
    else
    local want = (SIM.engDead[i] or SIM.fuelOf(i) <= 0) and 0 or s.set
    s.rpm = s.rpm + (want - s.rpm) * clamp(dt / (q.tau or 0.5), 0, 1); local u, x = s.rpm / (q.rpm or 256) * (q.sign or 1), V / q.a
    SIM.thrLv[i] = 15 * p * ((u >= 0) and u * clamp(1 - (u > 1e-6 and x / u or 1), 0, 1) or u * clamp(1 + x / -u, 0, 1))
    end
  end end
end
local function axes()
  local ps, th, ph = rad(SIM.psi), rad(SIM.th), rad(SIM.ph)
  local F = { cos(th) * sin(ps), sin(th), -cos(th) * cos(ps) }
  local r0 = { cos(ps), 0, sin(ps) }
  local u0 = { r0[2] * F[3] - r0[3] * F[2], r0[3] * F[1] - r0[1] * F[3], r0[1] * F[2] - r0[2] * F[1] }
  local R = { r0[1] * cos(ph) - u0[1] * sin(ph), r0[2] * cos(ph) - u0[2] * sin(ph), r0[3] * cos(ph) - u0[3] * sin(ph) }
  local U = { u0[1] * cos(ph) + r0[1] * sin(ph), u0[2] * cos(ph) + r0[2] * sin(ph), u0[3] * cos(ph) + r0[3] * sin(ph) }
  return F, R, U
end
local function quat()
  local F, R, U = axes()
  -- columns: plot +X -> -F, +Y -> U, +Z -> -R
  local m = { { -F[1], U[1], -R[1] }, { -F[2], U[2], -R[2] }, { -F[3], U[3], -R[3] } }
  local tr = m[1][1] + m[2][2] + m[3][3]
  local w, x, y, z
  if tr > 0 then
    local s = sqrt(tr + 1) * 2; w = 0.25 * s; x = (m[3][2] - m[2][3]) / s; y = (m[1][3] - m[3][1]) / s; z = (m[2][1] - m[1][2]) / s
  elseif m[1][1] > m[2][2] and m[1][1] > m[3][3] then
    local s = sqrt(1 + m[1][1] - m[2][2] - m[3][3]) * 2; w = (m[3][2] - m[2][3]) / s; x = 0.25 * s; y = (m[1][2] + m[2][1]) / s; z = (m[1][3] + m[3][1]) / s
  elseif m[2][2] > m[3][3] then
    local s = sqrt(1 + m[2][2] - m[1][1] - m[3][3]) * 2; w = (m[1][3] - m[3][1]) / s; x = (m[1][2] + m[2][1]) / s; y = 0.25 * s; z = (m[2][3] + m[3][2]) / s
  else
    local s = sqrt(1 + m[3][3] - m[1][1] - m[2][2]) * 2; w = (m[2][1] - m[1][2]) / s; x = (m[1][3] + m[3][1]) / s; y = (m[2][3] + m[3][2]) / s; z = 0.25 * s
  end
  return w, x, y, z
end

-- SURFINV=pitch,roll,yaw : the real bearings answer the other way round than the wiring table assumes
local SURFINV = {}
for ax in (os.getenv("SURFINV") or ""):gmatch("%a+") do SURFINV[ax] = true end
local function wsign(ax)
  local F = _G.FMS
  if SPEC or not F or not F.CFG or not F.CFG.surfaces0 then return 1 end
  local base = ((F.CFG.frameK or 0) % 2 == 1) and F.CFG.surfacesQ or F.CFG.surfaces0
  local b, c = base[ax][1], F.CFG.surfaces[ax][1]
  local truth = SURFINV[ax] and b.neg or b.pos
  return (c.pos == truth) and 1 or -1
end
local REALGND = tonumber(os.getenv("REALGND"))
local function physics(dt)
  local F, R, U = axes()
  local vx, vy, vz = SIM.vx - (P.windX or 0), SIM.vy - (P.windY or 0), SIM.vz - (P.windZ or 0)
  local V = sqrt(vx * vx + vy * vy + vz * vz)
  local p = (SIM.worldP or pressure)(SIM.y)      -- the same air the flight computer reads
  -- actuators (first-order lag on the quantised command)
  local cmd0 = _G.FMS and _G.FMS.surf or { pitch = 0, roll = 0, yaw = 0 }
  local cmd = { pitch = cmd0.pitch * wsign("pitch"), roll = cmd0.roll * wsign("roll"), yaw = cmd0.yaw * wsign("yaw") }
  if SPEC then cmd = SPEC.deflect() end         -- what the bearings really do with the signals on their faces
  if SPEC and SIM.inv then local c = {}; for k, v in pairs(cmd) do c[k] = v end; for k in pairs(SIM.inv) do c[k] = -(c[k] or 0) end; cmd = c end      -- (turned round in flight by a scenario)
  if TECH then TECH(cmd) end
  local k = clamp(dt / P.actTau, 0, 1)
  SIM.el = SIM.el + (math.floor(cmd.pitch * 15 + 0.5) / 15 - SIM.el) * k
  SIM.ail = SIM.ail + (math.floor(cmd.roll * 15 + 0.5) / 15 - SIM.ail) * k
  local thr = 0
  if SPEC and SPEC.engines[1].prop then propStep(dt, vx * F[1] + vy * F[2] + vz * F[3], p) end
  if SPEC then
    for i = 1, #SPEC.engines do thr = thr + SIM.engLv(i) / 15 / #SPEC.engines * ((SPEC.engShare and SPEC.engShare[i]) or 1) end
  else thr = (SIM.engLv(1) + SIM.engLv(2)) / 30 end
  -- fuel: FUEL0 = mB in each engine's own tank, BURN = mB/s at full power (without them the tanks never empty)
  if SIM.fuel then for i = 1, (SPEC and #SPEC.engines or 2) do
    SIM.fuel[i] = math.max(0, (SIM.fuel[i] or SIM.fuel0) - SIM.burn * SIM.engLv(i) / 15 * dt) end end
  -- FEED = mB/s that flow into every engine's tank from outside, up to FUEL0 (FEEDPER: in gushes, so many s apart; FEEDEND: the supply ends at this time)
  SIM.t00 = SIM.t00 or SIM.t
  if SIM.fuel and os.getenv("FEED") and SIM.t - (SIM.t00 or SIM.t) < (tonumber(os.getenv("FEEDEND")) or 1e9) and SIM.t - (SIM.t00 or SIM.t) >= (tonumber(os.getenv("FEEDFROM")) or 0) then local per = tonumber(os.getenv("FEEDPER") or 0); SIM.fdT = (SIM.fdT or 0) + dt
    if SIM.fdT >= per then for i = 1, (SPEC and #SPEC.engines or 2) do SIM.fuel[i] = math.min(SIM.fuel0, SIM.fuel[i] + tonumber(os.getenv("FEED")) * SIM.fdT) end; SIM.fdT = 0 end end
  -- aero: wing normal n = -U (wings face up, Sable normal = opposite of facing)
  local vn = -(U[1] * vx + U[2] * vy + U[3] * vz)                 -- velocity along n
  local Kp = P.K0 and P.K0 * p ^ (P.pExp or 1) or p * P.N      -- effective lift constant vs pressure
  local fn = -(P.liftS or 0.75) * Kp * vn                          -- along n
  local lift = 0.475 * Kp * V                                      -- along -n = +U
  local Fx = U[1] * (lift - fn) - 0.0689 * p * P.N * vx - P.dragK * p * vx + thr * P.thrustMax * F[1]
  local Fy = U[2] * (lift - fn) - 0.0689 * p * P.N * vy - P.dragK * p * vy + thr * P.thrustMax * F[2] - P.mass * P.g
  local Fz = U[3] * (lift - fn) - 0.0689 * p * P.N * vz - P.dragK * p * vz + thr * P.thrustMax * F[3]
  -- landing flaps (surf entries with flap = 1): P.flapS = their share of the wing, P.flapDeg = how far the bearings turn at 15, P.flapX = blocks behind the centre of
  -- gravity. Each is a piece of the wing that is tilted: its force acts along its own normal (BlockSubLevelLiftProvider), so take off the old one and put on the new
  local fq, fpd = 0, 0
  if SPEC and P.flapS then
    local L, n = { 0, 0 }, { 0, 0 }; for _, v in ipairs(SPEC.surf) do if v.flap then local k = v.r > 0 and 2 or 1; L[k] = L[k] - ((SIM.flapBad == k or SIM.flapBad == 3) and 0 or SPEC.te(v)); n[k] = n[k] + 1 end end
    SIM.fl = SIM.fl or { 0, 0 }
    for k = 1, 2 do
      SIM.fl[k] = SIM.fl[k] + ((n[k] > 0 and L[k] / n[k] or 0) - SIM.fl[k]) * clamp(dt / P.actTau, 0, 1); local d = rad(SIM.fl[k] * P.flapDeg)
      if math.abs(d) > 1e-4 or os.getenv("FLAPSYM") then      -- (FLAPSYM=1: the same aircraft with symmetric sails there instead of normal ones: up, they carry less than the wing it was made with)
        local N = { U[1] * cos(d) - F[1] * sin(d), U[2] * cos(d) - F[2] * sin(d), U[3] * cos(d) - F[3] * sin(d) }; local c = Kp * P.flapS / 2; local sw = os.getenv("FLAPSYM"); local sy = P.flapSym or sw; local lb, l0 = sy and 1.75 or 0.75, sy and 0 or 0.475      -- (the flap's own sails: normal 0.475 + 0.75, symmetric 0 + 1.75. It took the slope of the whole aircraft, and a real flap brought half of that)
        local a, b = l0 * V - lb * (N[1] * vx + N[2] * vy + N[3] * vz), (sw and 0.475 or l0) * V + (sw and 0.75 or lb) * vn; local up = 0
        local dF = {}; for i = 1, 3 do dF[i] = c * (N[i] * a - U[i] * b); up = up + dF[i] * U[i] end
        Fx, Fy, Fz = Fx + dF[1], Fy + dF[2], Fz + dF[3]
        fq = fq - deg(up * P.flapX) / SPEC.inertia[1]; fpd = fpd + ((k == 1) and 1 or -1) * deg(up * (P.flapR or SPEC.size.span * 0.2)) / SPEC.inertia[3]
      end
    end
    SIM.flapMax = math.max(SIM.flapMax or 0, SIM.fl[1], SIM.fl[2])
  end
  -- angle of attack (body)
  local alpha = V > 1 and deg(math.asin(clamp(vn / V, -1, 1))) or 0
  -- rotational
  local qd = P.elEff * SIM.el * V * p - P.qDamp * SIM.q - P.Ma * (alpha - P.alpha0) * V * p + (P.thrQ or 0) * thr + fq      -- (thrQ: full power lifts the nose, measured 5.4)
  local pd = P.ailEff * SIM.ail * V * p - P.pDamp * SIM.p + fpd
  -- yaw with uneven engines, measured in the real engine-off drill 2026-12-22 (flight 18, tools/yawfit.py): one of two engines at
  -- full power 24 deg/s2, full rudder 5, own straightening up to 0.25 per degree of slip, and the slip rolls the plane (all at V x p = 80)
  local rbd, vk = 0, V * p / (80 * (P.mass * P.g / (P.K0 or 540)) / 42.9)
  local beta = 0
  if V > 8 and not SIM.onGround and os.getenv("YAW") ~= "0" then
    local rgt = { cos(rad(SIM.psi)), sin(rad(SIM.psi)) }
    beta = deg(math.asin(clamp((vx * R[1] + vy * R[2] + vz * R[3]) / V, -1, 1)))      -- slip along the aircraft's own right side (it was horizontal: a clean bank read as slip)
    local m = 0
    if SPEC then
      local ax, hs = (SPEC.rr[1] ~= 0) and 1 or 3, 0.5; local c0 = ax == 3 and SPEC.router[3] or 0      -- (places are counted from the router: c0 = where that stands beside the balance point)
      for _, e in ipairs(SPEC.engines) do hs = math.max(hs, math.abs(e[ax] + c0)); for _, o in ipairs(e.prop and e.prop.at or {}) do hs = math.max(hs, math.abs(o[ax] + c0)) end end
      for i, e in ipairs(SPEC.engines) do m = m - ((SIM.prop[i] and SIM.prop[i].arm or e[ax]) + c0) * SPEC.rr[ax] / hs * SIM.engLv(i) / 15 * ((SPEC.engShare and SPEC.engShare[i]) or 1) * 2 / #SPEC.engines end
    else m = (SIM.engLv(1) - SIM.engLv(2)) / 15 end
    SIM.asym = (SIM.asym or 0) + (m - (SIM.asym or 0)) * clamp(dt / 0.3, 0, 1)
    -- RUDON=1: the rudder works from the start (without it only after two engines have differed once), and a slip rolls the aircraft in proportion to its
    -- wing: the 1.0 below was measured on an aircraft with ailEff 0.24 / 0.09; the same roll on one with 0.004 no aileron could hold
    if not SIM.yawed and SIM.rudOn ~= false and os.getenv("RUDON") == "1" then SIM.yawed = true; SIM.dihK = math.min(1, (P.ailEff or 0.09) / 0.09); if SIM.asym == 0 then SIM.asym = 1e-9 end end
    if SIM.asym ~= 0 or (SIM.rb or 0) ~= 0 then
      if math.abs(SIM.asym) > 0.05 then SIM.yawed = true end
      if SIM.yawed then
        -- rudder from the rudder kicks of flight 19 (tools/kickfit.py): 5; RUD=12 = an aircraft with a big rudder
        local ab = math.min(math.abs(beta), 60); local st = (0.25 * math.min(ab, 12) + 0.1 * math.max(ab - 12, 0)) * (beta < 0 and -1 or 1)
        rbd = 24 * SIM.asym + (tonumber(os.getenv("RUD")) or 5) * cmd.yaw * vk + st * vk - 0.3 * (SIM.rb or 0)
        -- YAWGEO=1 (other aircraft): the 24 were measured on the owner's aircraft and are up to 36 times too much for a big one with its engines near the middle. Thrust x arm / inertia
        -- instead; rudder, tail and damping in the proportion in which its elevator, pitch stability and pitch damping stand to the owner's
        if SPEC and SPEC.inertia and os.getenv("YAWGEO") == "1" then
          local ax, hs = (SPEC.rr[1] ~= 0) and 1 or 3, 0.5; local c0 = ax == 3 and SPEC.router[3] or 0
          for _, e in ipairs(SPEC.engines) do hs = math.max(hs, math.abs(e[ax] + c0)) end
          local vp = V * p; local K = SIM.yawK or { r = 5 / 80 / OWNP.elEff, s = 1 / 80 / OWNP.Ma, d = 0.3 / OWNP.qDamp }; SIM.yawK = K
          local w = os.getenv("YAWPART") or "ersd"      -- (which of them to take: e = engine, r = rudder, s = straightening, d = damping)
          rbd = (w:find("e") and deg(P.thrustMax / 2 * hs / SPEC.inertia[2]) or 24) * SIM.asym + (w:find("r") and K.r * P.elEff * vp or 5 * vk) * cmd.yaw + st * (w:find("s") and K.s * P.Ma * vp or vk) - (w:find("d") and K.d * P.qDamp or 0.3) * (SIM.rb or 0)
        end
        pd = pd - (SIM.dihK or 1) * clamp(beta, -30, 30) * vk
      end
    end
    SIM.beta = beta; if SIM.yawed then SIM.maxBeta = math.max(SIM.maxBeta or 0, math.abs(beta)) end
  end
  SIM.rb = SIM.onGround and 0 or (SIM.rb or 0) + rbd * dt
  local wx = 0
  if GR then
    -- GNDREAL=1: offroad WheelMountBlockEntity.sable$physicsTick. s = suspension strength (or the mass the wheel feels, if that is less); at the HUB of the wheel:
    -- spring 400 s x compression, damping 10 s x speed, drag 1.5 s x speed whatever weight it carries, until the hub is radius + 0.9 above the ground
    if not GR.rows then GR.make() end
    local thr_, N0 = rad(SIM.th), 63 + (SIM.groundH and SIM.groundH(SIM.x, SIM.z) or 0); local ct, st = cos(thr_), sin(thr_)
    local gs = vx * F[1] + vy * F[2] + vz * F[3]; local touch, any, tq, up = false, false, 0, 0; SIM.wheelN, SIM.wheelDrag = 0, 0
    for _, r in ipairs(GR.rows) do
      local dx, dy = r.f * ct + r.h * st, r.f * st - r.h * ct; local d = SIM.y + dy - N0; r.d, r.N = d, 0
      if d < 0.9 + GR.R then
        local c = 0.65 - clamp(0.1083 + d - GR.R, 0, 0.65); local hv = SIM.vy + rad(SIM.q) * dx
        local n = 400 * r.s * c - 10 * r.s * hv; local over = GR.R - 0.1083 - d; if over > 0 then n = n + 6000 * r.s * over - 100 * r.s * math.min(hv, 0) end      -- (at the stop: blocks on blocks)
        local w = 1.5 * r.s * math.sqrt(SIM.vx ^ 2 + SIM.vz ^ 2)
        any = true; if d < 1.5105 + 0.35 then touch = true end; if d < 1.5105 then r.on = true end
        up, wx, tq = up + n, wx + w, tq + dx * n + dy * w; r.N = n
        SIM.wheelN, SIM.wheelDrag = SIM.wheelN + n / P.mass, SIM.wheelDrag + w / P.mass
      end
    end
    Fy = Fy + up; GR.any, GR.touch = any, touch
    qd = qd + deg(tq) / (P.gndK2 * P.mass)
    if any then pd = -SIM.ph * 5 - SIM.p * 3 + 3 * P.ailEff * SIM.ail * V * p end
  elseif SIM.onGround then
    -- on the wheels: roll held level, pitch pivots on the main gear
    pd = -SIM.ph * 5 - SIM.p * 3 + 3 * P.ailEff * SIM.ail * V * p      -- the suspension gives a little under aileron
    local wForce = P.mass * P.g - (lift - fn) * U[2] - thr * P.thrustMax * F[2]; SIM.nW = math.max(wForce, 0) / P.mass
    if wForce > 0 and SIM.th <= 0.55 then qd = math.max(qd, 0) end
    -- the real plane's nose: the weight still on the main wheels (behind the centre of gravity) and their drag press it down, measured in
    -- 17 takeoffs. Without that the simulated nose came up at 65 m/s with a third of the elevator; the real one needs 0.8 of it at 73 m/s
    if P.noseW then
      qd = P.elEff * SIM.el * V * p - P.Ma * (alpha - P.alpha0) * V * p - P.noseW * math.max(wForce, 0) / P.mass - P.noseV * V - P.noseQ * SIM.q
      if SIM.th <= P.noseTh then qd = math.max(qd, 0) end      -- the nose wheel carries it
    elseif P.gndK2 then      -- the same from the aircraft's own geometry, see groundOf
      local n = math.max(wForce, 0) / P.mass
      -- every wheel drags for itself, as long as it touches, and it pulls at its mount, not at the ground (WheelMountBlockEntity 1.3.3): gndArm = how far the mounts of the main wheels are under
      -- the middle, gndMain = the share of the main wheels. The nose wheel comes off within about a degree. As in the real takeoffs with weak engines of 2026-12-25 (0.30 a second nose down, 0.27 nose up)
      local off = P.tailWheel and P.thHi - SIM.th or SIM.th - P.thLo; local drag = math.min(P.gndDrag * (1 - (1 - (P.gndMain or 1)) * clamp(off, 0, 1)) * V, P.gndMu * n)      -- what the main wheels carry, and the drag; both per unit of mass
      local arm = P.gndArm or P.gndH
      qd = P.elEff * SIM.el * V * p - P.Ma * (alpha - P.alpha0) * V * p - P.qDamp * SIM.q - deg((P.mainAft - arm * sin(rad(SIM.th))) * n + arm * drag) / P.gndK2 + (P.gndArm and SPEC and SPEC.pp and (SPEC.pp.thrQ or 0) * thr or 0)      -- (nose up brings the wheels forward under the middle)
      if SIM.th <= P.thLo - (SIM.sag or 0) and not P.tailWheel then qd = math.max(qd, 0) elseif SIM.th >= P.thHi and P.tailWheel then qd = math.min(qd, 0) end      -- the nose or tail wheel carries it
      SIM.wheelN, SIM.wheelDrag = n, drag
    end
    -- SAG="speed,degrees,seconds": the nose sinks into its suspension from that speed on, while the push builds up (first real propeller plane: 14 m/s, 3 degrees, 1.2 s)
    if SAG and P.thLo then
      if V > SAG[1] and not SIM.sagT then SIM.sagT = SIM.t; SIM.sag = SAG[2] end
      if SIM.sagT and SIM.t - SIM.sagT < SAG[3] then SIM.q = -SAG[2] / SAG[3]; qd = 0 end
    end
    -- GNDSOFT=1 (controls check): below flying speed the weight keeps the nose wheel down; the elevator only
    -- works the suspension a little
    if os.getenv("GNDSOFT") and V < 55 then qd = P.elEff * SIM.el * V * p - 8 * (SIM.th - 0.9) - 4 * SIM.q end
  end
  SIM.q = SIM.q + qd * dt; SIM.p = SIM.p + pd * dt
  SIM.r = (V > 10) and deg(P.g * math.tan(rad(clamp(SIM.ph, -60, 60))) / V) * cos(rad(SIM.th)) or 0
  SIM.r = SIM.r + SIM.rb
  if SIM.onGround then
    local gs = sqrt(vx * vx + vz * vz)
    if (SIM.steerM or 0) ~= 0 then SIM.mTop = math.max(SIM.mTop or 0, gs) end
    SIM.r = (SIM.steer - 0.45 * (SIM.steerM or 0)) * 25 * clamp(gs / 10, 0, 1) * clamp(30 / math.max(gs, 1), 0, 1) + cmd.yaw * 0.08 * gs
    -- REALGND = pull to the right in degrees a second at 75 m/s, as measured on the owner's plane (0.4 to 0.8; 74 takeoffs and landings, 2026-12-23):
    -- the nose wheel has 15 steps of 2 degrees, each turns the plane by at most 1.4 deg/s, none with the nose up; full rudder 3 deg/s; a gust from the side turns it into the wind
    if REALGND then
      local st = (SIM.steer >= 0 and math.floor(SIM.steer * 15 + 0.5) or -math.floor(-SIM.steer * 15 + 0.5)); SIM.stA = (SIM.stA or 0) + (st - (SIM.stA or 0)) * clamp(dt / 0.15, 0, 1)
      local side = (P.windX or 0) * cos(rad(SIM.psi)) + (P.windZ or 0) * sin(rad(SIM.psi))
      local want = (SIM.th < 2 and SIM.stA * math.min(0.08 * gs, 1.4) or 0) + (cmd.yaw * (tonumber(os.getenv("RUDG")) or 3) + REALGND) * gs / 75 - (gs > 10 and 0.25 * deg(side / gs) or 0) * clamp(gs / 75, 0, 1)
      SIM.rG = (SIM.rG or 0) + (want - (SIM.rG or 0)) * clamp(dt / (tonumber(os.getenv("RLAG")) or 0.3), 0, 1); SIM.r = SIM.rG
    end
  end
  local ph, th = rad(SIM.ph), rad(SIM.th)
  SIM.ph = SIM.ph + (SIM.p + (SIM.q * sin(ph) + SIM.r * cos(ph)) * math.tan(th)) * dt
  SIM.th = SIM.th + (SIM.q * cos(ph) - SIM.r * sin(ph)) * dt
  SIM.psi = (SIM.psi + (SIM.q * sin(ph) + SIM.r * cos(ph)) / cos(th) * dt) % 360
  -- TURNK=0.88: it turns that much of what the bank should give (measured on the real plane in a curved final, 2026-12-24: 2.57 deg/s at 83 m/s and 21 degrees)
  if TURNK and not SIM.onGround then local f = (TURNK - 1) * P.mass * P.g * math.tan(clamp(ph, -1, 1)); Fx, Fz = Fx + f * cos(rad(SIM.psi)), Fz + f * sin(rad(SIM.psi)); SIM.psi = SIM.psi + (TURNK - 1) * SIM.r * dt end
  -- with the nose up the dampers of the wheels push it up as long as they touch: they work along the aircraft's own axis, so rolling fast with the nose up looks to them like sinking
  -- (10 x strength for each m/s, the drag is 1.5 x strength). That is how weak engines get off the ground: the real plane hopped off at 58 m/s, its wings alone carry it from about 63 on
  if P.gndMain and P.gndK2 and SIM.onGround and not P.tailWheel then
    SIM.damp = P.gndMain * P.gndDrag / 0.15 * math.max(V * sin(rad(SIM.th)) - SIM.vy, 0)
    if SIM.damp > (SIM.wheelN or P.g) or SIM.hop then Fy = Fy + SIM.damp * P.mass end
  else SIM.damp = 0 end
  -- translation
  SIM.vx = SIM.vx + Fx / P.mass * dt; SIM.vy = SIM.vy + Fy / P.mass * dt; SIM.vz = SIM.vz + Fz / P.mass * dt
  -- ground
  -- terrain: SIM.groundH(x, z) = how much higher the ground is there than the default (scenarios set it)
  local gh = SIM.groundH and SIM.groundH(SIM.x, SIM.z) or 0
  local gh0 = gh; if P.gearArm then gh = gh + P.gearArm * math.max(sin(rad(SIM.th - P.noseTh)), 0) end      -- turning about the main wheels lifts the middle
  if P.gndK2 then
    -- turning about the main wheels moves the middle, and the springs of the wheels come out (0.8 m) while the last fifth of the weight leaves them
    local n = SIM.onGround and (SIM.wheelN or P.g) or 0
    local x, x0 = 0.8 * clamp(1 - n / (0.18 * P.g), 0, 1), SIM.susp or 0; if P.gndMain and not P.tailWheel then x = P.g / (400 * P.gndMain * P.gndDrag / 1.5) * clamp(1 - math.max(n - SIM.damp, 0) / P.g, 0, 1) end
     SIM.susp = x0 + (x - x0) * clamp(dt / (x > x0 and 0.3 or 1), 0, 1)
    gh = gh + P.mainAft * (sin(rad(clamp(SIM.th, P.thLo, P.thHi))) - sin(rad(P.tailWheel and P.thHi or P.thLo))) + SIM.susp
  end
  local ghRate = (gh - (SIM.ghPrev or gh)) / dt; SIM.ghPrev = gh; SIM.gh = gh0
  SIM.minClr = math.min(SIM.minClr or 1e9, SIM.y - P.gearY - gh0)
  if GR then
    local on = GR.any and (SIM.onGround or GR.rows[1].d < 1.5105 or GR.rows[2].d < 1.5105)
    if on and not SIM.onGround then
      local sink = -SIM.vy; SIM.maxVsTd = math.max(SIM.maxVsTd, sink)
      SIM.events[#SIM.events + 1] = string.format("t=%.1f TOUCHDOWN vs=%.2f pitch=%.1f roll=%.1f V=%.1f", SIM.t, -sink, SIM.th, SIM.ph, V)
      if sink > 4 or SIM.th < -2 and not P.tailWheel or abs(SIM.ph) > 12 then SIM.crashed = true; SIM.events[#SIM.events + 1] = "CRASH" .. ((sink > 4 and gh0 > 0) and " INTO TERRAIN" or "") end
    end
    if SIM.onGround and not on then SIM.events[#SIM.events + 1] = string.format("t=%.1f OFF V=%.1f pitch=%.1f", SIM.t, V, SIM.th) end
    SIM.onGround = on
    if on then
      if P.tailWheel and SIM.th <= P.thLo and not SIM.crashed and V > 5 and not SIM.inSetup then SIM.crashed = true; SIM.events[#SIM.events + 1] = string.format("t=%.1f CRASH: NOSE OVER at %.0f m/s", SIM.t, V) end
      if P.tailWheel and SIM.th < P.thLo then SIM.th = P.thLo; SIM.q = math.max(SIM.q, 0) end
      if SIM.th > P.tailStrike + (P.tailWheel and 3 or 0) then SIM.th = P.tailStrike + (P.tailWheel and 3 or 0); SIM.q = math.min(SIM.q, 0); SIM.events[#SIM.events + 1] = string.format("t=%.1f TAILSTRIKE", SIM.t) end
      local gs = sqrt(SIM.vx ^ 2 + SIM.vz ^ 2); gs = math.max(0, gs - (wx / P.mass + 0.3 * clamp(SIM.wheelN / P.g, 0, 1) + SIM.brake * 0.6 * gs) * dt)
      local hx, hz = sin(rad(SIM.psi)), -cos(rad(SIM.psi)); if SIM.prop[1] and SIM.vx * hx + SIM.vz * hz < 0 then gs = -gs end
      SIM.vx, SIM.vz = hx * gs, hz * gs
    end
  elseif SIM.y <= P.gearY + gh + 0.02 and SIM.vy - ghRate <= 0.01 then
    if not SIM.onGround then
      local sink = -(SIM.vy - ghRate)
      SIM.maxVsTd = math.max(SIM.maxVsTd, sink)
      SIM.events[#SIM.events + 1] = string.format("t=%.1f TOUCHDOWN vs=%.2f pitch=%.1f roll=%.1f V=%.1f", SIM.t, -sink, SIM.th, SIM.ph, V)
      if sink > 4 or SIM.th < -2 or abs(SIM.ph) > 12 then SIM.crashed = true; SIM.events[#SIM.events + 1] = "CRASH" .. ((sink > 4 and gh0 > 0) and " INTO TERRAIN" or "") end
    end
    SIM.onGround, SIM.hop = true, false
    SIM.y = P.gearY + gh; SIM.vy = math.max(SIM.vy, ghRate)
    local th0 = (P.thLo or P.noseTh or 0.5) - (SIM.sag or 0)
    if P.tailWheel then      -- it stands on its tail wheel; the nose touching the ground at speed is the end
      if SIM.th > P.thHi then SIM.th = P.thHi; SIM.q = math.min(SIM.q, 0) end
      if SIM.th <= th0 and not SIM.crashed and SIM.V and SIM.V > 5 then SIM.crashed = true; SIM.events[#SIM.events + 1] = string.format("t=%.1f CRASH: NOSE OVER at %.0f m/s", SIM.t, SIM.V) end
    end
    if SIM.th < th0 then SIM.th = th0; SIM.q = math.max(SIM.q, 0) end
    local ts = P.tailStrike + (P.gndMain and SPEC and deg(((SIM.susp or 0) + math.max(SIM.y - P.gearY - gh, 0)) / math.max(SPEC.size.tail - P.mainAft, 3)) or 0)      -- (the springs come out: more room under the tail)
    if SIM.th > ts then SIM.th = ts; SIM.q = math.min(SIM.q, 0); SIM.events[#SIM.events + 1] = string.format("t=%.1f TAILSTRIKE", SIM.t) end
    -- wheels: velocity follows heading, rolling friction + brakes
    local gs = sqrt(SIM.vx ^ 2 + SIM.vz ^ 2)
    -- calibrated to real rollouts: drag and brakes both scale with speed (82 -> 0 m/s in ~6 s, 172 m)
    -- rolling drag re-measured on the rebuilt plane 2026-12-21 (no brakes: 40 -> 1 m/s in 11.5 s, 139 m = 0.29/s);
    -- GNDDRAG=0.05 gives the old plane back
    local dec = ((P.gndMain and 0.3 * clamp(1 - gs / 5, 0, 1) or 0.3) + math.min(P.gndMain and SIM.wheelDrag or (P.gndDrag or tonumber(os.getenv("GNDDRAG")) or 0.29) * gs, os.getenv("GNDMU") and tonumber(os.getenv("GNDMU")) * (SIM.nW or 11) or 1e9) + SIM.brake * 0.6 * gs) * dt
    gs = math.max(0, gs - dec)
    local hx, hz = sin(rad(SIM.psi)), -cos(rad(SIM.psi))
    if SIM.prop[1] and SIM.vx * hx + SIM.vz * hz < 0 then gs = -gs end      -- (a propeller that turns the other way round pushes it backwards)
    SIM.vx, SIM.vz = hx * gs, hz * gs
  else
    if SIM.y > P.gearY + gh + 0.3 then SIM.onGround = false end
    -- taking off, the wheels go on touching for 0.36 m after their springs have come out, and hold it like a cushion: the real plane stays there for two seconds
    if P.gndMain and not P.tailWheel then
      if SIM.y > P.gearY + gh + 3 then SIM.flew = true end
      if not SIM.flew then SIM.onGround = SIM.y <= P.gearY + gh + 0.36 end
      SIM.hop = SIM.onGround and SIM.y > P.gearY + gh + 0.02
    end
    if SIM.onGround and P.gndMain and SIM.wheelDrag then local k = math.max(0, 1 - SIM.wheelDrag * dt / math.max(sqrt(SIM.vx ^ 2 + SIM.vz ^ 2), 1)); SIM.vx, SIM.vz = SIM.vx * k, SIM.vz * k end      -- (the springs are out, but the wheels still touch)
  end
  SIM.x = SIM.x + SIM.vx * dt; SIM.y = SIM.y + SIM.vy * dt; SIM.z = SIM.z + SIM.vz * dt
  SIM.V, SIM.alpha, SIM.press = V, alpha, p
end

-- ------------------------------------------------------------ CC mocks
local function noop() end
local monitor = setmetatable({}, { __index = function() return function() return 1, 1 end end })
local engine = function(i) return { no = i, setPower = function(l) SIM.thrLv[i] = l end, getFuelAmountMb = (not os.getenv("NOFUELREAD")) and function() return SIM.fuelOf(i) end or nil,
  getPower = function() return SIM.thrLv[i] / 15 end,
  getDisplayedThrustKN = function() return SIM.engShow(i) / 15 * 14580 * (tonumber(os.getenv("THRX")) or 3) end } end
local wheel = { setSteering = function(s) SIM.steer = s end, clearSteering = function() SIM.steer = 0 end,
  setBrake = function(b) SIM.brake = b end, clearBrake = function() SIM.brake = 0 end }
-- the main wheels: steered the other way the plane turns tighter (real plane, 6 m/s: 97 -> 66 m); SIM.mTop = the highest speed at which they were not straight
local function mSteer(s) SIM.steerM = s; if s ~= 0 then SIM.mN = (SIM.mN or 0) + 1 end end
local mainWheel = { setSteering = mSteer, clearSteering = function() mSteer(0) end, setBrake = function(b) SIM.brake = b end, clearBrake = function() SIM.brake = 0 end,
  getTouchingFriction = function() return 1 end,      -- as on the real plane: 1 in the air too
  getExtension = (not os.getenv("NO_WOW")) and function() return SIM.onGround and 1.25 or 0.65 end or nil }
local typewriter = { getPressedKeyCodes = function() local t = {} for k in pairs(SIM.keys) do t[#t + 1] = k end return t end }
local generic = setmetatable({}, { __index = function() return function() return 0 end end })
-- optical distance sensors: distance to the ground below the nose, the tail and both wing tips
local function optical(d0, armFwd, armRight)
  local function dist()
    local d = d0 + (SIM.y - 68.86) + armFwd * (math.sin(math.rad(SIM.th)) - math.sin(math.rad(0.12))) - armRight * math.sin(math.rad(SIM.ph))
    if SIM.distFault then d = SIM.distFault(d0, d) end
    return d
  end
  return { getDistance = function() local d = dist(); return (d < 15) and math.max(d, 0) or 15 end, hasHit = function() return dist() < 15 end }
end
local OPT = { ["2,-2,-1"] = optical(3.22, 39, 0), ["68,-2,-1"] = optical(2.86, -27, 0), ["45,0,-40"] = optical(5.07, -4, 39), ["45,0,38"] = optical(4.90, -4, -39) }
-- RADAR="down,fwd": Radar Mk.1 blocks under the belly and in the nose of the standard plane (world ground = SIM.groundH)
local function radarObj(f, u, dir)
  return { __ccr_bx = -f - 0.5, __ccr_by = u - 0.5, __ccr_bz = -0.5, getRange = function() return 256 end, getContact = function()
    local th, ph, ps = rad(SIM.th), rad(SIM.ph), rad(SIM.psi)
    local F = { sin(ps) * cos(th), sin(th), -cos(ps) * cos(th) }
    local U = { -sin(ps) * sin(th) * cos(ph) + cos(ps) * sin(ph), cos(th) * cos(ph), cos(ps) * sin(th) * cos(ph) + sin(ps) * sin(ph) }
    local D = dir == "down" and { -U[1], -U[2], -U[3] } or F
    local x, y, z = SIM.x + f * F[1] + u * U[1], SIM.y + f * F[2] + u * U[2], SIM.z + f * F[3] + u * U[3]
    for d = 0, 256, 1 do
      local g = 63 + (SIM.groundH and SIM.groundH(x + D[1] * d, z + D[3] * d) or 0)
      if y + D[2] * d <= g then return { kind = "terrain", distance = d, closingSpeed = 0 } end
    end
    return nil end }
end
local RAD = {}
for w in (os.getenv("RADAR") or ""):gmatch("%a+") do if w == "down" then RAD["40,-2,0"] = radarObj(0, -2, "down") elseif w == "fwd" then RAD["8,0,0"] = radarObj(34, 0, "fwd") end end
-- TANKS=n: n storage tanks of 23000 mB in the owner's plane (box x 40.., z -3..4); the program's own fuel task runs then too. SIM.tankDead = reads fail
local NT = tonumber(os.getenv("TANKS") or 0); SIM.tank = {}
local function tankNo(x, y, z) if NT > 0 and y == -1 and x >= 40 and x <= 60 and z >= -3 and z <= 4 then local n = (x - 40) * 8 + z + 4; if n <= NT then SIM.tank[n] = SIM.tank[n] or 23000; return n end end end
local PR = { wrap = function(x, y, z)
  if os.getenv("LEVAT") and os.getenv("LEVAT") == x .. "," .. y .. "," .. z then return peripheral.wrap("front") end
  if SPEC then return SPEC.wrap(x, y, z) end
  local tn = tankNo(x, y, z)
  if tn then if SIM.tankDead then return nil end
    return { tanks = function() return { { amount = SIM.tank[tn] } } end, pushFluid = function(e, m) local q = math.min(m, SIM.tank[tn]); local i = e.no; if not i or not SIM.fuel then return 0 end
      SIM.tank[tn] = SIM.tank[tn] - q; SIM.fuel[i] = (SIM.fuel[i] or SIM.fuel0) + q; return q end } end
  if x == 37 and z == 6 then return engine(1) elseif x == 37 and z == -10 then return engine(2)
  elseif x == 5 and y == -4 then return wheel elseif x == 41 and y == -3 then return mainWheel
  elseif x == 1 and y == 1 then return typewriter end
  if RAD[x .. "," .. y .. "," .. z] then return RAD[x .. "," .. y .. "," .. z] end
  if not os.getenv("NO_OPT") and OPT[x .. "," .. y .. "," .. z] then return OPT[x .. "," .. y .. "," .. z] end
  return generic end,
  getType = function(x, y, z)
    if SPEC then return SPEC.type(x, y, z) end
    if tankNo(x, y, z) then return "functionalstorage:fluid_1" end
    if (x == 5 and y == -4) or (x == 41 and y == -3) then return "wheel_mount" end
    if RAD[x .. "," .. y .. "," .. z] then return "radar" end
    if not os.getenv("NO_OPT") and OPT[x .. "," .. y .. "," .. z] then return "optical_sensor" end
    return nil end }
local RR = { setRedstone = noop, clearAll = noop }
if SPEC then
  local OPP = { up = "down", down = "up", north = "south", south = "north", east = "west", west = "east" }
  local at, sig = {}, {}
  local F2 = ({ { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } })[SPEC.fwd + 1]; local R2 = { -F2[2], F2[1] }
  -- router offsets of the spec: nose to -x, right wing to -z; the body axes are turned by fwd quarter turns
  local function body(o)
    if SPEC.swap then o = { o[3], o[2], o[1] } end
    local f, r = -o[1] - SPEC.router[1] * -1 * -1, -(o[3] + (SPEC.router[3] or 0)); f = -(o[1] + SPEC.router[1]); local u = o[2] + SPEC.router[2]
    return SPEC.com[1] + f * F2[1] + r * R2[1] - 0.5, SPEC.com[2] + u - 0.5, SPEC.com[3] + f * F2[2] + r * R2[2] - 0.5
  end
  local function put(o, ty, obj) local bx, by, bz = body(o); obj.__ccr_bx, obj.__ccr_by, obj.__ccr_bz = bx, by, bz; at[o[1] .. "," .. o[2] .. "," .. o[3]] = { ty = ty, o = obj } end
  if SPEC.engines[1].prop then      -- the thrust of all of them, and each one's share of it
    local sum = 0; for _, e in ipairs(SPEC.engines) do sum = sum + e.prop.F end; SPEC.engShare = {}
    P.thrustMax = sum; for i, e in ipairs(SPEC.engines) do SPEC.engShare[i] = e.prop.F * #SPEC.engines / sum end
  end
  for i, e in ipairs(SPEC.engines) do if e.prop then SIM.thrLv[i], SIM.prop[i] = 0, { set = 0, rpm = 0, n = 0, flick = 0 }; local s = SIM.prop[i]
    put(e.prop.ctl, "Create_RotationSpeedController", { getTargetSpeed = function() return s.set end, setTargetSpeed = function(v) assert(type(v) == "number", "bad argument #1 (number expected)")
      v = clamp(math.floor(v), -256, 256); if (v == 0) ~= (s.set == 0) or v * s.set < 0 then s.flick = s.flick + 1 end; s.n = s.n + 1; s.set = v end, getSpeed = function() return 16 end })      -- (getSpeed: of the shaft that comes in)
    -- as read in the real game 2026-12-23 (size right, sign as it comes): getThrust = the push it would have standing still at the speed it turns with now
    if e.prop.at then s.each = {}; for k, o in ipairs(e.prop.at) do local w = { rpm = 0 }; s.each[k] = w; local q, big = e.prop, not e.prop.small
      local sg = (i + k) % 2 == 0 and -1 or 1; local function here() if w.bad == "gone" then error("no peripheral attached", 0) end end
      if not E_("NOPROPREAD") then put(o, big and "propeller_bearing" or "andesite_propeller", { getThrust = function() here(); return sg * q.F / #q.at * w.rpm / q.rpm end, getAirflow = function() here(); return sg * q.a * w.rpm / q.rpm end,
        getRotationSpeed = function() here(); return w.rpm * 0.3 end, getSpeed = (not E_("NOPROPSPEED")) and function() here(); return w.bad and 0 or s.set end or nil,
        isActive = function() here(); return math.abs(w.rpm) > 0.04 end, isOverstressed = function() here(); return w.bad == "over" end, hasSource = function() here(); return w.bad ~= "stop" end,
        getSailPower = big and function() here(); return w.bad == "loose" and 0 or q.sails end or nil, isAssembled = big and function() here(); return w.bad ~= "loose" end or nil }) end end end
  else SIM.thrLv[i] = 0; put(e, "thruster", { setPower = function(l) SIM.thrLv[i] = l end, getPower = function() return (SIM.thrLv[i] or 0) / 15 end,
    getFuelAmountMb = (not os.getenv("NOFUELREAD")) and function() return SIM.fuelOf(i) end or nil, getDisplayedThrustKN = (not os.getenv("NOKN")) and function() return SIM.engShow(i) / 15 * SPEC.engKN * ((SPEC.engShare and SPEC.engShare[i]) or 1) end or nil }) end end
  for _, w in ipairs(SPEC.wheels) do local main = math.abs(w[SPEC.swap and 3 or 1] + SPEC.router[1] - SPEC.gnd.aft) < 1.5
    put(w, "wheel_mount", { setSteering = function(v) v = v * (SPEC.steerInv or P.tailWheel and -1 or 1); if main then mSteer(v) else SIM.steer = v end end, clearSteering = function() if main then mSteer(0) else SIM.steer = 0 end end,
    setBrake = noop, clearBrake = noop, getExtension = (not os.getenv("NOEXT")) and function() if GR and GR.rows then local d = GR.rows[main and GR.main or 3 - GR.main].d or 1.25; return d < 0.9 + GR.R and d or 0.65 end; return SIM.onGround and (tonumber(os.getenv("EXTGND")) or 1.25) or (tonumber(os.getenv("EXTAIR")) or 0.65) end or nil, getTireRadius = function() return 0.9 end }) end
  for _, v in ipairs(SPEC.surf) do put(v, "compactflap:analog_compact_flap_bearing", { getSpeed = function() return 64 end }) end
  -- FARMON="3,1,0 3,2,0": blocks of ONE monitor that only the router reaches
  if E_("FARMON") then local cx, cy = 1, 1; for x, y, z in E_("FARMON"):gmatch("(-?%d+),(-?%d+),(-?%d+)") do put({ tonumber(x), tonumber(y), tonumber(z) }, "monitor", { setCursorPos = function(a, b) cx, cy = a, b end, getCursorPos = function() return cx, cy end, getSize = function() return 57, 24 end, blit = noop }) end end
  put(SPEC.rr, "redstone_router", {}); put({ 0, 0, 0 }, "peripheral_router", {})      -- (it finds itself as well)
  SPEC.wrap = function(x, y, z) local e = at[x .. "," .. y .. "," .. z]; return e and e.o or nil end
  SPEC.type = function(x, y, z) local e = at[x .. "," .. y .. "," .. z]; return e and e.ty or nil end
  if SPEC.engines[1].prop then local w0, t0 = SPEC.wrap, SPEC.type; local G = {}; for i, e in ipairs(SPEC.engines) do for k, o in ipairs(e.prop and e.prop.at or {}) do G[o[1] .. "," .. o[2] .. "," .. o[3]] = i .. ":" .. k end end
    local function no(x, y, z) local g = G[x .. "," .. y .. "," .. z]; return g and SIM.propBad[g] == "gone" end
    SPEC.wrap = function(x, y, z) return not no(x, y, z) and w0(x, y, z) or nil end; SPEC.type = function(x, y, z) return not no(x, y, z) and t0(x, y, z) or nil end end
  -- ROUTER=q: the routers stand q quarter turns round, their coordinates and sides with them. Reach 128, as the mod has it.
  local RING, NO = { "north", "east", "south", "west" }, {}; for i, n in ipairs(RING) do NO[n] = i end
  local function turn(side, q) return NO[side] and RING[(NO[side] - 1 + q) % 4 + 1] or side end
  local function rot(x, z, q) for _ = 1, q % 4 do x, z = -z, x end return x, z end
  local seed = math.floor(P.mass) + #SPEC.surf; local Q = tonumber(os.getenv("ROUTER") or seed % 4)
  local function reach(x, y, z) if math.max(math.abs(x), math.abs(y), math.abs(z)) > 128 then error(("Offset (%d,%d,%d) exceeds max range of 128 blocks"):format(x, y, z), 0) end end
  RR.setRedstone = function(x, y, z, side, l) reach(x, y, z); x, z = rot(x, z, -Q); sig[(x + SPEC.rr[1]) .. "," .. (y + SPEC.rr[2]) .. "," .. (z + SPEC.rr[3]) .. turn(side, -Q)] = l end
  local w0, t0 = SPEC.wrap, SPEC.type
  SPEC.wrap = function(x, y, z) reach(x, y, z); x, z = rot(x, z, -Q); return w0(x, y, z) end
  SPEC.type = function(x, y, z) reach(x, y, z); x, z = rot(x, z, -Q); if SPEC.hide and SPEC.hide(x, y, z, at[x .. "," .. y .. "," .. z]) then return nil end; return t0(x, y, z) end
  -- FACE=out | in | mix: which way the bearings face (made up from the weight: 1 of 8 planes all inwards, 1 of 8 with one turned round)
  local CCW, OVER = { north = "west", west = "south", south = "east", east = "north" }, { west = "up", south = "up", north = "down", east = "down" }
  local function dir(x, z) return x > 0.5 and "east" or x < -0.5 and "west" or z > 0.5 and "south" or "north" end
  local fc = os.getenv("FACE") or (seed % 8 == 3 and "in" or seed % 8 == 5 and "mix" or "out")
  for i, v in ipairs(SPEC.surf) do
    v.f, v.r = -(v[1] + SPEC.router[1]), -(v[3] + (SPEC.router[3] or 0)); v.first = (seed + i * i * 3) % 7 < 3
    if v.yaw then v.dir = (seed % 2 == 0) and "up" or "down"; v.left = v.first and "south" or "west"; v.up = 1      -- turning to plus moves the rear edge to the right, whatever way the nose is
    else
      local s = (v.r >= 0) and 1 or -1; if fc == "in" or fc == "mix" and i == 1 then s = -s end
      v.dir = dir(s * R2[1], s * R2[2]); local X = v.dir == "east" or v.dir == "west"
      v.left = CCW[v.dir]; if v.first ~= X then v.left = OVER[v.left] end
      v.up = X and F2[2] or -F2[1]      -- plus = anticlockwise about +X or +Z; the rear edge lies away from the nose
    end
  end
  if SPEC.keys then put(SPEC.keys, "linked_typewriter", typewriter) end
  for _, l in ipairs(SPEC.lifts or {}) do      -- lift engines the router reaches: the desktop program writes them down that way
    put(l, l.ty, setmetatable({}, { __index = function(_, k) if type(k) == "string" and not k:find("^_") then return function(...) return SPEC.named[l.name][k](...) end end end })) end
  RR.clearAll = function() sig = {} end
  -- how far the rear edge is up (rudder: to the right), -1..1
  function SPEC.te(v) local k = v[1] .. "," .. v[2] .. "," .. v[3]; local j = SPEC.fwd      -- (sides of the aircraft -> sides in the plan of the made-up plane)
    return ((sig[k .. turn(v.left, j)] or 0) - (sig[k .. turn(OPP[v.left], j)] or 0)) / 15 * v.up end
  function SPEC.angle(v, ax) local t = SPEC.te(v); if ax == "flap" then return -t end; if ax == "roll" then return v.r > 0 and t or -t end return v.f < 0 and t or -t end
  function SPEC.deflect()                  -- share of each axis: sum over its bearings
    local c, w = { pitch = 0, roll = 0, yaw = 0 }, { pitch = 0, roll = 0, yaw = 0 }
    for _, v in ipairs(SPEC.surf) do for ax in pairs(c) do local g = v[ax]
      if g then c[ax] = c[ax] + SPEC.angle(v, ax); w[ax] = w[ax] + 1 end end end
    for ax in pairs(c) do c[ax] = w[ax] > 0 and c[ax] / w[ax] or 0 end
    return c
  end
end
local NAMED = {}; if SPEC then SPEC.named = NAMED end      -- parts of a VTOL that have a name of their own (SPEC.vt)
peripheral = { wrap = function(n)
  if NAMED[n] then return NAMED[n] end
  if SPEC and n == "front" then return nil end
  if SPEC and os.getenv("LEFT") == "router" and n == "left" then return RR end
  if SPEC and os.getenv("LEFT") == "none" and (n == "left" or n == "right") then return nil end
  if n == "peripheral_router_0" then return PR elseif n == "redstone_router_0" then return RR
  elseif n == "left" or n == "right" then return monitor elseif n == "front" then
    SIM.lever = SIM.lever or { state = 0, writes = 0 }
    return { getState = function() return SIM.lever.state end,
      setSignal = (not os.getenv("LEVER_RO")) and function(v) if not SIM.lever.stuck then SIM.lever.state = v end; SIM.lever.writes = SIM.lever.writes + 1 end or nil } end
  return nil end, getNames = function() return {} end, getType = function(n) if (n == "left" or n == "right") and not (SPEC and os.getenv("LEFT")) then return "monitor" end return nil end,
  find = function(k) if k == "peripheral_router" then return PR elseif k == "redstone_router" then return RR elseif k == "speaker" and os.getenv("SPK") then return { playNote = function(i, v, n) SIM.notes = (SIM.notes or "") .. i:sub(1, 2) .. n .. "@" .. math.floor(SIM.t - 1000) .. " " return true end } end end }
sublevel = {
  getLogicalPose = function()
    local w, x, y, z = quat()
    local fk = SPEC and SPEC.fwd or tonumber(os.getenv("FRAME") or 0)      -- the plane lies turned by fk quarter turns inside its body
    if fk ~= 0 then
      local c, sn = math.cos(-fk * math.pi / 4), math.sin(-fk * math.pi / 4)      -- q * (c, 0, sn, 0)
      w, x, y, z = w * c - y * sn, x * c - z * sn, w * sn + y * c, x * sn + z * c
    end
    local n = P.sensorNoise
    return { position = { x = SIM.x, y = SIM.y + (n > 0 and (math.random() - 0.5) * n or 0), z = SIM.z }, orientation = { a = w, v = { x = x, y = y, z = z } } }
  end,
  getLinearVelocity = function()
    -- JOLT=1: when it starts to roll for the first time, one reading says 6.7 m/s backwards (seen in the game right after the parts were put together)
    local h = math.sqrt(SIM.vx ^ 2 + SIM.vz ^ 2); if os.getenv("JOLT") and not SIM.jolt and h > 0.05 then SIM.jolt = true; return { x = -6.7 * SIM.vx / h, y = 0, z = -6.7 * SIM.vz / h } end
    return { x = SIM.vx, y = SIM.vy, z = SIM.vz } end,
  getMass = function() return P.mass end,
  getCenterOfMass = function() local c = SPEC and SPEC.com or { 0, 0, 0 }; return { x = c[1], y = c[2], z = c[3] } end,
  getInertiaTensor = function() local i = SPEC and SPEC.inertia or { 895684, 975745, 97381 }; if SPEC and SPEC.fwd % 2 == 0 then i = { i[3], i[2], i[1] } end
    return { { i[1], 0, 0 }, { 0, i[2], 0 }, { 0, 0, i[3] } } end,
}
local SABLE_DEF = { { altitude = -38.366277027041093, value = 1.5, slope = -0.006 }, { altitude = 63, value = 1, slope = -0.004 },
  { altitude = 263, value = 0.44932896411722156, slope = -0.0017973158564688863 },
  { altitude = 280, value = 0.41979029080811425, slope = -0.001679161163232457 }, { altitude = 320, value = 0, slope = -0.020989514540405714 } }
local function rawOf(pts, prio) return { pressure = 1, priority = prio or 0, dimension = "minecraft:overworld", gravity = { x = 0, y = -11, z = 0 },
  pressureFunction = { getPoints = function() return pts end } } end
aerodynamics = { getAirPressure = function(x, y, z) return (SIM.worldP or pressure)(y) end, getGravity = function() return P.g end,
  getRaw = function() return rawOf(SIM.srvPts or SABLE_DEF, SIM.srvPts and 5 or 0) end, getDefault = function() return rawOf(SABLE_DEF, 0) end }
-- HOLE = speed: when the takeoff roll reaches it the server stands still for 0.2 s and then makes up for it in four quick steps (real, 2026-12-23)
SIM.clkOff = 0
-- TPS=10: the server manages only so many ticks a second. The aircraft moves 0.05 s a tick as always, the real clock (os.epoch) runs on faster; os.clock counts ticks.
-- TPS=8-20: it changes every few seconds. SIM.real = how far the real clock is ahead
SIM.real = 0; do local a, b = (os.getenv("TPS") or ""):match("^([%d.]+)%-?([%d.]*)$"); a, b = tonumber(a), tonumber(b)
  if a then SIM.tpsNow = function() if not b then return a end; local n = math.floor(SIM.t / 4); return a + (b - a) * ((n * 7919 % 101) / 100) end end end
os.epoch = function() return (SIM.t + SIM.clkOff + SIM.real) * 1000 end
os.clock = function() return SIM.t end      -- (ticks: the short stop of HOLE is one of the real clock)
local armed = false      -- a wait for one's own timer (FR.idleRest) takes no time here, like sleep(); anything else that waits for events is a mistake
local function simTimer() armed = true; return 1 end
local function simEvent() if armed then armed = false; return "timer", 1 end; error("pullEvent not supported in sim") end
os.startTimer, os.pullEvent = simTimer, simEvent
os.queueEvent = noop
sleep = function() end
keys = { w = 87, s = 83, a = 65, d = 68, q = 81, e = 69, z = 90, x = 88, left = 263, right = 262, up = 265, down = 264,
  r = 82, f = 70, space = 32, backspace = 259, enter = 257, delete = 261, tab = 258, pageUp = 266, pageDown = 267,
  f1 = 290, f2 = 291, f3 = 292, f4 = 293, f5 = 294, f6 = 295, home = 268, ["end"] = 269 }
colors = {}; for i, n in ipairs({ "white", "orange", "magenta", "lightBlue", "yellow", "lime", "pink", "gray", "lightGray", "cyan", "purple", "blue", "brown", "green", "red", "black" }) do colors[n] = math.floor(2 ^ (i - 1)) end
colors.toBlit = function(c) for i = 0, 15 do if c == 2 ^ i then return ("%x"):format(i) end end error("bad colour " .. tostring(c), 2) end
colors.unpackRGB = function(v) return math.floor(v / 65536) % 256 / 255, math.floor(v / 256) % 256 / 255, v % 256 / 255 end
colours = colors
term = monitor
-- fs sandbox. MEMFS=1: the computer's disk is a table in memory, nothing is written anywhere (long series of runs; /tmp is memory too)
local MEM = os.getenv("MEMFS") and {} or nil; SIM.disk = MEM
if not MEM then os.execute("mkdir -p '" .. BOX .. "'") end
local function P_(p) return BOX .. "/" .. p:gsub("^/", "") end
local function N_(p) return "/" .. p:gsub("^/+", ""):gsub("/+$", "") end
local io0 = io
local io = MEM and setmetatable({ open = function(p, mode)      -- for the few files the simulator itself writes into the box
  if p:sub(1, #BOX + 1) ~= BOX .. "/" then return io0.open(p, mode) end
  local n, b = N_(p:sub(#BOX + 2)), {}; return { write = function(_, s) b[#b + 1] = s end, close = function() MEM[n] = table.concat(b) end } end }, { __index = io0 }) or io
-- the plane normally knows its engines' thrust from the last run (/thrust.txt); NO_THRFILE=1 = first start after a change
if os.getenv("FRAMEFILE") then
  local f = io.open(P_("/frame.txt"), "w"); f:write("{ k = " .. os.getenv("FRAMEFILE") .. " }"); f:close()
end
if not os.getenv("NO_THRFILE") then
  local f = io.open(P_("/thrust.txt"), "w"); f:write("{ scale = " .. (os.getenv("THRFILE") or os.getenv("THRX") or 3) .. " }"); f:close()
end
fs = {
  exists = function(p) local f = io.open(P_(p), "r"); if f then f:close(); return true end
    return os.execute("test -d '" .. P_(p) .. "'") == true end,
  open = function(p, mode)
    local f = io.open(P_(p), mode == "a" and "a" or (mode == "w" and "w" or "r")); if not f then return nil end
    return { readAll = function() return f:read("a") end, readLine = function() return f:read("l") end,
      write = function(s) f:write(s) end, writeLine = function(s) f:write(s, "\n") end, close = function() f:close() end, flush = noop }
  end,
  delete = function(p) os.remove(P_(p)) end, move = function(a, b) os.rename(P_(a), P_(b)) end,
  getSize = function(p) if os.getenv("FULLLOG") then return 0 end; local f = io.open(P_(p), "r"); if not f then return 0 end local n = f:seek("end"); f:close(); return n end,
  makeDir = function(p) os.execute("mkdir -p '" .. P_(p) .. "'") end, isDir = function() return false end,
  list = function(p)
    local out = {}
    local h = io.popen("ls -1 '" .. P_(p) .. "' 2>/dev/null")
    if h then for l in h:lines() do out[#out + 1] = l end; h:close() end
    return out
  end, combine = function(a, b) return a .. "/" .. b end,
}
if MEM then
  local function dir(p) local d = N_(p) .. "/"; for k in pairs(MEM) do if k:sub(1, #d) == d then return true end end return false end
  fs.exists = function(p) return MEM[N_(p)] ~= nil or dir(p) end
  fs.open = function(p, mode)
    local n, m = N_(p), (mode or "r"):sub(1, 1)
    if m == "r" then
      if not MEM[n] then return nil end
      local at = 1
      return { readAll = function() local r = MEM[n]:sub(at); at = #MEM[n] + 1; return r end, close = noop,
        readLine = function() if at > #MEM[n] then return nil end; local e = MEM[n]:find("\n", at, true) or #MEM[n] + 1; local r = MEM[n]:sub(at, e - 1); at = e + 1; return r end }
    end
    local b = { m == "a" and MEM[n] or "" }; if n:find("log%.csv$") and not os.getenv("DISK") then return { write = noop, writeLine = noop, close = noop, flush = noop } end
    MEM[n] = b[1]
    return { write = function(s) b[#b + 1] = tostring(s) end, writeLine = function(s) b[#b + 1] = tostring(s) .. "\n" end, flush = function() MEM[n] = table.concat(b) end, close = function() MEM[n] = table.concat(b) end }
  end
  fs.delete = function(p) MEM[N_(p)] = nil end
  if SPEC and SPEC.vt and not os.getenv("NOVT") then      -- a VTOL: its hover part lies on the disk too
    local d = (os.getenv("SIMDIR") or "tools/sim") .. "/../../"; for n, f in pairs({ ["/hover.lua"] = "suite/hover/hover.lua", ["/pp_vert.lua"] = "src/pp_vert.lua" }) do local h = io0.open(os.getenv("OLD_" .. n:match("%w+")) or d .. f, "rb"); MEM[n] = h:read("a"); h:close() end
    SIM.putCraft = function() MEM["/craft.txt"] = SPEC.craftText or textutils.serialize(SPEC.vt) end end
  fs.move = function(a, b) MEM[N_(b)], MEM[N_(a)] = MEM[N_(a)], nil end
  fs.getSize = function(p) return #(MEM[N_(p)] or "") end
  if os.getenv("DISK") then      -- DISK=bytes: what is free when the flight program starts (DISKSET()); the recording is kept, and a full disk refuses to write
    local D, open0 = 1e9, fs.open
    local function used() local u = 0; for _, v in pairs(MEM) do u = u + #v end; return u end
    function DISKSET() if D == 1e9 then D = used() + tonumber(os.getenv("DISK")); DISKBASE = used(); DISKTOP, DISKFULL = DISKBASE, 0 end end
    fs.getFreeSpace = function() return D - used() end
    fs.open = function(p, m)
      local f = open0(p, m); if not f or m == "r" or m == "rb" then return f end
      local close, n = f.close, N_(p); local was = MEM[n] or ""
      f.close = function() close(); DISKTOP = math.max(DISKTOP or 0, used()); if used() > D then MEM[n] = was; DISKFULL = (DISKFULL or 0) + 1; error("Out of space", 0) end end
      return f
    end
  end
  fs.makeDir = noop
  fs.list = function(p) local d, o, seen = N_(p) .. "/", {}, {}; if d == "//" then d = "/" end
    for k in pairs(MEM) do if k:sub(1, #d) == d then local n = k:sub(#d + 1):match("^[^/]+"); if n and not seen[n] then seen[n] = true; o[#o + 1] = n end end end; return o end
end
local function ser(v, ind)
  ind = ind or ""
  if type(v) == "table" then
    local o = { "{\n" }
    for k, x in pairs(v) do
      local key = type(k) == "string" and k:match("^[%a_][%w_]*$") and k or ("[" .. ser(k) .. "]")
      o[#o + 1] = ind .. "  " .. key .. " = " .. ser(x, ind .. "  ") .. ",\n"
    end
    o[#o + 1] = ind .. "}"; return table.concat(o)
  elseif type(v) == "string" then return string.format("%q", v) else return tostring(v) end
end
local function jsonDecode(str)
  local pos = 1
  local function ws() pos = str:find("%S", pos) or #str + 1 end
  local val
  local function strv()
    local e = pos + 1; local out = {}
    while true do
      local c = str:sub(e, e)
      if c == "" then error("json: open string") elseif c == '"' then break
      elseif c == "\\" then out[#out + 1] = str:sub(e + 1, e + 1); e = e + 2 else out[#out + 1] = c; e = e + 1 end
    end
    pos = e + 1; return table.concat(out)
  end
  function val()
    ws(); local c = str:sub(pos, pos)
    if c == "{" then
      local t = {}; pos = pos + 1; ws()
      if str:sub(pos, pos) == "}" then pos = pos + 1; return t end
      while true do
        ws(); if str:sub(pos, pos) ~= '"' then error("json: key") end
        local k = strv(); ws(); if str:sub(pos, pos) ~= ":" then error("json: colon") end; pos = pos + 1
        t[k] = val(); ws()
        local d = str:sub(pos, pos); pos = pos + 1
        if d == "}" then return t elseif d ~= "," then error("json: object") end
      end
    elseif c == "[" then
      local t = {}; pos = pos + 1; ws()
      if str:sub(pos, pos) == "]" then pos = pos + 1; return t end
      while true do
        t[#t + 1] = val(); ws()
        local d = str:sub(pos, pos); pos = pos + 1
        if d == "]" then return t elseif d ~= "," then error("json: array") end
      end
    elseif c == '"' then return strv()
    elseif str:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
    elseif str:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
    elseif str:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
    else
      local n = str:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos); if not n or n == "" then error("json: value at " .. pos) end
      pos = pos + #n; return tonumber(n)
    end
  end
  return val()
end
textutils = { unserializeJSON = function(s) local ok, r = pcall(jsonDecode, s); if ok then return r end return nil, r end, serialize = ser, unserialize = function(s) local f = load("return " .. s); if f then local ok, r = pcall(f); if ok then return r end end end }
-- parallel: only the control loop runs; each waitForAll = one 50 ms game tick
local SCEN = dofile(SCEN_FILE)
-- SCEN.screens = { mon = { top = { 3, 2 }, left = { 1, 1 }, monitor_0 = { 6, 3, basic = true } }, basic = true (a grey computer) }: real screens. The
-- program's own UI task then runs beside the control loop, with events and timers; without it (all older scenarios) nothing here is used.
if SCEN.screens then
  colours = colors
  local HEX, NAT = {}, {}; for i = 0, 15 do HEX[2 ^ i] = ("%x"):format(i); NAT[2 ^ i] = { i / 15, i / 15, i / 15 } end
  local U = { q = {}, tm = {}, id = 0 }; SIM.ui = U
  function U.ev(...) U.q[#U.q + 1] = table.pack(...) end
  -- what a terminal does (TermMethods); calls are counted in o.calls
  local function terminal(w, h, col)
    local o = { w = w, h = h, col = col, calls = 0, fg = 1, bg = 32768, cx = 1, cy = 1, T = {}, F = {}, B = {}, pal = {} }
    for c, v in pairs(NAT) do o.pal[c] = v end
    local M = {}; o.M = M
    function o.wipe() for y = 1, o.h do o.T[y] = (" "):rep(o.w); o.F[y] = HEX[o.fg]:rep(o.w); o.B[y] = HEX[o.bg]:rep(o.w) end end
    local function put(t, f, b)
      local y = o.cy; if y >= 1 and y <= o.h then for i = 1, #t do local x = o.cx + i - 1; if x >= 1 and x <= o.w then
        o.T[y] = o.T[y]:sub(1, x - 1) .. t:sub(i, i) .. o.T[y]:sub(x + 1); o.F[y] = o.F[y]:sub(1, x - 1) .. f:sub(i, i) .. o.F[y]:sub(x + 1); o.B[y] = o.B[y]:sub(1, x - 1) .. b:sub(i, i) .. o.B[y]:sub(x + 1) end end end
      o.cx = o.cx + #t
    end
    M.write = function(t) t = tostring(t); put(t, HEX[o.fg]:rep(#t), HEX[o.bg]:rep(#t)) end
    M.blit = function(t, f, b) assert(#t == #f and #t == #b, "Arguments must be the same length"); put(t, f, b) end
    M.clear = function() o.wipe() end; M.setCursorBlink = function(b) assert(type(b) == "boolean") end
    M.setCursorPos = function(x, y) o.cx, o.cy = math.floor(x), math.floor(y) end; M.getCursorPos = function() return o.cx, o.cy end
    M.getSize = function() return o.w, o.h end; M.isColour = function() return o.col end; M.isColor = M.isColour
    M.setTextColour = function(c) assert(HEX[c], "bad colour"); o.fg = c end; M.setTextColor = M.setTextColour
    M.setBackgroundColour = function(c) assert(HEX[c], "bad colour"); o.bg = c end; M.setBackgroundColor = M.setBackgroundColour
    M.setPaletteColour = function(c, r, g, b) assert(HEX[c], "bad colour"); if not g then r, g, b = colors.unpackRGB(r) end; o.pal[c] = { r, g, b } end; M.setPaletteColor = M.setPaletteColour
    M.getPaletteColour = function(c) return table.unpack(o.pal[c]) end; M.getPaletteColor = M.getPaletteColour
    M.scroll = noop; o.wipe(); return o
  end
  -- a monitor of W x H blocks: size in characters by the formula of ServerMonitor.rebuild
  local function jr(v) return math.max(1, math.floor(v + 0.5)) end
  function U.monitor(W, H, basic)
    local o = terminal(1, 1, not basic); o.W, o.H, o.scale, o.names = W, H, 1, {}
    function o.rebuild() local w, h = jr((o.W - 0.3125) / (o.scale * 6 / 64)), jr((o.H - 0.3125) / (o.scale * 9 / 64))
      if w ~= o.w or h ~= o.h then o.w, o.h = w, h; o.wipe(); for n in pairs(o.names) do U.ev("monitor_resize", n) end end end
    function o.M.setTextScale(v) local k = math.floor(v * 2); assert(k >= 1 and k <= 10, "Expected number in range 0.5-5"); if k / 2 ~= o.scale then o.scale = k / 2; o.rebuild() end end
    function o.M.getTextScale() return o.scale end
    o.rebuild(); return o
  end
  local at = {}; U.at = at
  function U.attach(n, o) at[n] = o; o.names[n] = true; U.ev("peripheral", n) end
  function U.detach(n) if at[n] then at[n].names[n] = nil end; at[n] = nil; U.ev("peripheral_detach", n) end
  function U.resize(n, W, H) at[n].W, at[n].H = W, H; at[n].rebuild() end
  function U.touch(o, x, y) if o.col then for n in pairs(o.names) do U.ev("monitor_touch", n, x, y) end end end      -- a grey one sends nothing
  for n, m in pairs(SCEN.screens.mon or {}) do if not m.same then U.attach(n, U.monitor(m[1], m[2], m.basic)) end end
  for n, m in pairs(SCEN.screens.mon or {}) do if m.same then U.attach(n, at[m.same]) end end; U.q = {}      -- (a second name through a modem)
  local pw, pt = peripheral.wrap, peripheral.getType
  local SD = { top = 1, bottom = 1, left = 1, right = 1, front = 1, back = 1 }
  peripheral.getNames = function() local l = {}; for n in pairs(at) do l[#l + 1] = n end; return l end
  peripheral.getType = function(n) if at[n] then return "monitor" end; if SD[n] and n ~= "front" or tostring(n):find("^monitor_") then return nil end; return pt(n) end
  peripheral.wrap = function(n)      -- the name is looked up at every call, as in the game: a monitor that is gone gives nil
    if not at[n] then if SD[n] and n ~= "front" or tostring(n):find("^monitor_") then return nil end; return pw(n) end
    local t = {}; for k in pairs(at[n].M) do t[k] = function(...) local o = at[n]; if not o then return nil end; o.calls = o.calls + 1; return o.M[k](...) end end; return t
  end
  -- SCEN.screens.far = { ["3,1,0"] = { 3, 2 } or { same = "top" } }: reached through the peripheral router only (no touches, as in the mod's code); U.far
  U.far = {}; if SCEN.screens.far then for k, m in pairs(SCEN.screens.far) do U.far[k] = m.same and at[m.same] or U.monitor(m[1], m[2], m.basic) end
    local w0, t0 = PR.wrap, PR.getType; PR.getType = function(x, y, z) return U.far[x .. "," .. y .. "," .. z] and "monitor" or t0(x, y, z) end
    PR.wrap = function(x, y, z) local o = U.far[x .. "," .. y .. "," .. z]; if not o then return w0(x, y, z) end
      local t = { __ccr_bx = x, __ccr_by = y, __ccr_bz = z }; for k in pairs(o.M) do t[k] = function(...) if o.gone then error("Monitor has been detached", 0) end; o.calls = o.calls + 1; return o.M[k](...) end end; return t end end
  U.own = terminal(51, 19, not SCEN.screens.basic); term = {}; for k, f in pairs(U.own.M) do term[k] = f end
  term.current = function() return U.own.M end; term.nativePaletteColour = function(c) return table.unpack(NAT[c]) end; term.nativePaletteColor = term.nativePaletteColour
  -- the part of the window API that is used here (WINLUA=file: the game's own rom/apis/window.lua)
  window = { create = function(par, wx, wy, w, h, vis)
    local o = terminal(w, h, true); local M, W2 = o.M, {}; local shown = vis ~= false; for c in pairs(NAT) do o.pal[c] = { par.getPaletteColour(c) } end
    local function draw() for y = 1, h do par.setCursorPos(wx, wy + y - 1); par.blit(o.T[y], o.F[y], o.B[y]) end; for c, v in pairs(o.pal) do par.setPaletteColour(c, v[1], v[2], v[3]) end end
    for k, f in pairs(M) do W2[k] = function(...) local a, b, c = f(...); if shown and k ~= "getSize" then draw() end; return a, b, c end end
    W2.getLine = function(y) return o.T[y], o.F[y], o.B[y] end; W2.isColour = function() return par.isColour() end; W2.isColor = W2.isColour
    W2.setVisible = function(v) if v and not shown then shown = v; draw() end; shown = v end; if shown then draw() end; return W2
  end }
  if os.getenv("WINLUA") then
    local d = dofile; local env = setmetatable({ dofile = function() return { expect = noop } end, dofile_ = d, colors = colors, colours = colors }, { __index = _G })
    env.term = term; env.math = setmetatable({ log = function(v, b) return math.log(v, b) end }, { __index = math }); assert(loadfile(os.getenv("WINLUA"), "t", env))(); window = { create = env.create }
  end
  local lf = loadfile; loadfile = function(p, m, e) if p == "/mcdu.lua" then p = os.getenv("MCDU") end; return lf(p, "bt", e or _G) end
  os.startTimer = function(t) if coroutine.running() ~= U.co and U.co then return simTimer() end; U.id = U.id + 1; U.tm[U.id] = SIM.t + t; return U.id end
  os.pullEvent = function() if coroutine.running() ~= U.co and U.co then return simEvent() end; return coroutine.yield() end      -- (the control loop's own wait: see simEvent)
  function U.start(f) U.co = coroutine.create(f); assert(coroutine.resume(U.co)) end
  function U.run()      -- the events of this game tick
    if not U.co then return end
    for id, t in pairs(U.tm) do if SIM.t >= t then U.tm[id] = nil; U.ev("timer", id) end end
    local q = U.q; U.q = {}
    for _, e in ipairs(q) do local ok, err = coroutine.resume(U.co, table.unpack(e, 1, e.n)); if not ok or coroutine.status(U.co) == "dead" then print("UI RESTART: task ended " .. tostring(err)); U.co = nil; return end end
  end
end
if SPEC and SPEC.vt then physics = loadfile((os.getenv("SIMDIR") or "tools/sim") .. "/vt_phys.lua")({ SPEC = SPEC, SIM = SIM, P = P, named = NAMED }); SIM.vt = SPEC.vt end
local DT, tick = 0.05, 0
local out = {}
local function tickHook()
  -- the computer stands still for SIM.lagS seconds while the aircraft flies on
  if SIM.lagS and SIM.lagS > 0 then local n = SIM.lagS; SIM.lagS = 0; for i = 1, math.floor(n / DT) * 2 do physics(DT / 2) end; SIM.t = SIM.t + n end
  for i = 1, 2 do physics(DT / 2) end
  -- the real computer needs two game ticks for each round while it takes off (recorded: 0.10 s, elsewhere 0.05)
  if P.slowTO and _G.FMS and (_G.FMS.M.phase == "TAKEOFF" or _G.FMS.M.liftT) then for i = 1, 2 do physics(DT / 2) end; SIM.t = SIM.t + DT end
  do local h, r = SIM.showH, {}; for i = 1, 8 do r[i] = SIM.engLv(i) end; h[#h + 1] = r; if #h > 60 then table.remove(h, 1) end end
  if SIM.clkOff > 0.001 then SIM.clkOff = math.max(SIM.clkOff - 0.0375, 0)
  elseif os.getenv("HOLE") and _G.FMS and _G.FMS.M.phase == "TAKEOFF" and not SIM.holed and sqrt(SIM.vx ^ 2 + SIM.vz ^ 2) > tonumber(os.getenv("HOLE")) then SIM.holed = true; SIM.clkOff = 0.15 end
  if SIM.tpsNow then SIM.real = SIM.real + DT * (20 / SIM.tpsNow() - 1) end
  SIM.t = SIM.t + DT; if SIM.inSetup then local v = SIM.vx * sin(rad(SIM.psi)) - SIM.vz * cos(rad(SIM.psi)); if math.abs(v) > 0.5 then SIM.rollB = v < 0 end; return end
  tick = tick + 1
  local el = SIM.t - SCEN.t0
  for _, ev in ipairs(SCEN.events) do
    if not ev.done and el >= ev.t then ev.done = true; ev.fn(_G.FMS, SIM, P) end
  end
  if _G.FMS and not SIM.ownFuel and (os.getenv("FUEL0") or os.getenv("OWNFUEL")) and not os.getenv("NOOWN") then SIM.ownFuel = true; _G.FMS.api.FR.set.tank = true end      -- (the own reading of the tanks is off unless it is switched on)
  if SIM.fuelTask then SIM.fuelTask() end; if SIM.aoTask then SIM.aoTask() end
  if SIM.ui and _G.FMS then SIM.ui.run() end
  if SCEN.every then SCEN.every(_G.FMS, SIM, P, el) end
  if tick % 10 == 0 and _G.FMS then
    local F = _G.FMS
    out[#out + 1] = string.format("%6.1f %-8s %-4s/%-5s V%5.1f/%3.0f y%6.1f hT%6.1f vs%+5.1f fpa%+5.1f/%+5.1f p%+5.1f r%+5.1f h%03d a%5.1f el%+.2f thr%.2f xtk%+5.0f wd%5.0f | %s %s",
      el, F.M.phase, F.M.lat, F.M.vert, SIM.V, F.M.spdSel or 0, SIM.y, F.NAV.hTgt or -1, SIM.vy, F.S.fpa, F.T.fpa or 0, SIM.th, SIM.ph, math.floor(SIM.psi), SIM.alpha, SIM.el,
      F.api.FR.thrNow(), F.NAV.xtk or 0, F.NAV.wpDist or 0, F.NAV.wpName or "", F.M.msg or "")
  end
  if el >= SCEN.duration or SIM.crashed then
    if not MEM or os.getenv("SIMOUT") then local f = io0.open(os.getenv("SIMOUT") or (BOX .. "/sim_out.txt"), "w"); f:write(table.concat(out, "\n"), "\n"); f:close() end
    local r = SCEN.report and SCEN.report(_G.FMS, SIM, P) or ""
    print(table.concat(SIM.events, "\n")); print(r)
    os.exit(SIM.crashed and 2 or 0)
  end
end
if os.getenv("SLEEP") then local n = 0; sleep = function(t) if _G.FMS and not SIM.inSetup then for _ = 1, math.max(1, math.floor((t or 0) * 20 + 0.5)) do if SIM.woke then SIM.woke = nil; SIM.wokeN = (SIM.wokeN or 0) + 1; return "woke" end; tickHook() end end end
  local tm = 0; os.startTimer = function(t) tm = t; return 1 end; os.pullEvent = function() return sleep(tm) == "woke" and "pp_wake" or "timer", 1 end; os.queueEvent = function(e) if e == "pp_wake" then SIM.woke = true end end end      -- SLEEP=1: sleep() in the control loop takes time, as in the game
parallel = {
  waitForAll = function(...) for _, f in ipairs({ ... }) do f() end
    if _G.FMS == nil and not SIM.inSetup then return end      -- the program is still starting: the flight has not begun
    tickHook()
    if SIM.offS then coroutine.yield("REBOOT") end end,      -- the computer goes off here, for SIM.offS seconds
  waitForAny = function(first, ui, fuel)
    if SIM.ui then SIM.ui.start(ui) end
    if NT > 0 then local sl = sleep; local co = coroutine.create(fuel); local wake = 0      -- the fuel task beside the control loop
      sleep = function(t) if coroutine.running() == co then coroutine.yield(t) else return sl(t) end end
      SIM.fuelTask = function() if SIM.t >= wake then local ok, t = coroutine.resume(co); wake = SIM.t + (ok and tonumber(t) or 1e9) end end end
    -- add-ons (PP=...): each loop() is a coroutine of its own, with sleep, timers and events. SIM.event("modem_message", ...) sends one to all of them
    local R = _G.FMS and _G.FMS.api.FR.ao
    if R and (#R.list > 0 or os.getenv("EARS")) then      -- EARS=1: the listeners for fuel reports run too
      local run, id, tms = {}, 1000, {}
      local function inAo() local c = coroutine.running(); for _, r in ipairs(run) do if r.co == c then return r end end end
      local sl, pe, pr, st = sleep, os.pullEvent, os.pullEventRaw, os.startTimer
      sleep = function(t) if inAo() then coroutine.yield({ t = SIM.t + math.max(t or 0, 0.05) }) else return sl(t) end end; os.sleep = sleep
      local wa = parallel.waitForAll; parallel.waitForAll = function(...) if not inAo() then return wa(...) end for _, f in ipairs({ ... }) do f() end sleep(0.05) end      -- (an add-on that asks the router waits a tick, the aircraft does not)
      os.startTimer = function(t) if inAo() then id = id + 1; tms[id] = SIM.t + math.max(t or 0, 0.05); return id else return st(t) end end
      local function pull(f) return function(w) if inAo() then return table.unpack(coroutine.yield({ ev = w or true })) else return f(w) end end end
      os.pullEvent, os.pullEventRaw = pull(pe), pull(pr)
      for _, n in ipairs(R.list) do if R.mods[n].loop then run[#run + 1] = { n = n, co = coroutine.create(function() while true do _G.FMS.api.FR.aoCall(n, "loop"); coroutine.yield({ t = SIM.t + 1 }) end end), q = {}, w = { t = 0 } } end end
      if os.getenv("EARS") then for i, f in ipairs(_G.FMS.api.FR.ears) do run[#run + 1] = { n = "ear" .. i, co = coroutine.create(f), q = {}, w = { t = 0 } } end end
      function SIM.event(...) for _, r in ipairs(run) do r.q[#r.q + 1] = { ... } end end
      function SIM.aoTask()
        for i, t in pairs(tms) do if SIM.t >= t then tms[i] = nil; SIM.event("timer", i) end end
        for _, r in ipairs(run) do
          for _ = 1, 50 do
            local w, a = r.w, nil
            if w.t then if SIM.t < w.t then break end
            else repeat a = table.remove(r.q, 1) until not a or w.ev == true or a[1] == w.ev; if not a then break end end
            local ok, nw = coroutine.resume(r.co, a); if not ok then SIM.events[#SIM.events + 1] = "ADD-ON " .. r.n .. " DIED: " .. tostring(nw); r.w = { t = 1e18 } else r.w = nw or { t = SIM.t + 1 } end
          end
        end
      end
    end
    first() end,
}
SIM.t = SCEN.t0 or 1000
SCEN.init(SIM, P)
-- the owner's plane as measured in 13 real flights after its rebuild (tools/idfit.py, 2026-12-22); OLDMODEL=1: as it was before
if not SPEC and (os.getenv("OLDMODEL") or "") == "" then P.elEff, P.qDamp, P.Ma, P.ailEff, P.pDamp = 0.125, 0.2, 0.0066, 0.24, 1.6 end
-- compared with flights 39-55 (work/review/D): the engines push as much as they display (46 m/s2, not 61), drag in the air is 0.12 of p x V (not
-- 0.19), 0.29 is ALL the drag on the wheels (the air was counted twice), the tail trims at 3.4 degrees (not 5.65), and the nose is heavy on the ground
if not SPEC and not OLDSIM and (os.getenv("OLDMODEL") or "") == "" then
  P.thrustMax = 32400 * (tonumber(os.getenv("THRX")) or 3); P.dragK = 210; P.gndDrag = tonumber(os.getenv("GNDDRAG")) or 0.17
  P.K0, P.liftS, P.alpha0, P.Ma, P.qDamp = 552, 0.86, 3.4, 0.0068, 0.3; P.noseW, P.noseV, P.noseQ, P.noseTh = 2.4, 0.048, -0.2, 0.2; P.slowTO = true
  P.gearArm, P.tailStrike = 11, 10
end
-- The ground model for any aircraft, from its own geometry. The main wheels stand mainAft behind the centre of gravity (tail wheel aircraft: ahead,
-- negative) and gndH under it: the weight on them and their drag turn the nose, against the inertia (k2 = pitch inertia / mass). Read from the same
-- recordings of the owner's plane: at 73.5 m/s, with 2 of 11 m/s2 of the weight on the wheels, the nose needs 0.8 of the elevator, and that need
-- goes to nothing in step with the weight on the wheels: their drag is gndDrag x V, but never more than 5.5 times the weight they carry.
function groundOf(aft, h, k2, tailWheel, thLo, thHi)
  P.mainAft, P.gndH, P.gndK2, P.gndMu, P.tailWheel, P.thLo, P.thHi, P.slowTO = aft, h, k2, 5.5, tailWheel, thLo, thHi, true
end
if SPEC and not OLDSIM then
  local aft, lean, tw, z = SPEC.gnd.aft, SPEC.gnd.lean, SPEC.gnd.tw, SPEC.size
  groundOf(aft, P.gearY - 63, SPEC.inertia[1] / P.mass, tw or nil, tw and -deg(math.atan(z.noseH / z.nose)) or 0.5, tw and lean or P.tailStrike)
  if tw then z.tailH = math.max(0.2, z.tailH - z.tail * sin(rad(lean))); z.noseH = z.noseH + z.nose * sin(rad(lean)) end      -- as measured where it stands
elseif os.getenv("OWNGEO") then      -- the owner's plane by the same rule, to compare with its measured numbers (centre of gravity at x = 38.7, wheels at 41)
  groundOf(2.3, 5.86, 895684 / 2106.25, nil, 0.2, P.tailStrike); P.noseW, P.gearArm = nil, nil
end
if (os.getenv("GNDREAL") or "") ~= "" and P.gndK2 then
  GR = { R = 0.96875 }
  function GR.make()
    local g = SPEC and SPEC.gnd or { tw = nil, aft = P.mainAft, other = 38.7 - 5 }; local tw = P.tailWheel; local fm = -g.aft
    local fo = SPEC and SPEC.gnd.other or g.other; local th0 = rad(SPEC and (tw and P.thHi or P.thLo) or 0.12); local H = P.gearY - 63
    local nm, no = SPEC and SPEC.gnd.nm or 2, SPEC and SPEC.gnd.no or 1
    local W = P.mass * P.g; local Lm = W * math.abs(fo) / (math.abs(fo) + (tw and fm or -fm) ); if not tw then Lm = W * fo / (fo - fm) end; local Lo = W - Lm
    local tot = P.gndDrag * P.mass / 1.5; local cm = tonumber(os.getenv("COMP")) or 0.45
    local sm = math.max(tot * nm / (nm + no), math.min(Lm / (400 * cm), 0.9 * tot)); local so = tot - sm      -- alike on every wheel, but none sits on its stop
    local function row(f, s, L) local d = 1.5105 - math.min(L / (400 * s), 0.65); return { f = f, s = s, L = L, h = (H + f * sin(th0) - d) / cos(th0), d = d } end
    local m, o = row(fm, sm, Lm), row(fo, so, Lo); GR.rows = { m, o }; GR.main = 1
  end
end
for k, v in pairs(SCEN.P or {}) do P[k] = v end
for k, v in (os.getenv("PP") or ""):gmatch("(%w+)=([%-%d%.]+)") do P[k] = tonumber(v) end; if tonumber(os.getenv("THRF")) then P.thrustMax = P.thrustMax * tonumber(os.getenv("THRF")) end      -- THRF=0.9: 10 % less push than everybody thinks. PP="noseW=2,noseV=0.06": single values
if SPEC then
  SIM.y = P.gearY; SIM.inSetup = true; SIM.onGround = true
  -- The player: sits in front of the 51 x 19 screen, reads it, looks at the flaps, and clicks (GREY=1: a grey computer, keys only; TOUCH=1: a 3x2
  -- golden monitor on top). OOPS=n: presses wrong buttons now and then. LAZY=1: all is right, whatever it looks like. SIZES=enter: takes the estimates.
  -- LATE=1: routers, wheels and flaps are built while the setup already runs. Reads take a game tick and answer with events, as in the game (SYNC=1: at once).
  -- KILLSETUP=s: Ctrl+T after s seconds (KILLHOW=power: switched off there, then on again). ANSWERS=file: SETUP_ANSWERS instead of a player.
  if not MEM then error("this harness needs MEMFS=1") end
  do local f = io0.open(FMS_FILE); MEM["/fms.lua"] = f:read("a"); f:close() end
  local E = os.getenv; local T0, KILL, OOPS = SIM.t, tonumber(E("KILLSETUP") or 0), tonumber(E("OOPS") or 0); math.randomseed(OOPS)
  local Qe, tm, id, taps, wrong = {}, {}, 0, 0, 0
  local function ev(...) if #Qe < 256 then Qe[#Qe + 1] = table.pack(...) end end      -- the game keeps no more than 256
  local function screen(w, h, col) local o = { t = {}, x = 1, y = 1 }
    for y = 1, h do o.t[y] = (" "):rep(w) end
    o.M = { blit = function(t, f, b) assert(#t == #f and #t == #b); if o.y >= 1 and o.y <= h and o.x >= 1 then o.t[o.y] = (o.t[o.y]:sub(1, o.x - 1) .. t .. o.t[o.y]:sub(o.x + #t)):sub(1, w); if o.c then o.c[o.y] = o.c[o.y] or {}; for i = 1, #t do o.c[o.y][o.x + i - 1] = f:sub(i, i) .. ":" .. b:sub(i, i) end end end; o.x = o.x + #t end,
      setCursorPos = function(x, y) o.x, o.y = x, y end, getCursorPos = function() return o.x, o.y end, getSize = function() return w, h end, clear = function() for y = 1, h do o.t[y] = (" "):rep(w) end end, isColour = function() return col end, isColor = function() return col end,
      setBackgroundColor = noop, setTextColor = noop, setCursorBlink = noop, setTextScale = noop, getTextScale = function() return 1 end, write = noop }
    return o end
  local own = screen(51, 19, not E("GREY")); term = own.M; local mon = E("TOUCH") and screen(57, 24, true); local face = mon or own
  local pt, pw, pf, cy = peripheral.getType, peripheral.wrap, peripheral.find, coroutine.yield
  peripheral.getType = function(n) if n == "top" and mon then return "monitor" end; if n == "left" or n == "right" then return nil end return pt(n) end
  peripheral.wrap = function(n) if n == "top" and mon then return mon.M end return pw(n) end
  if E("LATE") then
    peripheral.find = function(k) if SIM.t - T0 < (k == "redstone_router" and 9 or 5) then return nil end return pf(k) end
    SPEC.hide = function(x, y, z, p) if not p then return end; local t = SIM.t - T0; return p.ty == "wheel_mount" and t < 70 or p.ty:find("flap") and t < 100 end
  end
  if E("NOSABLE") then local keep, f = sublevel, peripheral.find; peripheral.find = function(k) if SIM.t - T0 < 6 then sublevel = nil else sublevel = keep end return f(k) end end      -- the mod CC: Sable is not there at first
  if E("NAME") then sublevel.getName = function() return E("NAME") end end
  -- reads: 180 in a game tick
  local nr, task, tid = 0, {}, 0
  local ty, fast = PR.getType, {}; PR.getType = function(...) nr = nr + 1; if nr % 180 == 0 and E("SYNC") then tickHook() end return ty(...) end
  if not E("SYNC") then
    local function slow(o, k) local f = o[k]; fast[#fast + 1] = function() o[k] = f end; o[k] = function(...) tid = tid + 1; local me, a = tid, table.pack(...); task[#task + 1] = { me, f, a }
      while true do local e = table.pack(cy("task_complete")); if e[1] == "terminate" then error("Terminated", 0) end
        if e[1] == "task_complete" and e[2] == me then if not e[3] then error(e[4], 0) end return table.unpack(e, 4, e.n) end end end end
    slow(PR, "getType"); slow(PR, "wrap"); slow(RR, "setRedstone"); slow(RR, "clearAll"); slow(sublevel, "getMass"); slow(sublevel, "getLinearVelocity"); slow(sublevel, "getCenterOfMass")
  end
  os.startTimer = function(t) id = id + 1; tm[id] = SIM.t + t; return id end; os.cancelTimer = function(i) tm[i] = nil end
  os.pullEventRaw = function(f) return cy(f) end; os.reboot = function() SIM.rebooted = true end
  local z, page0, since, last, tries, back = SPEC.size, nil, 0, 0, 0, false
  local pics = 0; if E("SETUPSHOT") then face.c = {} end      -- SETUPSHOT=dir: every page as it was tapped, with its colours (tools/book/cells.py)
  local function pic(k) pics = pics + 1; local o = assert(io0.open(("%s/shot_s%02d_%s"):format(E("SETUPSHOT"), pics, k), "w")); for y, l in ipairs(face.t) do local L = {}; for x = 1, #l do L[x] = l:byte(x) .. ":" .. (face.c[y] and face.c[y][x] or "0:f") end; o:write(table.concat(L, " "), "\n") end; o:close() end
  local function press(k)
    if face.c then pic(k) end; taps = taps + 1; last = SIM.t; local s = "[" .. (k == "enter" and "Enter" or k:upper()) .. "]"
    for y, l in ipairs(face.t) do local x = l:find(s, 1, true); if x then
      if E("GREY") then if k == "enter" then ev("key", keys.enter, false) else ev("key", 0, false); ev("char", k) end
      elseif mon then ev("monitor_touch", "top", x + 1, y) else ev("mouse_click", 1, x + 1, y); ev("mouse_up", 1, x + 1, y) end
      return true end end
  end
  local function moving() local n, L = 0, {}; for _, v in ipairs(SPEC.surf) do if math.abs(SPEC.te(v)) > 0.5 then n = n + 1; L[n] = v end end return n, L end
  local function decide(txt)      -- the right button
    local n, L = moving()
    if txt:find("THAT IS ALL") then
      local w, f = txt:match("(%d+) wheels"), txt:match("(%d+) flap bearings")
      if tonumber(w) == #SPEC.wheels and tonumber(f) == #SPEC.surf or E("LAZY") then return "y" end
      return txt:find("SOMETHING IS MISSING") and "m" or nil
    elseif txt:find("%[P%] PUSH") then return "p"
    elseif txt:find("A propeller does not push") or txt:find("The propeller at") and txt:find("did not move") then      -- SETUPBAD="1:1=over": so at the setup (SIM.propBad). FIX=1: put right after the first warning, else flown as it is
      if SIM.t - (SIM.oddT or -9) > 2 then io0.write("SETUP SAYS " .. txt:gsub("%s+", " ") .. "\n") end; SIM.oddT = SIM.t
      if E("FIX") then SIM.propBad = {}; return "enter" end; return txt:find("%[G%]") and "g" or "enter"
    elseif txt:find("Which way did it roll") then return SIM.rollB and "t" or "n"
    elseif txt:find("How big are the propellers") then
      if not SIM.asked then SIM.asked = true; io0.write("SETUP ASKS FOR THE SIZE\n") end
      if E("SIZES") == "enter" then return "y" end
      local dx = mon and 3 or 0
      for i, e in ipairs(SPEC.engines) do for c, k in ipairs({ "n", "sails" }) do local y = (mon and 2 or 0) + 5 + i; local v, w = tonumber(face.t[y]:sub((c == 1 and 16 or 34) + dx, (c == 1 and 18 or 37) + dx)), e.prop[k]
        if v and w and v ~= w then taps = taps + 1; local x = (c == 1 and (v < w and 25 or 21) or (v < w and 43 or 39)) + dx
          if E("GREY") then for _ = 1, 12 do if face.t[y]:sub(c == 1 and 15 or 33, c == 1 and 15 or 33) == ">" then break end; ev("key", keys.down, false); return true end; ev("key", v < w and keys.right or keys.left, false)
          elseif mon then ev("monitor_touch", "top", x, y) else ev("mouse_click", 1, x, y) end; return true end end end
      return "y"
    elseif txt:find("is this right%?") then
      if E("LAZY") then return "y" end
      local ax = txt:find("NOSE UP") and "pitch" or txt:find("FLAPS DOWN") and "flap" or txt:find("ROLL RIGHT:") and "roll" or "yaw"; local map = {}; for y = 4, 14 do map[y - 3] = face.t[y]:sub(1, 28) end
      local _, marks = table.concat(map):gsub("[%^v<>]", ""); if n == 0 then return "n" end
      local good, bad, odd = 0, 0, 0
      for _, v in ipairs(L) do if (v.yaw ~= nil) ~= (ax == "yaw") or (v.flap ~= nil) ~= (ax == "flap") then odd = odd + 1 elseif SPEC.angle(v, ax) > 0 then good = good + 1 else bad = bad + 1 end end
      if marks > n then odd = odd + 1 end
      return odd == 0 and bad == 0 and "y" or odd == 0 and good == 0 and "w" or "s"
    elseif txt:find("look at the one that moved") then
      if n == 0 then return "n" end; local v = L[1]; if not (v.pitch or v.roll or v.yaw or v.flap) then return "x" end
      local up = SPEC.te(v) > 0; return v.yaw and (up and "r" or "l") or up and "u" or not v.yaw and "d"
    elseif txt:find("Which flaps stand out") then local all = 0; for _, v in ipairs(SPEC.surf) do if v.pitch or v.roll or v.yaw or v.flap then all = all + 1 end end
      return n == 0 and "n" or n >= all and "a" or "s"
    elseif txt:find("does it stand out") then return n > 0 and "y" or "n"
    elseif txt:find("Is this about right") then
      if E("SIZES") == "enter" then return "y" end
      for i, k in ipairs({ "span", "tipH", "tail", "tailH", "nose", "noseH" }) do local v = tonumber(face.t[(mon and 2 or 0) + 5 + i]:sub(37 + (mon and 3 or 0), 41 + (mon and 3 or 0))); local st = i % 2 == 0 and 0.5 or 1
        if v and math.abs(v - z[k]) > st / 2 + 0.01 then local x = (v < z[k] and 48 or 44) + (mon and 3 or 0); taps = taps + 1; local y = 5 + i + (mon and 2 or 0)
          if E("GREY") then for _ = 1, 6 do if face.t[y]:find("^ >") then break end; ev("key", keys.down, false); return true end; ev("key", v < z[k] and keys.right or keys.left, false)
          elseif mon then ev("monitor_touch", "top", x, y) else ev("mouse_click", 1, x, y) end; return true end end
      return "y"
    elseif txt:find("hangs on a cable") then return E("CABLE") or "n"
    elseif txt:find("Show the instruments there") then io0.write("SETUP ASKS FOR THE MONITOR\n"); return E("FARYES") or "y"
    elseif txt:find("%] DONE") then return "enter"
    elseif txt:find("will not be used") then
      local x, no = 0, 0; for y = 4, 14 do local _, c = face.t[y]:sub(1, 28):gsub("X", ""); x = x + c end; for _, v in ipairs(SPEC.surf) do if not (v.pitch or v.roll or v.yaw or v.flap) then no = no + 1 end end
      return x > no and "e" or "y"
    elseif txt:find("LEAVE IT OUT") then tries = tries + 1; return tries % 2 == 0 and "l" or "enter"
    elseif txt:find("EACH FLAP AGAIN") or txt:find("ONE BY ONE") then tries = tries + 1; return txt:find("ONE BY ONE") and tries % 2 == 0 and "o" or "enter"
    elseif txt:find("TRY AGAIN") or txt:find("%] OK") then return "enter" end
  end
  local function player()
    local txt = table.concat(face.t, "\n"); local b = ""; for w in txt:gmatch("%[%w+%] %u+") do b = b .. w end; local p = face.t[mon and 4 or 2] .. b
    if p ~= page0 then page0, since = p, SIM.t end
    if SIM.t - since < 1.3 or SIM.t - last < 0.25 then return end
    if SIM.t - last < 1 and not txt:find("Is this about right") then return end
    local k = decide(txt); if not k or k == true then return end
    if back then back = false; if txt:find("%[B%] BACK") then press("b"); return end end
    if OOPS > 0 and wrong < 12 and math.random() < 0.35 then      -- the wrong button; a wrong "all right" is noticed on the next page
      local B = {}; for w0 in txt:gmatch("%[(%w+)%] ") do local w = w0:lower(); if w ~= k and w ~= "q" then B[#B + 1] = w end end
      if #B > 0 then local w = B[math.random(#B)]; wrong = wrong + 1; back = w == "y" and txt:find("is this right%?") ~= nil or w == "x" or w == "l" and txt:find("LEAVE") ~= nil
        if (w == "x" or w == "u" or w == "d" or w == "l" or w == "r") and txt:find("look at the one") then back = true end; press(w); return end
    end
    press(k)
  end
  local setup_ = assert(loadfile(E("SETUP") or (E("SIMDIR") or "tools/sim") .. "/../../src/setup.lua"))
  if E("ANSWERS") then SETUP_ANSWERS = dofile(E("ANSWERS")); SETUP_ANSWERS.truth = { moving = moving, SPEC = SPEC } end
  local arg1, killed = E("SETUPARG"), nil
  for k, w in (E("SETUPBAD") or ""):gmatch("(%d+:%d+)=(%a+)") do SIM.propBad[k] = w end
  if E("PRE") then local f = assert(io0.open(E("PRE"))); local t = f:read("a"); f:close(); local P0 = assert(load("return " .. t:gsub("^%s*return%s*", "")))()      -- /aircraft.txt is there already (MUT: changed first)
    P0.check = true; if E("MUT") then assert(load("local P = ... " .. E("MUT")))(P0) end; MEM["/aircraft.txt"] = textutils.serialize(P0) end
  for n, v in (E("STALE") or ""):gmatch("([%w_]+)=(%b{})") do MEM["/" .. n .. ".txt"] = v end      -- STALE="frame={...} fms_cfg={...}": left over from the time before this setup
  local function go(a)
    local co = coroutine.create(function() return setup_(a) end); local r = table.pack(coroutine.resume(co))
    while coroutine.status(co) ~= "dead" do
      if #Qe == 0 then
        tickHook(); for i, t in pairs(tm) do if SIM.t >= t then tm[i] = nil; ev("timer", i) end end
        local L = task; task = {}; for _, j in ipairs(L) do local a = table.pack(pcall(j[2], table.unpack(j[3], 1, j[3].n))); ev("task_complete", j[1], table.unpack(a, 1, a.n)) end
        if KILL > 0 and SIM.t - T0 >= KILL then KILL = 0; killed = true; if E("KILLHOW") == "power" then return false, "POWER" end; ev("terminate") end
        if not E("ANSWERS") then player() end
        if SIM.t - T0 > (tonumber(E("SETUPMAX")) or 3000) then return false, "NEVER ENDS at: " .. table.concat(face.t, "\n") end
      else local e = table.remove(Qe, 1); local f = r[2]
        if f == nil or f == e[1] or e[1] == "terminate" then r = table.pack(coroutine.resume(co, table.unpack(e, 1, e.n))) end end
    end
    return table.unpack(r, 1, r.n)
  end
  local pr = print; print = noop
  local ok, prof = go(arg1); print = pr; if not killed then for _, f in ipairs(fast) do f() end end
  if E("DUMP") and MEM["/aircraft.txt"] then local f = io0.open(E("DUMP"), "w"); f:write(MEM["/aircraft.txt"]); f:close() end
  if E("SETUPLOG") then print(MEM["/setup.log"] or "no log") end
  if E("FARMON") then local L = MEM["/aircraft.txt"] and (assert(load("return " .. MEM["/aircraft.txt"]:gsub("^%s*return%s*", "")))().monitors) or {}; print("SETUP MONITORS " .. #L .. (L[1] and (" at %d,%d,%d"):format(L[1][1], L[1][2], L[1][3]) or "")) end
  if E("SETUPLOG") or E("SETUPONLY") then local d = {}; for k, v in pairs(MEM) do if k ~= "/fms.lua" and k ~= "/thrust.txt" then d[#d + 1] = k end end; table.sort(d); print("DISK " .. table.concat(d, " ")) end
  print(("SETUP: %s, %d taps, %.0f s, %d wrong, rebooted %s"):format(ok and prof and "done" or "NOT DONE " .. tostring(prof), taps, SIM.t - T0, wrong, tostring(SIM.rebooted)))
  if killed or not (ok and prof) then
    local function st(h) local m, d = 0, SPEC.deflect(); for _, v in pairs(SIM.thrLv) do m = math.max(m, v) end
      print(("%s: engines at %s of 15, flaps pitch %.1f roll %.1f yaw %.1f"):format(h, tostring(m), d.pitch, d.roll, d.yaw)) end
    st("SETUP STOPPED (" .. tostring(prof) .. ")"); if E("KILLHOW") == "power" then print("run file " .. tostring(MEM["/setup.run"] ~= nil)); KILL = 0; go("off"); for _, f in ipairs(fast) do f() end; st("SWITCHED ON AGAIN") end
    os.exit(ok and prof and 0 or 4)
  end
  do      -- is the profile right? every entry must move its flap the way it says
    local badE, n = {}, 0
    for ax, L in pairs(prof.surfaces) do local M = {}
      for _, e in ipairs(L) do local k = e[1] .. "," .. e[2] .. "," .. e[3]; M[k] = M[k] or {}; table.insert(M[k], e) end
      for k, es in pairs(M) do n = n + 1; RR.clearAll(); for _, e in ipairs(es) do RR.setRedstone(e[1], e[2], e[3], e.pos, 15) end
        local c, m = moving(); if c ~= 1 or SPEC.angle(m[1], ax) < 0.5 or not m[1][ax] then badE[#badE + 1] = ax .. " " .. k .. (c == 0 and " dead" or " wrong") end end
      for _, v in ipairs(SPEC.surf) do if v[ax] then v.want = true end end
      local w = 0; for _, v in ipairs(SPEC.surf) do if v[ax] then w = w + 1 end end; local have = 0; for _ in pairs(M) do have = have + 1 end
      if have ~= w then badE[#badE + 1] = ("%s has %d of %d"):format(ax, have, w) end
    end
    if not prof.surfaces.flap then for _, v in ipairs(SPEC.surf) do if v.flap then badE[#badE + 1] = "flaps not found"; break end end end
    RR.clearAll(); print("WIRING: " .. (#badE == 0 and "right" or "WRONG " .. table.concat(badE, "; ")) .. (prof.frameK ~= SPEC.fwd and " NOSE WRONG" or ""))
  end
  if E("SETUPONLY") then os.exit(0) end
  PR.getType = ty; peripheral.getType, peripheral.wrap, peripheral.find, SPEC.hide = pt, pw, pf, nil; term = monitor; MEM["/fms.lua"] = nil
  os.startTimer, os.pullEvent = simTimer, simEvent; os.pullEventRaw = nil; os.reboot = nil
  sleep = function() end; SIM.inSetup = nil; SIM.prof = prof
  for _, k in ipairs({ "vx", "vy", "vz", "p", "q", "r", "x", "z", "ph" }) do SIM[k] = 0 end
  SCEN.t0 = SIM.t; SCEN.init(SIM, P); SIM.y = SCEN.keepY and SIM.y or P.gearY + (SIM.groundH and SIM.groundH(SIM.x, SIM.z) or 0); SIM.ghPrev = nil
end
-- SIM.offS = seconds (set by a scenario): the computer is switched off there and starts again that much later, with the files as they are.
-- The aircraft flies on meanwhile, surfaces and engines as they were left (OFFTHR=0: the engines go to nothing without the computer).
-- SIM.torn = function(): called while it is off, to cut files short.
if os.getenv("PP") then
  -- PP="link,voice": these add-ons are on the computer (from PPDIR, else src/pp_NAME.lua)
  local function pp(p) local n = tostring(p):match("^/pp_(%w+)%.lua$"); if n and ("," .. (os.getenv("PP") or "") .. ","):find("," .. n .. ",", 1, true) then return (os.getenv("PPDIR") or (os.getenv("SIMDIR") or "tools/sim") .. "/../../src") .. "/pp_" .. n .. ".lua" end end
  local fe = fs.exists; fs.exists = function(p) return pp(p) ~= nil or fe(p) end
  do local fo = fs.open; fs.open = function(p, m) local q = pp(p); if q and tostring(m):sub(1, 1) == "r" then local h = assert(io.open(q, "rb")); return { readAll = function() return h:read("a") end, close = function() h:close() end } end; return fo(p, m) end end      -- (a packed one reads itself)
  do local lf = loadfile; loadfile = function(p, m, e) return lf(pp(p) or p, m, e) end end
end
if SIM.putCraft then SIM.putCraft(); local lf = loadfile; loadfile = function(p, m, e) if p == "/hover.lua" or p == "/pp_vert.lua" then return load(MEM[p], "@" .. p, "t", e or _G) end; return lf(p, m, e) end end
while true do
  local run = function() dofile(FMS_FILE) end
  if os.getenv("LEVFAR") then local f = io0.open(FMS_FILE); local t, n = f:read("a"):gsub('throttleLever = "front"', "throttleLever = { " .. os.getenv("LEVAT") .. " }"); f:close(); assert(n == 1); run = assert(load(t, "@fms.lua")) end      -- the lever away from the computer
  local co = coroutine.create(run)
  local ok, what = coroutine.resume(co)
  if not ok then print("PROGRAM STOPPED: " .. tostring(what)); print(table.concat(SIM.events, "\n")); if SCEN.stopped then print(SCEN.stopped(SIM, what)) end; os.exit(3) end
  if what ~= "REBOOT" then break end
  if os.getenv("OFFTHR") == "0" then for i in pairs(SIM.thrLv) do SIM.thrLv[i] = 0; if SIM.prop[i] then SIM.prop[i].set = 0 end end end
  for i = 1, math.floor(SIM.offS / DT) * 2 do if not SIM.crashed then physics(DT / 2) end end
  SIM.t = SIM.t + SIM.offS; SIM.offS = nil; SIM.fuelTask = nil; SIM.aoTask = nil; SIM.boots = (SIM.boots or 0) + 1
  if SIM.torn then SIM.torn(BOX) end
end
