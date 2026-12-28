-- ============================================================================
--  Protopilot (formerly AeroFMS) : fly-by-wire + autopilot + FMS for the Create Aeronautics airliner
--  LNAV / VNAV / APPR (LOC+GS) / AUTOLAND / full-auto gate-to-gate
--  State from cc_sable (world pose, velocity), actuators via CC Relative Routing
-- ============================================================================
local VERSION = "1.0"

local abs, sqrt, sin, cos, atan2, asin, rad, deg, min, max, floor =
  math.abs, math.sqrt, math.sin, math.cos, math.atan2, math.asin, math.rad, math.deg, math.min, math.max, math.floor
local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end
local function wrap180(a) return (a + 180) % 360 - 180 end
-- The time of the game: os.clock counts its ticks, 0.05 s each. An aircraft moves just as far with every tick, however long the tick takes. By the real clock everything
-- here ran twice as fast as the aircraft on a server with 10 ticks a second: turn rates came out half as big, and it swung itself out of the sky.
-- (starts at the real time, so that what is saved with a date stays right. Across a restart only the real clock counts: FR.wall)
local now; do local d = os.epoch("utc") / 1000 - os.clock(); now = function() return os.clock() + d end end
local function round(v) return floor(v + 0.5) end

-- The power can go while a file is written. The new text is written next to the old one, and the old one stays as .bak. A file that is
-- missing: the power went between the two moves, .tmp is the new one. A file that cannot be read: .tmp, else .bak (LOST: said at the start).
local LOST = {}
local function loadT(path, def)
  local function get(p)      -- nil = no such file, false = damaged
    local ok, f = pcall(fs.open, p, "r"); if not fs.exists(p) or not ok or not f then return nil end
    local ok2, t = pcall(function() local q = f.readAll(); f.close(); return textutils.unserialize(q or "") end)
    return ok2 and type(t) == "table" and t or false
  end
  local t = get(path); if t then return t end
  local new = get(path .. ".tmp") or t == false and get(path .. ".bak") or nil
  if t == false then
    LOST[path] = new and "OLD" or "GONE"
    pcall(function() if fs.exists(path .. ".bad") then fs.delete(path .. ".bad") end; if new then fs.delete(path) elseif path ~= "/aircraft.txt" then fs.move(path, path .. ".bad") end end)
  end
  if new and not fs.exists(path) then pcall(function() local f = fs.open(path, "w"); f.write(textutils.serialize(new)); f.close() end) end
  return new or def
end
local function saveT(path, t)
  local txt = textutils.serialize(t)
  local function put() local f = fs.open(path .. ".tmp", "w"); f.write(txt); f.close() end
  -- the disk is full: the flight recorder goes first. If that does not help the old file stays (an error here would stop the control loop)
  if not pcall(put) then pcall(fs.delete, "/log.old"); pcall(fs.delete, "/log.csv"); if not pcall(put) then LOST.full = LOST.full or {}; LOST.full[path] = true; pcall(fs.delete, path .. ".tmp"); return end end
  -- (a small file that still fits says nothing about the big one that did not: the two took turns, and filled the message page)
  local q = LOST.full; if q then q[path] = nil; if next(q) == nil or fs.getFreeSpace and (tonumber(fs.getFreeSpace("/")) or 0) > 25000 then LOST.full = nil end end
  if fs.exists(path) then if fs.exists(path .. ".bak") then fs.delete(path .. ".bak") end; fs.move(path, path .. ".bak") end
  fs.move(path .. ".tmp", path)
end

-- ---------------------------------------------------------------- config ---
local CFG = {
  router = "peripheral_router_0", rsrouter = "redstone_router_0",
  -- peripheral-router offsets
  engines    = { { 37, -1, 6 }, { 37, -1, -10 } },
  wheelBrakes = false,                -- the computer does not use the wheel brakes: drag stops the plane
  noseWheel  = { 5, -4, -1 },
  mainWheels = { { 41, -3, -6 }, { 41, -3, -5 }, { 41, -3, 3 }, { 41, -3, 4 } },
  -- optical distance sensors looking down: under the nose, under the tail, under each wing tip (right = -z)
  -- (the four optical distance sensors at nose 2,-2,-1 / tail 68,-2,-1 / wing tips 45,0,-40 and 45,0,38 are no longer read)
  distPark = { nose = 3.22, tail = 2.86, wr = 5.07, wl = 4.90 },     -- height over the ground when parked: nose, tail, wing tips
  geom = { nose = 36.0, tail = 30.2, tipBack = 7.0 },                -- metres from the reference point: nose station ahead, tail station behind, wing tips behind
  parkPitch = 0.31, tailArm = 32, tailSensBack = 5, halfSpan = 39.5,                      -- metres: main gear -> tail end, sensor -> tail end, centre -> wing tip
  typewriter = { 1, 1, -3 },
  fuelBox    = { x0 = 40, x1 = 60, y = -1, z0 = -3, z1 = 4 },
  -- steam plant that drives every control surface (boiler + 9 liquid blaze burners)
  steam = { burnerTank = { 64, -1, -3 }, waterTank = { 62, -1, -3 }, boiler = { 62, 0, -2 },
            burners = { x0 = 62, x1 = 64, y = -1, z0 = -2, z1 = 0 }, probe = { 67, 2, -4 } },
  throttleLever = "front",
  -- redstone-router offsets. pos = nose-up / roll-right / yaw-right
  surfaces = {
    pitch = { { 67, 2, -2, pos = "west", neg = "east" }, { 67, 2, 4, pos = "east", neg = "west" } },
    roll  = { { 43, 0, -28, pos = "west", neg = "east" }, { 43, 0, 30, pos = "west", neg = "east" } },
    yaw   = { { 67, 4, 1, pos = "west", neg = "east" } },   -- verified by taxi test
  },
  -- the same surfaces when the plane lies a quarter turn round inside its physics body (frameK odd, see FR):
  -- the flap bearings then take their signals on other faces. Found 2026-12-21 by signalling each face while
  -- parked and reading which input of the bearing lit up; the direction (pos/neg) follows from the old faces
  -- by the bearing's own left/right inputs and is NOT yet proven in flight.
  surfacesQ = {
    pitch = { { 67, 2, -2, pos = "up", neg = "down" }, { 67, 2, 4, pos = "down", neg = "up" } },
    roll  = { { 43, 0, -28, pos = "up", neg = "down" }, { 43, 0, 30, pos = "up", neg = "down" } },
    yaw   = { { 67, 4, 1, pos = "north", neg = "south" } },
  },
  sign = { pitch = 1, roll = 1, yaw = 1 },   -- flipped by in-flight verification if needed
  gearOffset = 5.86,      -- COM height above wheel contact when parked
  groundY    = 63,        -- default terrain (superflat)
  -- speeds (m/s = blocks/s)
  Vr = 48, V2 = 65, Vclb = 85, Vcrz = 85, Vdes = 85, Vapp = 88, Vtaxi = 6,
  crzAlt = 140,           -- absolute Y (air pressure falls off fast above ~200)
  flapTO = 8, flapApp = 0, maxPitchGnd = 4.2,
  maxBank = 22, maxBankApp = 20, alphaRef = 11.0, Vref = 65, pRef = 0.97, maxPitch = 18, minPitch = -10,
  -- Sable wing physics (decoded): lift = p * V * N * (0.475 + 0.75 sin(alpha)); N learned in flight
  liftN = 610, liftA = 0.475, liftB = 0.75, maxAlpha = 20, ailEff = 0.0289, pDamp = 0.383, elEff = 0.0738, elMa = 0.00642, elC = 2.157,
  gsDeg = 2.5, tch = 3, aimDist = 80, fafDist = 2500, ifDist = 9000, flareH = 20, flapOff = { [0] = 0, [8] = 0, [15] = 0 },
  climbFpa = 7, descFpa = 3.0, ceiling = 230, alphaProt = 15,
  thrTOGA = 1.0, thrMax = 1.0, thrIdle = 0,
  massG = 23166, thrustMax = 43200,  -- mass*g, total thrust @ 100% (thrust values are rescaled by thrApply below)
  -- The control laws were tuned with the mod's default thrusters on lava: 14 580 kN per engine at full power.
  -- thrScale = how many times that the engines give now (read from the engines themselves, see FR.thrProbe).
  -- togaX = the most takeoff / climb thrust the computer uses, in units of the tuned thrust. 1 = it flies exactly
  -- as tested whatever the engines can give (at twice the thrust the plane is past 88 m/s before the nose is up).
  thrScale = 1, thrRef = 14580, togaX = 1, taxiVmax = 16,
  gains = {
    Kth = 1.2,  qmax = 6,       -- pitch angle -> rate (1/s), deg/s
    Kq = 0.10, Kqi = 0.04,      -- pitch rate -> elevator
    Kphi = 1.0, pmax = 10,      -- bank -> roll rate
    Kp = 0.15, Kpi = 0.03,      -- roll rate -> aileron (plus model feed-forward)
    Kbeta = 0.06, Kr = 0.05,    -- yaw damper
    Kgam = 0.25, Kgami = 0.12, Kgd = 0,     -- fpa error -> flight-path rate (1/s), integral
    Kh = 0.08,                  -- altitude error -> vs (1/s)
    Kv = 0.05, Kvi = 0.012,     -- speed -> thrust
    Kxtk = 2.5, xtkMax = 40,    -- cross track (deg per block), intercept clamp
    Ktrk = 1.0,                 -- track error -> bank
    Ksteer = 0.06, KsteerX = 0.05,
  },
}
-- The numbers above describe the first aircraft Protopilot flew. Any other aircraft brings its own in /aircraft.txt
-- (written by the setup program): parts, dimensions, how strongly the controls answer. What it leaves out stays.
CFG.gains0 = {}; for k, v in pairs(CFG.gains) do CFG.gains0[k] = v end
CFG.ref = { ailEff = CFG.ailEff, elEff = CFG.elEff, mass = 2106.25 }     -- what the gains above were tuned for
do
  local ac = loadT("/aircraft.txt", nil)
  -- (without it this program would fly the aircraft with the parts and wiring of the first one)
  if not ac and LOST["/aircraft.txt"] then error("The file /aircraft.txt, which says how this aircraft is built, is damaged. Type  setup  and answer its questions again.", 0) end
  if ac then
    -- parts the profile does not name do not exist on that aircraft
    for _, k in ipairs({ "steam", "fuelBox", "typewriter", "throttleLever", "surfacesQ" }) do if ac[k] == nil then CFG[k] = nil end end
    for k, v in pairs(ac) do
      if k == "gains" then for g, x in pairs(v) do CFG.gains[g] = x; CFG.gains0[g] = x end else CFG[k] = v end
    end
    CFG.profile = ac.name or "AIRCRAFT"
  end
end
local saved = loadT("/fms_cfg.txt", nil)
if saved then for k, v in pairs(saved) do CFG[k] = v end end
-- pilot-entered performance values (MCDU PERF page)
local PERFKEYS = { "Vr", "V2", "Vclb", "Vcrz", "Vdes", "Vapp", "climbFpa", "descFpa", "maxBank", "crzAlt" }
for k, v in pairs(loadT("/fms_perf.txt", {})) do CFG[k] = v end
local LEARN = loadT("/fms_learn.txt", {})
-- lift constant learned per air-pressure band (index = round(p*20), i.e. 0.05 steps)
local NP = type(LEARN.NP) == "table" and LEARN.NP or {}
for i = 8, 20 do NP[i] = type(NP[i]) == "number" and NP[i] > 0 and NP[i] < 1e6 and NP[i] or 535 * (CFG.profile and (CFG.mass or 2106.25) / 2106.25 or 1) end   -- starting value: lift is proportional to air pressure (real flight up to y=600, 2026-12-22: 535 +-30 from p=0.55 to 0.9)
LEARN.NP = NP
local function liftNat(p)
  local f = clamp(p * 20, 8, 20); local i = floor(f); local t = f - i
  return NP[i] + ((NP[i + 1] or NP[i]) - NP[i]) * t
end
-- Wing blocks are not all alike: some carry without any angle (sails, wing blocks), symmetric ones only with it, and mods have their own numbers. So the share
-- of both is a number of the aircraft: liftA + liftB * sin(angle), always written so that it is 0.592 at 9 degrees (what ordinary sails have). The import
-- program works it out from the blocks; without it, or with blocks it does not know, it is measured in flight (FR.wingTick) and kept here.
if CFG.profile and type(LEARN.ab) == "table" and type(LEARN.ab[1]) == "number" and type(LEARN.ab[2]) == "number" and LEARN.ab[2] > 0.1 then CFG.liftA, CFG.liftB = LEARN.ab[1], LEARN.ab[2] end
CFG.liftN = liftNat(CFG.pRef)
local G = CFG.gains

-- ------------------------------------------------------------- hardware ---
-- the routers get a new number whenever the plane is taken apart and put together again: find them by kind
local PR = peripheral.wrap(CFG.router) or (peripheral.find and peripheral.find("peripheral_router"))
local RR = peripheral.wrap(CFG.rsrouter) or (peripheral.find and peripheral.find("redstone_router"))
if not PR or not RR then error("no " .. (PR and "redstone" or "peripheral") .. " router attached to the flight computer", 0) end
if not sublevel then error("the mod CC: Sable is missing (it tells height and position)", 0) end
local function W(o) return PR.wrap(o[1], o[2], o[3]) end
local FR = { nfL = {}, nfA = {}, nfSkip = {} }      -- one table for late additions: the game allows 200 top-level local variables
FR.can = { pairs2 = true }      -- setup.lua looks for this word: a flap may name both pairs of sides (a comment would not do: comments are cut away when it is installed)
-- Lift / (pressure x speed) at every angle of attack that is flown, one mean per degree: a straight line through them says how much of it is there without an angle.
-- Only when it is clearly another wing than the one assumed (10 % at 2 degrees) the numbers are changed; an aircraft with ordinary sails keeps them.
FR.S9 = sin(rad(9))
FR.wT = CFG.profile and loadT("/aircraft.txt", {}).liftA and 0.25 or 0.1      -- (worked out from the blocks: better than what is measured, unless that is far away from it)
function FR.wingTick(a, k)
  local B = FR.wB or {}; FR.wB = B; if k <= 0 or a < -5 or a > 16 then return end
  local i, x = floor(a), sin(rad(a)); local c = B[i] or { n = 0, x = 0, k = 0 }; B[i] = c
  c.n = min(c.n + 1, 300); local o = k - c.k; c.x, c.k = c.x + (x - c.x) / c.n, c.k + o / c.n; c.v = (c.v or 0) + (o * (k - c.k) - (c.v or 0)) / c.n
  FR.wN = (FR.wN or 0) + 1; if FR.wN % 20 ~= 0 or FR.wN < 400 then return end      -- (20 seconds: with less, how much it scatters is not known yet)
  local n, sw, sx, sk, xx, xk, lo, hi = 0, 0, 0, 0, 0, 0, 99, -99
  for j, q in pairs(B) do if q.n >= 10 then local w = min(q.n, 60); n = n + 1; sw, sx, sk = sw + w, sx + w * q.x, sk + w * q.k; xx, xk = xx + w * q.x * q.x, xk + w * q.x * q.k; lo, hi = min(lo, j), max(hi, j) end end
  if n < 3 or hi - lo < 3 then return end
  local mx, mk = sx / sw, sk / sw; local v = xx / sw - mx * mx; if v < 2e-4 then return end      -- (not enough different angles yet)
  local b = (xk / sw - mx * mk) / v; local a0 = mk - b * mx
  if a0 < 0 then a0, b = 0, sk / sx end; if b < 0.25 * a0 then b = 0.25 * a0 end
  local k9 = a0 + b * FR.S9; if k9 <= 0 or b ~= b then return end
  -- gusts blur the angle, and every wing looks then as if it lifted without one (an ordinary one measured 0.54 instead of 0.475). In calm air the readings
  -- within one degree scatter by 0.005 to 0.017 of the slope, in gusts that mislead by 0.024 and more: such air is not believed
  local sv = 0; for _, q in pairs(B) do if q.n >= 10 then sv = sv + min(q.n, 60) * q.v end end; if sqrt(sv / sw) > 0.018 * b then FR.wC = 0; return end
  local u = 0.5923 / k9; local A, L = a0 * u, b * u; local x2 = sin(rad(2))
  if abs((A + L * x2) / (FR.A0 + CFG.liftB * x2) - 1) < FR.wT then FR.wC = 0; return end
  FR.wC = (FR.wC or 0) + 1; if FR.wC < 3 then return end      -- (three times in a row, a second apart)
  FR.wC = 0; FR.A0, CFG.liftA, CFG.liftB = A, A + CFG.liftA - FR.A0, L; LEARN.ab = { floor(A * 1e4) / 1e4, floor(L * 1e4) / 1e4 }
  for j = 8, 20 do NP[j] = clamp(1 / u, 3, 20000) end; FR.nX = nil; FR.refit = true
  saveT("/fms_learn.txt", LEARN); if FR.histAdd then FR.histAdd(("WINGS MEASURED: %d%% OF THE LIFT IS THERE WITHOUT AN ANGLE"):format(floor(100 * A / 0.5923 + 0.5))) end
end
local FUEL = { e = {}, tanks = nil, total = 0, hyd = 0, hydOk = false, burner = 0, probed = false }
local ENG = {}
-- A propeller as an engine: { x, y, z, prop = { ctl, F, a, tau, n } }. x,y,z = the middle of the propellers that hang on this control; ctl = what sets
-- their speed: { per = { router = { x, y, z } } or a name, call, hi = rpm at full power (its sign: the way that pushes ahead) }; F = thrust standing still
-- at full rpm in air of pressure 1; a = the speed at which nothing is left of it; tau = seconds until the propeller has followed. Several propellers on
-- one control are ONE engine. How they push: F * (rpm share - speed / a) * pressure. That can be turned round exactly, so "power" stays what it is for
-- thrusters: the share of what the engine can give at this moment.
function FR.propWrap(o)
  local q, c = o.prop, o.prop.ctl or {}
  local hi, call = tonumber(c.hi) or 256, c.call or "setTargetSpeed"
  local e = { prop = true, rm = max(abs(hi), 1), sg = (hi < 0) and -1 or 1, F = max(tonumber(q.F) or 0, 1), a0 = max(tonumber(q.a) or 0.1 * abs(hi), 1), tau = tonumber(q.tau) or 0.5 }
  local function has(w) return type(w) == "table" and w[call] and w or nil end
  function e.find()      -- by its place; else by its name; else the only one of its kind
    local w
    if type(c.per) == "table" then local p = c.per.router or c.per; local ok, x = pcall(PR.wrap, p[1], p[2], p[3]); w = ok and has(x) end
    if not w and type(c.per) == "string" then w = has(peripheral.wrap(c.per)) end
    if not w and peripheral.find and c.kind and #CFG.engines == 1 then local l = { peripheral.find(c.kind) }; if #l == 1 then w = has(l[1]) end end
    e.w = w or nil; return e.w
  end
  function e.put(n)
    local w = e.w or e.find(); if w and pcall(w[call], n * e.sg) then return end
    e.w, e.out = nil, nil      -- not there (any more): looked for again at the next change
  end
  local get = c.read or (call:gsub("^set", "get"))
  function e.getPower() local w = e.w; return w and w[get] and min(abs(tonumber(w[get]()) or 0) / e.rm, 1) or nil end      -- share of the full rpm
  e.find(); return e
end
for i, o in ipairs(CFG.engines) do if type(o.prop) == "table" then ENG[i] = FR.propWrap(o); FR.prop = true else ENG[i] = W(o) end end
-- prop.out = the places of the propellers themselves, { { x, y, z, r = blocks to the right of the middle }, ... }: they can be read (FR.propRead). They count
-- through over all engines, that is their name. Without the list nothing is read.
for i, o in ipairs(FR.prop and CFG.engines or {}) do for _, p in ipairs(type(o.prop) == "table" and type(o.prop.out) == "table" and o.prop.out or {}) do
  local L = FR.prOut or {}; FR.prOut = L; local n = #o.prop.out
  L[#L + 1] = { p[1], p[2], p[3], r = tonumber(p.r), i = i, no = #L + 1, n = n, F = ENG[i].F / n, tau = max(ENG[i].tau, 0.2), lo = 0, hi = 1, b = 0, off = 0 }      -- (hi = 1: after a restart it may still run at full speed. Taken as standing, its push was learned 2.6 times too high, and it counted as stopped for the whole flight)
end end
for i, e in ipairs(ENG) do if FR.prOut then local n = 0; for _, o in ipairs(FR.prOut) do if o.i == i then n = n + 1 end end; if n == 0 then FR.prOut = nil end end end      -- (all of them or none)
if FR.prOut then      -- counted from the left
  local Q = {}; for i, o in ipairs(FR.prOut) do Q[i] = o; if not o.r then Q = nil; break end end
  if Q then table.sort(Q, function(a, b) if a.r ~= b.r then return a.r < b.r end return a.no < b.no end); for i, o in ipairs(Q) do o.no = i end end
end
-- a part that was moved a little when the plane was rebuilt is looked for up to 4 blocks fore and aft
FR.whl = {}        -- where the wheels were found (for the self-test, FR.stParts)
local function Wfind(o, kind, what)
  for _, d in ipairs({ 0, 1, -1, 2, -2, 3, -3, 4, -4 }) do
    local ok, t = pcall(PR.getType, o[1] + d, o[2], o[3])
    if ok and t == kind then
      FR.whl[#FR.whl + 1] = { o[1] + d, o[2], o[3] }
      if d ~= 0 then print(what .. " found at x=" .. (o[1] + d) .. " (was " .. o[1] .. ")") end
      return PR.wrap(o[1] + d, o[2], o[3])
    end
  end
  error(what .. " not found near (" .. o[1] .. "," .. o[2] .. "," .. o[3] .. "): the plane was changed, its parts need mapping again", 0)
end
local NOSE = CFG.noseWheel and Wfind(CFG.noseWheel, "wheel_mount", "nose wheel") or { setSteering = function() end, clearSteering = function() end, setBrake = function() end, clearBrake = function() end }
if CFG.steerWheels and #CFG.steerWheels > 1 then      -- a twin nose wheel, or a pair at the corners: all of them steer together
  local L = {}; for i, o in ipairs(CFG.steerWheels) do L[i] = Wfind(o, "wheel_mount", "steered wheel " .. i) end
  NOSE = {}
  for _, f in ipairs({ "setSteering", "clearSteering", "setBrake", "clearBrake" }) do NOSE[f] = function(...) for _, w in ipairs(L) do w[f](...) end end end
end
local MAINS = {}
for i, o in ipairs(CFG.mainWheels) do MAINS[i] = Wfind(o, "wheel_mount", "main wheel " .. i) end
-- Owner, 2026-12-21: no distance sensors. The room under the nose, the tail and the wing tips is worked out from the
-- plane's dimensions (see CFG.geom and updateState); the sensors on the plane are not read.
local rawDist, distFns = {}, {}
local TW = CFG.typewriter and W(CFG.typewriter)
local LEVER = CFG.throttleLever; if type(LEVER) == "table" then LEVER = W(LEVER); if not (LEVER and LEVER.getState) then LEVER = nil end elseif LEVER then LEVER = peripheral.wrap(LEVER) end      -- (a place: the lever stands anywhere, the router reaches it)

-- ------------------------------------------------------------ IO batch ----
local pending = {}
local function queue(fn) pending[#pending + 1] = fn end

-- output caches (only write on change)
local outRS = {}          -- key -> level
local function setRS(o, side, lvl)
  local k = o[1] .. "," .. o[2] .. "," .. o[3] .. side
  if outRS[k] ~= lvl then
    outRS[k] = lvl
    queue(function() RR.setRedstone(o[1], o[2], o[3], side, lvl) end)
  end
end
local surfCmd = { pitch = 0, roll = 0, yaw = 0, flap = 0 }
local flapLvl, flapTgt = 0, 0
local surfLvl = { pitch = 0, roll = 0, yaw = 0 }
local function setSurface(axis, u)
  u = clamp(u, -1, 1) * (CFG.sign[axis] or 1)
  surfCmd[axis] = u
  local l = round(u * 15)
  if abs(l - surfLvl[axis]) == 1 and abs(u * 15 - surfLvl[axis]) < 0.65 then l = surfLvl[axis] end -- hysteresis
  surfLvl[axis] = l; FR.mixOut()
end
FR.lfLv = 0      -- landing flaps with bearings of their own: where they stand, 0..15 (see FR.lfTick)
function FR.mixOut()
  local mx = CFG.mixer; if not mx then return end
  -- Every bearing gets the sum of what the axes ask of it. Flaperons: a wing's trailing edge down is "neg" on the
  -- right (roll-right lifts that edge) and "pos" on the left, so flap counts -1 on the right and +1 on the left.
  for i = 1, #mx do
    local m = mx[i]
    local d = FR.ctO and ((FR.ctO == "*" or FR.ctO == m[1] .. "," .. m[2] .. "," .. m[3]) and clamp(round(15 * (m[FR.ctAx] or 0)), -15, 15) or 0) or clamp(round((m.pitch or 0) * surfLvl.pitch + (m.roll or 0) * surfLvl.roll + (m.yaw or 0) * surfLvl.yaw + (m.flap or 0) * flapLvl + (m.lf or 0) * FR.lfLv), -15, 15)
    if d >= 0 then setRS(m, m.pos, d); setRS(m, m.neg, 0) else setRS(m, m.neg, -d); setRS(m, m.pos, 0) end
  end
end
local function buildMixer()
  local by, L = {}, {}
  for _, ax in ipairs({ "pitch", "roll", "yaw", "flap" }) do
    for i, s in ipairs(CFG.surfaces[ax] or {}) do
      -- setup cannot see which of two pairs of sides a flap reads and names both (pairs2): each pair is an output of its own, the one it does not read
      -- does nothing. As one output the second pair turned the first one round.
      local key = s[1] .. "," .. s[2] .. "," .. s[3] .. (s.pos < s.neg and s.pos or s.neg)
      local m = by[key]
      if not m then m = { s[1], s[2], s[3], pos = s.pos, neg = s.neg }; by[key] = m; L[#L + 1] = m end
      m[ax] = (m.pos == s.pos) and (s.gain or 1) or -(s.gain or 1)
      if ax == "flap" then m.lf, m.flap = m.flap, nil end      -- (pos = its rear edge down)
      if ax == "roll" then m.flap = ((s.flap or ((i == 1) and -1 or (i == 2) and 1 or 0))) * ((m.pos == s.pos) and 1 or -1) end
    end
  end
  CFG.mixer = L
end

local function setFlap(lvl) flapTgt = clamp(round(lvl), 0, 15) end
local function updateFlap(dt)
  if flapLvl < flapTgt then flapLvl = flapLvl + 1 elseif flapLvl > flapTgt then flapLvl = flapLvl - 1 end
  surfCmd.flap = flapLvl
  if CFG.surfaces.flap and FR.lfTick then FR.lfTick(dt) end
end

local thrCmd, thrAcc, thrOut, thrFlip = 0, 0, {}, 0
local function setThrust(t, full)
  t = clamp(t, 0, full and 1 or min(1, FR.thrCap or 1)); thrCmd = t      -- thrCap: what the rudder can hold with an engine out
  if FR.prop then return FR.propSet(t) end
  -- n engines x 15 steps: the steps are shared out evenly, the odd ones wander from engine to engine
  local ne = #ENG; if ne == 0 then return end
  local want = t * 15 * ne + thrAcc
  local n = clamp(round(want), 0, 15 * ne)
  thrAcc = clamp(want - n, -1, 1)
  local a = floor(n / ne); local odd = n - a * ne
  thrFlip = ((thrFlip or 0) + 1) % ne
  local mix = FR.capOn and FR.mix and FR.mix(t)      -- an engine out and more than one left: each its own setting
  for i = 1, ne do
    local l = a + ((((i - 1 + thrFlip * max(odd, 1)) % ne) < odd) and 1 or 0)
    if mix and mix[i] then local w = mix[i] * 15 + (FR.mixA[i] or 0); l = clamp(round(w), 0, 15); FR.mixA[i] = clamp(w - l, -1, 1) end
    -- drill: this engine stays off for a while, unknown to everything else, to see how the aircraft copes (command "drill")
    local off = FR.drill and FR.drill.i == i
    if off and FR.drill.over then FR.drill = nil; off = false; thrOut[i] = -1 end
    if thrOut[i] ~= l then
      FR.lvH = FR.lvH or {}; local h = FR.lvH[i] or {}; FR.lvH[i] = h      -- the settings of the last moments: the thrust shown runs a little behind
      h[#h + 1] = { t = FR.S and FR.S.clk or 0, l = max(thrOut[i] or 0, 0) }; if #h > 24 then table.remove(h, 1) end
      thrOut[i] = l
      local e = ENG[i]; local p = off and 0 or l
      queue(function() pcall(e.setPower, p) end)
    end
  end
end

function FR.propSet(t)
  local S = FR.S; local V, clk = max(S.V or 0, 0), S.clk or 0
  local mix = FR.capOn and FR.mix and FR.mix(t)
  for i, e in ipairs(ENG) do
    local s = mix and mix[i] or t; if s < 0.004 then s = 0 end
    -- (no power in the air: just slow enough to push nothing. Stopping and starting again wears the shafts and takes time)
    local x = min(V / e.a0, 1); local u = s > 0 and x + s * (1 - x) or (S.onGround or V < 3) and 0 or 0.9 * x
    local n = round(e.rm * u); e.u = n / e.rm; thrOut[i] = s > 0 and max(round(s * 15), 1) or 0
    local d = e.out and abs(n - e.out) or 1e3
    if d >= 3 or d >= 1 and (n == 0 or e.out == 0 or clk - (e.t or 0) > 0.5 or clk < (e.t or 0)) then e.out, e.t = n, clk; queue(function() e.put(n) end) end
  end
end

local steerOut, brakeOut = nil, nil
local steerE, steerT = 0, 0
local function setSteer(s)
  -- The wheel has 15 steps of 2 degrees and nothing between, and at takeoff speed one of them turns the plane by 1 to 2 degrees a second. What a
  -- command asks for between two steps is given in turns, each for at least 0.15 s. (Before, it was 0 or a whole step, whichever was closer.)
  s = clamp(s * (CFG.steerSign or 1), -1, 1) * 15; local clk = now()
  if s == 0 or abs(s) >= 15 or clk < steerT or clk - steerT > 1 then steerE, steerT, s = 0, clk, round(s)
  elseif clk - steerT < 0.15 then return
  else local w = s + steerE; s = round(w); steerE, steerT = clamp(w - s, -0.6, 0.6), clk end
  s = s / 15
  if s ~= steerOut then
    steerOut = s
    queue(function() if s == 0 then NOSE.clearSteering() else NOSE.setSteering(s) end end)
  end
end
local function setBrake(b, byPilot)
  -- Owner, 2026-12-21: no wheel brakes on this plane - its rolling drag stops it, the brakes stopped it far too
  -- short to look real. The computer never brakes (CFG.wheelBrakes = true brings that back); the pilot's key still can.
  if not CFG.wheelBrakes and not byPilot then b = 0 end
  b = round(clamp(b, 0, 1) * 10) / 10
  if b ~= brakeOut then
    brakeOut = b
    for _, w in ipairs(MAINS) do queue(function() if b == 0 then w.clearBrake() else w.setBrake(b) end end) end
    queue(function() if b == 0 then NOSE.clearBrake() else NOSE.setBrake(b * 0.5) end end)
  end
end

-- ---------------------------------------------------------------- state ---
local S = {
  x = 0, y = 0, z = 0, vx = 0, vy = 0, vz = 0,
  hdg = 0, pitch = 0, roll = 0, p = 0, q = 0, r = 0,
  V = 0, gs = 0, trk = 0, vs = 0, fpa = 0, beta = 0, alpha = 0,
  ra = 0, onGround = true, gndCount = 10, press = 0.97, alphaM = 4, t = now(), dt = 0.05,
  mass = 2106.25, grav = 11, fpaRate = 0, thrust = 0,
}
FR.S = S
local qPrev
local rawPose, rawVel, rawKeys = nil, nil, {}
local function readPose() rawPose = sublevel.getLogicalPose() end
local function readVel() rawVel = sublevel.getLinearVelocity() end

local function qrot(w, x, y, z, vx, vy, vz)
  local cx, cy, cz = y * vz - z * vy, z * vx - x * vz, x * vy - y * vx
  local ccx, ccy, ccz = y * cz - z * cy, z * cx - x * cz, x * cy - y * cx
  return vx + 2 * (w * cx + ccx), vy + 2 * (w * cy + ccy), vz + 2 * (w * cz + ccz)
end

local groundY = CFG.groundY
-- Which way the plane lies inside its physics body. Rebuilding the plane (taking it apart into the world and
-- assembling it again) can turn it by quarter turns, and then heading, pitch and roll would be read off the
-- wrong axes. frameK = quarter turns; found by itself on the first ground roll (see FR.check), kept in /frame.txt.
FR.wowW = {}
for _, i in ipairs({ 1, #MAINS }) do if MAINS[i] and MAINS[i].getExtension then FR.wowW[#FR.wowW + 1] = MAINS[i] end end
FR.wow = {}
function FR.readWow()
  local m = FR.wowW; if not m then return end
  local any, got = false, false
  local lim = CFG.wheelExt or 0.72
  if CFG.wheelPark then      -- another aircraft: how far its wheels hang free is known after the first flight
    lim = FR.wowFree and abs(CFG.wheelPark - FR.wowFree) > 0.04 and FR.wowFree + 0.2 * (CFG.wheelPark - FR.wowFree)
    FR.wow.val = nil
  end
  for i = 1, #m do
    -- the suspension tells: 0.65 hanging free in the air, about 1.2 with weight on it (measured in flight 2026-12-21;
    -- getTouchingFriction reads 1 in the air as well and is no use)
    local ok, f = pcall(m[i].getExtension)
    if ok and type(f) == "number" then got = true; if CFG.wheelPark then FR.wow.val = f end
      if lim and ((not CFG.wheelPark or CFG.wheelPark > FR.wowFree) and f > lim or CFG.wheelPark and CFG.wheelPark < FR.wowFree and f < lim) then any = true end end
  end
  if got and lim then FR.wow.raw = any else FR.wow.raw = nil end
end
FR.axF = { { -1, 0, 0 }, { 0, 0, 1 }, { 1, 0, 0 }, { 0, 0, -1 } }
FR.axR = { { 0, 0, -1 }, { -1, 0, 0 }, { 0, 0, 1 }, { 1, 0, 0 } }
FR.file = loadT("/frame.txt", nil) or {}
CFG.k0 = CFG.frameK or 0      -- as setup said
CFG.frameK = (tonumber(FR.file.k) or CFG.frameK or 0) % 4      -- (a profile knows it too, in case /frame.txt is lost)
CFG.surfaces0 = CFG.surfaces
function FR.surf()                     -- pick the surface wiring that fits how the plane lies in its body
  -- FR.file.inv[axis] = the controls check found that axis answering the wrong way round: its two faces are swapped
  -- FR.file.fl["x,y,z"] = the same for one flap alone, said by the player (page CONTROLS)
  local q, inv, one = (CFG.frameK % 2 == 1), FR.file.inv or {}, FR.file.fl or {}
  local key = (q and "Q" or "0") .. (inv.pitch and "p" or "") .. (inv.roll and "r" or "") .. (inv.yaw and "y" or "")
  do local L = {}; for k in pairs(one) do L[#L + 1] = k end; table.sort(L); key = key .. table.concat(L, ";") end
  if key == FR.surfKey then return end
  local first = (FR.surfKey == nil and key == "0")
  local want = {}
  for ax, list in pairs(q and CFG.surfacesQ or CFG.surfaces0) do       -- (a profile holds only the wiring that fits)
    want[ax] = {}
    for i, o in ipairs(list) do
      local e = {}; for k2, v2 in pairs(o) do e[k2] = v2 end
      if (inv[ax] or false) ~= (one[o[1] .. "," .. o[2] .. "," .. o[3]] or false) then e.pos, e.neg = o.neg, o.pos end
      want[ax][i] = e
    end
  end
  FR.surfKey = key; CFG.surfaces = want; buildMixer()
  if not first then
    for k in pairs(outRS) do outRS[k] = nil end
    queue(function() RR.clearAll() end)
  end
end
FR.surf()
-- The computer stood still while the aircraft flew on: the surfaces stayed where they were all that time. For the next 30 s nothing is
-- commanded that would do harm if it were held as long again (FR.lateD).
FR.lateK, FR.lateG = 0.5, 1      -- share of the angle still to go, and of a rate error, that one held command may take away
-- (The first aircraft, without a profile: only when pauses come one after another. A single one, even of 5 s, it survives better without.)
function FR.slow() return (CFG.profile or FR.late2) and FR.lateT and S.clk - FR.lateT < 30 and FR.lateD or nil end
local function updateState()
  local t = now()
  local dt = clamp(t - S.t, 0.05, 0.5); S.t = t; S.dt = dt; S.clk = (S.clk or 0) + dt; FR.paceTick(t)      -- S.clk: flying time; stands still when the game does
  local p, o = rawPose.position, rawPose.orientation
  local w, x, y, z = o.a, o.v.x, o.v.y, o.v.z
  -- after a pause of the computer: the time the aircraft really flew on, told by the distance (the clock may jump one round earlier than the
  -- position, and when the whole server stands still only the clock jumps). Without it the turn rates came out up to 30 times too high
  -- (59 degrees a second for 3), every damper went to its stop, and the next pause held it there
  local dtR = dt
  if S.x and (S.V or 0) > 25 * FR.sv and not S.onGround then
    local d = sqrt((p.x - S.x) ^ 2 + (p.y - S.y) ^ 2 + (p.z - S.z) ^ 2) / S.V
    if d > 0.7 and d < 10 then FR.late2 = FR.lateT and S.clk - FR.lateT < 60 end
    if d > 0.4 and d > 2 * dt and d < 10 and (CFG.profile or FR.late2) then dtR = d end
    if d > 0.025 and d < 0.4 and dt < 0.4 then dtR = floor(d * 20 + 0.5) / 20 end      -- (a tick may be counted one round before the position moves)
    if d > 0.7 and d < 10 then FR.lateD = max(d, FR.slow() or 0); FR.lateT = S.clk end
  end
  S.x, S.y, S.z = p.x, p.y, p.z
  local af, ar = FR.axF[CFG.frameK + 1], FR.axR[CFG.frameK + 1]
  local Fx, Fy, Fz = qrot(w, x, y, z, af[1], af[2], af[3])
  local Rx, Ry, Rz = qrot(w, x, y, z, ar[1], ar[2], ar[3])
  local Ux, Uy, Uz = qrot(w, x, y, z, 0, 1, 0)
  S.F = { Fx, Fy, Fz }; S.R = { Rx, Ry, Rz }; S.U = { Ux, Uy, Uz }
  S.hdg = deg(atan2(Fx, -Fz)) % 360
  S.pitch = deg(asin(clamp(Fy, -1, 1)))
  S.roll = deg(atan2(-Ry, Uy))
  -- body rates from quaternion delta (body frame): qrel = conj(qprev) * q
  if qPrev then
    local w1, x1, y1, z1 = qPrev[1], -qPrev[2], -qPrev[3], -qPrev[4]
    local rw = w1 * w - x1 * x - y1 * y - z1 * z
    local rx = w1 * x + x1 * w + y1 * z - z1 * y
    local ry = w1 * y - x1 * z + y1 * w + z1 * x
    local rz = w1 * z + x1 * y - y1 * x + z1 * w
    if rw < 0 then rx, ry, rz = -rx, -ry, -rz end
    local k = 2 / dtR
    local wx, wy, wz = rx * k, ry * k, rz * k        -- rad/s, body(plot) frame
    -- body axes in plot frame: fwd=(-1,0,0) right=(0,0,-1) up=(0,1,0)
    local p_, q_, r_ = deg(wx * af[1] + wz * af[3]), deg(wx * ar[1] + wz * ar[3]), deg(-wy)
    local a = 0.5
    S.p = S.p * a + p_ * (1 - a); S.q = S.q * a + q_ * (1 - a); S.r = S.r * a + r_ * (1 - a)
  end
  qPrev = { w, x, y, z }
  local v = rawVel
  S.vx, S.vy, S.vz = v.x, v.y, v.z
  S.V = sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
  S.gs = sqrt(v.x * v.x + v.z * v.z)
  S.vs = v.y
  if S.gs > 1 then S.trk = deg(atan2(v.x, -v.z)) % 360 else S.trk = S.hdg end
  if S.V > 3 then
    S.fpa = deg(asin(clamp(v.y / S.V, -1, 1)))
    S.beta = deg(asin(clamp((v.x * Rx + v.y * Ry + v.z * Rz) / S.V, -1, 1)))
  else S.fpa = 0; S.beta = 0 end
  S.ra = S.y - CFG.gearOffset - groundY
  -- Room under the nose, the tail (at its sensor station) and both wing tips, from the dimensions, the attitude
  -- and the height over the (flat) ground. The dimensions were fitted to 2900 sensor readings of real takeoffs and
  -- landings before the sensors were dropped (rms 0.3-0.4 m) and agree with the block positions.
  do
    local GM, DP = CFG.geom, CFG.distPark
    local sp, sr = sin(rad(S.pitch)) - sin(rad(CFG.parkPitch)), sin(rad(S.roll))
    S.dnose = DP.nose + S.ra + GM.nose * sp
    S.dtail = DP.tail + S.ra - GM.tail * sp
    S.dwr = DP.wr + S.ra - GM.tipBack * sp - CFG.halfSpan * sr
    S.dwl = DP.wl + S.ra - GM.tipBack * sp + CFG.halfSpan * sr
    S.optOk = S.ra > -3      -- "under the ground" means the ground height is wrong: no protection may act on it
  end
  if S.ra < 0.6 and abs(S.vs) < 2.5 then S.gndCount = (S.gndCount or 0) + 1 else S.gndCount = 0 end
  -- wheels: a main wheel whose suspension carries weight is on the ground. The signal is believed only after it has been seen both
  -- ways in this run (grip while standing still, none high in the air); until then the height alone decides.
  local W = FR.wow
  if CFG.wheelPark and not FR.wowFree and W.val and S.ra > 15 and FR.M and FR.M.phase == "AIR" then
    -- well clear of the ground: this is the wheel hanging free
    W.fN = (W.fV and abs(W.val - W.fV) < 0.02) and (W.fN or 0) + 1 or 0; W.fV = W.val
    if W.fN > 40 then FR.wowFree = W.val; LEARN.wFree = W.val; saveT("/fms_learn.txt", LEARN); W.seenGnd = true end
  end
  if W.raw ~= nil then
    S.wow = W.raw
    if W.raw then W.lastT = t end
    if W.raw and S.V < 0.5 then W.seenGnd = true end
    if not W.raw and S.ra > 15 then W.seenAir = true end
    if W.raw and S.ra > 25 then W.bad = true end           -- grip reported high in the air: never believe it
    S.wowOk = W.seenGnd and W.seenAir and not W.bad
  end
  if S.wowOk then S.onGround = S.ra < 6 and (t - (W.lastT or 0)) < 0.3 and (W.raw or S.onGround == true)
  else S.onGround = S.ra < 1.2 and S.ra > -3 and (S.gndCount or 0) > 2 end
  S.alpha = S.pitch - S.fpa
  S.fpaRate = S.fpaRate * 0.85 + ((S.fpa - (S.fpaPrev or S.fpa)) / dtR) * 0.15; S.fpaPrev = S.fpa
  S.alphaM = S.alphaFor and S.alphaFor(0) or 4
  -- learn the lift constant only in steady, wings-level flight well above ground
  -- full vertical equation: L = m (g cos(fpa) + V dfpa/dt) / cos(bank)
  if not S.onGround and S.ra > 15 and S.V > 40 * (FR.sv or 1) and abs(S.roll) < 30 and abs(S.q) < 3 and not FR.lfT and not (FR.vt and FR.vt.on) then
    local cb = cos(rad(S.roll))
    local alphaB = S.alpha / max(cb, 0.5)             -- body AoA: pitch-fpa = alpha*cos(bank)
    local sa = CFG.liftA + CFG.liftB * sin(rad(alphaB))
    local see = sa > (CFG.liftA < 0.3 and 0.08 or 0.2)
    -- Other wings than the learned ones (rebuilt)? Lift goes with the air pressure, so what is seen up here holds for every height: all of them are put right at once.
    -- Each height by itself was learned only while flying there: with 30 % less lift than learned the plane knew it in the cruise, not near the ground, and crashed in the flare
    if see and (not CFG.profile or LEARN.flown) and (FR.lfLv or 0) == 0 and abs(S.q) < 1.5 and S.press > 0.25 then
      if not FR.npB then FR.npB = {}; for j = 8, 20 do FR.npB[j] = NP[j] end; FR.lrQ, FR.lrN, FR.lrA = 0, 0, 0 end
      local f = clamp(S.press * 20, 8, 20); local i = floor(f); local b = FR.npB[i] + ((FR.npB[i + 1] or FR.npB[i]) - FR.npB[i]) * (f - i)
      local L = S.mass * (S.grav * cos(rad(S.fpa)) + S.V * rad(S.fpaRate or 0)) / cb - (thrCmd * CFG.thrustMax) * sin(rad(alphaB))
      -- (all the lift by all that was expected, 10 seconds at a time, twice in a row. At small angles, in a fast cruise, only a big difference counts:
      -- a wing that lifts otherwise there than assumed is right again on the approach. Taken for other wings it came in wrong, and gave up in gusts)
      if FR.lrN == 0 then FR.lrA, FR.lrX, FR.lrG = 0, 0, 0 end
      FR.lrN, FR.lrA, FR.lrX, FR.lrG = FR.lrN + 1, FR.lrA + L, FR.lrX + max(S.press, 0.2) * S.V * sa * b, FR.lrG + alphaB
      if FR.lrN >= 200 then
        local q = clamp(FR.lrA / FR.lrX, 0.2, 5); FR.lrN = 0
        if abs(q - 1) <= (FR.lrG > 200 * 4 and 0.15 or 0.25) then FR.lrQ = 0 elseif abs(q - FR.lrQ) > 0.05 then FR.lrQ = q
        else for j = 8, 20 do NP[j] = clamp(FR.npB[j] * (q + FR.lrQ) / 2, 3, 20000) end; FR.npB, FR.lrL = nil, true; FR.lrOff("lift"); if CFG.profile then FR.refit = true end end
      end
    end
    if see and not FR.lrn() and not FR.lrL then FR.nAir = nil; CFG.liftN = liftNat(S.press)      -- (learning is off)
    elseif see then
      local L = S.mass * (S.grav * cos(rad(S.fpa)) + S.V * rad(S.fpaRate or 0)) / cb - (thrCmd * CFG.thrustMax) * sin(rad(alphaB))
      local Nest = L / (max(S.press, 0.2) * S.V * sa)
      if CFG.profile and (FR.lfLv or 0) == 0 and abs(S.q) < 1.5 and S.press > 0.25 then FR.wingTick(alphaB, L / (S.press * S.V)) end
      if CFG.profile then Nest = clamp(Nest, liftNat(S.press) * 0.5, liftNat(S.press) * 2) else Nest = clamp(Nest, 250, 2000) end
      local f = clamp(S.press * 20, 8, 20); local i = floor(f); local t = f - i
      local n1 = CFG.profile and not LEARN.flown and (FR.nAir or 0) + 1 or nil; FR.nAir = n1
      NP[i] = NP[i] + (Nest - NP[i]) * 0.006 * (1 - t)
      if NP[i + 1] then NP[i + 1] = NP[i + 1] + (Nest - NP[i + 1]) * 0.006 * t end
      if CFG.profile then           -- air it has not flown in yet is estimated from the air it is flying in
        local nv = LEARN.nv or {}; LEARN.nv = nv; nv[i] = (nv[i] or 0) + 1
        if nv[i] % 100 == 0 and nv[i] >= 200 then
          for j = 8, 20 do if (nv[j] or 0) < 200 then NP[j] = NP[i] end end
          FR.refit = true
        elseif n1 and n1 <= 200 then
          -- first flight: one mean for all air, in which the measurement at the lift-off counts like two seconds in the air (it can be wrong: a bump that
          -- threw it up. Too slow for its wings a plane came down 15 seconds later)
          -- (all the lift divided by all the speed x angle: the mean of the quotients came out 10 % too high in gusts)
          local x = max(S.press, 0.2) * S.V * sa
          if not FR.nX then FR.nX = 40 * x; FR.nL = FR.nX * liftNat(S.press) end
          FR.nX, FR.nL = FR.nX + x, FR.nL + L; FR.nE = clamp(FR.nL / FR.nX, 3, 20000)
          for j = 8, 20 do if (nv[j] or 0) < 200 then NP[j] = FR.nE end end
          if n1 % 20 == 0 and abs(FR.nE / (FR.n1F or 1) - 1) > 0.05 then FR.n1F = FR.nE; FR.refit = true end
        end
      end
      CFG.liftN = liftNat(S.press)
    end
  end
end

-- angle of attack needed to fly a flight-path rate gdot (rad/s) at the current speed/bank/pressure
function S.alphaFor(gdot)
  local V = max(S.V, (FR.prop or CFG.profile and FR.A0 > 0.48 and CFG.Vapp < 28) and 8 or 25)
  local cb = max(cos(rad(clamp(S.roll, -60, 60))), 0.5)
  local L = S.mass * (S.grav * cos(rad(S.fpa)) + V * (gdot or 0)) / cb
  local k = max(S.press, 0.2) * V * liftNat(S.press)
  -- wing: k*(A + B sin a), thrust along the body: T sin a  ->  both linear in sin(a)
  local sa = (L - CFG.liftA * k) / (CFG.liftB * k + thrCmd * CFG.thrustMax)
  return clamp(deg(math.asin(clamp(sa, -0.6, 0.9))), FR.syOn and FR.sy.amin or -6, (FR.syOn or S.fpa < -11) and max(FR.sy.amax, CFG.maxAlpha) or CFG.maxAlpha)
end

-- ------------------------------------------------------------------ PID ---
local function newI() return { i = 0 } end
local I = { q = newI(), p = newI(), gam = newI(), v = newI() }
local function resetI() for _, v in pairs(I) do v.i = 0 end end

-- ---------------------------------------------------------- engine thrust ---
-- Thruster strength is a game setting (and depends on the fuel). The engines report their thrust, so the computer
-- reads it whenever they run and rescales its own numbers: the speed control keeps the same grip whatever the
-- setting, and takeoff thrust is capped at togaX times the tuned thrust until more has been flown.
local THRS = loadT("/thrust.txt", nil) or {}
function FR.propGive(V, p, all)      -- what the propellers that run give at speed V in air of pressure p
  local s, f = 0, 0
  for i, e in ipairs(ENG) do local lv = (all or not FR.dead or not FR.dead[i] or FR.deadN >= #ENG) and 1 or e.lv or 0; s = s + e.F * lv * (1 - min(V / e.a0, 1)); f = f + e.F * lv end      -- (lv: the share of its propellers that still turn)
  return max(s, 0.05 * f) * p * CFG.thrScale, s * p * CFG.thrScale
end
local function thrApply(sc)
  local oldMax = CFG.thrustMax
  CFG.thrScale = clamp(tonumber(sc) or 1, CFG.profile and 0.002 or 0.3, CFG.profile and 100 or 10)
  CFG.thrustMax = 21600 * max(#ENG - (FR.deadN or 0), 1) * CFG.thrScale      -- what the engines that run can give
  if FR.prop then CFG.thrustMax = FR.propGive(max(S.V or 0, 0), clamp(S.press or 1, 0.2, 1.5)); thrCmd = min(1, thrCmd * (FR.prNow and oldMax or CFG.thrustMax) / CFG.thrustMax); FR.prNow = true end      -- (less the faster it flies)
  -- one unit of tuned thrust, as a fraction of engine power. Tuned = 43200 on 2106 mass units: what counts for the
  -- laws is the acceleration, so a lighter aircraft needs less thrust for one unit and a heavier one more
  FR.mk = CFG.profile and S.mass / CFG.ref.mass or 1
  CFG.thrK = 43200 * FR.mk / CFG.thrustMax
  CFG.thrTOGA = min(1, CFG.togaX * CFG.thrK)
  -- full engine thrust whenever the computer wants it (fuel is no concern): speed hold may use
  -- everything the engines have; thrTOGA (1 unit of tuned thrust) stays the climb-out / go-around setting
  CFG.thrMax = 1.0
  CFG.thrIMax = min(FR.prop and 1 or 0.9, 1.5 * CFG.thrK)            -- the slow part of speed hold stays near what level flight needs
  I.v.i = min(I.v.i * (oldMax or CFG.thrustMax) / CFG.thrustMax, CFG.thrIMax)                -- the held thrust stays the same thrust
end
thrApply((not FR.prop or THRS.prop) and THRS.scale or 1)

-- ---------------------------------------------------------- flight plan ---
-- nav database: runways keyed "APT/NN" (flat; grouped by .apt for display), waypoints by name, stored routes
local AIRPORTS = loadT("/airports.txt", {})
-- (one runway without a place, wherever it is, stopped the control loop for ever, also after a restart)
for id, r in pairs(AIRPORTS) do
  if type(r) ~= "table" or type(r.x) ~= "number" or type(r.z) ~= "number" or type(r.crs) ~= "number" then AIRPORTS[id] = nil
  else
    for _, k in ipairs({ "len", "ex", "ez", "elev" }) do if r[k] ~= nil and type(r[k]) ~= "number" then r[k] = nil end end
    if r.len and not (r.ex and r.ez) then r.len, r.ex, r.ez = nil, nil, nil end
  end
end
local PLAN = loadT("/fplan.txt", { wps = {}, dest = nil, crz = CFG.crzAlt })
if type(PLAN.wps) ~= "table" then PLAN.wps = {} end; if type(PLAN.dest) ~= "string" then PLAN.dest = nil end; if type(PLAN.crz) ~= "number" then PLAN.crz = CFG.crzAlt end
local WPDB = loadT("/wpdb.txt", nil)
local ROUTES = loadT("/routes.txt", {})
-- (FIELD, the open ground where it comes down without fuel, is no place to keep: neither as a runway nor as the destination)
local function savePlan() local d = PLAN.dest; if d == "FIELD" then PLAN.dest = FR.fldDest end; saveT("/fplan.txt", PLAN); PLAN.dest = d end
local function saveApts() local f = AIRPORTS.FIELD; if f and f.tmp then AIRPORTS.FIELD = nil end; saveT("/airports.txt", AIRPORTS); AIRPORTS.FIELD = f end
FR.saveApts = saveApts
local function saveWpdb() saveT("/wpdb.txt", WPDB) end
function FR.saveRoutes() saveT("/routes.txt", ROUTES) end
local function rwyIdent(crs) local n = round(crs / 10) % 36; if n == 0 then n = 36 end; return string.format("%02d", n) end
do -- one-time migration of the old flat runway names (HOME, HOME216, FAR ...) to APT/NN
  local ren = {}
  for k, rw in pairs(AIRPORTS) do if not k:find("/") then ren[#ren + 1] = k end end
  for _, k in ipairs(ren) do
    local rw = AIRPORTS[k]; local apt = k:gsub("%d+$", ""); if apt == "" then apt = k end
    local id = apt .. "/" .. rwyIdent(rw.crs or 0)
    while AIRPORTS[id] do id = id .. "X" end
    rw.apt = apt; AIRPORTS[id] = rw; AIRPORTS[k] = nil
    if PLAN.dest == k then PLAN.dest = id end
  end
  for k, rw in pairs(AIRPORTS) do rw.apt = rw.apt or k:match("^[^/]+") end
  if #ren > 0 then saveApts(); savePlan() end
  if not WPDB then
    WPDB = {}
    for _, w in ipairs(loadT("/waypoints.txt", {})) do if w.name then WPDB[w.name:upper()] = { x = w.x, z = w.z } end end
    saveWpdb()
  end
  PLAN.wps = PLAN.wps or {}; PLAN.nid = PLAN.nid or 1
  for _, w in ipairs(PLAN.wps) do if not w.id then w.id = PLAN.nid; PLAN.nid = PLAN.nid + 1 end end
end

local function rwyDir(rw) local c = rad(rw.crs); return sin(c), -cos(c) end
-- ===== ground height: real terrain =====
-- The ground is not the same height everywhere. It is taken from where the plane stands (captured while standing
-- still), from the runway it is rolling on or landing on (sloped between its two ends when both heights are known),
-- and in the air from the nearest known place. The computer cannot see hills: those are entered as rules per runway
-- (see APP) and as "highest ground" for the cruise (/terrain.txt).
FR.gnd = { n = 0, t = 0 }
FR.terr = loadT("/terrain.txt", {}); if FR.terr.auto and FR.terr.kind == "mountains" and (tonumber(FR.terr.top) or 999) < 319 then FR.terr.top = 319 end      -- (saved when 258 was believed enough)
function FR.rwElev(rw, x, z)
  if not (rw.len and rw.elev2 and rw.len > 0) then return rw.elev end
  local dx, dz = rwyDir(rw)
  return rw.elev + (rw.elev2 - rw.elev) * clamp(((x - rw.x) * dx + (z - rw.z) * dz) / rw.len, 0, 1)
end
function FR.oppRwy(id)      -- the same runway in the other direction
  local rw = AIRPORTS[id]; if not rw then return end
  local best, bd
  for k, r in pairs(AIRPORTS) do
    if k ~= id and (r.apt or k:match("^[^/]+")) == (rw.apt or id:match("^[^/]+")) and abs(wrap180(r.crs - rw.crs)) > 150 then
      -- (runways side by side: the one that begins where this one ends, never the neighbour)
      local d = rw.ex and sqrt((r.x - rw.ex) ^ 2 + (r.z - rw.ez) ^ 2) or abs((r.x - rw.x) * cos(rad(rw.crs)) + (r.z - rw.z) * sin(rad(rw.crs)))
      if d < (rw.ex and (r.ex and 30 or 300) or 60) and (not bd or d < bd) then best, bd = k, d end
    end
  end
  return best
end
function FR.sameRwy(r, x1, z1, x2, z2)      -- is r the runway between these two ends, only measured again? (not: one beside it, or one across it)
  local dx, dz = x2 - x1, z2 - z1; local len = sqrt(dx * dx + dz * dz); if len < 1 then return false end; dx, dz = dx / len, dz / len
  local dc = abs(wrap180(r.crs - deg(atan2(dx, -dz)))); if min(dc, 180 - dc) >= 20 then return false end
  local function at(x, z) return (x - x1) * dx + (z - z1) * dz, abs((z - z1) * dx - (x - x1) * dz) end
  local a, l = at(r.x, r.z); if not (r.ex and r.ez) then return l < 40 and a > -300 and a < len + 300 end
  local b, m = at(r.ex, r.ez); return min(l, m) < 20 and max(l, m) < max(20, 0.08 * len) and max(a, b) > 0 and min(a, b) < len
end
-- Runways in the same direction at one airport get letters as real ones do, from left to right as the pilot sees them: 36L 36R, 36L 36C 36R; from four on
-- some take the number next to it: 35L 35R 36L 36R. Worked out anew whenever one is added or taken away; everything that points at a runway goes along.
function FR.rwyNames(apt)
  local G, B, seen, fixed = {}, {}, {}, {}
  for _, id in ipairs((function() local l = {}; for k, r in pairs(AIRPORTS) do if not r.tmp and (r.apt or k:match("^[^/]+")) == apt then l[#l + 1] = k end end; table.sort(l); return l end)()) do
    if not seen[id] then
      local o = FR.oppRwy(id); if o and (seen[o] or FR.oppRwy(o) ~= id) then o = nil end; seen[id] = true; if o then seen[o] = true end
      local n, sf = id:match("/(%d%d)(.*)$"); local n2, s2 = (o or ""):match("/(%d%d)(.*)$"); n, n2 = tonumber(n), tonumber(n2)
      if not n or o and not n2 or sf == "" and (n < 1 or n > 36) or sf == "" and s2 == "" and (n - n2) % 36 ~= 18 then fixed[id] = true; if o then fixed[o] = true end      -- a name of the pilot's own: stays
      else
        if sf ~= "" or o and s2 ~= "" then n = tonumber(rwyIdent(AIRPORTS[id].crs)) end
        local lo, hi, g = id, o, n; if g > 18 then lo, hi, g = o, id, g - 18 end
        local r = AIRPORTS[lo or hi]; local q = { lo = lo, hi = hi, crs = lo and r.crs or (r.crs + 180) % 360, x = r.ex and (r.x + r.ex) / 2 or r.x, z = r.ez and (r.z + r.ez) / 2 or r.z }
        if not G[g] then G[g] = {}; B[#B + 1] = g end; G[g][#G[g] + 1] = q
      end
    end
  end
  local map, any = {}, false
  local function two(n) return ("%s/%02d"):format(apt, (n - 1) % 36 + 1) end
  table.sort(B); local taken = {}; for _, g in ipairs(B) do taken[g] = true end
  for _, g in ipairs(B) do
    local L = G[g]; local sx, sz = 0, 0
    for _, q in ipairs(L) do sx, sz = sx + sin(rad(q.crs)), sz + cos(rad(q.crs)) end
    local c = atan2(sx, sz); for _, q in ipairs(L) do q.s = q.x * cos(c) + q.z * sin(c) end      -- how far to the right, flying the lower number
    table.sort(L, function(a, b) if abs(a.s - b.s) > 0.5 then return a.s < b.s end; return tostring(a.lo or a.hi) < tostring(b.lo or b.hi) end)
    local N = { 0 }; for d = 1, 8 do for _, e in ipairs({ -d, d }) do local h = (g + e - 1) % 18 + 1; if #N < math.ceil(#L / 3) and not taken[h] then taken[h] = true; N[#N + 1] = e end end end
    table.sort(N); local i = 0
    for k, e in ipairs(N) do
      local m = floor(#L / #N) + (k <= #L % #N and 1 or 0)
      for j = 1, m do i = i + 1; local q = L[i]
        local a = m == 1 and "" or j == 1 and "L" or j == m and "R" or m == 3 and "C" or "C" .. j - 1; local b = a == "L" and "R" or a == "R" and "L" or m > 3 and a ~= "" and "C" .. m - j or a
        local function put(id, new) if id then while fixed[new] do new = new .. "X" end; map[id] = new; if id ~= new then any = true end end end
        put(q.lo, two(g + e) .. a); put(q.hi, two(g + e + 18) .. b)
      end
    end
  end
  if not any then return {} end
  local R = {}; for id in pairs(map) do R[id] = AIRPORTS[id]; AIRPORTS[id] = nil end; for id, new in pairs(map) do AIRPORTS[new] = R[id]; AIRPORTS[new].apt = apt; if id == new then map[id] = nil end end
  local rs, ps; for _, q in pairs(ROUTES) do if type(q) == "table" then for _, k in ipairs({ "dest", "orig" }) do if map[q[k] or ""] then q[k] = map[q[k]]; rs = true end end end end; if rs then FR.saveRoutes() end
  for _, k in ipairs({ "dest", "orig" }) do if map[PLAN[k] or ""] then PLAN[k] = map[PLAN[k]]; ps = true end end; if ps then savePlan() end
  local M = FR.M or {}; for _, q in ipairs({ M.rwyStart or {}, FR.try or {} }) do for _, k in ipairs({ "id", "dest" }) do if map[q[k] or ""] then q[k] = map[q[k]] end end end
  if map[FR.dId or ""] then FR.dId = map[FR.dId] end; if map[FR.unkOk or ""] then FR.unkOk = map[FR.unkOk] end
  if FR.rwyRen then FR.rwyRen(map) end; saveApts()
  return map
end
function FR.strips(apt)      -- the runways of an airport, each one once: { its two names }, 09 before 18
  local l, seen = {}, {}; for k, r in pairs(AIRPORTS) do if not r.tmp and (r.apt or k:match("^[^/]+")) == apt then l[#l + 1] = k end end; local function key(k) return (k:gsub("(%d%d)([LCR])$", function(n, c) return n .. ({ L = 1, C = 2, R = 3 })[c] end)) end; table.sort(l, function(u, v) return key(u) < key(v) end)      -- from left to right
 
  local L = {}; for _, id in ipairs(l) do if not seen[id] then local o = FR.oppRwy(id); if o and seen[o] then o = nil end; seen[id] = true; if o then seen[o] = true end; L[#L + 1] = { id, o } end end; return L
end
function FR.rwyAt(apt, x1, z1, x2, z2)      -- what is saved there: the same runway, how far beside it the nearest in this direction is, how far away the airport is
  local same, gap, far; local c = rad(deg(atan2(x2 - x1, z1 - z2)))
  for k, r in pairs(AIRPORTS) do if not r.tmp and (r.apt or k:match("^[^/]+")) == apt then
    if FR.sameRwy(r, x1, z1, x2, z2) and not (same and same < k) then same = k end
    local d = sqrt((r.x - x1) ^ 2 + (r.z - z1) ^ 2); d = min(d, sqrt((r.x - x2) ^ 2 + (r.z - z2) ^ 2)); if not far or d < far then far = d end
    if abs(sin(rad(r.crs) - c)) < 0.17 then local g = abs((r.x - x1) * cos(c) + (r.z - z1) * sin(c)); if not gap or g < gap then gap = g end end end end
  return same, gap, far
end
function FR.rwyDel(id)      -- one runway, both directions. The others keep their places and may lose a letter
  local r = AIRPORTS[id]; if not r then return end; local o = FR.oppRwy(id); local apt = r.apt or id:match("^[^/]+")
  AIRPORTS[id] = nil; if o then AIRPORTS[o] = nil end; if PLAN.dest and not AIRPORTS[PLAN.dest] then PLAN.dest = nil; savePlan() end
  saveApts(); FR.rwyNames(apt); return true
end
function FR.aptName(old, new)      -- another name for a whole airport, with all its runways
  local map = {}; for k, r in pairs(AIRPORTS) do if not r.tmp and (r.apt or k:match("^[^/]+")) == old then map[k] = new .. (k:match("/.*$") or "") end end
  local R = {}; for k in pairs(map) do R[k] = AIRPORTS[k]; AIRPORTS[k] = nil end; for k, n in pairs(map) do R[k].apt = new; AIRPORTS[n] = R[k] end
  for _, q in pairs(ROUTES) do if type(q) == "table" then for _, k in ipairs({ "dest", "orig" }) do if q[k] == old then q[k] = new elseif map[q[k] or ""] then q[k] = map[q[k]] end end end end; FR.saveRoutes()
  if map[PLAN.dest or ""] then PLAN.dest = map[PLAN.dest]; savePlan() end; if map[FR.dId or ""] then FR.dId = map[FR.dId] end
  if FR.rwyRen then FR.rwyRen(map) end; saveApts(); return map
end
-- a saved airport on a hill within 3 km of the way ahead is high ground too, whatever was said about the land
function FR.aptTop()
  local H = FR.aptT or { t = -9 }
  if S.t - H.t < 1 and S.t >= H.t and H.dest == PLAN.dest then return H.h end
  FR.aptT = H; if H.dest ~= PLAN.dest or S.onGround then H.h = nil end      -- in flight it stays: the approach must not change when the hill is behind
  H.t, H.dest = S.t, PLAN.dest
  local rw = PLAN.dest and AIRPORTS[PLAN.dest]; if not rw then return nil end
  local from = FR.M and FR.M.toPos or S
  local P = { { x = S.x, z = S.z } }; for _, w in ipairs(PLAN.wps) do P[#P + 1] = w end; P[#P + 1] = rw
  local base = max(rw.elev or CFG.groundY, CFG.groundY)
  for _, r in pairs(AIRPORTS) do
    if (r.elev or 0) > base + 20 and (r.x - rw.x) ^ 2 + (r.z - rw.z) ^ 2 > 9e6 and (r.x - from.x) ^ 2 + (r.z - from.z) ^ 2 > 9e6 and r.elev > (H.h or -1e9) then
      for i = 2, #P do
        local ax, az = P[i].x - P[i - 1].x, P[i].z - P[i - 1].z; local l2 = max(ax * ax + az * az, 1)
        local f = clamp(((r.x - P[i - 1].x) * ax + (r.z - P[i - 1].z) * az) / l2, 0, 1)
        if (P[i - 1].x + f * ax - r.x) ^ 2 + (P[i - 1].z + f * az - r.z) ^ 2 < 9e6 then H.h = r.elev; break end
      end
    end
  end
  return H.h
end
-- THE TERRAIN LINE (owner, 2026-12-22): one number for the whole server, "no ground is higher than Y n" (FR.terr.top; `terrain 350`, `land flat|hills|mountains`).
-- MSA, the minimum safe altitude, is 40 m above it. Automatic flight goes below it only to take off, on the final approach, to land and to climb away again,
-- and where the pilot selects a lower altitude himself (FR.lowSay warns). FR.terrFloor() = the lowest altitude the autopilot aims at: a few metres more,
-- so that a dip in a turn stays above MSA
function FR.terrTop()
  local top, hi = tonumber(FR.terr.top), FR.aptTop()
  -- "hills" and "mountains" are told by their height above the sea; round a high airport they stand on high land
  local dst = PLAN.dest and AIRPORTS[PLAN.dest]
  if top and FR.terr.auto then
    if S.onGround or not FR.depY then FR.depY = groundY end
    top = max(top, max(FR.depY, dst and dst.elev or -1e9) + 100)
  end
  if hi and hi > (top or -1e9) then top = hi end
  return top
end
function FR.msa()      -- the MSA, and whether this air is too thin to fly there
  local top = FR.terrTop(); if not top then return nil end
  local y = top + (CFG.terrClear or 40); return round(y), y + CFG.gearOffset > CFG.ceiling - 10
end
function FR.terrFloor()
  local top = FR.terrTop(); return top and min(top + (CFG.terrClear or 40) + CFG.gearOffset + (CFG.profile and 8 or 4), CFG.ceiling - 10)
end
function FR.lowSay(y)      -- an altitude selected by hand below the MSA: said, not refused
  local m = FR.msa(); if m and y and y < m then return "BELOW MSA " .. m .. ": TERRAIN UP TO " .. round(FR.terrTop()) end
end
-- the caution on the screens: flown by hand, or at an altitude or a rate selected by hand, below the MSA and not at an airport
function FR.lowNow()
  local M = FR.M; if not M or M.phase ~= "AIR" or M.liftT or M.gaT or S.onGround or M.ap and (M.vert == "VNAV" or M.vert == "GS") and M.lat ~= "MAN" then return nil end
  local m = FR.msa(); return m and S.y < m - 1 and not FR.inApt(S.x, S.z) and m or nil
end
-- height above the highest ground there may be here. The cruise over hills is 40 m above their tops: enough for the tune
function FR.clear() return (FR.gd and FR.gd.y and S.t - FR.gd.t < 2.5) and S.ra or S.ra - FR.hillOver() end
function FR.hillOver() return max(0, (tonumber(FR.terr.top) or groundY) - groundY) end      -- how far hills may stand above the ground believed here
-- can this air carry the plane to runway rw at all? nil = yes, else the reason
function FR.thin(rw)
  if rw and CFG.ceiling - (rw.elev or CFG.groundY) - CFG.gearOffset < (FR.prop and 34 or 70) then return "AIR TOO THIN THERE: RUNWAY AT Y " .. round(rw.elev) .. ", PLANE'S TOP " .. round(CFG.ceiling) end
  local top = tonumber(FR.terr.top)
  if top and not (FR.hmId and FR.hmCov == FR.hmId) and top + (CFG.terrClear or 40) + CFG.gearOffset > CFG.ceiling - 10 then return "MOUNTAINS TOO HIGH FOR THIS AIR: MSA " .. round(top + (CFG.terrClear or 40)) .. ", PLANE'S TOP " .. round(CFG.ceiling) .. (FR.hmOpp and ", BETTER " .. FR.hmOpp or ", FLY AROUND") end
end
-- saved airports are the only ground heights the computer knows: near one that lies higher than the plain, automatic
-- height stays 60 m above it (the destination: at its approach height), whatever the cruise height or a stop says
function FR.aptFloor()
  local H = FR.aptF or { t = -9 }; FR.aptF = H
  if S.t - H.t < 1 and S.t >= H.t then return H.h, H.id end
  H.t, H.h, H.id = S.t, nil, nil
  for id, r in pairs(AIRPORTS) do
    if r.elev and r.elev > CFG.groundY + 20 then
      local need = r.elev + 60
      if id == PLAN.dest and FR.dstFaf then need = min(need, FR.dstFaf) end
      need = min(need, CFG.ceiling - 10)
      local d = sqrt((S.x - r.x) ^ 2 + (S.z - r.z) ^ 2)
      if d < 9000 + max(0, need - S.y) * 20 and need > (H.h or -1e9) then H.h, H.id = need, id end
    end
  end
  return H.h, H.id
end
-- approach definition per runway (rw.app overrides): glideslope, FAF height above the runway, IF distance,
-- threshold crossing height, aim point, missed-approach pattern side and altitude
local APPDEF = { gs = 2.5, fafAgl = 80, ifDist = 9000, tch = 3, aim = 80, side = "R", via = "STR", patW = 3000 }
-- limits for pilot entries (MCDU PERF APPR)
-- (glideslope: the first aircraft landed at up to 7 degrees in the simulator, sinking 2.1 m/s at the touch; others only checked up to 4.5)
local APPLIM = { gs = { 1.5, CFG.profile and 8 or 10 }, fafAgl = { 40, 250 }, ifDist = { 3000, 25000 }, tch = { 0, 15 }, aim = { 0, 400 }, cvA = { 20, 90 }, sd = { 12, 45 },
  maAlt = { 90, 250 }, patW = { 1500, 6000 }, obsD = { 0, 6000 }, obsH = { 0, 600 } }
-- ===== air by altitude. Flying always uses the pressure the world reports at the plane; this part finds the top
-- height (where the air gets too thin) from the chosen air-curve preset (see below)
local AIR = { sel = "DEFAULT", src = "DEFAULT", minP = CFG.minPress or 0.51 }
local function airCurve(pts, y)   -- Sable's rule: cubic Hermite between points, flat outside them, never below 0
  local n = #pts
  if n == 0 then return 1 end
  if n == 1 or y <= pts[1].altitude then return pts[1].value end
  if y >= pts[n].altitude then return pts[n].value end
  for i = 1, n - 1 do
    local a, b = pts[i], pts[i + 1]
    if y < b.altitude then
      local h = b.altitude - a.altitude; local D = b.value - a.value; local t = (y - a.altitude) / h
      local c3 = (a.slope + b.slope) * h - 2 * D
      local c2 = 3 * D - (2 * a.slope + b.slope) * h
      return max(((c3 * t + c2) * t + h * a.slope) * t + a.value, 0)
    end
  end
  return pts[n].value
end
local function worldP(y)
  local ok, p = pcall(function() return aerodynamics.getAirPressure(S.x or 0, y, S.z or 0) end)
  return ok and tonumber(p) or nil
end
-- Air curves are kept as presets. DEFAULT is the curve the mod ships with (Sable's own default, exact values) and
-- is used until another one is chosen. SERVER is read live from Sable: the curve this server really applies in
-- this dimension. Every other preset is an imported Sable dimension-physics file in /air/NAME.json.
local AIR_DEFAULT = { base = 1, g = -11, pts = {
  { altitude = -38.366277027041093, value = 1.5, slope = -0.006 },
  { altitude = 63, value = 1, slope = -0.004 },
  { altitude = 263, value = 0.44932896411722156, slope = -0.0017973158564688863 },
  { altitude = 280, value = 0.41979029080811425, slope = -0.001679161163232457 },
  { altitude = 320, value = 0, slope = -0.020989514540405714 } } }
function FR.airPts(list)
  local pts = {}
  for _, q in ipairs(list) do
    if type(q) == "table" and tonumber(q.altitude) and tonumber(q.value) then
      pts[#pts + 1] = { altitude = tonumber(q.altitude), value = tonumber(q.value), slope = tonumber(q.slope) or 0 }
    end
  end
  table.sort(pts, function(a, b) return a.altitude < b.altitude end)
  return pts
end
function FR.airParse(txt)
  local ok, j = pcall(textutils.unserializeJSON, txt)
  if not ok or type(j) ~= "table" then return nil, "FILE NOT READABLE" end
  local g = type(j.base_gravity) == "table" and tonumber(j.base_gravity[2]) or nil
  if j.pressure_function == nil and (j.dimension or j.base_pressure) then
    -- Sable itself falls back to its default curve when a file leaves the curve out
    return { pts = AIR_DEFAULT.pts, base = tonumber(j.base_pressure) or 1, g = g, dim = j.dimension }
  end
  if type(j.pressure_function) ~= "table" then return nil, "NOT A PRESSURE FILE" end
  local pts = FR.airPts(j.pressure_function)
  if #pts == 0 then return nil, "NO CURVE POINTS IN FILE" end
  return { pts = pts, base = tonumber(j.base_pressure) or 1, g = g, dim = j.dimension }
end
local function airServer()
  local ok, r = pcall(function() return aerodynamics.getRaw() end)
  if not ok or type(r) ~= "table" or type(r.pressureFunction) ~= "table" then return nil end
  local ok2, p = pcall(r.pressureFunction.getPoints)
  if not ok2 or type(p) ~= "table" then return nil end
  local pts = FR.airPts(p)
  if #pts == 0 then return nil end
  return { pts = pts, base = tonumber(r.pressure) or 1, g = type(r.gravity) == "table" and tonumber(r.gravity.y) or nil,
           dim = r.dimension, prio = tonumber(r.priority) }
end
local function airName(n)
  n = tostring(n or ""); n = n:gsub("^.*[/\\]", ""); n = n:gsub("%.[Jj][Ss][Oo][Nn]$", ""); n = n:upper():gsub("[^A-Z0-9_%-]", "")
  n = n:sub(1, 10)
  if n == "" or n == "DEFAULT" or n == "SERVER" or n == "MEASURED" or n == "SELECTED" then return nil end
  return n
end
local function airGet(name)
  if name == "DEFAULT" then return AIR_DEFAULT end
  if name == "SERVER" then local p = airServer(); if p then return p end; return nil, "SERVER CURVE NOT READABLE" end
  if name == "MEASURED" then        -- the air as measured at the plane's place, turned into a curve
    if AIR.airMeasure then AIR.airMeasure() end
    local ys = {}
    for y in pairs(AIR.meas or {}) do ys[#ys + 1] = y end
    table.sort(ys)
    if #ys < 3 then return nil, "AIR NOT MEASURABLE" end
    local pts = {}
    for i, y in ipairs(ys) do
      local a, b = ys[max(i - 1, 1)], ys[min(i + 1, #ys)]
      pts[i] = { altitude = y, value = AIR.meas[y], slope = (AIR.meas[b] - AIR.meas[a]) / (b - a) }
    end
    return { pts = pts, base = 1 }
  end
  local path = "/air/" .. tostring(name) .. ".json"
  if not fs.exists(path) then return nil, "NOT FOUND" end
  local f = fs.open(path, "r"); local txt = f.readAll(); f.close()
  return FR.airParse(txt)
end
local function airFn(p) return function(y) return p.base * airCurve(p.pts, y) end end
local function airTop(fn)             -- highest level where the air still carries the plane
  local c
  for y = CFG.groundY, CFG.groundY + 800, 2 do
    local v = fn(y); if not v or v < AIR.minP then break end
    c = y
  end
  return (c and c > CFG.groundY + 60) and c or nil
end
local function airDiff(fa, fb, top)    -- biggest difference between two curves from the ground to the top height
  local w
  for y = CFG.groundY, top or (CFG.groundY + 300), 20 do
    local a, b = fa(y), fb(y)
    if a and b then w = max(w or 0, abs(a - b)) end
  end
  return w
end
local function pressAt(y) return (AIR.base or 1) * airCurve(AIR.pts or AIR_DEFAULT.pts, y) end
-- Thin air at a high airport: the wings need more speed for the same lift. The speeds used near the ground (rotation,
-- liftoff, approach, flare) are scaled with the air at that ground; at the usual ground height the factor is 1.
function FR.vk() return FR.airK(groundY) end
function FR.airK(y)      -- the same for ground at any height y
  local C = FR.kC; if not C or C.pts ~= AIR.pts or C.base ~= AIR.base then C = { pts = AIR.pts, base = AIR.base, n = 0 }; FR.kC = C end      -- (another air curve chosen while parked: the old factor stayed)
  y = round((y or CFG.groundY) * 2) / 2; local k = C[y]
  if not k then
    if C.n > 400 then C = { pts = AIR.pts, base = AIR.base, n = 0 }; FR.kC = C end; C.n = C.n + 1
    k = clamp(pressAt(CFG.groundY + CFG.gearOffset) / max(pressAt(y + CFG.gearOffset), 0.3), 0.55, 1.7)      -- lift = pressure x speed: straight proportion. (Below 1: a runway far under sea level, where the air is denser. With at least 1 it came to Y -60 with 88 m/s instead of 58, rose again in every flare and went around for ever: in the game, 2026-12-26)
    C[y] = k
  end
  return k
end
-- The chosen preset sets the top height. It is then checked twice: against the curve the server reports for this
-- dimension (exact), and against the air really measured at the plane's place. Both are shown, neither overrides.
-- A reading takes one game tick, but many can be asked for in the same tick: every 20 m at once, then metre by metre where the air gets
-- too thin. (One after the other they took 2.4 s of the 3.4 s that a restart lasts, in flight or in the takeoff roll without anybody at the controls.)
function FR.airMeasure(force)
  if AIR.meas and not force and os.epoch("utc") - AIR.measT < 60000 then return end
  local function read(l) local r, f = {}, {}; for i, y in ipairs(l) do f[i] = function() r[y] = worldP(y) end end; parallel.waitForAll(table.unpack(f)); return r end
  local g, L = CFG.groundY, {}
  for y = g, g + 860, 20 do L[#L + 1] = y end
  local all = read(L); local top
  if all[g + 60] and all[g + 60] >= AIR.minP then
    top = g + 60; while top < g + 800 and all[top + 20] and all[top + 20] >= AIR.minP do top = top + 20 end
    if top < g + 800 then
      local F = {}; for y = top + 1, top + 19 do F[#F + 1] = y end
      local fine = read(F); while fine[top + 1] and fine[top + 1] >= AIR.minP do top = top + 1 end
    end
  end
  local meas = {}
  for y = g, (top or (g + 200)) + 60, 20 do meas[y] = all[y] end
  AIR.meas, AIR.ceilWorld, AIR.measT = meas, top, os.epoch("utc")
end
AIR.airMeasure = FR.airMeasure
local function measP(y) return AIR.meas and AIR.meas[y] end
function FR.airScan(force)
  local srv = airServer()
  FR.airMeasure(force)
  AIR.ceilSel = airTop(pressAt)
  AIR.ceilSrv = srv and airTop(airFn(srv)) or nil
  -- the plane obeys the curve that is selected (the owner's choice: DEFAULT, SERVER, MEASURED or a file);
  -- a difference to the server's curve or the measured air is shown and said at startup, never applied silently
  local use = AIR.ceilSel or AIR.ceilSrv or AIR.ceilWorld
  if use then CFG.ceiling = use; AIR.ceil = use; FR.ceil0 = use; if FR.prop then FR.propTop() end end
  local top = max(AIR.ceilSel or 0, AIR.ceilSrv or 0, AIR.ceilWorld or 0, CFG.groundY + 100)
  AIR.diffSrv = srv and airDiff(pressAt, airFn(srv), top) or nil         -- chosen preset vs server's curve
  AIR.diff = airDiff(pressAt, measP, top)                                -- chosen preset vs measured air
  AIR.srvMeas = srv and airDiff(airFn(srv), measP, top) or nil           -- server's curve vs measured air
  AIR.srvIsDefault = nil
  if srv then AIR.srvIsDefault = (airDiff(airFn(srv), airFn(AIR_DEFAULT), top) or 1) < 0.001 end
  AIR.srvPrio, AIR.srvDim = srv and srv.prio, srv and srv.dim
  local d = AIR.diffSrv or AIR.diff
  AIR.match = nil
  if d then AIR.match = d < 0.02 end
end
local function airUse(name, force)
  name = tostring(name or "DEFAULT"):upper():gsub("%s", "")
  local p, e = airGet(name)
  AIR.err = nil
  if not p then AIR.err = name .. ": " .. tostring(e); name, p = "DEFAULT", AIR_DEFAULT end
  AIR.sel, AIR.src, AIR.pts, AIR.base, AIR.g = name, name, p.pts, p.base, p.g
  if not AIR.err then               -- a preset that could not be read this time stays the remembered choice
    if not fs.exists("/air") then fs.makeDir("/air") end
    local f = fs.open("/air/selected.txt", "w"); f.write(name); f.close()
  end
  FR.airScan(force)
  if AIR.err then return AIR.err end
  return "AIR " .. name .. ", TOP " .. tostring(AIR.ceil) .. ((AIR.match == false) and " - DIFFERS FROM THIS WORLD" or "")
end
local function airImport(name, txt)
  local p, e = FR.airParse(txt)
  if not p then return nil, e end
  name = airName(name) or "CUSTOM"
  if not fs.exists("/air") then fs.makeDir("/air") end
  local f = fs.open("/air/" .. name .. ".json", "w"); f.write(txt); f.close()
  return name
end
function FR.airDelete(name)
  name = airName(name)
  if not name or not fs.exists("/air/" .. name .. ".json") then return "NO SUCH PRESET" end
  fs.delete("/air/" .. name .. ".json")
  if AIR.sel == name then airUse("DEFAULT") end
  return "AIR PRESET " .. name .. " DELETED"
end
function FR.airList()
  local names = {}
  if fs.exists("/air") then
    for _, f in ipairs(fs.list("/air")) do
      local n = f:match("^(.+)%.json$"); if n and airName(n) == n then names[#names + 1] = n end
    end
  end
  table.sort(names)
  table.insert(names, 1, "MEASURED"); table.insert(names, 1, "SERVER"); table.insert(names, 1, "DEFAULT")
  local srv = airServer()
  local L = {}
  for _, n in ipairs(names) do
    local p, e = airGet(n)
    local it = { name = n, builtin = (n == "DEFAULT" or n == "SERVER" or n == "MEASURED"), sel = (n == AIR.sel), err = (not p) and e or nil }
    if p then
      it.top = airTop(airFn(p))
      local top = max(it.top or 0, CFG.groundY + 100)
      if srv then it.diff = airDiff(airFn(p), airFn(srv), top) else it.diff = airDiff(airFn(p), measP, top) end
    end
    L[#L + 1] = it
  end
  return L
end
function FR.airBoot()
  local sel
  if fs.exists("/air/selected.txt") then local f = fs.open("/air/selected.txt", "r"); sel = f.readAll(); f.close() end
  if fs.exists("/pressure.json") then          -- the single file of the first version becomes a preset
    local f = fs.open("/pressure.json", "r"); local txt = f.readAll(); f.close()
    local n = airImport("CUSTOM", txt); fs.delete("/pressure.json")
    if n and not sel then sel = n end
  end
  -- (another aircraft, nothing chosen yet: the air the game itself uses here, if it tells)
  return airUse(sel or (CFG.profile and airServer() and "SERVER") or "DEFAULT")
end
local airLoad = function() return airUse(AIR.sel, true) end       -- measure and check again (same preset)
pcall(FR.airBoot)

-- stopping / takeoff performance of THIS airframe, learned from its own landings and takeoffs
-- (last 5 of each kept, the worst one is used). Defaults = measured on the real plane.
local LPERF = loadT("/lperf.txt", nil) or {}
for k, L in pairs(LPERF) do      -- (lists of numbers, tdE = lists of them: anything else in there stopped the control loop at every start)
  local function cl(t) for i = #t, 1, -1 do if type(t[i]) ~= "number" then table.remove(t, i) end end end
  if type(L) == "table" and k ~= "def" then cl(L); if k == "tdE" then for q, t in pairs(L) do if type(t) == "table" then cl(t) elseif type(q) ~= "number" then L[q] = nil end end end end
end
-- float = touchdown distance past the aim point (normal flare), floatS = same with the short-field flare,
-- roll = touchdown -> stop with normal braking, rollS = with max braking at once, to = brake release -> liftoff
local LDEF = { float = 265, floatS = 230, roll = 176, rollS = 160, to = 851 }
if not CFG.wheelBrakes then LDEF.roll, LDEF.rollS = 300, 300 end      -- coasting to a stop from touchdown speed (until a landing is measured)
function FR.lperfDefaults(force)
  for k, v in pairs(LDEF) do if force or type(LPERF[k]) ~= "table" or #LPERF[k] == 0 then LPERF[k] = { v }
    if CFG.profile then LPERF.def = LPERF.def or {}; LPERF.def[k] = true end end end
  if force then LPERF.to15, LPERF.to20, LPERF.toQ, LPERF.toQm, LPERF.toF = nil, nil, nil, nil, nil; if CFG.profile then for i = 11, 30 do LPERF["to" .. i] = nil end end end
end
FR.lperfDefaults()
-- roll distances learned with wheel brakes say nothing about coasting (and the other way round): start again
if (LPERF.nb == true) ~= (not CFG.wheelBrakes) then
  LPERF.nb = not CFG.wheelBrakes
  LPERF.roll, LPERF.rollS = { LDEF.roll }, { LDEF.rollS }
  if CFG.profile then LPERF.def = LPERF.def or {}; LPERF.def.roll = true; LPERF.def.rollS = true end
  saveT("/lperf.txt", LPERF)
end
local NOSE = CFG.noseLen or 40           -- nose ahead of the reference point: must stay on the runway
-- ground stop distance from speed V with full brakes. Measured: drag and brakes both act like dampers,
-- V decays ~0.9/s braked (0.25/s unbraked), so distance ~ V/0.9; 0.59/s used = 50 % margin
-- Without wheel brakes the plane coasts: measured 2026-12-21 (40 -> 1 m/s in 11.5 s, 139 m), V decays 0.29/s,
-- distance ~ V/0.29 = 3.45 V; 5 = 45 % margin.
local function stopD(V) return V * (CFG.wheelBrakes and 1.7 or 5) end
local function pmax(t) local m = 0; for _, v in ipairs(t or {}) do m = max(m, v) end; return m end
-- LEARNING OFF (PLANE page, or /learning off): what was measured on this aircraft stays as it is. What was never measured is still measured once, and an aircraft
-- that has not landed yet learns until it has. Thrust and fuel are no learned habits but the state of the engines today: they are always measured.
function FR.lrn() return not FR.set.noLrn or CFG.profile and not LEARN.flown or false end
function FR.lrOff(what) if not FR.lrW or FR.lrW == "lift" and FR.lrS then FR.lrW = what; FR.lrS = nil end end      -- it no longer flies as learned: said once (FR.lrTick), and shown on the PLANE page
function FR.setLrn(on)
  FR.set.noLrn = not on or nil; saveT("/apset.txt", FR.set); FR.lrW, FR.lrS, FR.lrL, FR.npB = nil, nil, nil, nil
  return on and "LEARNING ON" or FR.lrn() and "LEARNING STOPS AFTER THE FIRST LANDING" or "LEARNING OFF: THE VALUES STAY AS THEY ARE"
end
local function learn(k, v)
  FR.appC = nil
  if not FR.lrn() and type(LPERF[k]) == "table" and #LPERF[k] > 0 and not (LPERF.def and LPERF.def[k]) then
    local to = k:sub(1, 2) == "to"
    -- (one or two takeoffs of another aircraft: the next ones take up to a third more, toNeed counts on it too)
    local n = #LPERF[k]; if (to and v or v / FR.vapX()) > (to and CFG.profile and (n == 1 and 1.6 or n == 2 and 1.4) or 1.25) * pmax(LPERF[k]) + 20 * min(FR.sv or 1, 1) then FR.lrOff(to and "takeoff" or "landing") end
    return
  end
  if type(LPERF[k]) ~= "table" then LPERF[k] = {} end
  if LPERF.def and LPERF.def[k] then LPERF[k] = {}; LPERF.def[k] = nil end      -- the first own value replaces the estimate
  if k:sub(1, 2) ~= "to" then v = v / FR.vapX() end
  -- a landing aimed at the threshold that once floated far (a gust) made the runways it needs too short for ever: it never landed on one again, and
  -- so never learned better. It floats no further than a normal landing: what is far above that is forgotten with the next one
  if k == "float" and type(LPERF.floatS) == "table" and not (LPERF.def and LPERF.def.floatS) then
    for i = #LPERF.floatS, 1, -1 do if LPERF.floatS[i] > v * 1.15 then table.remove(LPERF.floatS, i) end end
    if #LPERF.floatS == 0 then LPERF.floatS[1] = min(LDEF.floatS, round(v)) end
  end
  if k == "toQ" then if LPERF.toQm and abs(S.mass / LPERF.toQm - 1) > 0.01 or abs((LPERF.toQx or 3) / CFG.thrScale - 1) > 0.1 then LPERF.toQ = {} end; LPERF.toQm = S.mass; LPERF.toQx = CFG.thrScale end
  local t = LPERF[k]; t[#t + 1] = round(v); while #t > 5 do table.remove(t, 1) end
  saveT("/lperf.txt", LPERF)
end
FR.flDv = 6      -- the last 15 m of the flare: the engines ease off by so many m/s more, for less floating (a player's idea; 7 left the tail 0.9 m, 14 only 0.1)
-- The flare is a curve from the glideslope to the touchdown point (how an airliner lands itself): FR.flX = how far behind the point where the glideslope
-- would meet the runway it ends. It takes FR.flT seconds, longer when there is much sinking to take away.
FR.flT, FR.flA = 6.5, 0.45; FR.fl = { k = 0.25, p = 0.7, h = 0.2, m = 1.5, lead = 2.2, q = 0.2, b = 2, r = 2 }
-- (a small plane sinks 1.2 m/s on the glideslope: there is little to take away. With the 6.5 seconds of an airliner it floated 10 to 19 s and touched 150 m late,
-- the first real propeller plane 200 m)
-- (only in calm air: in gusts the longer flare is the safer one, precision does not count there. Decided in FR.gustTick, before the flare begins)
function FR.flFit() if FR.flC == nil then return CFG.profile and true or false end return FR.flC end
function FR.flV0(a) local v = a.short and 1.2 or 0.9; return FR.flFit() and min(v, max(0.7 * a.vapp * 0.93 * math.tan(rad(a.gs)), 0.5)) or v end      -- the sink it touches down with
-- A steep way down is there to need less runway: the round-out is as firm as that of a real aircraft (up to 0.15 g instead of 0.05), so it begins low and
-- ends early. FR.flF = how much of that counts on this slope: nothing up to 4.5 degrees, all of it from 8.5 on
FR.flS = { a = 1, lead = 1.2, h = 0.5, m = 4, n = 2, v = 3, r = 0.7, e0 = 8, e1 = 16, l1 = 2.2, g = 1, k = 1, nx = 1.25, kg = 0.25, hn = 2, la = 0.5, c = 0.22, cr = 1, sh = 1, nm = 1.2 }      -- a: braking of the sink in m/s2, e0/e1: elevator strength (deg/s2 at approach speed) from which it counts and counts fully, lead/l1: seconds it begins early (strong/weak elevator), v: m/s slower at the start, c: most sink per metre of height near the ground, sh: how far the slope is moved forward on a short runway, nx/nm: reserve in the needed length
function FR.flE() return CFG.profile and clamp((CFG.elEff * (LEARN.tuned and 1 or 0.7) * CFG.Vapp - FR.flS.e0) / (FR.flS.e1 - FR.flS.e0), 0, 1) or 0 end
function FR.flF(gs) return clamp(((gs or 0) - 4.5) / 4, 0, 1) * FR.flE() end
function FR.flL() return FR.flS.l1 + (FR.flS.lead - FR.flS.l1) * FR.flE() end
function FR.flCurve(vs, v0, gs) local t = max(FR.flT * (FR.flFit() and clamp(vs / 2.4, 0.55, 1) or 1) * (1 - 0.4 * FR.flF(gs)), (vs - v0) / max(FR.flA, (0.075 - 0.005 * clamp(vs - 8, 0, 3)) * (vs + v0), FR.flS.a * FR.flF(gs))); return t, (vs + v0) / 2 * t end      -- seconds, height where it begins
function FR.flX(a) local v = a.vapp * 0.93; local tn = math.tan(rad(a.gs)); local t, h = FR.flCurve(v * tn, FR.flV0(a), a.hot and 0 or a.gs); return v * t - (h - a.tch) / tn end
-- the touchdown point of a runway: what is set for it, or where the aiming marks are painted on a real one of that length
function FR.tdRule(l) l = l or 1600; return l < 800 and 170 or l < 1200 and 250 or l < 2400 and 300 or 400 end
function FR.fsAim(a, rw)      -- moves the glideslope so that the flare ends at the touchdown point
  -- (a short runway, coming down steeply: the round-out is longer than on a flat slope, so on free land the slope ends before the runway. It crosses the
  -- start as high as it needs for the round-out, and touches where it would have from 3 degrees)
  local sF = a.short and not a.hot and FR.flS.sh * FR.flF(a.gs) or 0; if a.short and sF <= 0 then return end; local lo
  if FR.hmKnows(rw) and not (a.cv == "L" or a.cv == "R") and not (rw.tops and #rw.tops > 0) then      -- the map: how far forward it may go over all it knows
    local q = FR.hmC and FR.hmC[rw]; if not q or q.id ~= FR.hmId or not q.P or a.obsBad then return end
    local tn = math.tan(rad(a.gs)); lo = -1e9; for _, w in ipairs(q.P) do lo = max(lo, (w[2] + (CFG.obsClear or 15) - a.tch) / tn - max(w[1] - 50 - w[2] * 0.5, 20)) end      -- (a hill has a foot: as hillFit counts it)
  elseif a.obsH or rw.tops and #rw.tops > 0 or (FR.terr.kind or "flat") ~= "flat" and rw.clr ~= true then return end
  local aim0 = a.aim; if a.short then a.aim = round(aim0 - sF * max(FR.flS.nx * FR.flX(a) - FR.flX({ short = true, gs = 3, vapp = a.vapp, tch = a.tch }), 0)); a.shA = a.aim else a.aim = round(max(rw.app and rw.app.aim or FR.tdRule(rw.len), 150) - FR.flX(a) - FR.tdBias(a)); a.tdB = FR.tdBias(a) end
  if lo and lo > a.aim then if lo >= aim0 then a.aim, a.tdB = aim0, nil; return end; a.aim = math.ceil(lo) end; return true
end
-- how far from there it really touched, the last three times on such a slope (normal, steep, very steep): the glideslope moves by as much. (Three real
-- landings touched 96, 110 and 117 m behind the start instead of 300: always the same, so it can be learned)
-- (the short flare of a slow plane in calm air learns for itself: with what two long ones had taught, the glideslope lay 230 m too early and the real
-- propeller plane touched 31 m behind the start of the runway instead of 170)
function FR.tdKey(a) return (a.stp and "x" or a.gs < 4.5 and "n" or "s") .. (FR.flFit() and "c" or "") end
function FR.tdLearn(e, a) FR.appC = nil; local L = type(LPERF.tdE) == "table" and not LPERF.tdE[1] and LPERF.tdE or {}; LPERF.tdE = L; local k = FR.tdKey(a); local t = L[k] or {}; L[k] = t; if #t > 0 and not FR.lrn() then return end
  t[#t + 1] = round(clamp(e, -250, 250)); while #t > 3 do table.remove(t, 1) end; saveT("/lperf.txt", LPERF) end
function FR.tdBias(a) local t, n = type(LPERF.tdE) == "table" and LPERF.tdE[FR.tdKey(a)] or {}, 0; for _, v in ipairs(t) do n = n + v end; return #t > 0 and round(n / (#t + (CFG.profile and #t < 3 and 0.5 or 0))) or 0 end      -- (one landing alone is not believed whole)
function FR.tdOf(a) return round(a.aim + FR.flX(a) + (a.tdB or 0)) end      -- where it will touch down, from the start of the runway
-- a steeper way down floats further before it touches (real landing at 4 degrees: 137 m more than at 2.5)
-- But not without end: from 7 degrees on it stays the same (real landing at 10 degrees: 358 m past the aim point, simulated 440 to 480 at 7 to 10
-- degrees). Counted straight on it was 690 m, and two of three runways among mountains were called too short that are long enough
function FR.floatX(gs, v, hot) local g = max(0, (gs or 2.5) - 2.5); local x = (min(g, 2) * 92 + clamp(g - 2, 0, 3.5) * 50) * (v or CFG.Vapp) / 88
  -- (as far as the round-out is the firm one it touches where that ends)
  local f = hot and 0 or FR.flF(gs); if f > 0 then local function X(q) return FR.flX({ short = true, gs = q, vapp = v or CFG.Vapp, tch = APPDEF.tch }) end; x = x * (1 - f) + f * (max(FR.flS.nx * X(gs) - X(2.5), 0) + FR.flS.nm * (v or CFG.Vapp)) end
  return x end
-- In thin air it comes in faster and is slowed less: the distances it knows are those of the usual ground height, a high runway takes
-- FR.farK times as much (simulated: Y 110 1.3 times, Y 150 1.8 times; the plane rolled over the end of runways it had called long enough)
function FR.farK(y, x) local k = FR.airK(y); return k > 1.02 and k ^ (x or 1.6) or 1 end
-- Until a landing has been measured the float is a guess from the size of the aircraft (the first propeller plane: 20 m; its flare alone takes 82).
-- It called runways long enough on which it then went around three times: it floats at least as far as the flare that it plans
function FR.flG(short)
  local k = short and "floatS" or "float"; local b = pmax(LPERF[k])
  if CFG.profile and LPERF.def and LPERF.def[k] then b = max(b, round(1.25 * FR.flX({ short = short, gs = 2.5, vapp = FR.nrm and FR.nrm.Vapp - FR.lfDV() or CFG.Vapp, tch = APPDEF.tch })))
    if short and not LPERF.def.float then b = max(b, pmax(LPERF.float)) end end      -- (what a normal landing really took is the best guess for a short one)
  return b
end
local function ldgNeed(aim, short, gs, y, v, hot)      -- v: approach speed (default: the one set now)
  return round((aim + (FR.floatX(gs, v, hot) + (FR.flG(short) + pmax((short and CFG.wheelBrakes) and LPERF.rollS or LPERF.roll)) * FR.vapX(v)) * FR.farK(y)) * 1.15 + NOSE)
end
-- Every airport has its own approach speed: what the pilot chose there (rw.app.dV, a difference), else the usual one, and on a runway that is too
-- short for that as much slower as it takes (at most 6 %). Gives back the difference in m/s, and true if the computer lowered it.
function FR.vapLim(gs) local b = FR.nrm.Vapp; return -round(b * ((gs or 0) > 4.05 and 0.03 or 0.06)), round(b * 0.05) end      -- (steep and slow: up to 3.5 m/s at the touch in gusts)
function FR.vapD(rw, gs)
  if not FR.nrm then return 0 end
  local lo, hi = FR.vapLim(gs); local own = rw and rw.app and tonumber(rw.app.dV)
  local lo1, hi1 = lo, hi; if FR.ov("dV") then lo1, hi1 = -round(0.4 * FR.nrm.Vapp), round(0.6 * FR.nrm.Vapp) end
  if own then return clamp(own, lo1, hi1) end
  local d = clamp(tonumber(FR.set.dVapp) or 0, lo1, hi1); if not (rw and rw.len) then return d end
  local d0 = d
  while d > lo and rw.len < ldgNeed(0, true, gs, rw.elev, FR.nrm.Vapp - FR.lfDV() + d) do d = max(d - 1, lo) end
  if rw.len < ldgNeed(0, true, gs, rw.elev, FR.nrm.Vapp - FR.lfDV() + d) then return d0 end      -- too short anyway
  return d, d < d0
end
-- Takeoff thrust is chosen like on an airliner: the least that the runway allows. Level 1 = FLEX, the thrust the
-- plane was tuned and flown on; higher levels (in units of that thrust, up to what the engines have and toMaxX)
-- are used only when the runway is too short for FLEX. Each level learns its own takeoff distance; until then
-- it is estimated from the FLEX distance (ratios from the simulator).
FR.toEst = { [1] = 1, [1.5] = 0.65, [2] = 0.55, [3] = 0.52 }      -- deliberately long until that level has been flown
function FR.toLevels()
  local L = { 1 }
  if CFG.profile then               -- other aircraft: normal thrust, and everything the engines have
    local x = floor(min(1 / (FR.prop and FR.propK0() or CFG.thrK), CFG.toMaxX or 3) * 10 + 0.5) / 10
    if x > 1.05 then L[2] = x end
    return L
  end
  for _, x in ipairs({ 1.5, 2, 3 }) do if x <= 1 / CFG.thrK + 0.01 and x <= (CFG.toMaxX or 3) then L[#L + 1] = x end end
  local f = min(1 / CFG.thrK, CFG.toMaxX or 3); if f > L[#L] * 1.02 then L[#L + 1] = f end      -- everything they have: at x1.1 it took off with 91 % (real, 2026-12-25)
  return L
end
-- (another aircraft always takes off with the most thrust it has. Its distances stood under the thrust ratio of that day, and the ratio changes when it has been
-- weighed or tuned: it never found them again and went by half of a wrong number, 8 of 28 aircraft were told 180 to 350 m where they need up to 435)
function FR.toKey(x) return CFG.profile and "toF" or (x == 1) and "to" or string.format("to%d", round(x * 10)) end
function FR.toRun(x)      -- the run of another aircraft to the lift-off, how often it was measured
  local t, m = LPERF.toF, 0; if type(t) == "table" and #t > 0 then return pmax(t), #t end
  for k, v in pairs(LPERF) do if type(v) == "table" and (tostring(k):match("^to%d+$") or k == "to" and not (LPERF.def and LPERF.def.to)) then m = max(m, pmax(v)) end end      -- (as older versions kept it)
  if m > 0 then return m, 1 end
  return pmax(LPERF.to) * (FR.toEst[x] or max(0.52, 1.35 - 0.35 * x)), 0
end
-- Too late to stop, but does it fly before the end? Airliners decide the same with V1. Only with what this aircraft has shown: how it gains speed now, or in the first two seconds how far it needed before
function FR.goOn(rem)
  if not CFG.profile or FR.first or not LEARN.vlo or type(LPERF.toF) ~= "table" or #LPERF.toF == 0 then return false end
  if FR.ac and FR.ac.a and FR.ac.id == FR.M.toT then return FR.liftD() < 0.85 * rem end
  return pmax(LPERF.toF) * FR.farK(groundY, 0.8) * max(1 - (S.V / (LEARN.vlo * FR.vk())) ^ 2, 0) * 1.3 < rem
end
local function toNeed(x, y)      -- y: height of the runway (default: where the plane stands)
  x = x or 1
  local t = LPERF[FR.toKey(x)]
  local d = (x ~= 1 and type(t) == "table" and #t > 0) and pmax(t) or pmax(LPERF.to) * (FR.toEst[x] or max(0.52, 1.35 - 0.35 * x))
  local n; if CFG.profile then d, n = FR.toRun(x) end
  -- with the elevator up at once (FR.isShortTO) it needs far less: 385 m in the first real one, instead of 600 to 680. Known only after one
  -- (and only for the weight it was flown with: 3 % heavier it needs 120 m more, 10 % heavier the nose does not come up at all)
  -- (and with engines as strong as then: 385 m at x3 are 900 at x1.1)
  if not CFG.profile and x > 1 and type(LPERF.toQ) == "table" and #LPERF.toQ > 0 and CFG.thrScale > 0.9 * (LPERF.toQx or 3) then
    if not LPERF.toQm and (S.mass or 0) > 0 then LPERF.toQm = S.mass end
    if (S.mass or 0) <= (LPERF.toQm or 0) * 1.01 then d = min(d, pmax(LPERF.toQ) * 1.1) end
  end
  -- the pilot chose a later rotation: the roll grows with the square of the speed (on the safe side)
  if FR.nrm and FR.nrm.Vr and not FR.first and CFG.Vr > FR.nrm.Vr then d = d * (CFG.Vr / FR.nrm.Vr) ^ 2 end
  -- (another aircraft knows it from one or two takeoffs, the first with all its thrust: the next one took up to a third more)
  return round(d * ((n and n < 3) and (n == 1 and 1.6 or 1.4) or 1.15) * FR.farK(y or S.onGround and groundY or CFG.groundY, 0.8) + NOSE)
end
local function toNeedMin(y) local L = FR.toLevels(); return toNeed(L[#L], y) end
function FR.toPick(rem)          -- takeoff always uses the most thrust there is; nil = runway too short even so
  local L = FR.toLevels(); local x = L[#L]
  -- (before its first takeoff nobody knows how far another aircraft needs: the guess says 650 to 1300 m, 15 aircraft took 48 to 860. It is not refused with a made-up
  -- number; on the roll it stops by itself while there is room to)
  if not rem or rem >= toNeed(x) or CFG.profile and FR.first and rem >= 300 then return x end
end
-- FLEX, as on an airliner: the pilot allows it, and the least thrust is taken for which this runway is long enough. Never under 60 % (airliners have
-- the same limit): on its wheels the first aircraft already needs 56 % to hold 72 m/s. Full thrust all the same when something speaks against it
function FR.toPct(x) return round(min(1, x * (FR.prop and FR.propK0() or CFG.thrK)) * 100) end
function FR.fxKey(x) return "tofx" .. FR.toPct(x) end
function FR.fxRun(x)      -- the run to the lift-off with this thrust, held until it flies
  local L = FR.toLevels(); local X = L[#L]; local f = x / X
  local q = LPERF[FR.fxKey(x)]; if type(q) == "table" and #q > 0 then return pmax(q) * (#q < 3 and 1.3 or 1.15), true end
  if not CFG.profile then      -- first aircraft: from its full-thrust runs (simulator: with 60 % 1.06 times as far)
    local t = LPERF[FR.toKey(X)]; t = type(t) == "table" and #t > 0 and not (LPERF.def and LPERF.def[FR.toKey(X)]) and t
    return t and pmax(t) * (1 + 0.3 * (1 - f)) * 1.2 or nil
  end
  -- others: the drag that grows with the square of the speed follows from the run with full thrust and how hard it pulled at the start
  local d, n = FR.toRun(X); local a, v = LEARN.toA, LEARN.vlo
  if n < 1 or not a or not v then return end
  local d0 = v * v / (2 * a); local lo, hi = 0.3, 0.98
  for _ = 1, 20 do local u = (lo + hi) / 2; if -math.log(1 - u) / u * d0 < d then lo = u else hi = u end end
  local u = hi / f; if u > 0.85 then return end      -- too little left over the drag to reach that speed
  return max(d, d0) * (math.log(1 - u) / u / f) / (math.log(1 - hi) / hi) * (n == 1 and 1.6 or n < 3 and 1.4 or 1.25)
end
function FR.toFlex(id, rem)      -- the thrust level, or nil and why not
  if FR.prop then return nil, "PROPELLERS" end
  if FR.first or not FR.thrKnown then return nil, "FIRST FLIGHT" end
  if FR.st and FR.st.chg then return nil, "PLANE WAS CHANGED" end
  if (FR.deadN or 0) > 0 then return nil, "ENGINE STOPPED" end
  if not (id and rem) then return nil, "NO RUNWAY LENGTH" end
  local opp = FR.oppRwy(id); local oa = opp and AIRPORTS[opp] and AIRPORTS[opp].app
  if oa and oa.obsD and (oa.obsH or 0) > 0 then return nil, "HILL AHEAD" end
  if FR.vk() > 1.05 then return nil, "THIN AIR" end
  if FR.nrm and FR.nrm.Vr and CFG.Vr > FR.nrm.Vr then return nil, "YOUR OWN VR" end
  local L = FR.toLevels(); local X = L[#L]; if FR.toPct(X) < 95 then return nil, "NEEDS ALL OF IT" end
  local some
  for _, f in ipairs({ 0.6, 0.67, 0.75, 0.83, 0.9 }) do
    local d = FR.fxRun(f * X); some = some or d
    if d and rem >= round(d * FR.farK(groundY, 0.8) + NOSE) then return f * X, round(d * FR.farK(groundY, 0.8) + NOSE) end
  end
  return nil, some and "RUNWAY IS SHORT" or CFG.profile and LEARN.toA and LEARN.vlo and "NEEDS ALL OF IT" or CFG.profile and LEARN.vlo and not LEARN.toA and "A VERY SHORT ROLL" or "FULL ONCE FIRST"
end
function FR.toga(why)      -- all the thrust there is, in the middle of a FLEX takeoff
  if FR.M.phase ~= "TAKEOFF" or not FR.M.flex then return end
  local L = FR.toLevels(); FR.M.toX = L[#L]; FR.M.flex = nil; FR.M.toMix = true; FR.M.full = CFG.profile and true or nil; return "TOGA" .. (why and (": " .. why) or " SET")
end
function FR.fxTick(rem)      -- FLEX is watched on the roll: slower than planned (heavier, a wheel dragging), or the nose stays down: full thrust
  FR.accTick()
  if FR.M.lineUp or S.V < 12 or not FR.M.toT then return end
  local t = FR.M.rotate and FR.M.rotT and S.clk - FR.M.rotT or 0
  if t > 10 then return FR.toga("NO LIFT-OFF") end
  if FR.ac.a0 and FR.ac.a and not FR.M.rotate and rem and FR.liftD() > rem - NOSE - 20 then return FR.toga("FLEX IS NOT ENOUGH") end
end
-- save a runway from its two ends: both directions, each with threshold, end and length
local function saveRwyEnds(apt, x1, z1, x2, z2, elev, fwdId, elev2, oldId)      -- oldId: the saved runway that is changed (else: the one at the same place, if any)
  if not (apt and x1 and z1 and x2 and z2) or #apt == 0 or #apt > 6 or apt:find("/") then return nil, "FORMAT ERROR" end
  local dx, dz = x2 - x1, z2 - z1; local len = sqrt(dx * dx + dz * dz)
  if len < 100 then return nil, "ENDS TOO CLOSE" end
  local M = FR.M or {}
  local dr = PLAN.dest and AIRPORTS[PLAN.dest]
  if dr and (dr.apt or PLAN.dest:match("^[^/]+")) == apt then
    if M.phase == "APPROACH" or M.phase == "FLARE" or (M.phase == "ROLLOUT" and M.td) then return nil, "LANDING THERE NOW" end
    if M.phase == "AIR" then FR.destNew = true end      -- the runway may have moved: the route to it is made again
  end
  local crs = round((deg(atan2(dx, -dz)) % 360) * 10) / 10
  local gone, was = {}, oldId or fwdId; was = was and AIRPORTS[was] and was
  if was then gone[was] = AIRPORTS[was]; local o = FR.oppRwy(was); if o then gone[o] = AIRPORTS[o] end end
  for k, r in pairs(AIRPORTS) do if not r.tmp and (r.apt or k:match("^[^/]+")) == apt and FR.sameRwy(r, x1, z1, x2, z2) then gone[k] = r end end
  local dk, from; for k, r in pairs(gone) do if k == PLAN.dest then dk = abs(wrap180(r.crs - crs)) < 90 and 1 or 2 end; if (r.apt or apt) ~= apt then from = r.apt end end
  for k in pairs(gone) do AIRPORTS[k] = nil end
  local ids, new = {}, {}
  for k = 0, 1 do
    local c = (crs + 180 * k) % 360
    local id = (k == 0 and fwdId) or (apt .. "/" .. rwyIdent(c))
    while AIRPORTS[id] do id = id .. "~" end      -- (one beside it has that number: the letters follow)
    local app, el; for _, r in pairs(gone) do if abs(wrap180(r.crs - c)) < 90 then app, el = app or r.app, el or r.elev end end
    new[k + 1] = { x = (k == 0) and x1 or x2, z = (k == 0) and z1 or z2, ex = (k == 0) and x2 or x1, ez = (k == 0) and z2 or z1,
      crs = c, elev = elev or el or CFG.groundY, len = round(len), apt = apt, app = app }
    if elev and elev2 then new[k + 1].elev = (k == 0) and elev or elev2; new[k + 1].elev2 = (k == 0) and elev2 or elev end
    AIRPORTS[id] = new[k + 1]; ids[k + 1] = id
  end
  if dk then PLAN.dest = ids[dk] end
  local map = FR.rwyNames(apt); local own, other = { [ids[1]] = true, [ids[2]] = true }, nil
  ids[1], ids[2] = map[ids[1]] or ids[1], map[ids[2]] or ids[2]
  for k, n in pairs(map) do if not own[k] and AIRPORTS[n].crs < 180 == (AIRPORTS[ids[1]].crs < 180) then other = other and "OTHERS RENAMED" or k:match("/(.*)$") .. " IS NOW " .. n:match("/(.*)$") end end
  if from then FR.rwyNames(from) end
  if dk then savePlan() end
  saveApts()
  return apt .. "/" .. ids[1]:match("/(.*)$") .. "+" .. ids[2]:match("/(.*)$") .. " " .. round(len) .. "M", ids[1], ids[2], other
end
-- ===== very steep approaches =====
-- As the Space Shuttle did it: down a steep line, an early pull-up onto a shallow one (3 degrees), and from there the usual flare. The wings carry nearly
-- the whole weight even at an angle of attack of 0, so the nose cannot just be pushed over: the plane slows down first and gets slower still while the
-- path bends down (at 45 degrees the wings need only 70 % of the lift). FR.syPlan works the bends out from the wings and the air:
-- a table of points { x (before the aim point), h (above it), g (angle, degrees), v (speed) } from the bottom to the top, or nil if there is no room.
FR.syT = { sl = 14, sv = 4, sr = 2.2, lt = 1.2, er = 6, ta = 0.7, ka = 1.2, td = 0.5, tt = 0.6, kv = 1.2, go = 0.3, kx = 0.05, t1 = 1.4, w = 0.5, kg = 0.6, kh = 0.25, tp = 0.5, br = 0.8, kq = 0.25 }
FR.sy = { sh = { { 3, 90 }, { 5, 75 } }, au = 21, as = 15, dn = -11, lv = 20, vs = 60, vo = 1.45, vlo = 0.6, tm = 34, tr = 30, te = 7, ar = 13, qx = 15, kr = 4, rk = 0.6, ne = 0.09, nm = 0.0072, nt = 5, er = 4, hold = 1, cl = { 0, 10, 20, 26, 32 }, gd = 32, lz = 18, vz = 70, az = 18, tz = 16, lead = 6, up2 = 8,
  amax = 23, amin = -12, dk = CFG.profile and 0 or 0.12, lb = CFG.profile and CFG.liftB or 0.84, tk = CFG.profile and CFG.thrustMax or 97200 }      -- (measured in flights 39 to 55)
-- Everything is flown in small steps on paper first, as the plane will do it: with the engines idle the speed bleeds away at the top, the wings let go
-- and the bend gets tight; down the straight part SLOWLY, close to the slowest speed; at the bottom the engines push it round the corner. With a fixed
-- speed all the way (as it was until v127) 26 degrees was the end. C.au and C.tm leave a reserve of lift and thrust for wind and errors.
-- points { x, h, g, v, t }: t = thrust in m/s2.
local pressAt0 = pressAt
function FR.syPlan(go, elevC, vapp, top, gi, hi, hmin)
  local C, M0, G0 = FR.sy, S.mass, S.grav
  local dt = 0.1
  local function K(p) return p * liftNat(p) / M0 end      -- lift per m/s, m/s2
  -- (the air of every 10 m is looked up once: this runs on a small computer)
  local AT, KT = {}, {}; local function pressAt(y) local i = floor(y / 10); local a, b = AT[i], AT[i + 1]; if not a then a = pressAt0(i * 10); AT[i] = a end; if not b then b = pressAt0(i * 10 + 10); AT[i + 1] = b end; return a + (b - a) * (y / 10 - i) end
  local mem = {}
  local function step(q, a, t)      -- q: v, g (descent angle), x, y (height); a: angle of attack
    local p = pressAt(q.y); local sa = sin(rad(a)); local k = K(p) * q.v
    local up = k * (CFG.liftA + C.lb * sa) + t * sa - G0 * math.cos(rad(q.g))
    q.dg = -deg(up / q.v); q.g = q.g + q.dg * dt
    q.v = max(q.v + (t * math.cos(rad(a)) + G0 * sin(rad(q.g)) - C.dk * q.v * p - k * sa * (CFG.liftA + C.lb * sa)) * dt, 20)
    q.x = q.x + q.v * math.cos(rad(q.g)) * dt; q.y = q.y - q.v * sin(rad(q.g)) * dt
  end
  -- the nose: the elevator against the aircraft's own straightening, its damping and the lift of the engines (measured in 3400 moments of real flights)
  local ra = 0; local function lim(a, q, t)      -- how quickly it can begin to turn up and down
    local vp = q.v * pressAt(q.y); local own = -C.nm * vp * (a + 0.5) - 0.3 * (ra - (q.dg or 0)) + C.nt * (t or 0) * M0 / C.tk
    return max(C.ne * vp + own, 2), max(C.ne * vp - own, 2) end
  local function nose(a, want, q, t)
    local up, dn = lim(a, q, t)
    local e = want - a; local g = q.dg or 0; local r = clamp(clamp(e * 2, max(-C.ar, -C.qx + g), min(C.ar, C.qx + g)), -sqrt(1.4 * up * abs(e)), sqrt(1.4 * dn * abs(e))); ra = clamp(r, ra - dn * dt, ra + up * dt); return a + ra * dt end
  local function aFor(v, g, p, t) return deg(asin(clamp((G0 * math.cos(rad(g)) - K(p) * v * CFG.liftA) / (K(p) * v * C.lb + (t or 0)), -1, 1))) end      -- angle of attack on a straight line
  local function low(g, p) return FR.vAt(C.as, p) * math.cos(rad(g)) end      -- the slowest speed on the straight part
  local function pull(gm, tq, vi)      -- the corner at the bottom; its height is not known beforehand, so start from a guess and correct it
    local y0 = elevC + hi + (mem.pull or 120); local L, q, vs, rec
    for _ = 1, mem.pull and 1 or 3 do
      local p = pressAt(y0); vs = max(C.vs * vapp / 88, low(gm, p), vi or 0); q = { v = vs, g = gm, x = 0, y = y0 }; local a, t = aFor(vs, gm, p), 0; L = { { x = 0, y = y0, g = gm, v = vs, t = 0, a = a } } ra = 0
      rec = nil; for n = 1, 150 do if n % 40 == 0 and FR.syRest then FR.syRest() end
        local as = aFor(q.v, q.g, pressAt(q.y), t); local _, d2 = lim(a, q, t)
        local pg = q.g - max(-(q.dg or 0), 0) * (0.5 * max(a - as, 0) / C.ar + max(ra + C.ar, 0) / (2 * d2))      -- where it ends if the nose begins to go back now
        rec = rec or pg <= gi; a = nose(a, rec and as or C.au, q, t)
        local th = max(C.dk * q.v * pressAt(q.y) - G0 * sin(rad(q.g)), 0); t = clamp((q.g > gi + C.te) and max(tq, th) or th, t - C.tr * dt, t + C.tr * dt)      -- then only what holds the speed
        step(q, a, t); L[#L + 1] = { x = q.x, y = q.y, g = max(q.g, gi), v = q.v, t = t, a = a }
        if rec and abs(a - as) < 2.5 then break end
      end
      if not rec or abs(q.g - gi) > 5 then return nil end
      mem.pull = y0 - q.y; y0 = elevC + hi + mem.pull
    end
    return L, q, vs
  end
  local make1
  local function make(gm, cl)      -- the speed on the straight part is whatever the dive makes it: work both ends out until they agree
    local vi, R, H; local gi2 = gm; mem = {}
    for _ = 1, 6 do local v, g; R, H, v, g = make1(gm, cl, vi, gi2); if not v then return nil, H end; if abs(v - (vi or 0)) < 1.5 and abs(g - gi2) < 0.3 then break end; vi = vi and (vi + v) / 2 or v; gi2 = g end
    return R, H
  end
  function make1(gm, cl, vi, gp)
    local lo, hi2 = 0, C.tm; local L, q, vs
    for n = 1, 5 do      -- as much thrust as it may have without coming out too fast
      local t = (n == 1) and hi2 or (lo + hi2) / 2; if FR.syRest then FR.syRest() end; local a, b, c = pull(gp, t, vi)
      if a and b.v <= C.vo * vapp then L, q, vs = a, b, c; lo = t; if n == 1 then break end elseif a or n == 1 then hi2 = t else lo = t end
    end
    if not L then return nil, 9e3 end
    local R = { { x = 0, h = 0, g = gi, v = vapp, t = -1 }, { x = hi / math.tan(rad(gi)) * 0.45, h = hi * 0.45, g = gi, v = vapp, t = -1 } }      -- the flat part: back to approach speed in its first half
    local xi = hi / math.tan(rad(gi)); local yE, xE = L[#L].y, L[#L].x
    for i = #L, 1, -2 do local w = L[i]; R[#R + 1] = { x = xi + xE - w.x, h = hi + w.y - yE, g = w.g, v = w.v, t = w.t, a = w.a, s = (i - 1) * dt } end; local nP = #R
    local e = R[#R]; local h0, x0 = e.h, e.x
    -- the bend at the top: how high is it, and how fast does the plane come out of it?
    local hs, th, T, u, vn = 0, 0; local gE = gm
    local function push(yt)      -- from level flight at height yt until the path is as steep as wanted; how high above the corner is it then?
      local p = pressAt(yt); u = { v = (cl > 0) and max(FR.vAt(C.lz, p), C.vz * vapp / 88) or FR.vAt(C.lv, p), g = 0, x = 0, y = yt }; T = { { x = 0, y = yt, g = 0, v = u.v, t = 0, a = aFor(u.v, 0, p) } }
      local up, crest, rec = cl > 0, yt; local a, t = (cl > 0) and aFor(u.v, 0, p) or C.lv, 0; ra = 0
      for n = 1, 250 do if n % 40 == 0 and FR.syRest then FR.syRest() end
        local vE = max(low(gm, pressAt(u.y)), C.vs * vapp / 88 * 0.95); local left = (gm - u.g) / max(C.er, 1); local as = aFor(u.v, u.g, pressAt(u.y), t)
        local u2 = lim(a, u, t)
        local pg = u.g + max(u.dg or 0, 0) * (0.5 * max(as - a, 0) / C.ar + max(C.ar - ra, 0) / (2 * u2)) * C.rk; rec = rec or not up and pg >= gm
        if up and -u.g >= cl - C.lead then up = false end      -- the hop: a short climb, so that it is slow at the crest
        a = nose(a, up and C.az or rec and as or C.dn, u, t)
        t = (up or u.v < (rec and vE or FR.vAt(C.lv + 2, pressAt(u.y)) * math.cos(rad(u.g)) * C.vlo)) and min(t + C.tr * dt, up and C.tz or C.tm * 0.6) or max(t - C.tr * dt, 0)      -- idle until the bend is nearly done
        step(u, a, t); crest = max(crest, u.y); T[#T + 1] = { x = u.x, y = u.y, g = u.g, v = u.v, t = t, a = a }
        if rec and abs(a - as) < 2.5 then break end
        if u.y < elevC + h0 or crest > min(top + 60, 960) then return nil, crest end
      end
      if not rec or abs(u.g - gm) > 6 then return nil, crest end; local ge = u.g; gE = ge
      th = yt - u.y; R.crest = crest - yt
      -- the straight part: its engines only help when it would be too slow for the pull-up
      local ps = pressAt(elevC + h0 + 20); local v, s = u.v, 0; local v2 = max(C.vs * vapp / 88, low(ge, ps))
      while s < v * C.hold or v < v2 - 1 and s < 3000 do local af = sin(rad(aFor(v, ge, ps))); v = v + ((v < v2) and C.up2 or G0 * sin(rad(ge)) - C.dk * v * ps - K(ps) * v * af * (CFG.liftA + C.lb * af)) * 0.2; s = s + v * 0.2 end
      vn, hs = v, max(s * sin(rad(ge)), (hmin or 0) - h0 - th); return u.y - (elevC + h0 + hs), crest
    end
    -- the height of the level part, by halving: too low = it gets there under the corner (or not at all)
    local ya, yb = elevC + h0 - 60, top; local ok
    if mem.push and mem.push > ya and mem.push < yb then ya, yb = max(ya, mem.push - 40), min(yb, mem.push + 40) end      -- (the round before came out about here)
    for n = 1, 9 do local m = (ya + yb) / 2; if FR.syRest then FR.syRest() end; local e, cr = push(m)
      if e and abs(e) < 4 then ok = true; mem.push = m; break end
      if (e and e > 0) or (not e and cr > min(top + 60, 960)) then yb = m else ya = m end end
    if not ok then mem.push = nil; local e = push((ya + yb) / 2); if not e or abs(e) > 12 then return nil, 9e3 end; hs = hs + e end
    local H = h0 + hs + th; if FR.syDbg then print(('DBG gm %d pull %.0f (v %.0f->%.0f thrust to %.0f) straight %.0f bend %.0f+%.0f (v %.0f->%.0f, %.1fs) H %.0f'):format(gm, h0 - hi, vs, q.v, lo, hs, th, R.crest, T[1].v, u.v, #T * dt, H)) end; if elevC + H + R.crest > top then return nil, H + R.crest end
    local xs = x0 + hs / math.tan(rad(gE))
    local sB = (#T - 1) * dt; local sP = sB + hs / sin(rad(gE)) / max((u.v + vs) / 2, 20)
    for i = 3, nP do R[i].s = R[i].s + sP end; R[2].s = R[3].s + (R[3].x - R[2].x) / vapp; R[1].s = R[2].s + R[2].x / vapp
    for i = #T, 1, -2 do local w = T[i]; R[#R + 1] = { x = xs + u.x - w.x, h = h0 + hs + w.y - u.y, g = w.g, v = w.v, t = (i == #T) and -1 or w.t, a = w.a, s = (i - 1) * dt } end; R.nP, R.sB, R.hP = nP, sB, h0
    e.t = -1      -- (-1: no thrust from the plan, the speed law alone)
    local z = R[#R]; if #T % 2 == 0 then z = { x = xs + u.x, h = H, g = 0, v = T[1].v, t = 0, a = T[1].a, s = 0 }; R[#R + 1] = z end
    R.H, R.X, R.g, R.xi = H, z.x, floor(gE + 0.5), xi; return R, H, vn, gE
  end
  -- the steepest one that fits: the height grows with the angle
  local function best(gm)      -- straight over the top while that fits well, else with a hop
    local n, a; for i = 1, #C.cl do if i > 1 or gm <= C.gd then local L, H = make(gm, C.cl[i]); if L then return L end; n = min(n or H, H) end end
    return nil, n
  end
  local L, H = best(floor(go)); local need = H
  if L then      -- (it comes out a few degrees beside what was aimed at: aim again)
    local t, aim = floor(go), floor(go)
    for _ = 1, 4 do if L.g == t then break end; aim = clamp(aim + t - L.g, 8, 50); local q = best(aim); if not q then aim = aim - floor((t - L.g) / 2) - 1; q = best(aim) end      -- (that much does not fit: half way)
      if not q or abs(q.g - t) >= abs(L.g - t) then break end; L = q end
    L.need = L.H; return L end
  local a, b = 12, floor(go); L = best(a); if not L then return nil end
  while b - a > 1 do local m = floor((a + b) / 2); local q = best(m); if q then L, a = q, m else b = m end end
  L.need = need; return L
end
function FR.syGet(rw, a, sd, sh, hmin)      -- the plan of this runway for that angle, worked out again only when something it depends on has changed
  if FR.M and FR.M.phase == "APPROACH" and FR.syUse and FR.syUse.rw == rw then return FR.syUse.L end      -- never another one on the way down
  local top = CFG.ceiling - 15; local elevC = rw.elev + CFG.gearOffset + a.tch
  if abs((S.mass or 0) - (FR.syM or -99)) > 20 then FR.syM = S.mass or 0 end      -- (not again for every few kilograms of fuel)
  local k = table.concat({ elevC, a.vapp, round(top), round(FR.syM), round(FR.vAt(9, 0.9) / 2), tostring(AIR.pts), hmin, FR.sy.ne }, " ")
  local C = FR.syC; if not C or C.k ~= k then C = { k = k, old = C and C.id == rw and not FR.syMax and C or nil, id = rw }; if C.old then C.old.old = nil end; FR.syC = C end
  local i, q = sh * 100 + sd, FR.sy.sh[sh]
  if C[i] == nil then
    local j = { C = C, i = i, sd, elevC, a.vapp, top, q[1], q[2], hmin }
    if not FR.syBg then FR.syDo(j)      -- in the game the worker does it in small pieces, seconds of work must not stop the controls. Until then the last one
    else if not FR.syJob then FR.syJob = j end; local L = C.old and C.old[i]; if L then return L end; return nil, "WAIT" end
  end
  return C[i] or nil
end
function FR.syDo(j) local ok, L = pcall(FR.syPlan, table.unpack(j, 1, 7)); j.C[j.i] = ok and L or false; if not ok then FR.syErr = tostring(L) end end
function FR.syLoop()
  FR.syBg = true
  while true do
    local j = FR.syJob
    if j then
      local t = os.epoch("utc"); FR.syRest = function() if os.epoch("utc") - t > 12 then sleep(0.05); t = os.epoch("utc") end end
      FR.syDo(j); FR.syRest = nil; FR.syJob = nil; if j.C[j.i] and not (j.C.old and j.C.old[j.i]) then FR.syNew = j.C.id end; sleep(0.05)
    else      -- the first plan for this runway is ready: the route was made without it, so once more
      if FR.syNew and FR.M and FR.M.phase == "AIR" and not S.onGround then if PLAN.dest and AIRPORTS[PLAN.dest] == FR.syNew then FR.destNew = true end; FR.syNew = nil end
      sleep(FR.idling and 1 or 0.2) end
  end
end
function FR.syX(L, h) local i = 1; while L[i + 1] and L[i + 1].h < h do i = i + 1 end      -- how far before the aim point it is that high
  local A, B = L[i], L[i + 1]; return B and A.x + (B.x - A.x) * (h - A.h) / max(B.h - A.h, 0.01) or 1e9 end
-- height above the aim point and angle there, x metres before it
function FR.syAt(L, x)
  if x >= L.X then return L.H, 0, L[#L].v end; if x <= 0 then return 0, L[1].g, L[1].v end
  local i, j = 1, #L; while j - i > 1 do local m = floor((i + j) / 2); if L[m].x <= x then i = m else j = m end end
  local A, B = L[i], L[j]; local t = (x - A.x) / max(B.x - A.x, 0.01)
  local u = (A.t or -1) >= 0 and (B.t or -1) >= 0 and A.t + t * (B.t - A.t) or -1
  return A.h + t * (B.h - A.h), A.g + t * (B.g - A.g), A.v + t * (B.v - A.v), u
end
function FR.syS(L, s)      -- height, angle, speed, thrust s seconds after the start of the manoeuvre
  if s <= 0 then local z = L[#L]; return z.h, 0, z.v, z.t end; if s >= L[1].s then return 0, L[1].g, L[1].v, -1 end
  local i, j = 1, #L; while j - i > 1 do local m = floor((i + j) / 2); if L[m].s >= s then i = m else j = m end end
  local A, B = L[i], L[j]; local k = (s - A.s) / min(B.s - A.s, -0.01); local u = (A.t or -1) >= 0 and (B.t or -1) >= 0 and A.t + k * (B.t - A.t) or -1
  return A.h + k * (B.h - A.h), A.g + k * (B.g - A.g), A.v + k * (B.v - A.v), u, A.x + k * (B.x - A.x), A.a and B.a and A.a + k * (B.a - A.a)
end
function FR.syH(L, h)      -- on the straight part and in the pull-up the height says where it is: seconds, and metres before the aim point
  local i = 2; while i < L.nP + 1 and L[i + 1] and L[i + 1].h < h do i = i + 1 end
  local A, B = L[i], L[i + 1]; local k = (h - A.h) / max(B.h - A.h, 0.01); return A.s + k * (B.s - A.s), A.x + k * (B.x - A.x)
end
function FR.syU(L, g)      -- in the pull-up the angle says where it is: seconds, and the height planned there
  local i = 3; while i < L.nP and L[i].g < g do i = i + 1 end; if L[i].g < g then return L[i].s, L[i].h end
  local A, B = L[i], L[i - 1]; if i == 3 then return A.s, A.h end; local k = clamp((g - A.g) / min(B.g - A.g, -0.01), 0, 1); return A.s + k * (B.s - A.s), A.h + k * (B.h - A.h)
end
function FR.APP0(rw)
  local a = {}
  rw.elev = rw.elev or CFG.groundY or 63
  for k, v in pairs(APPDEF) do a[k] = v end
  if FR.dk < 1 then a.ifDist = 0; a.patW = a.patW * FR.dk end      -- a slow aircraft: see FR.dkFit
  if FR.set and FR.set.gs then a.gs = FR.set.gs; a.gsWhy = "STD" end
  if FR.terr and FR.terr.kind and FR.terr.kind ~= "flat" then      -- peaks near the runway: come down more steeply
    local g = (FR.terr.kind == "mountains") and 3.5 or 3; if g > a.gs then a.gs = g; a.gsWhy = "TERRAIN" end
    -- nobody has said what stands before this runway: as steep as it goes. Landed there before: never flatter than that time
    if FR.unkR(rw) then a.gs = APPLIM.gs[2]; a.gsWhy = "UNKNOWN LAND" elseif type(rw.clr) == "number" and rw.clr > a.gs then a.gs = min(rw.clr, APPLIM.gs[2]); a.gsWhy = "TERRAIN" end
  end
  for k, v in pairs(rw.app or {}) do a[k] = v end
  if rw.app and rw.app.gs then a.gsWhy = "SET" end
  if FR.ov("gs") and (a.gsWhy == "SET" or a.gsWhy == "STD") then a.gs = clamp(a.gs, 1, 20) else a.gs = clamp(a.gs, APPLIM.gs[1], APPLIM.gs[2]) end
  -- runway length: switch to a short-field landing (aim at the threshold, firm flare, full brakes)
  if FR.short == rw then a.gs = max(a.gs, 3) end
  -- the usual glideslope of the pilot is steeper than normal, and the runway is too short for that: as much flatter as it takes
  if (a.gsWhy == "STD" or a.gsWhy == "UNKNOWN LAND") and rw.len and FR.nrm then
    local unk = a.gsWhy == "UNKNOWN LAND"
    local g0 = a.gs; local function need() return ldgNeed(0, true, a.gs, rw.elev, FR.nrm.Vapp - FR.lfDV() + (rw.app and rw.app.dV and FR.vapD(rw, a.gs) or (FR.vapLim(a.gs)))) end      -- (steep: it may not come in as slowly)
    while a.gs > (unk and 5.5 or APPDEF.gs) + 0.05 and rw.len < need() do a.gs = a.gs - 0.1; if not unk then a.gsWhy = "SHORT" end end
    if rw.len < need() then a.gs = unk and a.gs or g0; if not unk then a.gsWhy = "STD" end end      -- unknown land: never flatter than 5.5, then it is too short
  end
  local function fit()
    a.gF = a.gs; a.dV, a.vAuto = FR.vapD(rw, a.gs); a.vapp = (FR.nrm and FR.nrm.Vapp - FR.lfDV() or CFG.Vapp) + a.dV
    a.need = ldgNeed(a.aim, false, a.gs, rw.elev, a.vapp, a.hot); a.needS = ldgNeed(a.short and (a.shA or a.aimH) or 0, true, a.gs, rw.elev, a.vapp, a.hot); a.len = rw.len
    if rw.len and rw.len < a.need and not a.short then a.short = true; a.aim = 0 end
    a.tooShort = rw.len ~= nil and rw.len < a.needS and not (FR.first and FR.M and FR.M.phase == "PARKED")      -- before the first flight the need is only a guess
  end
  local s0, a0 = a.short, a.aim
  fit()
  if rw.app and rw.app.aim and not a.short then a.aim = max(round(rw.app.aim - FR.flX(a)), 0); a0 = a.aim; fit() end      -- the aim point is where it touches down
  if a.gsWhy == "UNKNOWN LAND" and CFG.profile and not FR.prop and a.gs > 3 and not (rw.app and rw.app.gs) and FR.hotIn(rw, a) then
    local g0 = a.gs; while a.gs > 3 and FR.hotIn(rw, a) do a.gs = max(a.gs - 0.5, 3); fit() end; if CFG.elEff * a.vapp >= 0.9 and FR.hotIn(rw, a) and not FR.hotIn(rw, a, nil, 1.35) then a.gs = g0; fit() end end      -- (no slope is long enough: the steep one only for an aircraft that can round out from it)
  -- a hill (or anything high) before the runway: obsD metres before the threshold, obsH metres above it. The approach
  -- must pass it with room to spare: first by coming in higher for longer (if it lies beyond the final descent),
  -- then by a steeper glideslope, then by landing further down the runway if that is long enough.
  if a.obsD and a.obsH and a.obsH > 0 then
    local needH = a.obsH + (CFG.obsClear or 15)
    local function hAt() return a.tch + (a.obsD + a.aim) * math.tan(rad(a.gs)) end
    a.obsNeed = needH; local gs0, aim0, sh0 = a.gs, a.aim, a.short
    -- (steeper it floats further: the room it needs is worked out again, and a landing aimed at the threshold has to come in steeper still)
    for _ = 1, 3 do
      if hAt() >= needH - 0.01 then break end
      local g = deg(math.atan((needH - a.tch) / max(a.obsD + a.aim, 1)))
      if g > a.gs then a.gs = min(g, max(APPLIM.gs[2], a.gs)); a.obsAdj = "GS"; a.gsWhy = "HILL" end
      fit()
    end
    -- Steeper passes the hill sooner but floats further, flatter has to land further in: of all slopes the one that leaves the most runway
    -- (taking just the steepest one refused 28 of 60 runways among real mountains, this way it is fewer than ten)
    if hAt() < needH - 0.01 or a.tooShort or FR.hotIn(rw, a, needH) then
      local bg, bm, ba, bs, br
      for g = max(gs0, 3), APPLIM.gs[2] + 0.01, 0.25 do
        a.gs, a.aim, a.short = g, aim0, sh0; fit()
        local n = max(a.aim, (needH - a.tch) / math.tan(rad(g)) - a.obsD)
        local m = min(rw.len and (rw.len - ldgNeed(0, a.short, g, rw.elev, a.vapp)) / 1.15 or APPLIM.aim[2], 900) - n      -- (the runway itself says how far in it may aim)
        local q = m; if m > 0 and FR.hotIn(rw, a, needH) then q = q - 1000 - 60 * (g - 3) end      -- (too fast on all of them: then rather a flat one)
        if not br or q > br + 2 then bg, bm, ba, bs, br = g, m, n, a.short, q end
      end
      a.gs, a.aim, a.short = bg or a.gs, aim0, sh0; fit()
      if ba then a.aim, a.short = ba, bs; a.obsAdj, a.gsWhy = "GS+AIM", "HILL"; if bm < -1 then a.obsBad = true end; if bs and ba > 0 then a.aimH = ba; fit() end end      -- (aimH: the needed length counts from where it aims behind the hill)
    end
    if CFG.profile and not a.obsBad and a.gs > 4.5 and a.gsWhy == "HILL" and CFG.elEff * a.vapp < 0.9 and FR.hotIn(rw, a, needH) then a.obsBad = true end
    a.fafAgl = max(a.fafAgl, needH); a.maMin = rw.elev + CFG.gearOffset + needH + 10
  end
  if CFG.profile and FR.M and PLAN.dest and AIRPORTS[PLAN.dest] == rw then local ph, k = FR.M.phase, ("%s/%s/%s/%s/%s/%s"):format(tostring(a.obsD), tostring(a.obsH), tostring(rw.len), tostring(rw.app and rw.app.gs), tostring(rw.app and rw.app.aim), tostring(CFG.obsClear)); local K = FR.gsK
    if (ph == "APPROACH" or ph == "FLARE") and K and K.rw == rw and K.k == k then if abs(K.gs - a.gs) > 0.3 then a.gs, a.aim, a.short, a.gsWhy, a.obsBad = K.gs, K.aim, K.short, K.why, K.bad; fit() end
    elseif ph ~= "APPROACH" and ph ~= "FLARE" then FR.gsK = { rw = rw, k = k, gs = a.gs, aim = a.aim, short = a.short, why = a.gsWhy, bad = a.obsBad } end end
  local tf = FR.terrFloor(); if tf then local hi = min(tf, CFG.ceiling - (FR.prop and 3 or 15)) - rw.elev - CFG.gearOffset; local lo, L = FR.hmFin(rw, a, hi); if lo then a.hiAgl, a.hiL = hi, L end; a.tfU = true; if lo then a.fafMin = lo else a.tfMin = hi end; a.fafAgl = max(a.fafAgl, lo or hi) end      -- (lo: what the map knows, always kept. tfMin: only the line for the whole server, OVERRIDE may go below it)
  -- the pilot wants a short final, but it starts down from the terrain line: steeper, as much as it takes and as the runway and the speed allow (a glideslope he set himself stays)
  local ws = tf and rw.app and (FR.ifQ and 1 or tonumber(rw.app.ifDist)); if ws and not rw.app.gs and not a.sd and not (a.cv == "L" or a.cv == "R") and a.gsWhy ~= "HILL" and FR.short ~= rw then
    local ph, K = FR.M and FR.M.phase, FR.gsT
    if (ph == "APPROACH" or ph == "FLARE") and K and K.rw == rw then if K.gs > a.gs then a.gs, a.gsWhy, a.gsT = K.gs, "TERRAIN", true; fit() end
    else
      local g0, s1, a1 = a.gs, a.short, a.aim; local g = min(deg(math.atan((a.fafAgl - a.tch) / max(ws - 400, 300))), APPLIM.gs[2])
      while g > g0 + 0.005 do a.gs, a.short, a.aim = min(math.ceil(g * 10) / 10, APPLIM.gs[2]), s1, a1; fit(); if not a.tooShort and a.short == s1 and not FR.hotIn(rw, a) and (not CFG.profile or FR.pushH(a) <= 0.42 * a.fafAgl) then break end; g = g - 0.5 end
      if g > g0 + 0.005 then a.gsWhy, a.gsT = "TERRAIN", true else a.gs, a.short, a.aim = g0, s1, a1; fit() end
      if not FR.ifQ and rw == AIRPORTS[PLAN.dest] then FR.gsT = { rw = rw, gs = a.gsT and a.gs or 0 } end end end
  -- A big aircraft with a weak elevator needs seconds to follow the change from level to down and back: from 80 m at 3.5 degrees one was still
  -- pushing over when it had to round out, and hit the ground with 5.5 m/s (random aircraft 4 and 55, 2026-12-22). It starts down from higher.
  if CFG.profile then
    local qa = max(CFG.elEff * a.vapp, 0.05)      -- how fast the elevator can speed up the nose, deg/s2
    local function h(g) local v = 1.1 * a.vapp * sin(rad(g)); return max(CFG.flareH, (v - 0.9) / 0.15) + v * 6 * sqrt(g / qa) end
    local top = max(CFG.ceiling - 15 - rw.elev - CFG.gearOffset, 40)
    if a.gsWhy ~= "HILL" then while a.gs > 2 and h(a.gs) > top do a.gs = a.gs - 0.1; a.gsWhy = "PLANE" end end
    a.fafMin = max(a.fafMin or 0, h(a.gs)); a.fafAgl = max(a.fafAgl, h(a.gs))
  end
  if FR.flF(a.gs) > 0 and FR.hotIn(rw, a) then a.hot = true; local g = a.gs; a.gs = a.gF or g; if a.gsWhy ~= "HILL" then a.short, a.aim = s0, a0 end; fit(); a.gs = g end      -- (too fast to slow down on this slope: it needs the long round-out for that, and the length for the slope that was asked for)
  if FR.fsAim(a, rw) then fit() end
  a.tan = math.tan(rad(a.gs))
  a.elevC = rw.elev + CFG.gearOffset + a.tch                      -- glide path height at the aim point
  a.fafAlt = min(rw.elev + CFG.gearOffset + a.fafAgl, CFG.ceiling - (FR.prop and 3 or 15))
  a.fafAgl = a.fafAlt - rw.elev - CFG.gearOffset
  if a.obsNeed and a.fafAgl < a.obsNeed - 5 then a.obsBad = true end      -- the air ends too low to pass over that hill
  a.fafDist = max(600, (a.fafAgl - a.tch) / a.tan - a.aim)       -- FAF distance before the threshold
  -- a very steep approach (only with the extended limits): chosen for this runway, or when hills block the usual way in, or nobody has said what
  -- stands there. The gentlest one that passes over the hill; over unknown land the steepest
  local onA = FR.M and FR.M.phase == "APPROACH" and FR.syUse and FR.syUse.rw == rw
  if FR.set.ext and FR.vAt and (S.mass or 0) > 0 and not a.cv and (onA or FR.deadN == 0) then
    local hill = a.obsH and a.obsD and a.obsH > 0; local unk
    local want = onA and FR.syUse.sd or a.sd or (hill and (a.obsBad or a.tooShort or a.gsWhy == "HILL" and a.gs > 6)) and 12 or nil
    if want then
      local keep = {}; for k, v in pairs(a) do keep[k] = v end; local why = "HEIGHT"; local best
      local need = hill and a.obsH + (CFG.obsClear or 15) + 15 or 0; local aim0 = rw.app and rw.app.aim and max(round(rw.app.aim - FR.flX(a)), 0) or APPDEF.aim
      -- it begins above everything that stands further out: the terrain floor, or the highest top the pilot told
      local tf = FR.terrFloor(); local hmin = tf and tf - rw.elev - CFG.gearOffset - a.tch or 0
      for _, t in ipairs(rw.tops or {}) do hmin = max(hmin, t[2] - rw.elev + (CFG.obsClear or 15) + 15 - a.tch) end; hmin = round(hmin)
      local function set(sh, aim) a.gs, a.aim, a.short, a.obsBad, a.obsAdj = FR.sy.sh[sh][1], aim, false, nil, nil; fit(); if aim > 0 and a.short then a.aim = aim end end
      if onA then best = { L = FR.syUse.L, sd = FR.syUse.sd, sh = FR.syUse.sh, aim = FR.syUse.aim }
      else for sh = 1, #FR.sy.sh do      -- the soft shape first, the shorter one only when the runway needs it
        for g = min(want, FR.syMax or 45), FR.syMax or 45, (want == 12) and 3 or 1 do set(sh, aim0)
          local P, w = FR.syGet(rw, a, g, sh, hmin); if not P then why = w or why; break end
          local aim = hill and max(aim0, FR.syX(P, need - a.tch) - a.obsD) or aim0
          if hill and P.H + a.tch < need then why = "HEIGHT" else set(sh, aim); why = "SHORT"
            local room = rw.len and rw.len - ldgNeed(aim, a.short, a.gs, rw.elev, a.vapp) or 1e3
            if room >= 0 and (not best or aim < best.aim - 40) then best = { L = P, sd = g, sh = sh, aim = aim } end
            if best and best.aim <= aim0 + 1 then break end end
          if P.g < g - 1 then break end      -- (steeper does not fit under the ceiling)
        end
        if best or why == "WAIT" then break end end end
      if best then set(best.sh, best.aim); local L = best.L; a.stp, a.sdU, a.shU = L, best.sd, best.sh; a.gsWhy = "STEEP"; a.tooShort = false
        a.elevC = rw.elev + CFG.gearOffset + a.tch; a.fafAgl = L.H + a.tch; a.fafAlt = a.elevC + L.H; if not hill and not onA then FR.fsAim(a, rw) end; a.fafDist = max(600, L.X - a.aim)
      else for k in pairs(a) do a[k] = keep[k] end; for k, v in pairs(keep) do a[k] = v end; a.stNo = why end
      a.tan = math.tan(rad(a.gs))
    end
  end
  a.ifDist = max(a.ifDist, a.fafDist + (FR.dk < 1 and not (rw.app and rw.app.ifDist) and 6500 or 3000) * FR.dk)
  a.hiAlt = a.fafAlt
  if a.hiAgl and not a.stp and a.hiAgl > a.fafAgl + 20 then a.hiAlt = rw.elev + CFG.gearOffset + a.hiAgl; a.ifDist = max(a.ifDist, a.fafDist + a.hiL + (a.hiAgl - a.fafAgl) / 0.052) end
  -- thin air at a high airport: faster, and the turn onto the final grows with the square of the speed
  a.wide = 1
  if FR.vAt and (S.mass or 0) > 0 then
    local v = FR.vAt(FR.aLim(), pressAt(a.hiAlt)) + 3 * (FR.dk < 1 and min(FR.sv, 1) or 1)
    a.wide = clamp(1 + ((v / max(CFG.Vapp + (FR.lfSub or 0), 1)) ^ 2 - 1.35) * 2, 1, 2.8)
    if FR.capOn then a.wide = max(a.wide, 1.6) end      -- an engine out: only gentle turns, so a longer final
    if FR.set.maxBank and CFG.maxBank < 18 then a.wide = max(a.wide, 1.35 * math.tan(rad(18)) / math.tan(rad(CFG.maxBank))) end      -- the pilot wants gentle turns
    if a.wide > 1.05 then a.ifDist = max(a.ifDist, a.fafDist + (FR.dk < 1 and 6500 * FR.dk or CFG.ifDist - 1500) * a.wide) end
  end
  -- another aircraft that did not get onto the final in time: the next one starts further out (the same way again missed it ten times in a row)
  if CFG.profile and FR.missN then a.ifDist = a.ifDist + (a.ifDist - a.fafDist) * 0.5 * min(FR.missN, 3) end
  -- a landing near by (FR.near, set by buildRoute): the final starts as close as the turns at approach speed allow. With 9 km for all of them it flew 40 km
  -- to an airport 4 km away. In 600 random trips with gusts and thin air: 31 km, a sixth less time, no more second tries. Shorter still it missed the final.
  -- Only the first aircraft: others miss it more often (one in seven instead of one in ten). Missed once (FR.nearNo): the usual long way
  if a.nfD and FR.nfA[1] and a.nfD < a.fafDist + 300 then a.obsBad, a.nfBad = true, true end
  a.legBad = FR.hmLeg(rw, a)
  if FR.near == rw and FR.vAt and (S.mass or 0) > 0 and not (rw.app and rw.app.ifDist) and not FR.capOn and not CFG.profile and a.via == "STR" and not a.cv and not a.stp and FR.nearNo ~= rw then      -- (not for a very steep way in: at 138 m/s it came out of the turn 620 m beside the line and needs 8 km to get onto it)
    local v = max((CFG.Vapp + 8) * FR.airK(rw.elev), min(FR.vAt(FR.aLim() + ((FR.aLim() >= 9) and (FR.set.ext and FR.ext.a or 2) or 0), pressAt(a.fafAlt + 20)) / math.cos(rad(CFG.maxBank)), 170 * (FR.sv or 1)))
    local R = v ^ 2 / (max(S.grav or 0, 5) * math.tan(rad(max(CFG.maxBank, 8))))
    local d = a.fafDist + 2.5 * R
    if d < a.ifDist then a.ifDist = d; a.Rn = R end
  end
  -- too little fuel for the usual way round (FR.shortWay): everything as tight as the turns allow
  if FR.short == rw and FR.vk then
    a.R = (1.1 * (CFG.Vapp + 8) * FR.vk()) ^ 2 / (max(S.grav or 0, 5) * math.tan(rad(max(CFG.maxBank, 8))))
    a.ifDist = a.fafDist + max(1.9 * a.R, 1500); a.Rn = nil
  elseif (a.cv == "L" or a.cv == "R") and (S.grav or 0) > 0 and not (FR.cvNo == rw and not a.obsH and not (rw.tops and #rw.tops > 0) and ((FR.terr.kind or "flat") == "flat" or rw.clr)) then
    -- the bend: flown as slowly as the wings carry it (the speed the stall protection keeps anyway) and at 20 degrees of bank, so it is as tight as
    -- it can be: 1.6 km radius instead of 3.8. The straight part is long enough to be steady and back at landing speed well above the flare
    local b = FR.set.ext and not CFG.profile and FR.deadN == 0 and FR.ext.bend or clamp(CFG.maxBank - 2, 8, CFG.profile and FR.capOn and FR.deadN > 0 and 13 or 20); a.cvW = rad(clamp(a.cvA or 60, 20, 90)); a.cvB = b; local h = 150
    for _ = 1, 3 do
      local v = FR.cvV(pressAt(min(rw.elev + CFG.gearOffset + h, CFG.ceiling)), b); a.cvR = math.ceil((v + 2) ^ 2 / (S.grav * math.tan(rad(b))) / 50) * 50
      a.cvF = round(max(v * (CFG.profile and ((a.obsH or rw.tops and #rw.tops > 0) and 18 + 15 * min(FR.missN or 0, 2) or 30) or 13) + v * FR.rollT(b, v), (60 - a.tch) / a.tan - a.aim, a.cvL or 0) / 50) * 50; h = min(a.fafAgl, a.tch + (a.cvF + a.aim + a.cvR * a.cvW * 0.6) * a.tan)
    end
    FR.cvSet(rw, a); a.Rn = nil; a.ifDist = max(a.ifDist, a.cvD + 6500 * (FR.sv or 1) ^ 2 * max(1, a.wide), a.fafDist + 3000)      -- (lined up before the bend begins: 4.5 km before it were too short for the real plane)
  else a.cv = nil end
  -- the final as short as the pilot said (a.ifN: how long it would be; with a bend or a very steep way in only with OVERRIDE). Missed it: the same again, or with FR.set.ifG half way back to that, then all the way
  local own = not FR.ifQ and (FR.ov("ifDist") or not a.vr and not a.stp) and rw.app and tonumber(rw.app.ifDist)
  if own and own < a.ifDist - 1 and FR.short ~= rw then
    a.ifN = a.ifDist; own = max(own, FR.ifLO(a, FR.ov("ifDist"))); a.ifDist = min(a.ifN, own + (a.ifN - own) * 0.5 * (FR.set.ifG and clamp((FR.missN or 0) - (FR.miss0 or 0), 0, 2) or 0))
    if not a.vr and not a.stp and a.fafDist > a.ifDist - 300 then      -- shorter than the way down from the usual height: it starts down from lower (after a miss higher again)
      a.fafDist = a.ifDist - 300; a.fafAgl = (a.fafDist + a.aim) * a.tan + a.tch; a.fafAlt = rw.elev + CFG.gearOffset + a.fafAgl; a.hiAlt, a.hiAgl, a.hiL, a.fafLow = a.fafAlt, nil, nil, true end
    if not a.vr then a.legBad = FR.hmLeg(rw, a) end end
  if FR.ifX and not S.onGround and rw == AIRPORTS[PLAN.dest] and FR.ifX.id == PLAN.dest then a.ifDist = a.ifDist + FR.ifX.d; if not a.vr then a.legBad = FR.hmLeg(rw, a) end end
  if a.vr then a.legBad = FR.hmLeg(rw, a) end
  if a.legBad and a.nfD and FR.nfA[1] then a.nfBad = true end
  if FR.rkOn(rw) then a.rk = a.tooShort and "SHORT" or (a.obsBad or a.nfBad or a.legBad) and "HILL" or true; a.tooShort, a.obsBad, a.nfBad, a.legBad = false, nil, nil, nil end      -- (the pilot said: anyway)
  return a
end
-- The approach to a runway is asked for up to thirty times in one step of the control loop, and working it out took half of all computing time. Within a
-- step nothing changes that it depends on, except what FR.appKey lists: worked out once, then copied. FR.appC = nil: always worked out anew (screens, commands).
function FR.rkOn(rw) local q, d = FR.set and FR.ov and FR.ov("land") and FR.set.rk, PLAN and PLAN.dest; return q and d and q[d] and AIRPORTS[d] == rw or false end      -- OVERRIDE: he lands there whatever speaks against it
function FR.appKey(rw) return rw.app, rw.elev, rw.len, rw.clr, rw.tops, FR.syUse, FR.short, FR.deadN, FR.M and FR.M.phase, FR.first, CFG.Vapp, FR.hfNo, FR.set.gs, CFG.ceiling, FR.syNew, FR.syJob,
  FR.near, FR.nearNo, FR.missN, FR.ifX, FR.ifX and FR.ifX.d, FR.capOn, PLAN.dest, CFG.maxBank, FR.set.maxBank, FR.set.ext, FR.rkOn(rw), (FR.set.risk and 1 or 0) + (FR.set.ifG and 2 or 0), FR.flFit() or false end
local function APP(rw)
  local C = FR.appC; if not C then return FR.APP0(rw) end
  local k, c = table.pack(FR.appKey(rw)), C[rw]
  if c then for i = 1, 27 do if k[i] ~= c.k[i] then c = nil; break end end end
  if not c then local a = FR.APP0(rw); c = { a = a, k = table.pack(FR.appKey(rw)) }; C[rw] = c end
  local b = {}; for q, v in pairs(c.a) do b[q] = v end; return b
end
-- ===== curved final =====
-- The last part before the runway is straight (A.cvF metres), before that the way bends with radius A.cvR through A.cvW (radians) and goes on
-- straight. All guidance goes on working with a straight line: the position is "unrolled", that is, given as metres to go along the bent way and
-- metres beside it, seen from a runway that lies straight ahead of the first part (A.vr). A.cvS: 1 = it comes in from the right of the final, -1 left.
function FR.cvSet(rw, a, v)
  local dx, dz = rwyDir(rw); local s, F, R, W = (a.cv == "R") and 1 or -1, a.cvF, a.cvR, a.cvW
  local nx, nz = -dz * s, dx * s; local tx, tz = dx * math.cos(W) - nx * sin(W), dz * math.cos(W) - nz * sin(W); local D = F + R * W
  local px = rw.x - dx * F + nx * R - nx * R * math.cos(W) - dx * R * sin(W); local pz = rw.z - dz * F + nz * R - nz * R * math.cos(W) - dz * R * sin(W)
  a.cvS = s; a.cvD = D; a.vr = { x = px + tx * D, z = pz + tz * D, crs = (rw.crs - s * deg(W)) % 360, elev = rw.elev }
end
function FR.cvAt(rw, a, x, z)      -- metres to go, metres right of the way, radians still to turn
  local dx, dz = rwyDir(rw); local px, pz = x - rw.x, z - rw.z; local d, o = -(px * dx + pz * dz), px * -dz + pz * dx
  if not a.vr or d <= a.cvF then return d, o, 0 end
  local s, R = a.cvS, a.cvR; local qx, qz = d - a.cvF, R - s * o      -- from the middle of the bend: back along the final, and away from it
  local w = atan2(qx, qz)
  if w >= 0 and w < a.cvW then return a.cvF + R * w, s * (R - sqrt(qx * qx + qz * qz)), w end
  local tx, tz = rwyDir(a.vr); px, pz = x - a.vr.x, z - a.vr.z
  return -(px * tx + pz * tz), px * -tz + pz * tx, a.cvW
end
function FR.cvP(rw, a, d)      -- the place d metres before the runway
  local dx, dz = rwyDir(rw)
  if not a.vr or d <= a.cvF then return rw.x - dx * d, rw.z - dz * d end
  if d >= a.cvD then local tx, tz = rwyDir(a.vr); return a.vr.x - tx * d, a.vr.z - tz * d end
  local s, R, w = a.cvS, a.cvR, (d - a.cvF) / a.cvR; local nx, nz = -dz * s, dx * s; local q = R * (1 - math.cos(w))
  return rw.x - dx * (a.cvF + R * sin(w)) + nx * q, rw.z - dz * (a.cvF + R * sin(w)) + nz * q
end
FR.ext = { bend = 33, a = 5, bank = 45 }      -- extended limits: bank in a bend, angle of attack above the usual one, bank the pilot may set
function FR.cvV(p, b) return max(min(FR.vAt(FR.aLim(), p), 160 * (FR.sv or 1)), min(FR.vAt(FR.aLim() + ((FR.aLim() >= 9) and (FR.set.ext and FR.ext.a or 2) or 0), p) / cos(rad(b)), 170 * (FR.sv or 1))) + 1 end
FR.cvK = 2.5
-- where the plane is on its final: metres to go, metres beside it, track minus the direction it should have, the bank the bend needs now, course there
FR.cvLate = 1      -- s: the turn is ended that much later than one roll time before the straight (bends of 45 to 90 degrees: 1 to 5 m off at 900 m, before 8 to 32)
function FR.fin(rw, a)
  local d, o, w = FR.cvAt(rw, a, S.x, S.z); local c = rw.crs - (a.cvS or 0) * deg(w); local b = 0
  if a.vr then
    local l = S.gs * FR.rollT(a.cvB or 20); if d - l - (CFG.profile and clamp(S.gs * 3.6 - l, 0, min(S.gs * 1.6, 1.3 * l)) or 0) - S.gs * ((FR.cvLs or 0) - (CFG.profile and 0 or FR.cvLate)) > a.cvF and d - l < a.cvD and abs(o) < 400 then b = a.cvS * deg(math.atan(S.gs ^ 2 / (max(S.grav or 0, 5) * (FR.tEff or 1) * a.cvR))) end
  end
  if a.vr and FR.M.phase == "APPROACH" and d < a.cvF and d > 0 then local q = o * a.cvS; if not FR.cvPk or abs(q) > abs(FR.cvPk) then FR.cvPk = q end end
  return d, o, wrap180(S.trk - c), b, c % 360
end
-- a go-around: along the rest of the bend, out over the runway, to the missed-approach side and back to the start of the final
function FR.cvGa(rw, a, y, m1, W, sd)
  local c = rad(rw.crs); local dx, dz, rx, rz = sin(c), -math.cos(c), math.cos(c), sin(c); local r = { { x = S.x, z = S.z, name = "PPOS", kind = "ppos" } }; a = FR.cvNow(rw)
  local d = FR.cvAt(rw, a, S.x, S.z)
  for _, k in ipairs({ 0.75, 0.5, 0.25, 0 }) do local e = a.cvF + (a.cvD - a.cvF) * k
    if d > e + 500 then local x, z = FR.cvP(rw, a, e); r[#r + 1] = { x = x, z = z, name = "MA0", kind = "ma", alt = y, altType = "A" } end end
  local function P(l, q, n) return { x = rw.x + dx * l + rx * q * sd, z = rw.z + dz * l + rz * q * sd, name = n, kind = "ma", alt = y, altType = "A" } end
  r[#r + 1] = P(m1, 0, "MA1"); local h = #r; r[#r + 1] = P(m1, W, "MA2")
  return r, h
end
-- The shortest way onto the final of a near airport that can really be flown, from the place and the direction the plane has now: straight to the
-- start of the final, or over a base point on the left or on the right, further out if there is no room for the turns. nil = straight to it.
function FR.nearBase(rw, A, px, pz, trk)
  local dx, dz = rwyDir(rw); local R, L = 1.05 * A.Rn, A.ifDist
  local function go(x, z)      -- turn onto the way there, then straight: metres of both, of the straight part alone, direction of arrival
    local bt, bs, bh
    for s = -1, 1, 2 do
      local t = rad(trk); local cx, cz = px + s * R * math.cos(t), pz + s * R * sin(t); local ex, ez = x - cx, z - cz; local d = sqrt(ex * ex + ez * ez)
      if d > R then
        local h = deg(atan2(ex, -ez)) + s * deg(math.asin(R / d)); local l = sqrt(d * d - R * R)
        local w = rad((s * (h - trk)) % 360); if w > 6.2 then w = 0 end
        if not bt or w * R + l < bt then bt, bs, bh = w * R + l, l, h end
      end
    end
    return bt or 1e9, bs or 0, bh or trk
  end
  local function tan(a) return R * math.tan(rad(min(abs(wrap180(a)), 150) / 2)) end
  local ix, iz = rw.x - dx * L, rw.z - dz * L
  local t, l, h = go(ix, iz); local best, B = 1e8, nil
  if abs(wrap180(h - rw.crs)) < 95 and l > tan(h - rw.crs) + 0.3 * R then best = t end
  for s = -1, 1, 2 do for e = 0, 2 do
    local W, o = 2.3 * A.Rn, e * A.Rn; local x, z = ix - dz * W * s - dx * o, iz + dx * W * s - dz * o
    local t, l, h = go(x, z); local b = deg(atan2(ix - x, -(iz - z))); local w = sqrt(W * W + o * o)
    local ok = abs(wrap180(b - h)) < 125 and l > tan(b - h) + 0.3 * R and w > tan(b - h) + tan(rw.crs - b)
    t = t + w + (ok and 0 or 1e7)
    if t < best then best = t; B = { x = x, z = z, name = "BASE", kind = "pat", alt = A.hiAlt, altType = "@", soft = true } end
  end end
  return B
end
-- build the route used for guidance: list of points {x,z,name,alt,altType,spd,kind}
local ROUTE, legIdx = {}, 1
local buildRoute
-- ----- round a place: hold.orb = radius of a circle round it; hold.area = { w across, l along, s gap }: an area flown in lanes, hold.crs = the way they run -----
function FR.patV(w)      -- about the speed it will have there, and the radius of its turns
  local y = min(max(w.alt or PLAN.crz or CFG.crzAlt, FR.terrFloor() or -1e9), CFG.ceiling - 10)
  local v = max(w.spd or FR.spdOf("vCrz") or CFG.Vcrz or 85, FR.hmV(y), 8); return v, v * v / (11 * math.tan(rad(max(CFG.maxBank - 3, 5))))
end
-- Neighbouring lanes lie closer together than the plane can turn: it flies one, comes back on another one j lanes further, and so on. Narrow areas: it comes back beside them
function FR.arLanes(n, J)
  local Q, b, nb = {}, 0, max(1, floor(n / (2 * J) + 0.35))
  for q = 1, nb do local m = floor(n * q / nb + 0.5) - b; local j = max(J, math.ceil(m / 2))
    for k = 0, min(j, m) - 1 do Q[#Q + 1] = { b + k + j, 1, k + j >= m }; Q[#Q + 1] = { b + k, -1 } end; b = b + m end
  if Q[1][3] then table.remove(Q, 1) end; return Q
end
function FR.arKey(w) local a = w.hold.area; return ("%s/%d/%d/%d/%d/%d/%d"):format(tostring(w.id), w.x, w.z, a.w, a.l, a.s, w.hold.crs or 0) end
-- the shortest way that can be flown with turns of radius R, from x z on the track t to X Z on the track T (radians): a turn, straight on, a turn. Its length, and the corners of it
function FR.curve(x, z, t, X, Z, T, R)
  local best, B; local tau = 2 * math.pi
  for s = -1, 1, 2 do for q = -1, 1, 2 do
    local dx, dz = X + q * R * cos(T) - x - s * R * cos(t), Z + q * R * sin(T) - z - s * R * sin(t); local D = sqrt(dx * dx + dz * dz)
    if s == q or D > 2 * R then local w = atan2(dx, -dz) + (s == q and 0 or asin((s - q) * R / D)); local a, b = (s * (w - t)) % tau, (q * (T - w)) % tau; if a > 6.2 then a = 0 end; if b > 6.2 then b = 0 end
      local l = R * (a + b) + (s == q and D or sqrt(D * D - 4 * R * R)); if not best or l < best then best = l; B = { s, a, w, q, b, l - R * (a + b) } end end end end
  local o = {}; local function arc(h, a, s, e) local n = math.ceil(a / 1.6); for _ = 1, n do local g = R * math.tan(a / n / 2); x, z = x + sin(h) * g, z - cos(h) * g; o[#o + 1] = { x, z, e }; h = h + s * a / n; x, z = x + sin(h) * g, z - cos(h) * g end end
  if B[2] > 0.05 then arc(t, B[2], B[1]) end; x, z = x + sin(B[3]) * B[6], z - cos(B[3]) * B[6]; if B[5] > 0.05 then arc(B[3], B[5], B[4], true) end
  return best, o
end
function FR.arRec(r) return r and r.arK and FR.arM and FR.arM[r.arK] or nil end      -- what is known about the area a point of the route belongs to
function FR.arRoute(w, wi, fx, fz, keep)      -- the points of the lanes that are left. FR.arM[key]: k = the lane it is at, nd = lanes flown before the last layout, rem = where the others lie (metres across)
  local a, c, K = w.hold.area, rad(w.hold.crs or 0), FR.arKey(w); local at = not S.onGround and FR.arM and FR.arM[K] or nil; if at and at.done then return {} end
  local gap = max(a.s, a.w / 40); local N = max(1, math.ceil(a.w / gap - 0.05)); local V, R = FR.patV(w); local rm = 2.15 * R + 2 * V * max(1, 1.5 * (FR.rollT(CFG.maxBank, V) - 1.7)); local J = max(1, math.ceil(rm / gap))      -- rm: room for the turn from one lane to the next (a slow roller needs 8 s to bank: 1.7 km beside the lane)
  if at then at.J = at.J or J end
  if at and not keep then local q = {}; for k, v in pairs(at) do q[k] = v end; at = q end
  local L, n, su, sv; local function use() L = at and at.rem or nil; if not L then L = {}; for i = 1, N do L[i] = (i - 1 - (N - 1) / 2) * gap end end; n = #L end
  local function at0(i) if sv < 0 then i = n - 1 - i end; return i < 0 and L[1] + gap * i or i >= n and L[n] + gap * (i - n + 1) or L[i + 1] end
  use(); local Q = FR.arLanes(n, at and at.J or J); local new = not at
  -- the part of this lane inside the area is behind the plane, and it would have to come back for the rest of its run-out: flown, on to the next (it flew the lane again)
  if at and at.fly and at.su and Q[at.k] and not S.onGround then local q = Q[at.k]; sv = at.sv; local v, h = at0(q[1]), q[2] * at.su; local dx, dz = S.x - w.x, S.z - w.z; local u, y = (dx * sin(c) - dz * cos(c)) * h, dx * cos(c) + dz * sin(c)
    local on = abs(y - v) < 200 and abs(wrap180((S.trk or 0) - (w.hold.crs or 0) - (h < 0 and 180 or 0))) < 40
    if on and u > a.l / 2 then at.k = at.k + 1; at.fly = nil; if at.k > #Q then at.done = true; return {} end
    elseif not on and u < -a.l / 2 then at.fly = nil end end      -- (still turning onto it: it may be laid out again)
  if at and not at.fly and abs(R / at.R - 1) > 0.15 then new = true -- (not in the middle of a lane)
    if at.k > 1 then local q = {}; sv = at.sv; for k = at.k, #Q do if not Q[k][3] then q[#q + 1] = at0(Q[k][1]) end end; table.sort(q); at.nd, at.rem, at.k = (at.nd or 0) + at.k - 1, q, 1; if #q == 0 then at.done = true; return {} end end
    at.V, at.R, at.J = V, R, J; use(); Q = FR.arLanes(n, J) end
  if not at then at = { key = K, id = w.id, k = 1, V = V, R = R, J = J } end
  local rT = FR.rollT(CFG.maxBank, V); local e = a.l / 2 + R + V * (rT + 11 + 6 * max(0, rT - 4)) + max(0, rm - at.J * gap) + 1.6 * max(R - 3000, 0)      -- (very wide turns, high up: more room to line up)
  local function P(q, u) local v = at0(q[1]); u = u * q[2] * su; return w.x + sin(c) * u + cos(c) * v, w.z - cos(c) * u + sin(c) * v end
  local e0; local function way(q, m)      -- from the plane itself onto the beginning of lane q (m further along)
    if S.onGround or fx ~= S.x or fz ~= S.z then return end; local x, z = P(q, (m or 0) - e); local x1, z1 = P(q, e); local t = rad(S.trk or 0); local g = max(S.gs or 0, 5); local l = g * (FR.rollT(CFG.maxBank, g) + 1)
    return FR.curve(fx + sin(t) * l, fz - cos(t) * l, t, x, z, atan2(x1 - x, -(z1 - z)), 1.12 * max(R, g * g / (11 * math.tan(rad(max(CFG.maxBank - 3, 5)))))) end
  if new then local b      -- it begins at the corner it reaches first
    for _, i in ipairs({ 1, -1 }) do for _, k in ipairs({ 1, -1 }) do su, sv = i, k; local x, z = P(Q[1], -e); local d = way(Q[1]) or (x - fx) ^ 2 + (z - fz) ^ 2; if not b or d < b[1] then b = { d, i, k } end end end; at.su, at.sv = b[2], b[3]
    if keep then FR.arM = FR.arM or {}; FR.arM[K] = at end end
  su, sv = at.su, at.sv; V, R = at.V, at.R; at.n = #Q; local nd = at.nd or 0
  local o = {}; local function put(k, u, z) local x, y = P(Q[k], u); o[#o + 1] = { x = x, z = y, name = w.name, alt = w.alt, altType = w.altType or "@", spd = w.spd or not at.run and round(V) or nil, kind = "wp", id = w.id, pi = wi, ar = nd + k, arN = nd + #Q, arE = z, arO = Q[k][3], arK = K } end
  for k = min(at.k, #Q), #Q do
    local x0, z0 = P(Q[k], -e); local x1, z1 = P(Q[k], e); local d = sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2); local ux, uz = (x1 - x0) / d, (z1 - z0) / d
    local l, v = (fx - x0) * ux + (fz - z0) * uz, (fx - x0) * -uz + (fz - z0) * ux
    if k > at.k or S.onGround or abs(v) > 200 or l < 0 or l > d - (at.fly and 0 or 2 * R) or abs(((S.trk or 0) - deg(atan2(ux, -uz)) + 180) % 360 - 180) > 40 then      -- (else it is on this lane already)
      if k == at.k then at.run = true; local x, z = P(Q[k], -e - 1.3 * R); local gx, gz = x - fx, z - fz; local d, g = sqrt(gx * gx + gz * gz), deg(atan2(gx, -gz)); local t1, t2 = abs(wrap180(deg(atan2(ux, -uz)) - g)), S.onGround and 0 or abs(wrap180(g - (S.trk or g)))
        local n, W = way(Q[k]); if W and S.ra > 15 then local n2, W2 = way(Q[k], R); if n2 + 1.5 * R < n then W, e0 = W2, e - R end end      -- (a shorter run-in, when the whole one means a loop)
        if W then for i, v in ipairs(W) do put(k, -e); local q = o[#o]; q.x, q.z, q.spd = v[1], v[2], w.spd or round(v[3] and V or max(V, S.V)) end      -- (the turns at the speed they were planned for)
        elseif t1 > 100 or d < R * (math.tan(rad(min(t1, 150) / 2)) + math.tan(rad(min(t2, 150) / 2))) then local b, bx, bz      -- (no room to line up from here: by a point 2.3 turn radii beside it)
          for m = -1, 1, 2 do local X, Z = x - uz * m * 2.3 * R, z + ux * m * 2.3 * R; local l = sqrt((X - fx) ^ 2 + (Z - fz) ^ 2); l = l < 2.2 * R and 1e6 - l or l; if not b or l < b then b, bx, bz = l, X, Z end end
          put(k, -e - 1.3 * R); local q = o[#o]; o[#o + 1] = {}; for i, v in pairs(q) do o[#o][i] = v end; q.x, q.z = bx, bz
        else put(k, -e - 1.3 * R) end; at.run = nil end; put(k, -(e0 or e)); e0 = nil end
    put(k, e, true)
  end
  return o
end
-- the highest thing under a circle of radius r (zones count as high as they reach), and whether it is too high to fly over
function FR.orbTop(w, r)      -- (asked again and again while its page is open: kept)
  local C, k = FR.orbC, ("%.0f/%.0f/%.0f/%s/%.0f"):format(w.x, w.z, r, tostring(FR.hmId), CFG.ceiling); if not C or C.n > 80 then C = { n = 0 }; FR.orbC = C end; local q = C[k]; if q then return q[1], q[2] end
  local f, bad = FR.orbTop0(w, r); C.n = C.n + 1; C[k] = { f, bad }; return f, bad
end
function FR.orbTop0(w, r)
  local h; local n = max(24, min(400, math.ceil(6.3 * r / 150))); for i = 0, n - 1 do local a = i / n * 2 * math.pi; for _, d in ipairs({ -150 - 0.1 * r, -150, 0, 150 }) do local q = FR.hAt(w.x + sin(a) * (r + d), w.z - cos(a) * (r + d)); if q and q > (h or -1e9) then h = q; if h + 25 + CFG.gearOffset > CFG.ceiling - 10 then return h + (CFG.terrClear or 40) + CFG.gearOffset, true end end end end
  local f = h and h + (CFG.terrClear or 40) + CFG.gearOffset; return f, h and h + 25 + CFG.gearOffset > CFG.ceiling - 10 or false
end
function FR.orbR(w) local _, R = FR.patV(w); return max(w.hold.orb, 1.08 * R) end      -- (a tighter circle than it can turn: as tight as it can)
-- a clear place for the tightest circle: the waypoint itself, else the nearest place beside it without a zone or a peak
function FR.orbSpot(w)
  local r = FR.orbR(w); for k = 0, 5 do for i = 0, k == 0 and 0 or 7 do local a = i * math.pi / 4; local x, z = w.x + sin(a) * k * r, w.z - cos(a) * k * r; if not select(2, FR.orbTop({ x = x, z = z }, r)) then return round(x), round(z) end end end; return w.x, w.z
end
-- the last point of route R is a circle: a point before it where the circle begins (its middle may lie in a zone or on a peak), and high enough for what stands under it
function FR.orbPut(R)
  local w, q = R[#R], R[#R - 1]; if not q or q == w then q = S end; local r = FR.orbR(w); local f, bad = FR.orbTop(w, r); if f and not bad and f > max(w.alt or -1e9, w.hold.alt or -1e9, PLAN.crz or CFG.crzAlt) then w.alt, w.altType = f, "@" end
  local _, Rt = FR.patV(w); local dx, dz = q.x - w.x, q.z - w.z; local d = sqrt(dx * dx + dz * dz); local e = r + 1.2 * Rt; if d < e + 300 then return end
  -- where it joins: from the straight way, or as near to it as nothing stands in the way of the turn onto the circle; the side too, if nobody chose one
  local a0, best = atan2(dx, -dz), nil; local own = w.hold.turn and (w.hold.turn == "L" and -1 or 1)
  for k = 0, FR.hmId and 12 or 0 do for _, g in ipairs(k == 0 and { 1 } or { 1, -1 }) do for _, v in ipairs(own and { own } or { g, -g }) do
    if not best then local a = a0 + g * k * 0.26; local h = FR.orbIn(w, r, Rt, w.x + sin(a) * e, w.z - cos(a) * e, a + math.pi, v); if not h or h + 25 + CFG.gearOffset < CFG.ceiling - 10 then best = { a, v } end end end end end
  best = best or { a0, own or 1 };
  local p = {}; for k, v in pairs(w) do p[k] = v end; p.hold, p.own, p.ent = nil, nil, true; p.x, p.z = w.x + sin(best[1]) * e, w.z - cos(best[1]) * e; table.insert(R, #R, p)
end
-- the highest thing under the turn onto the circle to the side s, from x z on the track t (radians), flown in thought; and how long it takes
function FR.orbIn(w, r, Rt, x, z, t, s, bk)      -- (bk: part of its bank it has already; it takes time to roll)
  local h, n; local v = sqrt(Rt * 11 * math.tan(rad(max(CFG.maxBank - 3, 5)))); local q1 = clamp(150 / max(v * FR.rollT(CFG.maxBank, v), 1), 0.05, 1); bk = bk or 0
  for i = 1, 160 do n = i
    for _, o in ipairs({ -200, 0, 200 }) do local q = FR.hAt(x + cos(t) * o, z + sin(t) * o); if q and q > (h or -1e9) then h = q end end
    if h and h + 25 + CFG.gearOffset > CFG.ceiling - 10 then return h, n end
    local dx, dz = x - w.x, z - w.z; local d = sqrt(dx * dx + dz * dz); local g = atan2(dx, -dz) + s * (math.pi / 2 + rad(clamp(deg(atan2(d - r, min(0.6 * r, 2200))), -60, 60)))
    local er = (g - t + math.pi) % (2 * math.pi) - math.pi; if abs(er) < 0.1 and abs(d - r) < 80 then break end
    bk = bk + clamp(clamp(er * Rt / 150, -1, 1) - bk, -q1, q1); t = t + bk * 150 / Rt; x, z = x + sin(t) * 150, z - cos(t) * 150 end
  return h, n
end
function FR.patAsk()      -- before the takeoff: can it fly those circles at all?
  for _, w in ipairs(PLAN.wps) do if w.hold and w.hold.orb and select(2, FR.orbTop(w, FR.orbR(w))) then return "CIRCLE ROUND " .. tostring(w.name) .. " BLOCKED: OTHER RADIUS" end end
  if PLAN.dest or not FR.hmId then return end; FR.hmWay = nil; buildRoute(S.x, S.z)      -- (with a destination the way there is looked at anyway)
  local t = (FR.hmWay or ""):find("^NO WAY") and "NO WAY TO " .. tostring(PLAN.wps[#PLAN.wps].name) .. (FR.hmT and " ROUND THE PEAKS" or " ROUND NO-FLY ZONES"); if not t or FR.paOk == t then FR.paOk = nil; return end
  FR.paOk = t; return t .. ". AGAIN = GO"
end
function buildRoute(fromX, fromZ, startIdx)
  ROUTE = {}; if S.onGround then FR.arAt, FR.arM = nil, nil end
  if fromX then ROUTE[1] = { x = fromX, z = fromZ, name = "PPOS", kind = "ppos" } end
  for wi, w in ipairs(PLAN.wps) do if wi >= (startIdx or 1) then ROUTE[#ROUTE + 1] = { x = w.x, z = w.z, name = w.name, alt = w.alt, altType = w.altType or "@", spd = w.spd, kind = "wp", id = w.id, pi = wi, hold = w.hold }
    local r = ROUTE[#ROUTE]; if r.hold and r.hold.orb then FR.orbPut(ROUTE)
    elseif r.hold and r.hold.area then ROUTE[#ROUTE] = nil; local q = ROUTE[#ROUTE] or S; for _, v in ipairs(FR.arRoute(w, wi, q.x, q.z, true)) do ROUTE[#ROUTE + 1] = v end end end end
  local rw = PLAN.dest and AIRPORTS[PLAN.dest]
  -- no destination: at the last waypoint it holds until somebody chooses one (it flew on over the edge of the map)
  if not rw and #PLAN.wps > 0 then local r, w = ROUTE[#ROUTE], PLAN.wps[#PLAN.wps]
    if r.ar or r.kind ~= "wp" then r = { name = w.name, x = w.x, z = w.z, alt = w.alt, altType = w.altType or "@", spd = w.spd, kind = "wp", id = w.id, pi = #PLAN.wps }; ROUTE[#ROUTE + 1] = r end
    if not r.hold then r.hold = { crs = 0, orb = 1 }; r.own = true; r.x, r.z = FR.orbSpot(r); FR.orbPut(ROUTE) end end
  if rw then
    if rw.pad and FR.vt then FR.vt.aim(rw, ROUTE[#ROUTE]) end
    local dx, dz = rwyDir(rw)
    local q = ROUTE[#ROUTE]; FR.near = q and not CFG.profile and (rw.x - q.x) ^ 2 + (rw.z - q.z) ^ 2 < 9000 ^ 2 and rw or nil
    local A = APP(rw); local rw0 = rw; if A.vr then rw = A.vr; dx, dz = rwyDir(rw) end      -- (a curved final: up to its bend everything is as if the runway lay straight ahead)
    if not A.Rn then FR.near = nil end      -- (it flies at approach speed only where the turns need it)
    FR.ifC = nil; if A.ifN and not A.vr and q then FR.ifTurn(rw, A, q, PLAN.dest) end
    if A.via == "L" or A.via == "R" then
      -- traffic-pattern arrival: join downwind abeam the far end, base turn onto the IF
      local sd = (A.via == "L") and -1 or 1
      local rx, rz = -dz, dx
      local function P(a, n) return { x = rw.x + dx * a + rx * A.patW * sd, z = rw.z + dz * a + rz * A.patW * sd, name = n, kind = "pat", alt = A.hiAlt, altType = "@" } end
      ROUTE[#ROUTE + 1] = P(2000, "DWND")
      ROUTE[#ROUTE + 1] = P(-A.ifDist, "BASE")
    elseif #ROUTE >= 1 then
      local fromX, fromZ = ROUTE[#ROUTE].x, ROUTE[#ROUTE].z      -- the present position, or the last waypoint
      -- straight from the present position to the IF: if that needs a turn of more than ~100 deg onto final
      -- (coming from the airport side), fly a base leg first so the plane can line up
      local ix, iz = rw.x - dx * A.ifDist, rw.z - dz * A.ifDist
      local lx, lz = ix - fromX, iz - fromZ
      local L = max(sqrt(lx * lx + lz * lz), 1)
      if A.Rn then
        local p = ROUTE[#ROUTE - 1]; local B = FR.nearBase(rw, A, fromX, fromZ, p and deg(atan2(fromX - p.x, -(fromZ - p.z))) or S.trk or rw.crs)
        if B then ROUTE[#ROUTE + 1] = B end
      elseif (lx * dx + lz * dz) / L < -0.17 then
        local xt = (fromX - rw.x) * (-dz) + (fromZ - rw.z) * dx
        local sd = (abs(xt) > 300) and (xt > 0 and 1 or -1) or ((A.side == "L") and -1 or 1)
        -- 4.5 km beside the final and 2 km further out than the IF: the turn onto the final is then about 65 deg
        -- instead of 90 (the real plane overshot the centreline by 860 m after a 3 km base leg with a 90 deg turn)
        local W = A.R and 2.1 * A.R or max(max(A.patW, 4500 * FR.dk) * (A.wide or 1), FR.ifC and 2.1 * FR.ifC.R or 0)      -- (FR.ifC: a short final, room for both turns)
        ROUTE[#ROUTE + 1] = { x = ix - dz * W * sd - dx * 2000 * FR.dk, z = iz + dx * W * sd - dz * 2000 * FR.dk, name = "BASE", kind = "pat", alt = A.hiAlt, altType = "@", soft = true }      -- soft: passed on the way down, no height of its own
      end
    end
    ROUTE[#ROUTE + 1] = { x = rw.x - dx * A.ifDist, z = rw.z - dz * A.ifDist, name = "IF", kind = "if", alt = A.hiAlt, altType = "@" }
    local fx, fz = FR.cvP(rw0, A, A.fafDist)
    ROUTE[#ROUTE + 1] = { x = fx, z = fz, name = "FAF", kind = "faf", alt = A.fafAlt, altType = "@" }
    ROUTE[#ROUTE + 1] = { x = rw0.x, z = rw0.z, name = PLAN.dest, kind = "rwy" }
    if A.vr then
      local f, r = ROUTE[#ROUTE - 1], ROUTE[#ROUTE]; f.vx, f.vz, r.vx, r.vz = rw.x - dx * A.fafDist, rw.z - dz * A.fafDist, rw.x, rw.z; f.cv, r.cv = A, A; ROUTE[#ROUTE - 2].cd, f.cd, r.cd = A.ifDist, A.fafDist, 0
    end
  end
  if FR.hmSl and FR.hmId and not FR.hmOff and FR.M.phase == "AIR" and ROUTE[1].kind == "ppos" then FR.hmLt, FR.hmWay, FR.hmCov = ROUTE, nil, nil      -- (FR.hmLate does it from the next turn of the loop on)
  elseif FR.hmId and not FR.hmOff then local ok, e = pcall(FR.hmRound); if not ok then FR.hmErr = e end end; FR.hmOff = nil
  legIdx = 2
end
function FR.hmPre()
  if not FR.hmId or not S.onGround or not PLAN.dest then return end
  local R, i = ROUTE, legIdx; FR.hmCov = nil; pcall(buildRoute, S.x, S.z)
  FR.hmOpp = nil; local id, o = PLAN.dest, not FR.hmCov and FR.oppRwy(PLAN.dest)
  if o then local C, key = FR.hmOpC, ("%s/%s/%d/%.0f/%.0f/%.0f"):format(id, FR.hmId, #PLAN.wps, S.x, S.z, CFG.ceiling)      -- (asked again and again while the page is open: worked out once)
    if not C or C.key ~= key then C = { key = key }; FR.hmOpC = C
      local way, near, x = FR.hmWay, FR.near, FR.ifX; FR.hmMute, FR.ifX = true, nil; PLAN.dest = o; local ok = pcall(buildRoute, S.x, S.z); local A = APP(AIRPORTS[o])
      if ok and FR.hmCov and not A.obsBad and not A.tooShort and not A.legBad and not FR.unk(o) then C.o = o end
      PLAN.dest, FR.hmMute, FR.hmCov, FR.hmWay, FR.near, FR.ifX, FR.appC = id, nil, nil, way, near, x, nil end
    FR.hmOpp, FR.hmOppD = C.o, id end
  ROUTE, legIdx = R, i
end

-- -------------------------------------------------------------- modes ----
local M = {
  phase = "PARKED",        -- MANUAL, TAXI, TAKEOFF, AIR, APPROACH, FLARE, ROLLOUT, PARKED
  lat = "MAN",             -- MAN, HDG, LNAV, LOC, RWY
  vert = "MAN",            -- MAN, FPA, VS, ALT, VNAV, GS, FLARE, TO
  athr = "OFF",            -- OFF, SPD, TOGA, IDLE
  ap = false, auto = false,
  hdgSel = 0, altSel = 160, vsSel = 0, fpaSel = 0, spdSel = 45,
  bankT = 0, fpaT = 0, thrMan = 0,
  msg = "", msgT = 0,
}
FR.M = M
-- Tones, if a speaker stands next to the computer (or on a wired modem): warning, autopilot off, go-around, and the
-- radio heights 100 50 40 30 20 10 before a landing. `sound off` silences them.
FR.SND = {
  warn = { "bit", 3, { 18, 12 } }, off = { "didgeridoo", 3, { 12, 9, 6 } }, info = { "bell", 1.5, { 12, 16 } },
  h100 = { "pling", 2, { 8 } }, h50 = { "pling", 2, { 10 } }, h40 = { "pling", 2, { 12 } }, h30 = { "pling", 2, { 14 } }, h20 = { "pling", 2, { 17 } }, h10 = { "pling", 3, { 20 } },
}
-- What the computer says, in plain words for the Easy screen: { pattern, level, words, how long it holds }.
-- 3 = danger (red, while the cause lasts), 2 = warning (15 s), 1 = news (6 s), 0 = not shown (codes, answers to a tap).
-- The first fitting line counts; what fits nowhere is shown as it is. A letter at the end picks the tone (default: 3 and 2 warn).
FR.WORDS = {
  { "^NEXT LANDING: (.+)", 2, "IT TAKES OFF TO %1 BY ITSELF SOON", function() return FR.lg and (FR.lg.left or 0) > 18 end },
  { "^TAKING OFF IN 10 S: (.+)", 2, "TAKING OFF TO %1 IN 10 SECONDS", function() return FR.lg and FR.lg.left and FR.lg.left <= 10 end },
  { "^NOT FLYING ON: (.+)", 2, "IT WAITS FOR YOU: %1" }, { "^LEG: ", 0 },
  { "^ENGINE (%d+) RUNNING AGAIN", 1, "ENGINE %1 RUNS AGAIN" },
  { "^ENGINE (%d+) OUT", 3, "ENGINE %1 STOPPED: LAND SOON", function() return FR.deadN > 0 and not FR.em end },
  { "^PROPELLER (%d+)(.*) RUNS AGAIN", 1, "PROPELLER %1%2 RUNS AGAIN" }, { "^PROPELLER (%d+)(.*) %- LAND SOON", 3, "PROPELLER %1%2: LAND SOON", function() return FR.deadN > 0 and not FR.em end },
  { "^RTO: PROPELLER (%d+)(.*)", 2, "TAKEOFF REJECTED: PROPELLER %1%2" },
  { "^A PROPELLER STOPPED", 3, "A PROPELLER STOPPED: LAND SOON", function() return FR.deadN > 0 and not FR.em end }, { "^THE PROPELLER RUNS", 1 },
  { "^RTO: ONLY", 2, "TAKEOFF REJECTED: DOES EVERY PROPELLER TURN? IF SO, RUN THE SETUP AGAIN" }, { "^RTO: A PROPELLER", 2, "TAKEOFF REJECTED: A PROPELLER DOES NOT PUSH" }, { "^PROPELLERS WEIGHED", 0 }, { "^PROPELLERS LOOK", 2, "THE PROPELLERS LOOK TOO WEAK: MORE SAILS, OR LESS WEIGHT" },
  { "^SPEED CONTROL OF PROPELLER (%d+)", 2, "THE SPEED CONTROL OF PROPELLER %1 IS NOT THERE" },
  { "^ENGINES OUT", 3, "ALL ENGINES STOPPED", function() return FR.deadN > 0 and not FR.em end },
  { "^NOT NOW: LANDING", 3, "NOT NOW: LANDING STRAIGHT AHEAD", function() return FR.em ~= nil end },
  { "^NO THRUST %- LANDING", 3, "NO ENGINES: COMING DOWN STRAIGHT AHEAD", function() return FR.em ~= nil end },
  { "^ONE ENGINE: IT CANNOT", 3, "THE RUDDER IS TOO WEAK: LANDING STRAIGHT AHEAD", function() return FR.em ~= nil end },
  { "^ONE ENGINE CANNOT", 3, "TOO WEAK TO STAY UP: LANDING STRAIGHT AHEAD", function() return FR.em ~= nil end },
  { "^THRUST IS BACK", 1, "THE ENGINES ARE BACK: FLYING ON" }, { "^FLYING ON", 1 },
  { "^LANDED: ENGINE OUT", 2, "LANDED: AN ENGINE STOPPED IN FLIGHT" },
  { "^NO DRILL: THE ENGINE", 1, "PRACTICE NEEDS THE ENGINE CHECK: SWITCH IT ON" }, { "^ENGINE CHECK", 0 }, { "^FLIGHTS ARE", 0 }, { "^RECORDED FLIGHTS", 0 }, { "^FLIGHT LOG", 0 }, { "^LEARNING", 0 },
  { "^LONGER (%u+) THAN LEARNED", 2, "LONGER %1 THAN LEARNED: SWITCH LEARNING ON (PLANE)" }, { "^THE WINGS LIFT DIFF", 2, "THE WINGS LIFT DIFFERENTLY NOW: MEASURED AGAIN" },
  { "^NO DRILL", 1, "NO PRACTICE WITH PROPELLERS" }, { "^DRILL ENDED", 2, "PRACTICE ENDED: TOO WEAK TO STAY UP" }, { "^DRILL: ENGINE (%d+) OFF", 1, "PRACTICE: ENGINE %1 IS OFF" },
  { "TAKE OFF AGAIN = GO ANYWAY$", 0, nil, nil, "warn" }, { " MISSING: ", 2 }, { "^PLANE WAS CHANGED", 2 }, { "^STILL CHECKING", 0 }, { "^NOTED: ", 0 }, { "^PARTS OK", 0 },
  { "^ENGINE THRUST IS", 0 }, { "^ENGINES WEIGHED", 0 },
  { "^PULL UP$", 3, "PULL UP: TOO LOW", function() return M.pullUp end }, { "^HILL AHEAD", 3, "HILL AHEAD", function() return M.pullUp end }, { "^PULL UP O", 0 }, { "^GROUND! AUTO", 3, "TOO LOW: THE AUTOPILOT TOOK OVER" },
  { "^MOUNTAIN AHEAD", 3, "TERRAIN AHEAD: PULLING UP", function() return FR.mtn and S.clk - FR.mtn < 3 end },
  { "^PEAK AHEAD", 3, "TERRAIN AHEAD: TURNING AWAY", function() return FR.back ~= nil end }, { "^NO%-FLY ZONE AHEAD", 3, "NO-FLY ZONE AHEAD: TURNING AWAY", function() return FR.back ~= nil end }, { "^PEAK OR ZONE AHEAD", 3, "PEAK OR ZONE AHEAD: TURNING AWAY", function() return FR.back ~= nil end }, { "^CLEAR OF ", 1 },
  { "^NO%-FLY ZONE (%S+) IN (%d+)", 3, "NO-FLY ZONE %1 IN %2 SECONDS: TURN AWAY", function() return S.clk - (FR.nfW or -99) < 12 end }, { "^IN NO%-FLY ZONE (%S+): SH", 3, "IN NO-FLY ZONE %1: TAKING THE SHORTEST WAY OUT", function() return FR.nfSay ~= nil end }, { "^IN NO%-FLY ZONE", 3, nil, function() return FR.nfSay ~= nil end }, { "^OUT OF NO%-FLY", 1 }, { "^FLIES THROUGH NO", 2 }, { "^NO%-FLY ZONE", 2 }, { "^ZONE", 0 }, { "^NO ZONE", 0 }, { "^ALL ZONES", 0 }, { "^CLEAR OF THE PEAKS", 1 },
  { "^MOUNTAIN TOO HIGH: TURN", 3, "TERRAIN TOO HIGH: TURNING BACK", function() return FR.back ~= nil end },
  { "^MOUNTAIN TOO HIGH: CIRC", 3, "TERRAIN TOO HIGH: HOLDING. PICK ANOTHER WAY", function() return M.hold ~= nil end },
  { "^NO WAY ROUND (.+): CIRC", 3, "NO WAY ROUND %1: HOLDING. PICK ANOTHER RUNWAY", function() return M.hold ~= nil end }, { "^NO WAY TO (%S+) ROUND NO", 2 }, { "^NO WAY ROUND", 2 }, { "^NO WAY TO (%S+), NO ANSWER: GOING TO (%S+)", 2, "NO WAY TO %1: GOING TO %2" }, { "^FOUND A WAY ROUND", 1 }, { "^TERRAIN CHECK FAULT", 3, "TERRAIN CHECK HAS A FAULT: WATCH THE PEAKS YOURSELF" }, { "^OVER THE MOUNTAIN", 1 }, { "^HIGH GROUND ON THE WAY: (%-?%d+)", 1, "HIGH GROUND AHEAD (Y %1): FLYING HIGHER" },
  { "^STAYING ABOVE (.+)", 1, "STAYING HIGH ABOVE %1" }, { "^HILL AHEAD", 1, "HILL AHEAD: CLIMBING STEEPLY" },
  { "^BELOW MSA (%-?%d+)", 2, "BELOW MSA %1: TERRAIN MAY BE HIGHER THAN YOU" }, { "^CLIMBING TO MSA (%-?%d+)", 1, "CIRCLING UP TO MSA %1 BEFORE IT LEAVES", 15 }, { "^MSA REACHED", 1, "MSA REACHED: ON THE WAY" }, { "^TERRAIN LINE", 0 }, { "^MSA %-?%d+ IS TOO", 0 },
  { "^CONTROL POWER LOST", 3, "THE CONTROLS HAVE NO POWER", function() return not FUEL.hydOk end },
  { "^CONTROL POWER REST", 1, "THE CONTROLS HAVE POWER AGAIN" }, { "^NO CONTROL POWER", 2, "THE CONTROLS HAVE NO POWER: CANNOT GO" },
  { "^ALPHA PROT", 2, "STALL PROTECTION: LOWERING THE NOSE" }, { "^SPEED LOW", 2, "TOO SLOW: SPEED IS AUTOMATIC AGAIN" }, { "^TOO FAST", 2, "OVERSPEED: THRUST REDUCED" },
  { "^(%a+) CLOSE TO GROUND", 1, "THE %1 IS CLOSE TO THE GROUND", nil, "warn" },
  { "^RTO: ENGINES WEAKER, RUNWAY (%d+)<(%d+)", 2, "ENGINES WEAKER THAN BEFORE: RUNWAY %1 M, NEEDS %2" }, { "^RTO: RESTART", 2, "TAKEOFF REJECTED: THE COMPUTER RESTARTED" }, { "^RTO: ENGINE (%d+)", 2, "TAKEOFF REJECTED: ENGINE %1 GIVES NO THRUST" }, { "^RTO: RUNWAY END.*THIN", 2, "THIN AIR: NEEDS A LONGER OR A LOWER RUNWAY" }, { "^RTO: RUNWAY END", 2, "THE RUNWAY WAS ENDING: NEEDS A LONGER ONE" },
  { "^ONCE MORE AT FULL", 1, "TAIL CAME UP: ONCE MORE, AT FULL POWER" }, { "^RTO: TAIL.*ONCE MORE", 2, "TAIL CAME UP: TAXI BACK AND TAKE OFF AGAIN" },
  { "^RTO: TAIL.*THIN", 2, "TAIL COMES UP: LOWER RUNWAY OR BIGGER ELEVATOR" }, { "^RTO: .*THIN AIR", 2, "AIR TOO THIN UP HERE: TRY FROM A LOWER RUNWAY" }, { "^RTO: TOO LITTLE", 2, "TOO WEAK TO FLY: MORE ENGINES, OR LESS WEIGHT" }, { "^RTO: ELEV", 2, "TAIL CAME UP: ELEVATOR REVERSED, TAKE OFF AGAIN" },
  -- (more elevator is what helps: 30 made-up aircraft with a tail wheel fly or not by that; the wheels would have to go 4 to 30 blocks forward)
  { "^RTO: TAIL", 2, "TAIL COMES UP: BIGGER ELEVATOR, OR A NOSE WHEEL" }, { "^RTO: NOSE STAYS", 2, "NOSE STAYS DOWN: NEEDS MORE THRUST OR ELEVATOR" }, { "^RTO: NOSE", 2, "TAKEOFF REJECTED: THE NOSE DID NOT COME UP" },
  { "^LIFTED OFF AFTER ALL", 1, "IT LIFTED OFF AFTER ALL: FLYING ON" }, { "^RTO", 2, "TAKEOFF REJECTED: THE PLANE DID NOT LIFT OFF" }, { "^TAKEOFF REJECTED %(LEVER", 1, "TAKEOFF REJECTED WITH THE LEVER" }, { "^TAKEOFF REJECTED", 1, "YOU STOPPED THE TAKEOFF" }, { "^TOO LATE TO STOP", 2 },
  { "^POWER IS FADING: LANDING AT (.+)", 3, "THE ENGINES GET WEAKER: LANDING AT %1", function() return FR.fd and FR.fd.on end }, { "^POWER IS FADING: LANDING IN", 3, "THE ENGINES GET WEAKER: LANDING IN THE FIELD AHEAD", function() return FR.fd and FR.fd.on end },
  { "^POWER IS FADING", 3, "THE ENGINES GET WEAKER: LAND SOON", function() return FR.fd and FR.fd.on end },
  { "^FUEL LOW: LANDING AT (.+)", 3, "FUEL LOW: LANDING AT %1", function() return FR.fuel.low end },
  { "^LANDED IN THE FIELD: CHECK", 2, "LANDED IN THE FIELD: THE ENGINES GOT WEAKER, FIND OUT WHY" }, { "^LANDED IN THE FIELD", 2, "LANDED IN THE FIELD: FILL THE TANKS FIRST" },
  { "^NO FUEL FOR A RUNWAY", 3, "TOO LITTLE FUEL: LANDING IN THE FIELD AHEAD", function() return PLAN.dest == "FIELD" end },
  { "^FUEL LOW: (%d+)", 3, "FUEL FOR ONLY %1 MINUTES: LAND SOON", function() return FR.fuel.low end },
  { "^FUEL MAY NOT REACH (.+)", 2, "THE FUEL MAY NOT REACH %1", function() return FR.fuel.said end }, { "^THE TANKS FILL UP AGAIN", 1 },
  { "^NO FUEL REPORT ANY MORE", 2, "THE FUEL PROGRAM IS SILENT: ASSUMING ENOUGH FUEL" }, { "^FUEL REPORT NOT", 2 }, { "^FUEL PROGRAM", 2 },
  { "^NO ROOM TO CIRCLE", 2, "NO ROOM TO CIRCLE BETWEEN THESE PEAKS: STAYING ON THE WAY" }, { "^NO ROOM ON THE DISK", 2, "NO STORAGE LEFT FOR THE TERRAIN MAP" },
  { "^NO ROOM", 1, "TOO CLOSE TO INTERCEPT FINAL: FLYING A PATTERN", 15 },
  { "^TRAFFIC .+: %u+ %u* ?%d+$", 2 }, { "^TRAFFIC .+ CLOSE, ", 2 },
  { "^(%d) TRIES", 2 },
  { "^GO AROUND: ENGINE", 1, "ENGINE BACK: GOING AROUND", 15 }, { "^GO AROUND: LEVER", 1, "GOING AROUND: MISSED APPROACH" },
  { "^GO AROUND: FLOATED", 2, "FLOATED TOO FAR: GOING AROUND" }, { "^GO AROUND: TOO FAST", 2, "TOO FAST TO LAND: GOING AROUND" }, { "^GO AROUND: TOO HIGH", 2, "TOO HIGH TO LAND: GOING AROUND" }, { "^GO AROUND: ", 2, "UNSTABLE APPROACH: GOING AROUND" }, { "^GO AROUND", 1, "GOING AROUND: MISSED APPROACH" },
  { "^NOT LANDING", 2, "ALTITUDE SET BY HAND: TAP AUTO AT ALT TO LAND" }, { "^APPROACH LEFT", 2, "MANUAL FLIGHT: APPROACH CANCELLED" },
  { "^APPR: RWY TOO", 2, "THIS RUNWAY IS TOO SHORT FOR THIS PLANE" }, { "^APPR: ", 1, "ESTABLISHED ON FINAL APPROACH", nil, "info" },
  { "^ARRIVED (.+)", 1, "ARRIVED AT %1", nil, "info" }, { "^TOUCHDOWN", 1, "TOUCHDOWN" }, { "^LIFTOFF", 1, "LIFTOFF" },
  { "^ALT CEILING", 1, "SERVICE CEILING: THE AIR IS TOO THIN ABOVE" }, { "REVERSED: SEE CONTROLS", 2, "A CONTROL SEEMS REVERSED: PERF > SYSTEMS > CONTROLS" }, { "^NOSE DIRECTION SEEMS", 2, "NOSE DIRECTION SEEMS WRONG: PERF > SYSTEMS > CONTROLS" }, { "NOT AS IN SETUP", 1, "CONTROLS WERE TURNED ROUND: PERF > SYSTEMS > CONTROLS" }, { "SIGN FLIPPED", 2, "THE CONTROLS WORKED THE WRONG WAY: CORRECTED" },
  { "^NOSE DIRECTION", 2, "THE NOSE DIRECTION WAS READ WRONG: CORRECTED" }, { "^END OF ROUTE", 2, "END OF THE FLIGHT PLAN: PICK A DESTINATION" },
  { "^NO CLEAR CIRCLE", 2, "NO ROOM FOR THAT CIRCLE: HOLDS HERE. OTHER RADIUS OR DIVERT", function() return M.hold ~= nil end }, { "^THAT CIRCLE IS BLOCKED", 2, "SOMETHING STANDS THERE: STAYS ON THE OLD CIRCLE" }, { "^NO PLACE LEFT", 2, "NO PLACE LEFT IN THE PLAN: HOLDS HERE. TAP DIVERT TO LAND", function() return M.hold ~= nil end },
  { "^HOLD DONE", 2, "HOLD DONE: TAP DIVERT TO LAND SOMEWHERE", function() return M.hold ~= nil end }, { "^AREA FLOWN: WHERE", 2, "AREA FLOWN: TAP DIVERT TO LAND SOMEWHERE", function() return PLAN.dest == nil end }, { "^AREA", 1 }, { "^LANE %d", 1 }, { "^NOTHING COMES", 0 }, { "^CIRCLE ROUND", 0 },
  { "^HOLD EXIT", 0 }, { "^HOLD HERE", 0 }, { "^HOLD CANC", 0 }, { "^HOLD CHANGED", 0 }, { "^VMO", 0 }, { "GLIDESLOPE", 0 }, { "VAPP", 0 }, { "ARRIVAL: ", 0 }, { " SPEED: ", 0 }, { " ANGLE: ", 0 }, { "^HOLD ", 1, "HOLDING" }, { "^MANUAL THRUST", 1, "MANUAL THRUST: AUTO AT SPEED = AUTOTHRUST" },
  { "^THRUST LEVER DOES", 2, "THE THRUST LEVER DOES NOT MOVE" }, { "^AUTOPILOT OFF", 2, "AUTOPILOT OFF: YOU ARE FLYING", nil, "off" },
  { "^GETTING TO KNOW", 1, "TESTING THE CONTROLS: SMALL MOVEMENTS FOR 30 S", 15 }, { "^TUNED", 1, "THE CONTROLS ARE TUNED TO THIS PLANE" },
  { "^NO TYPEWRITER", 2, "NO TYPEWRITER OR JOYSTICK: NOBODY COULD STEER THE PLANE" }, { "^JOYSTICK LOST", 3, nil, function() return FR.jyG and true or false end }, { "^JOYSTICK", 0 },
  { "^YOU ARE FLYING", 1, "YOU ARE FLYING", nil, "off" }, { "^GROUND PROTECTION: PULL", 3, "TOO LOW: PULLING UP. TO LAND THERE: LAND HERE" }, { "^TOO SLOW: FULL", 3, "TOO SLOW: FULL THRUST FOR A MOMENT" }, { "^LAND HERE", 1 }, { "^OPEN GROUND", 2 }, { "^YOUR THRUST AGAIN", 1 }, { "^LANDED BY HAND", 1 }, { "^TAKEOFF BY HAND", 1 }, { "^MANUAL O", 1 }, { "^TOUCH AND GO", 1 }, { "^NEVER FLOWN", 2 }, { "PROTECTION OFF", 2 }, { "PROTECTIONS? ", 0 }, { "^GROUND RESTART", 2, "THE COMPUTER RESTARTED: ROLLING TO A STOP" },
  { "^RESTARTED: STILL LANDING", 2, "THE COMPUTER RESTARTED: LANDING GOES ON" }, { "^(%S+) IS TOO SHORT: (%d+) m, NEEDS (%d+) m", 2, "%1 IS TOO SHORT FOR THIS PLANE (%2 m, NEEDS %3 m): PICK ANOTHER" }, { "^%S+ IS TOO SHORT: GOING TO (%S+)", 2, "THAT RUNWAY IS TOO SHORT: GOING TO %1" }, { "^RWY TOO SHORT: CIRC", 2, "THIS RUNWAY IS TOO SHORT: HOLDING, PICK ANOTHER", function() local r = PLAN.dest and AIRPORTS[PLAN.dest]; return M.phase == "AIR" and r and APP(r).tooShort end },
  { "^RESTARTED: HOLDING ON", 2, "THE COMPUTER RESTARTED: HOLDING ON" }, { "^RESTARTED: NO TRIP", 2, "HOLDING HEADING: PICK A DESTINATION", function() return M.phase == "AIR" and M.ap and M.lat == "HDG" and M.hdgSel == FR.rsHdg end },
  { "^FILE DAMAGED: (.+)", 2 }, { "^AIR CURVE (%S+): ", 2, "AIR CURVE %1 CANNOT BE READ: USING DEFAULT" },
  { "^RESTARTED IN FLIGHT: GOING ON TO (.+)", 2, "THE COMPUTER RESTARTED: FLYING ON TO %1" }, { "^AIR RESTART", 2, "THE COMPUTER RESTARTED: FLYING STRAIGHT ON" },
  { "^AIR CURVE .+ DIFFERS", 2, "THE AIR SETTING DOES NOT FIT THIS WORLD" }, { "^NO RUNWAY", 2 },
  { "^AUTOPILOT FAULT: (.+)", 3, "AUTOPILOT FAULT: %1", function() return FR.bugS and (FR.bugS.st or 0) > 0 and M.phase == "AIR" and not M.auto end }, { "^AUTOPILOT WORKS AGAIN", 2, "THE AUTOPILOT WORKS AGAIN: AUTO GOES ON WITH THE TRIP" }, { "^TAKEOFF STOPPED: AUTO", 2 },
  { "^CTRL", 2, "COMPUTER PROBLEM: SEE MORE > MESSAGES" }, { "^MCDU", 2, "COMPUTER PROBLEM: SEE MORE > MESSAGES" }, { "^ERR ", 2, "COMPUTER PROBLEM: SEE MORE > MESSAGES" }, { " RESTART: ", 2, "COMPUTER PROBLEM: SEE MORE > MESSAGES" },
  -- codes, and answers to something that was just tapped (the screen shows those by itself)
  { "^TRYING THE LANDING", 1, "TRYING THE LANDING FLAPS: GOING DOWN IN STEPS", 15 }, { "^FLAPS TRIED: LANDING (%d+)", 1, "FLAPS MEASURED: LANDINGS %1 %% SLOWER NOW" },
  { "^FLAPS NOT USED: WRONG", 2, "THE LANDING FLAPS GO UP, NOT DOWN: RUN SETUP" }, { "^FLAPS NOT USED: UNEVEN", 2, "ONLY ONE LANDING FLAP WORKS: THEY STAY UP" }, { "^FLAPS NOT USED: TOO SMALL", 1, "THE FLAPS ARE TOO SMALL TO HELP: THEY STAY UP" },
  { "^FLAPS NOT USED: PULL", 1, "THE FLAPS PULL THE NOSE TOO HARD: THEY STAY UP" }, { "^FLAPS NOT USED: TOO MUCH", 1, "THE FLAPS BRAKE TOO HARD: THEY STAY UP" }, { "^FLAPS UNEVEN", 2, "FLAPS PULL TO ONE SIDE: LANDING WITHOUT THEM" },
  { "^SEQ ", 0 }, { "^LNAV", 0 }, { "^VNAV", 0 }, { "^DEST ", 0 }, { "^DIR", 0 }, { "^FLAP", 0 }, { "^FLARE", 0 }, { "^PARKED", 0 }, { "^MANUAL", 0 }, { "^TAKEOFF %d", 0 }, { "^T/O THRUST", 0 }, { "^TOGA: ONLY", 0 }, { "^TOGA SET", 0 }, { "^TOGA: ", 1, "NOT ENOUGH THRUST: FULL THRUST SET" },
  { "^HEIGHT CAPTURED", 0 }, { "^SPEED AUTO", 0 }, { "^GROUND CONTACT", 0 }, { "^FLYING SPEED FOUND", 0 }, { "^HOLD", 0 }, { "^CIRCLE", 0 }, { "^ALREADY", 0 }, { "^TOO LOW TO", 0 },
  { "^LEVEL", 0 }, { "^BANK LIMIT", 0 }, { "^MAX SPEED", 0 }, { "^CRUISE", 0 }, { "^FLAT LAND", 0 }, { "^PEAKS", 0 }, { "^HIGHEST", 0 }, { "^RWY ", 0 }, { "^SOUND", 0 }, { "^DRILL", 0 },
  { "^REROUTE", 0 }, { "^AUTOPILOT", 0 }, { "^DRIVE", 0 }, { "^CLIMB RATE", 0 }, { "^NO RADAR", 0 }, { "^RADARS FOUND", 0 }, { "^LOOKING FOR", 0 }, { "^RADAR SEARCH", 0 }, { "^APPR ARMED", 0 }, { "^DIVERT", 0 }, { "^NEAREST", 0 }, { "^NO LANDING ON", 0 }, { "^LANDING ", 0 }, { "^ON GROUND", 0 }, { "ON GROUND ONLY$", 0 },
  { "^T/O RWY", 0 }, { "AGAIN = GO", 0 }, { "^LEARNED", 0 }, { "^GROUND HEIGHTS", 0 }, { "^TUN", 0 }, { "^RUDDER", 0 }, { "^AIR ", 0 }, { "^cfg", 0 }, { "^%?", 0 }, { "^unknown", 0 }, { "^no", 0 }, { "ready$", 0 },
}
FR.notes = {}
FR.hist = {}      -- the last 20 messages for the page MORE > MESSAGES: words, level, time, raw text of a computer problem, how often
function FR.histAdd(w, lv, raw)
  local H = FR.hist
  for i = #H, max(1, #H - 7), -1 do local h = H[i]; if h.w == w and h.raw == raw and (raw or i == #H) then table.remove(H, i); h.t = now(); h.n = h.n + 1; H[#H + 1] = h; return end end
  H[#H + 1] = { w = w, lv = lv, t = now(), raw = raw, n = 1 }; if #H > 20 then table.remove(H, 1) end
end
function FR.note(s)      -- keeps what matters for the screen; gives back the tone
  local r; for _, q in ipairs(FR.WORDS) do if s:find(q[1]) then r = q; break end end
  local lv = r and r[2] or 1
  if lv > 0 then
    local w = s; if r and r[3] then local m = { s:match(r[1]) }; w = r[3]:gsub("%%(%d)", function(i) return tostring(m[tonumber(i)] or "") end) end
    local L = FR.notes; for i = #L, 1, -1 do if L[i].w == w then table.remove(L, i) end end
    L[#L + 1] = { w = w:sub(1, 110), lv = lv, t = now(), on = r and r[4] }; if #L > 6 then table.remove(L, 1) end
    FR.histAdd(w:sub(1, 110), lv, w:find("^COMPUTER PROBLEM") and s:sub(1, 200) or nil)
  end
  return r and r[5] or (lv >= 2 and "warn") or nil
end
function FR.say()      -- the message for the screen now: words, level
  local t, best, D = now(), nil, {}
  for i = #FR.notes, 1, -1 do local n = FR.notes[i]; local age = t - n.t
    local live
    if type(n.on) == "function" then local ok, v = pcall(n.on); live = age < 3 or (ok and v and true or false) else live = age < (n.on or (n.lv == 3 and 20) or (n.lv == 2 and 15) or 6) end
    if not live or age < 0 then table.remove(FR.notes, i)
    elseif n.lv == 3 then D[#D + 1] = n
    elseif not best or n.lv > best.lv then best = n end
  end
  if #D > 0 then best = D[floor(t / 3) % #D + 1] end      -- several dangers take turns
  if best then return best.w, best.lv end
end
function FR.play(k)
  if FR.spk == nil then local ok, p = pcall(function() return peripheral.find and peripheral.find("speaker") end); FR.spk = ok and p or false end
  local d = FR.SND[k]; if not (d and FR.spk) or (FR.set and FR.set.sound == false) then return end
  for _, n in ipairs(d[3]) do if not pcall(FR.spk.playNote, d[1], d[2], n) then FR.spk = nil; return end end
end
function FR.callouts()
  if (M.phase == "APPROACH" or M.phase == "FLARE" or FR.mlOn() and FR.ml and FR.ml.ldg) and S.ra then
    for _, h in ipairs({ 100, 50, 40, 30, 20, 10 }) do if FR.raOld and FR.raOld > h and S.ra <= h then FR.play("h" .. h) end end
  end
  FR.raOld = S.ra
end
local function msg(s)
  if FR.nfA[1] then s = FR.nfTxt(tostring(s)) end; M.msg = s; M.msgT = now(); s = tostring(s)
  local tone = FR.note(s); if tone then FR.play(tone) end
  if FR.ao then for _, n in ipairs(FR.ao.list) do FR.aoCall(n, "note", s, tone) end end
end
FR.APP = APP
-- the slowest speed that can be asked for by hand. By itself the plane keeps to 9 degrees of angle of attack; its stall protection begins at 15. (With the
-- 9 degrees as the limit for the pilot as well he could not go below 110 m/s at 170 m, and the plane had plenty left)
function FR.aSlow() local a = FR.aLim(); if FR.first then return a end; return max(a, min(11, CFG.elCv and (0.65 * CFG.elEff + CFG.elCv) / CFG.elMa or 11)) end
-- (with the nose up the engines carry as well: in 24000 records of real level flight it held 85 m/s at 170 m with 10.6 degrees, where the wings alone asked for 110)
function FR.vSlow(b)
  local v0 = FR.vMin(); if FR.first or FR.em or FR.deadN > 0 then return v0 end
  local a, p = sin(rad(FR.aSlow())), max(S.press or 1, 0.2); local k = p * liftNat(p) * (CFG.liftA + CFG.liftB * a); local W = S.mass * S.grav / cos(rad(min(abs(b or 0), 45)))
  local av = 0.85 * (FR.prop and FR.propGive(v0, p) or CFG.thrustMax); local v = W / k
  for _ = 1, 3 do v = max((W - a * 0.8 * min(FR.need(v, p), av)) / k, 0.75 * v0) end
  while v < v0 and FR.need(v, p) > av do v = v + 0.02 * v0 end      -- (so slow it costs more thrust than there is)
  return min(v, 160 * (FR.sv or 1))
end
function FR.spdLo() return floor(max(FR.vSlow() + (FR.first and 3 or 1), 5)) end
-- may this plane land on runway id? nil = yes, else the reason
function FR.noUse(id)
  FR.hmDo(id)
  local r = AIRPORTS[id]; if not r then return "NO RUNWAY " .. tostring(id) end
  if r.pad and not FR.vt then return id .. " IS A PAD: ONLY FOR CRAFT THAT LAND STRAIGHT DOWN" end
  if FR.rkOn(r) then return end
  local A = APP(r)
  if r.app and r.app.noLdg then return "NO LANDING ALLOWED ON " .. id .. (r.app.note and (": " .. r.app.note) or "") end
  if A.tooShort and A.gsWhy == "UNKNOWN LAND" then return "HILLS BEFORE " .. id .. "? TOO SHORT TO COME IN STEEPLY: SAY SO FIRST" end
  if A.tooShort then return ("%s IS TOO SHORT: %d m, NEEDS %d m"):format(id, r.len, A.needS) end
  if A.nfBad and not (FR.deadN > 0 or FR.em or FR.fuel.low) then return "NO-FLY ZONE " .. r.app.nfN .. " BEFORE " .. id end
  if A.obsBad and not A.nfBad and not FR.hmPass(AIRPORTS[id], A) then return "THE HILL BEFORE " .. id .. " IS TOO HIGH" end
  if CFG.ceiling - (r.elev or CFG.groundY) - CFG.gearOffset < 70 then return "THE AIR IS TOO THIN AT " .. id end
end
-- metres to fly until the wheels are on runway id: to the start of its final, the turns, and the final itself. An airport
-- just ahead can take longer than one further away that needs no way round
function FR.wayTo(id)
  local r = AIRPORTS[id]; local A, c = APP(r), rad(r.crs); local dx, dz = sin(c), -cos(c)
  local L = A.ifDist; local gx, gz = r.x - dx * L - S.x, r.z - dz * L - S.z; local d = sqrt(gx * gx + gz * gz)
  local brg = deg(atan2(gx, -gz))
  local w = d + L + abs(wrap180(r.crs - brg)) * 30
  if not S.onGround then w = w + abs(wrap180(brg - S.trk)) * 20 end
  return w
end
function FR.pick(not1)      -- the runway this plane can be on soonest and safely; not1 = leave out this one
  local best, bw
  for id in pairs(AIRPORTS) do if id ~= not1 and not FR.noUse(id) then local w = FR.wayTo(id); if not bw or w < bw then best, bw = id, w end end end
  return best, bw
end
-- a runway where the landing fails again and again: after the third try the next best one, or circle and ask
function FR.shTick()
  local id = PLAN.dest; local rw = id and AIRPORTS[id]
  if not rw or not rw.len or M.phase ~= "AIR" or not M.ap or FR.shTold == id or FR.tsK == id or FR.em or FR.deadN > 0 or not APP(rw).tooShort then FR.shT = nil; return end
  FR.shT = FR.shT or S.t; if S.t < FR.shT then FR.shT = S.t end
  if S.t - FR.shT > 5 then FR.shTold = id; msg(("%s IS TOO SHORT: %d m, NEEDS %d m"):format(id, rw.len, APP(rw).needS)) end
end
function FR.lineTick()
  local L = FR.lineN; if not L or L.dest ~= PLAN.dest or M.phase ~= "AIR" or not M.ap then FR.lineN = { dest = PLAN.dest, n = 0, on = true }; return end
  local w = ROUTE[legIdx]; local on = M.lat == "LNAV" and w ~= nil and w.kind == "faf"
  if on and not L.on then L.n = L.n + 1; if L.n >= 4 then L.n = 0; local T = FR.try; if not T or T.dest ~= PLAN.dest then T = { dest = PLAN.dest, n = 0 }; FR.try = T end; T.n = max(T.n, 3) end end
  L.on = on
end
function FR.tryTick()
  FR.shTick()
  FR.lineTick()
  local T = FR.try; local few = T and T.n > 0 and T.n < 3 and T.dest == PLAN.dest and AIRPORTS[T.dest] and (APP(AIRPORTS[T.dest]).tooShort or FR.hotNo == T.dest)      -- (hotNo: too fast there, and the calculation knows no better way) -- it measured itself: this runway will never do. (It circled there until the fuel was gone)
  if not T or T.n < 3 and not few or T.dest ~= PLAN.dest or M.phase ~= "AIR" or not M.ap or S.ra < 60 or FR.em or FR.back then return end
  local hot = few and not APP(AIRPORTS[T.dest]).tooShort; if hot then if FR.hotD then FR.hotNo = nil; return end; FR.hotD = T.dest end; local n = T.n; T.n = hot and n or 0
  local id, w = FR.pick(T.dest); local U = FR.fuel
  if few and not id then      -- none is without a "but": then the nearest one long enough and without a hill in the way (it started from one of them)
    for k, r in pairs(AIRPORTS) do local A = k ~= T.dest and r.len and APP(r); if A and not A.tooShort and not A.obsBad then local d = FR.wayTo(k); if not w or d < w then id, w = k, d end end end
  end
  if few then if id and not (U.endur and U.endur < FR.timeTo(w) * 1.25 + 60) then FR.cmd("divert " .. id); T.n = 0; msg(T.dest .. (hot and " WANTS A SLOWER PLANE: GOING TO " or " IS TOO SHORT: GOING TO ") .. id) end; FR.hotNo = nil; return end
  if id and not (U.endur and U.endur < FR.timeTo(w) * 1.25 + 60) then FR.cmd("divert " .. id); msg(n .. " TRIES AT " .. T.dest .. " FAILED: GOING TO " .. id)
  elseif FR.short and FR.short == AIRPORTS[T.dest] then return      -- too little fuel to circle and ask: the short way round is already flown
  else M.hold = nil; FR.cmd("hold here force"); FR.askH = ROUTE[legIdx]; msg(n .. " TRIES AT " .. T.dest .. " FAILED: CIRCLING. WHERE TO?") end
end
-- Rolling on its wheels under thrust the plane can only move the way its nose points. If the heading read from
-- the physics body is a quarter or half turn away from that for a second, the plane lies differently in its
-- body than assumed: correct it, remember it, and stop a takeoff that was started with the wrong axes.
-- Only its own engines prove where the nose is: pushed, towed or rolling back down a slope it moves tail first,
-- and that is no reason to turn the axes round. So: thrust on, and the speed growing along the track.
FR.badT, FR.badV = nil, nil
function FR.check()
  if not (S.onGround and S.gs and S.gs > 8 and S.ra < 0.5) then FR.badT = nil; return end
  local d = wrap180((deg(atan2(S.vx, -S.vz)) % 360) - S.hdg)
  local q = round(d / 90)
  if q == 0 or abs(d - q * 90) > 20 or FR.thrNow() < 0.3 then FR.badT = nil; return end
  if not FR.badT or S.gs < FR.badV then FR.badT, FR.badV = now(), S.gs end      -- (slowing down: the engines work against it)
  if now() - FR.badT < 1.0 or S.gs < FR.badV + 0.5 then return end
  FR.badT = nil
  if not FR.set.fix then
    if M.phase == "TAKEOFF" then M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false elseif FR.noseT and S.clk - FR.noseT < 15 then return end
    FR.noseT = S.clk; FR.sgS = FR.sgS or {}; FR.sgS.nose = S.clk; msg("NOSE DIRECTION SEEMS WRONG: SEE CONTROLS"); return
  end
  CFG.frameK = (CFG.frameK - q) % 4
  FR.file.k = CFG.frameK; saveT("/frame.txt", FR.file)
  FR.surf()
  if M.phase == "TAKEOFF" then M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false end
  msg("NOSE DIRECTION WAS READ WRONG - CORRECTED")
end
if AIR.err then msg("AIR CURVE " .. AIR.err)
elseif AIR.match == false then msg("AIR CURVE " .. AIR.sel .. " DIFFERS FROM THIS WORLD") end
-- tail clearance: the distance sensor under the tail is read by the flight loop whenever the plane is low; this
-- keeps the lowest value of each takeoff and landing (at the tail END, behind the sensor), so it shows how much
-- room the tail really has. Old records made with the height sensor were about 0.9 m more generous.
local TAIL = loadT("/tail.txt", nil) or {}
if TAIL.v ~= 2 then TAIL = { v = 2 } end
function FR.tailWatch()
  local ph = M.phase
  local hl = ph == "AIR" and FR.mlOn() and FR.ml and FR.ml.ldg      -- (coming down by hand is a landing, also where it floats up a little)
  local k = hl and ((S.ra or 99) < 6 and "ldg" or nil) or ((ph == "TAKEOFF" or FR.mlR) and S.V > 30 or not hl and (ph == "AIR" and (S.ra or 99) < 6 and (S.vs or 0) > 0)) and "to"
    or ((ph == "FLARE" or (ph == "ROLLOUT" and S.V > 30)) and "ldg") or nil
  if not k then
    if TAIL.dirty and (ph == "PARKED" or (ph == "AIR" and (S.ra or 0) > 30)) then TAIL.dirty = nil; TAIL.cur = nil; saveT("/tail.txt", { v = 2, to = TAIL.to, ldg = TAIL.ldg }) end
    return
  end
  if TAIL.cur ~= k then TAIL.cur = k; TAIL[k] = nil; TAIL.warned = nil end          -- a new takeoff / landing starts a new minimum
  local c = S.optOk and S.dtail
  if not c then return end
  c = c - CFG.tailSensBack * sin(rad(max(S.pitch, 0)))      -- at the tail end, not at the sensor
  if not TAIL[k] or c < TAIL[k].h then
    TAIL[k] = { h = round(c * 10) / 10, pitch = round(S.pitch * 10) / 10, V = round(S.V) }; TAIL.dirty = true
    if c < (CFG.tailWarn or 0.4) and not TAIL.warned and not FR.tw then TAIL.warned = true; msg("TAIL CLOSE TO GROUND " .. TAIL[k].h .. "M") end
  end
end

-- shared targets output from guidance
local T = { bank = 0, fpa = 0, pitch = nil, spd = nil, thr = nil, steer = 0, brake = 0 }

local rwyDep = nil     -- departure runway (set at takeoff)
local NAV = { xtk = 0, dtg = 0, crs = 0, wpName = "", wpDist = 0, hTgt = nil, gsDev = 0, locDev = 0, todDist = nil }

-- the leg guidance is really on: a "circle here" hold stands in front of the leg that was active
local function curLeg()
  local c = ROUTE[legIdx]
  if c and c.kind == "hold" then return ROUTE[legIdx + 1] or { kind = "wp" } end
  return c
end
-- plan index to resume guidance from: the active TO waypoint (by id), else the first waypoint
function FR.arCur() local c = ROUTE[legIdx]; for i = legIdx, #ROUTE do local r = ROUTE[i]; if r.kind ~= "avd" then return r.ar and M.lat == "LNAV" and r or nil end end end      -- the lane it flies now
local function activeStart()
  local cur = curLeg()
  if cur and cur.id then
    for i, w in ipairs(PLAN.wps) do if w.id == cur.id then return i end end
    return min(cur.pi or 1, #PLAN.wps + 1)
  end
  if cur and cur.kind == "avd" then return cur.pi or #PLAN.wps + 1 end
  if cur and (cur.kind == "if" or cur.kind == "faf" or cur.kind == "rwy" or cur.kind == "pat" or cur.kind == "ma") then return #PLAN.wps + 1 end
  return 1
end
-- re-derive the guidance route after the plan changed (MCDU INSERT); never turns back to waypoint 1
function FR.cvOei()
  local r = ROUTE[#ROUTE]; local a, rw = r and r.cv, AIRPORTS[PLAN.dest or ""]
  if not (CFG.profile and FR.capOn and FR.deadN > 0 and a and rw and (a.cvB or 0) > 13.5) or FR.em or M.phase ~= "AIR" or M.lat ~= "LNAV" or M.hold or M.gaT or S.clk - (FR.cvOe or -99) < 20 then return end
  local c = ROUTE[legIdx]; if not c or c.kind == "ma" or c.kind == "rwy" or c.kind == "faf" and FR.cvAt(rw, a, S.x, S.z) < a.cvD + 6 * S.gs + 9000 * min(FR.sv or 1, 1) then return end
  FR.cvOe = S.clk; if c.kind ~= "wp" and c.kind ~= "ppos" and c.kind ~= "avd" then buildRoute(S.x, S.z, #PLAN.wps + 1) else FR.replan() end
end
function FR.replan(startIdx)
  if M.lat ~= "LNAV" or S.onGround then return true end
  local cur = curLeg()
  if cur and cur.kind ~= "wp" and cur.kind ~= "ppos" and cur.kind ~= "avd" then return false end   -- approach / missed approach active
  FR.hmSl = true; buildRoute(S.x, S.z, startIdx or activeStart()); FR.hmSl = nil
  return true
end
-- approach (or missed approach) legs are being flown: destination/approach edits must wait
local function apprActive()
  local cur = curLeg()
  return (M.lat == "LNAV" or M.lat == "LOC") and cur ~= nil and cur.kind ~= "wp" and cur.kind ~= "ppos" and cur.kind ~= "avd" and cur.kind ~= "dep"
    or M.phase == "APPROACH" or M.phase == "FLARE" or M.phase == "ROLLOUT"
end
-- rebuild from present position and carry on with the leg that is active now (or with an approach point kind)
local function resumeRoute(targetKind)
  M.hold = nil
  local cur = curLeg()
  local kind = targetKind
  if not kind and cur and not cur.id and (cur.kind == "pat" or cur.kind == "if" or cur.kind == "faf" or cur.kind == "rwy") then kind = cur.kind end
  local name = (not targetKind) and cur and cur.name
  buildRoute(S.x, S.z, targetKind and (#PLAN.wps + 1) or activeStart())
  if kind then
    for k = 2, #ROUTE do
      if ROUTE[k].kind == kind and (targetKind or ROUTE[k].name == name) then
        legIdx = k; ROUTE[k - 1] = { x = S.x, z = S.z, name = "PPOS", kind = "ppos" }; break
      end
    end
  end
end

-- along-route distance from position to destination aim point
local function routeDistFrom(i, px, pz)
  local d, lx, lz = 0, px, pz
  for k = i, #ROUTE do d = d + sqrt((ROUTE[k].x - lx) ^ 2 + (ROUTE[k].z - lz) ^ 2); lx, lz = ROUTE[k].x, ROUTE[k].z end
  return d
end

-- VNAV: target altitude as function of position
local function vnavTarget()
  local tfl = FR.terrFloor(); FR.undL = nil
  if M.desCap and not PLAN.dest and not M.hold then local w = ROUTE[legIdx]; if w and w.kind == "wp" and not w.alt then M.desCap = nil end end      -- (no runway yet, and the next place "as cruise": up again)
  local crz = min(max(PLAN.crz or CFG.crzAlt, tfl or -1e9), M.desCap or 1e9)   -- descent phase never climbs back to cruise
  if M.vert == "GS" and PLAN.dest and AIRPORTS[PLAN.dest] then
    -- on the glideslope: pure glide path from the aim point (never capped)
    local rw = AIRPORTS[PLAN.dest]; local A = APP(rw)
    local d = FR.cvAt(rw, FR.cvNow(rw), S.x, S.z) + A.aim
    NAV.dtg = d
    if A.stp then local h, g = FR.syAt(A.stp, d); return A.elevC + h, -math.tan(rad(g)) end
    local h = A.elevC + max(d, 0) * A.tan
    -- round the corner into the glideslope: the nose needs a few seconds to come down, so it starts before the FAF
    -- (without this the plane was 15 m above the path at 45 m when fast). A steep one takes longer, the nose goes down 1 degree a second:
    -- at 9 degrees it was still 65 m above the path when it had to level off, and touched 843 m in (real landing 2026-12-22)
    local L = S.gs * max(4, A.gs * 1.3)
    if CFG.profile and not FR.prop then L = FR.cornL(A, rw, L) end
    local dI = (A.fafAlt - A.elevC) / A.tan
    local u = dI + L / 2 - d
    if u < L then
      local w = clamp((u + S.gs * 1.2) / L, 0, 1); u = max(u, 0)
      return A.fafAlt - A.tan * u * u / (2 * L), -A.tan * w
    end
    return h, -A.tan
  end
  if M.hold then
    local w = ROUTE[legIdx]
    local ha = M.hold.alt or (w and w.alt); if M.hold.flr and M.hold.flr > (ha or crz) then ha = M.hold.flr end
    if ha then return min(max(ha, FR.terrFloor() or -1e9, FR.mapFloor() or -1e9), CFG.ceiling - 10), 0 end
  end
  local rw = PLAN.dest and AIRPORTS[PLAN.dest]
  local tanG = math.tan(rad(CFG.descFpa))
  -- descent ceiling from destination backwards (with "@"/"B" constraints)
  -- the descent cap must not hold the plane below the height the approach begins at (a low stop, then a higher airport),
  -- and a high airport is approached at that height from 20 km out, however low the cruise height is set
  if rw then
    local fa = min(APP(rw).fafAlt, CFG.ceiling - (FR.prop and 3 or 10)); FR.dstFaf = fa
    if M.desCap and crz < fa then crz = max(crz, min(PLAN.crz or CFG.crzAlt, fa)) end
    if rw.elev > CFG.groundY + 20 and crz < fa and routeDistFrom(legIdx, S.x, S.z) < 20000 then crz = fa end
  end
  local ceil, slope = crz, 0
  if rw then
    -- compute DTG to aim point
    local A = APP(rw)
    local dtg = routeDistFrom(legIdx, S.x, S.z) + A.aim
    NAV.dtg = dtg
    -- OVERRIDE: a final that begins below the terrain line. On the last stretch before it he wants to be lower: nothing holds it up at the line any more (it climbed back and came in too high)
    if tfl and A.fafLow and A.tfMin and A.fafAlt < tfl and dtg < (FR.ifC and FR.ifC.id == PLAN.dest and FR.ifC.D or A.ifDist) + (tfl - A.fafAlt) / tanG + 1500 and not (ROUTE[legIdx] and ROUTE[legIdx].kind == "ma") then tfl, FR.undL = nil, true end
    local elevC = A.elevC
    -- walk constraints backwards: ceiling(d) = min over constraints of (alt_c + (d - d_c)*tan)
    local best = elevC + dtg * A.tan
    local bestSlope = -A.tan; NAV.hLvl = nil
    local dAcc = 0; local lx, lz = S.x, S.z
    for k = legIdx, #ROUTE do
      local w = ROUTE[k]
      dAcc = dAcc + sqrt((w.x - lx) ^ 2 + (w.z - lz) ^ 2); lx, lz = w.x, w.z
      if w.alt and not w.soft and (w.altType == "@" or w.altType == "B") and w.kind ~= "faf" and w.kind ~= "if" then
        local de = 1500 + 2.5 * S.gs                   -- reach it ~1.5 km early (turn anticipation sequences it early)
        local c = w.alt + max(0, dAcc - de) * tanG
        if c < best then best = c; bestSlope = (dAcc > de) and -tanG or 0; NAV.hLvl = w.alt end
      end
    end
    -- distance-based descent profile only below the FAF-equivalent: use 3 deg nominal profile
    local fd = A.fafDist + A.aim
    -- level at the FAF height from the IF on: fast and high it could not slow down before the final descent
    local fl = max(fd, A.ifDist + A.aim) + (A.fafLow and A.gs > 4.05 and 8 * S.gs or 0)      -- (a short steep one: eight seconds level before it)
    local prof = elevC + max(0, dtg - fl) * tanG + min(dtg, fd) * A.tan
    local hu, profSlope = 0, (dtg > fl) and -tanG or (dtg > fd) and 0 or -A.tan
    if FR.hmHigh(A, rw, dtg - fd, crz) then prof = 1e9
    elseif dtg > fd then hu = FR.hmStep(A, dtg - fd); if hu > 0 then prof = prof + hu; if hu < A.hiAlt - A.fafAlt then profSlope = -0.052 end end end
    if prof < best then best = prof; bestSlope = profSlope; NAV.hLvl = (dtg > fl) and (elevC + fd * A.tan + hu) or nil end
    if best < ceil then ceil = best; slope = bestSlope end
    NAV.todDist = (crz - elevC - fd * A.tan) / tanG + fl
    NAV.fafAlt = A.fafAlt
  else      -- no runway yet: down to the heights set for the places on the way (they were ignored: it flew over an area at cruise height, planned for the lower one)
    NAV.dtg = 0; NAV.hLvl = nil; local d, x, z = 0, S.x, S.z; local tn = math.tan(rad(CFG.descFpa))
    for k = legIdx, #ROUTE do local w = ROUTE[k]; d = d + sqrt((w.x - x) ^ 2 + (w.z - z) ^ 2); x, z = w.x, w.z
      if w.alt and w.kind == "wp" and not w.soft and (w.altType == "@" or w.altType == "B") then local e = 1500 + 2.5 * S.gs; local c = w.alt + max(0, d - e) * tn
        if c < ceil then ceil = c; slope = d > e and -tn or 0; NAV.hLvl = w.alt end end
      if d > 60000 then break end end
  end
  -- next "A"/"@" constraint ahead acts as a floor only if below ceiling
  local floorH = -1e9
  local w = ROUTE[legIdx]
  if w and w.alt and (w.altType == "A") then floorH = w.alt end
  local h = max(min(crz, ceil), floorH)
  -- an "@" constraint above the profile (e.g. above cruise) is climbed to; lower ones are met by the
  -- descent path computed above (top of descent), not by levelling off early
  if w and w.alt and w.altType == "@" and w.kind == "wp" and w.alt > h then h = w.alt; slope = 0 end
  -- intermediate approach: fly the IF->FAF segment at the FAF altitude (glideslope is intercepted from level flight)
  if w and (w.kind == "if" or w.kind == "faf") and h < w.alt then h = w.alt; slope = 0 end
  -- a very steep approach that is not captured yet: stay up there (it went down on its own, 280 m above the path, and the tail came to 0.2 m; real flight 2026-12-22)
  if w and w.kind == "rwy" and rw and APP(rw).stp then h = APP(rw).fafAlt; slope = 0 end
  -- the terrain line: never below it before the final approach, whatever the cruise altitude, a waypoint or the last descent says
  if tfl and h < tfl then
    -- (the final begins at that height or higher: up to its FAF there is no reason to be lower, on the traffic pattern and the missed approach neither)
    local k = w and w.kind; local fl = k ~= "faf" and k ~= "rwy" and ((k == "ma" or k == "pat" or k == "if") and rw and min(tfl, APP(rw).hiAlt) or tfl)
    if fl and h < fl then h = fl; slope = 0 end
  elseif tfl and slope < 0 and not (w and (w.kind == "faf" or w.kind == "rwy")) then NAV.hLvl = max(NAV.hLvl or tfl, tfl) end      -- level off in time (it went 8 m through it)
  -- still below the MSA: aimed 25 m higher, so that the last metres are not climbed ever more slowly
  if tfl and FR.terr.top and S.y < tfl + (FR.lowCl and 3 or -12) then FR.lowCl = true; FR.clT = max(FR.clT or 0, S.clk + 12)      -- (12 s longer: levelling off at once it sank up to 5 m again)
  elseif S.clk >= (FR.clT or 0) or not (tfl and FR.terr.top) then FR.lowCl = nil end
  if FR.lowCl and h < tfl + 25 and w and w.kind ~= "faf" and w.kind ~= "rwy" then h = max(h, min(tfl + 25, CFG.ceiling - 10)); slope = 0 end
  if FR.keepY and not FR.undL and FR.terr.kind ~= "flat" and M.phase == "AIR" and w and w.kind ~= "faf" and w.kind ~= "rwy" and h < FR.keepY
     and not (w.kind == "if" and (NAV.wpDist or 0) < (FR.keepY - h) * 20 + 1500) then h = min(FR.keepY, CFG.ceiling - 10); slope = 0 end
  local mfl = FR.mapFloor()
  if mfl and h < mfl and M.vert ~= "GS" and not (w and (w.kind == "faf" or w.kind == "rwy")) then
    h = mfl; slope = 0
    if not FR.mapSaid then FR.mapSaid = true; msg("HIGH GROUND ON THE WAY: " .. round(FR.mapH.h or 0)) end
  else FR.mapSaid = nil end
  local afl, aid = FR.aptFloor()
  if rw and w and w.kind ~= "ma" and M.phase == "AIR" then h = max(h, min(rw.elev + 80 + CFG.gearOffset, CFG.ceiling - 10)) end
  if afl and h < afl and not (w and (w.kind == "faf" or w.kind == "rwy" or w.kind == "ma" or w.kind == "if")) then
    h = afl; slope = 0
    if FR.aptSaid ~= aid then FR.aptSaid = aid; msg("STAYING ABOVE " .. tostring(aid)) end
  end
  return h, slope
end

-- fpa command to track an altitude target with a path slope feed-forward
local function fpaToAlt(hT, slope, fpaMinDeg, fpaMaxDeg)
  local V = max(S.V, 15)
  -- fast flight: the plane answers more slowly in height, and pushing over hard runs the elevator to its stop
  local vf = CFG.Vcrz + 10; local kf = (V > vf and hT < S.y and M.vert ~= "GS") and max(vf / V, 0.5) ^ 2 or 1
  kf = 1 - (1 - kf) * clamp((S.y - hT - 6) / 12, 0, 1)      -- small corrections as quick as ever
  local vsCmd = (slope or 0) * S.gs + G.Kh * kf * (hT - S.y)
  -- rounded bottom: the sink rate shrinks with the height left above the level it ends at (0.4 m/s2 to level off)
  local lv = M.vert == "VNAV" and (slope or 0) < 0 and NAV.hLvl
  if lv then vsCmd = max(vsCmd, S.y > lv - 2 and -sqrt(0.8 * max(S.y - lv, 0)) - 0.3 or S.y < lv - 6 and G.Kh * (lv - 6 - S.y) or -1e9) end      -- (and never on down far below it)
  if FR.stpT and M.vert == "VNAV" then      -- hills beside the climb-out: steeply, and levelling off late
    if S.clk > FR.stpT or S.y > hT - 8 or M.phase ~= "AIR" then FR.stpT = nil else return clamp(deg(asin(clamp(min(FR.hmVs(hT - S.y), FR.hmVs(CFG.ceiling - 10 - S.y)) / V, 0, 0.5))), 0, max(CFG.hillFpa or 12, CFG.climbFpa)) end end
  local f = deg(asin(clamp(vsCmd / V, -0.5, 0.5)))
  return clamp(f, fpaMinDeg or -CFG.descFpa - 3, fpaMaxDeg or CFG.climbFpa)
end

-- LNAV guidance -> bank
-- ------------------------------------------------------ holding pattern ---
-- racetrack: inbound course H.crs into the fix, turns to side s (+1 right), legs by time or distance.
-- entries (from the track when crossing the fix): direct, teardrop (30 deg offset), parallel.
local function trkBank(want, bankLim, ff)
  return clamp((ff or 0) + FR.ktrk(bankLim) * wrap180(want - S.trk), -bankLim, bankLim)
end
local function holdParams(H, spec)
  H.crs = spec.crs or H.crs
  if not H.s or H.st == "INB" then H.s = (spec.turn == "L") and -1 or 1 end      -- the other way round only from the fix on: in the middle of a turn it would cut across
  H.legT = spec.legT or 60; H.legD = spec.legD; H.laps = spec.laps; H.alt = spec.alt; H.orb = spec.orb
end
-- nothing comes after this hold: it goes on until a destination is chosen
function FR.arLeft()      -- seconds until the area is flown
  local L = FR.arCur(); if not L then return end; local x, z, d = S.x, S.z, 0
  for i = legIdx, #ROUTE do local r = ROUTE[i]; if r.ar and r.id == L.id or r.kind == "avd" then d = d + sqrt((r.x - x) ^ 2 + (r.z - z) ^ 2); x, z = r.x, r.z else break end end
  return d / max(S.gs or 0, 5)
end
function FR.holdLast() local F = ROUTE[legIdx]; return F and F.kind == "wp" and not PLAN.dest and legIdx == #ROUTE end
function FR.orbOff(F)      -- the circle is not clear: it holds where there is room, and asks
  if F.kind == "hold" then F.orbGo = true; return end      -- (that is such a place)
  M.hold = nil; FR.cmd("hold here force"); local c = ROUTE[legIdx]; if c and c.kind == "hold" then FR.askH = c; msg("NO CLEAR CIRCLE THERE: HOLDING. WHERE TO?"); return end
  F.orbGo = true      -- (too low for that)
end
function FR.orbNav(H, F, gs, bl)      -- round the place: radius, and whether the circle is left now
  local Rt = gs * gs / (11 * math.tan(rad(max(bl - 3, 5)))); local r, K, tn = max(H.orb, 1.08 * Rt), H.ok, F.hold.turn
  if not K or K.orb ~= H.orb or K.turn ~= tn or r > K.r + 100 or K.id ~= FR.hmId then      -- new, changed, wider because it flies faster, or another zone: is it clear, and the way onto it from here?
    local f, bad = FR.orbTop(F, r); local b, sd, hi, no
    for _, v in ipairs(tn and { tn == "L" and -1 or 1 } or K and { K.s } or { 1, -1 }) do local h, n = FR.orbIn(F, r, Rt, S.x, S.z, rad(S.trk), v, clamp(S.roll / max(bl, 5), -1, 1)); local x = h and h + 25 + CFG.gearOffset > CFG.ceiling - 10; if x then n = n + 1000 end; if not b or n < b then b, sd, hi, no = n, v, h, x end end
    bad = (bad or no) and not F.orbGo
    if bad and K and K.id == FR.hmId and (K.orb ~= H.orb or K.turn ~= tn) then      -- changed by the pilot: it stays on the old one
      F.hold.orb, F.hold.turn, H.orb = K.orb, K.turn, K.orb; for _, w in ipairs(PLAN.wps) do if F.id and w.id == F.id and w.hold and w.hold.orb then w.hold.orb, w.hold.turn = K.orb, K.turn; savePlan() end end
      r = max(H.orb, 1.08 * Rt); msg("THAT CIRCLE IS BLOCKED: STAYS ON THE OLD ONE")
    elseif bad then H.no = true
    else K = { orb = H.orb, turn = tn, r = r, id = FR.hmId, s = sd }; H.ok = K; hi = hi and hi + (CFG.terrClear or 40) + CFG.gearOffset; f = max(f or -1e9, hi or -1e9); H.flr = f > -1e9 and min(f, CFG.ceiling - 10) or nil end
  end
  H.s = K and K.s or 1
  H.R = r; local a = deg(atan2(S.x - F.x, -(S.z - F.z))); if H.a then H.ang = (H.ang or 0) + ((a - H.a + 180) % 360 - 180) * H.s; if H.ang >= 360 then H.ang = H.ang - 360; H.lap = H.lap + 1 end end; H.a = a
  local e = sqrt((S.x - F.x) ^ 2 + (S.z - F.z) ^ 2) - r; H.i = abs(e) < 0.25 * r and clamp((H.i or 0) + e / r * clamp(S.dt or 0.05, 0, 0.2) * gs / r * 40, -12, 12) or 0      -- (a turn is never quite as tight as the book says)
  return r, M.holdExit or H.laps and H.lap >= H.laps
end
function FR.enterHold(B, bankLim)
  local H = { id = B.id or B.name, lap = 0, t0 = now() }
  holdParams(H, B.hold)
  local k = CFG.profile and min(FR.sv or 1, 1) or 1; local gs = max(S.gs * (k < 1 and 1.1 or 1), 60 * k)
  H.R = gs * gs / (11 * math.tan(rad(bankLim - 3)))
  local xs = wrap180(S.trk - H.crs) * H.s
  if H.orb then H.st = "ORB"; H.entry = "CIRCLE"
  elseif xs >= -70 and xs <= 110 then H.st = "TURN1"; H.entry = "DIRECT"
  elseif xs > 110 then H.st = "TEAR"; H.entry = "TEARDROP"
  else H.st = "PAR"; H.entry = "PARALLEL" end
  M.hold = H; M.holdExit = false
  msg("HOLD " .. (B.name or "") .. " " .. H.entry)
end
local function holdNav(bankLim)
  local H = M.hold
  local F = ROUTE[legIdx]
  if not F or not F.hold or (F.id or F.name) ~= H.id then M.hold = nil; return nil end
  holdParams(H, F.hold)                       -- pick up edits made on the MCDU
  local c = rad(H.crs); local s = H.s
  local ux, uz = sin(c), -cos(c)             -- inbound direction
  local nx, nz = -uz * s, ux * s             -- toward the holding side
  local px, pz = S.x - F.x, S.z - F.z
  local u, v = px * ux + pz * uz, px * nx + pz * nz
  local gs = max(S.gs, 40 * (CFG.profile and min(FR.sv or 1, 1) or 1))
  local Rr, out = H.R, nil; if H.orb then Rr, out = FR.orbNav(H, F, gs, bankLim); if H.no then FR.orbOff(F); return nil, "exit" end elseif H.st == "ORB" then FR.enterHold(F, bankLim); return holdNav(bankLim) end
  if H.orb and H.st ~= "ORB" then H.st, H.a, H.ang = "ORB", nil, 0 end
  if out and FR.holdLast() then M.holdExit = false; out = nil; if H.laps and not H.said then H.said = true; msg("HOLD DONE: WHERE TO?") end end
  if out then M.hold, M.holdExit = nil, false; FR.hmSl = true; buildRoute(S.x, S.z, (F.pi or #PLAN.wps) + 1); FR.hmSl = nil; msg("HOLD EXIT " .. (F.name or "")); return nil, "exit" end
  local inb = H.crs % 360; local outb = (inb + 180) % 360
  local ffMag = deg(math.atan(gs * gs / (11 * Rr)))
  NAV.wpName = F.name; NAV.wpDist = sqrt(px * px + pz * pz); NAV.crs = inb
  local function orbit(cx, cz, dir)
    local rx, rz = S.x - cx, S.z - cz
    local r = max(sqrt(rx * rx + rz * rz), 1)
    local tan = (dir > 0) and deg(atan2(-rz, -rx)) or deg(atan2(rz, rx))
    local want = tan + dir * (clamp(deg(atan2(r - Rr, H.orb and min(0.6 * Rr, 2200 * (CFG.profile and min(FR.sv or 1, 1) or 1)) or 0.6 * Rr)), -60, 60) + (H.orb and H.i or 0))
    return trkBank(want, bankLim, (r < 2.5 * Rr) and dir * ffMag or 0)
  end
  if H.orb then NAV.xtk = NAV.wpDist - Rr; NAV.crs = round(S.trk) % 360; return orbit(F.x, F.z, s) end
  local function line(lineTrk, xtk)
    NAV.xtk = xtk
    return trkBank(lineTrk - clamp(deg(atan2(xtk, CFG.profile and max(FR.xtkD(500, bankLim), 150) or 500)), -45, 45), bankLim)
  end
  local function centerAhead(dir)             -- turn centre beside the aircraft, on side dir
    local t = rad(S.trk)
    return S.x + dir * Rr * cos(t), S.z + dir * Rr * sin(t)
  end
  local function legDone(t0, d0x, d0z)
    if M.holdExit and u <= -12 * gs then return true end      -- leaving: turn back at once, 12 s are enough to line up again
    if H.legD then return sqrt((S.x - d0x) ^ 2 + (S.z - d0z) ^ 2) >= H.legD end
    return now() - t0 >= H.legT
  end
  local st = H.st
  if st == "TURN1" then
    if abs(wrap180(S.trk - outb)) < 25 and v > 0.8 * Rr then H.st = "OUT"; H.tA = nil; return holdNav(bankLim) end
    return orbit(F.x + nx * Rr, F.z + nz * Rr, s)
  elseif st == "OUT" then
    if not H.tA and u <= 0 then H.tA = now(); H.ax, H.az = S.x, S.z end      -- timing starts abeam the fix
    if H.tA and legDone(H.tA, H.ax, H.az) then H.st = "TURN2"; H.cx, H.cz = centerAhead(s); return holdNav(bankLim) end
    return line(outb, s * (2 * Rr - v))
  elseif st == "TURN2" then
    if abs(wrap180(S.trk - inb)) < 25 then H.st = "INB"; return holdNav(bankLim) end
    return orbit(H.cx, H.cz, s)
  elseif st == "INB" then
    if u >= 0 then
      H.lap = H.lap + 1
      if (M.holdExit or (H.laps and H.lap >= H.laps)) and FR.holdLast() then M.holdExit = false; if H.laps and not H.said then H.said = true; msg("HOLD DONE: WHERE TO?") end
      elseif M.holdExit or (H.laps and H.lap >= H.laps) then
        M.hold = nil; F.holdDone = true; legIdx = legIdx + 1; msg("HOLD EXIT " .. (F.name or ""))
        if legIdx > #ROUTE then M.lat = "HDG"; M.hdgSel = round(S.trk) % 360 end   -- nothing to go back to: keep straight on
        return nil, "exit"
      end
      H.st = "TURN1"; return holdNav(bankLim)
    end
    return line(inb, s * v)
  elseif st == "TEAR" then
    if not H.tA then H.tA = now(); H.ax, H.az = S.x, S.z end
    if legDone(H.tA, H.ax, H.az) then H.st = "TURN2"; H.cx, H.cz = centerAhead(s); return holdNav(bankLim) end
    return trkBank(outb - 30 * s, bankLim)
  elseif st == "PAR" then
    if not H.tA and u <= 0 then H.tA = now(); H.ax, H.az = S.x, S.z end      -- (from the fix on, as above: counted from the start of the turn, 5 km before it, the circle ended round the fix)
    if H.tA and legDone(H.tA, H.ax, H.az) then H.st = "PART"; H.cx, H.cz = centerAhead(-s); return holdNav(bankLim) end
    return trkBank(outb, bankLim)
  elseif st == "PART" then
    local brg = deg(atan2(F.x - S.x, -(F.z - S.z)))
    if abs(wrap180(S.trk - brg)) < 30 then H.st = "DIRF"; return holdNav(bankLim) end
    -- the fix lies inside this turn: its nose will never point at it (it went round and round there until the fuel was gone). Fly in on the line instead
    if abs(wrap180(S.trk - inb)) < 15 and sqrt((F.x - H.cx) ^ 2 + (F.z - H.cz) ^ 2) < 0.95 * max(Rr, sqrt((S.x - H.cx) ^ 2 + (S.z - H.cz) ^ 2)) then H.st = "INB"; return holdNav(bankLim) end
    return orbit(H.cx, H.cz, -s)
  elseif st == "DIRF" then
    if NAV.wpDist < 150 or (u >= 0 and abs(v) < 1500) then H.st = "TURN1"; return holdNav(bankLim) end
    return trkBank(deg(atan2(F.x - S.x, -(F.z - S.z))), bankLim)
  end
  return nil
end

-- A big turn: to which side? The shorter one, unless it sweeps over known peaks or a zone and the other one is lower (after a go-around in a valley a
-- U-turn, 10 km wide in thin air, led into the mountains beside it). -> 1 right, -1 left, nil = no matter. Decided once for a turn
function FR.arcPick(err, b)
  local q = FR.arcS; local t = S.clk; if q and t >= q.t and t - q.t < 3 then q.t = t; return q.s end
  local y = max(S.y, min(NAV.hTgt or S.y, S.y + 100)); local g = max(S.gs, FR.hmV(y)); local tr = rad(S.trk); local lim = y - CFG.gearOffset - 25
  local function top(s) local n = rad(err * s > 0 and abs(err) or 360 - abs(err)); local m = -1e9
    for _, v in ipairs({ S.gs, g }) do local R = v * v / (max(S.grav or 0, 5) * math.tan(rad(max(b or 20, 8)))); local st = max(250 / R, 0.04)
      local cx, cz = S.x + cos(tr) * R * s, S.z + sin(tr) * R * s
      for a = st, n, st do local u = tr + a * s; for _, k in ipairs({ 1, 1.12 }) do m = max(m, FR.hAt(cx - cos(u) * R * s * k, cz - sin(u) * R * s * k) or -1e9) end end end
    return m end
  local s = err > 0 and 1 or -1; if abs(S.roll) > 12 and abs(err) > 135 then s = S.roll > 0 and 1 or -1 end
  local h = top(s); local r; if h > lim then local o = top(-s); if o < lim or o < h - 40 then r = -s; if not (q and q.s) then msg("PEAKS IN THE TURN: TURNING " .. (r > 0 and "RIGHT" or "LEFT")) end else r = s end end
  FR.arcS = { t = t, t0 = t, s = r }; return r
end
-- how much it really turns for its bank (1 = as the book says), learned in every steady turn: the real plane 0.88
function FR.turnLearn()
  local t, q = S.clk, FR.tEq; if not t then return end
  if not q or t < q.t or t - q.t > 2 or S.onGround or S.ra < 25 then FR.tEq = { t = t, trk = S.trk, r = S.roll, s = 0, n = 0 }; return end
  q.s, q.n = q.s + math.tan(rad(S.roll)), q.n + 1; if t - q.t < 1 then return end
  local m = q.s / q.n; if q.n > 4 and abs(m) > 0.17 and abs(S.roll - q.r) < 2.5 and S.gs > 8 then
    local e = rad(wrap180(S.trk - q.trk)) / (t - q.t) * S.gs / (max(S.grav or 0, 5) * m); if e > 0.4 and e < 1.4 then FR.tEff = clamp((FR.tEff or 1) + 0.15 * (e - (FR.tEff or 1)), 0.7, 1.15) end end
  FR.tEq = { t = t, trk = S.trk, r = S.roll, s = 0, n = 0 }
end
function FR.cvSlow() local B = ROUTE[legIdx]; local a = B and B.cv; local r = a and AIRPORTS[PLAN.dest or ""]; if not r then return end
  local d = FR.cvAt(r, a, S.x, S.z); return d > a.cvF + S.V * 2 and d < a.cvD + 3000 * (FR.sv or 1) ^ 2 end      -- in the bend, or just before it
function FR.cvNow(rw) local B = ROUTE[#ROUTE]; return B and B.cv and AIRPORTS[PLAN.dest or ""] == rw and B.cv or APP(rw) end      -- the bend as it was laid out (fuel burnt since makes no difference)
local function lnav(bankLim)
  if #ROUTE < 2 or legIdx > #ROUTE then return nil end
  if M.hold then
    local b, why = holdNav(bankLim)
    if b then return b, NAV.xtk, NAV.crs end
    if why ~= "exit" then M.hold = nil end
    if legIdx > #ROUTE or #ROUTE < 2 then return nil end
  end
  FR.turnLearn()
  local A, B = ROUTE[legIdx - 1], ROUTE[legIdx]
  -- S: the place and track of the plane. On a curved final those of the way unrolled into a straight line, bend: the bank the turn itself needs
  local S, bend, real = S, 0, S
  if B.cv then
    local rw, a = AIRPORTS[PLAN.dest], B.cv
    if rw then
      local d, o, dt, b = FR.fin(rw, a); local vx, vz = rwyDir(a.vr); bend = b
      S = { x = a.vr.x - vx * d - vz * o, z = a.vr.z - vz * d + vx * o, trk = (a.vr.crs + dt) % 360, gs = real.gs, V = real.V, press = real.press }; setmetatable(S, { __index = real })
      if A.vx then A = { x = A.vx, z = A.vz, kind = A.kind } end
      local q = B; B = setmetatable({ x = q.vx, z = q.vz }, { __index = q, __newindex = function(_, k, v) q[k] = v end })
    end
  end
  -- joining the final from anywhere but the IF (after a circle, autopilot back on, a direct-to): do not aim straight
  -- at the FAF, intercept the extended runway centreline so the plane is lined up when the approach starts.
  -- If there is no room left for that, go back out to the IF instead.
  -- Passing the IF far off to the side or after a turn back: can it still line up before the FAF? Measured over 140 random
  -- trips: room / need was 0.48-0.62 when the approach failed, 0.97 and more when it went well. Better to go round now.
  if B.kind == "faf" and A.kind == "if" and not B.ifOk then
    B.ifOk = true
    local rw = PLAN.dest and AIRPORTS[PLAN.dest]
    if FR.ifD ~= PLAN.dest then FR.ifN = 0; FR.ifD = PLAN.dest end
    if rw and (FR.ifN or 0) < 2 and FR.short ~= rw then
      local dx, dz = rwyDir(B.cv and B.cv.vr or rw)
      local alongF = (B.x - S.x) * dx + (B.z - S.z) * dz - (B.cv and max(0, B.cv.cvD - B.cv.fafDist) or 0)
      local offS = (S.x - B.x) * (-dz) + (S.z - B.z) * dx
      local turn = abs(wrap180((B.cv and B.cv.vr or rw).crs - deg(atan2(offS, FR.dkL())) - S.trk))
      local need = 2500 * FR.dk + S.gs * S.gs / (11 * math.tan(rad(bankLim))) * rad(turn) + FR.dkL() * math.log(max(abs(offS), 60) / 40)
      if alongF < 0.8 * need and not ((not FR.set.ifG or (FR.missN or 0) <= (FR.miss0 or 0)) and APP(rw).ifN) then      -- (he wants the short one)
        FR.ifN = (FR.ifN or 0) + 1
        -- the IF itself is too near to turn round for it (it counted as passed at once, twice, and the plane joined 500 m beside the final: real flight
        -- 2026-12-22): it moves out along the final by what is missing
        if (A.x - S.x) ^ 2 + (A.z - S.z) ^ 2 < (S.gs * S.gs / (11 * math.tan(rad(bankLim))) + 2000 * (FR.sv or 1) ^ 2) ^ 2 then
          FR.ifX = { id = PLAN.dest, d = (FR.ifX and FR.ifX.id == PLAN.dest and FR.ifX.d or 0) + clamp(need - alongF, 1500 * FR.dk, 9000) }
        end
        buildRoute(real.x, real.z, #PLAN.wps + 1); msg("NO ROOM - JOINING VIA IF")
        M.desCap = min(M.desCap or 1e9, APP(rw).hiAlt)      -- down to the approach height now: in thick air it can fly slowly and turn tightly
        return lnav(bankLim)
      end
    end
  end
  if B.kind == "faf" and A.kind ~= "if" then
    local rw = PLAN.dest and AIRPORTS[PLAN.dest]
    if rw then
      local dx, dz = rwyDir(B.cv and B.cv.vr or rw)
      if abs((A.x - B.x) * (-dz) + (A.z - B.z) * dx) > 30 then
        local alongF = (B.x - S.x) * dx + (B.z - S.z) * dz - (B.cv and max(0, B.cv.cvD - B.cv.fafDist) or 0)            -- metres still to fly to the FAF along the final
        local offS = (S.x - B.x) * (-dz) + (S.z - B.z) * dx           -- metres beside the centreline (+ right)
        -- room needed: turn onto the intercept track, close the gap, and be steady 1.2 km before the FAF
        local Rj = S.gs * S.gs / (11 * math.tan(rad(bankLim)))
        local turn = abs(wrap180((B.cv and B.cv.vr or rw).crs - deg(atan2(offS, FR.dkL())) - S.trk))
        local need = 2500 * FR.dk + Rj * rad(turn) + FR.dkL() * math.log(max(abs(offS), 60) / 40)
        if not B.joinOk and alongF < need then
          buildRoute(real.x, real.z, #PLAN.wps + 1); msg("NO ROOM - JOINING VIA IF")
          return lnav(bankLim)
        end
        B.joinOk = true
        A = { x = B.x - dx * 20000, z = B.z - dz * 20000, kind = "virt" }
      end
    end
  end
  if FR.hmDir then      -- (until it points there)
    if S.clk > FR.hmDir or B.kind ~= "avd" and A.kind ~= "ppos" and A.kind ~= "avd" or M.lat ~= "LNAV" then FR.hmDir = nil
    elseif (B.x - S.x) ^ 2 + (B.z - S.z) ^ 2 > 300 ^ 2 then
      local w = abs(wrap180(deg(atan2(B.x - S.x, -(B.z - S.z))) - S.trk)); if S.ra > 20 then A = { x = S.x, z = S.z, kind = A.kind, name = A.name }; ROUTE[legIdx - 1] = A end
      if w < 4 and not (B.name or ""):find("^OUT") then FR.hmDir = nil end end
  end
  local lx, lz = B.x - A.x, B.z - A.z
  local L = max(sqrt(lx * lx + lz * lz), 1)
  local ux, uz = lx / L, lz / L
  local px, pz = S.x - A.x, S.z - A.z
  local at = FR.arRec(B); if at then FR.arAt = at; at.k = B.ar - (at.nd or 0); at.fly = B.arE
    if B.ar == B.arN and B.arE and L - (px * ux + pz * uz) < at.R + 2 * S.gs then      -- the last lane is behind it
      at.done = true; msg("AREA FLOWN" .. ((PLAN.dest or (B.pi or 0) < #PLAN.wps) and "" or ": WHERE TO?")); FR.hmSl = true; buildRoute(real.x, real.z, B.pi); FR.hmSl = nil; return lnav(bankLim) end
    if not B.arE and S.clk - (FR.arRl or -99) > 20 then FR.arRl = S.clk; local _, R = FR.patV(PLAN.wps[B.pi] or B);      -- (the place itself: the point still has the old speed)
      if R / at.R > (A.arE and 1.15 or 1.3) or A.arE and R / at.R < 0.85 then FR.hmSl = true; buildRoute(real.x, real.z, B.pi); FR.hmSl = nil; return lnav(bankLim) end end end      -- (it turns wider or tighter than when the lanes were laid out)
  local along = px * ux + pz * uz
  local xtk = px * (-uz) + pz * ux       -- + right of track
  local crs = deg(atan2(ux, -uz)) % 360
  NAV.xtk, NAV.crs, NAV.wpName = xtk, crs, B.name
  NAV.wpDist = sqrt((B.x - S.x) ^ 2 + (B.z - S.z) ^ 2)
  -- turn anticipation onto next leg
  local C = ROUTE[legIdx + 1]
  local togo = L - along
  do local O = B.hold and B or B.ent and C; if O and O.hold and O.hold.orb and not O.orbGo then local t = S.gs * S.gs / (11 * math.tan(rad(bankLim))); local r = max(O.hold.orb, 1.08 * t)      -- (a blocked circle: it turns off well before it)
    if (O.x - S.x) ^ 2 + (O.z - S.z) ^ 2 < (r + 4.5 * t) ^ 2 and select(2, FR.orbTop(O, FR.orbR(O))) then FR.orbOff(O); if not O.orbGo then return lnav(bankLim) end end end end
  if B.hold and not B.holdDone then
    -- hold fix: fly over it (no turn anticipation), then enter the hold
    if B.hold.orb then local r = FR.orbR(B); if NAV.wpDist < r + 1.3 * S.gs * S.gs / (11 * math.tan(rad(bankLim))) then
      if select(2, FR.orbTop(B, r)) and not B.orbGo then FR.orbOff(B); return lnav(bankLim) end
      FR.enterHold(B, bankLim); return lnav(bankLim) end
    elseif togo < 30 then FR.enterHold(B, bankLim); return lnav(bankLim) end
  elseif C and B.kind ~= "rwy" then
    local ncrs = deg(atan2(C.x - B.x, -(C.z - B.z))) % 360
    local dpsi = abs(wrap180(ncrs - crs))
    local Rturn = S.gs * S.gs / (11 * math.tan(rad(bankLim)))
    -- the turn starts early enough to end on the next leg; never more than 45 % of either leg before the point
    local lead = clamp(Rturn * math.tan(rad(min(dpsi, 150) / 2)), 5, max(2000, min(9000, (FR.short and 0.6 or 0.45) * min(L, sqrt((C.x - B.x) ^ 2 + (C.z - B.z) ^ 2)))))
    if CFG.profile and C.kind ~= "ma" then lead = max(lead, min(lead + S.gs * FR.rollT(bankLim) * (FR.dk < 1 and min(dpsi / 20, 1) or 1), 0.6 * L)) end      -- (a big one needs 5 s to bank: it came 2800 m past the line)
    if B.kind == "if" and FR.ifC and FR.ifC.id == PLAN.dest and FR.ifC.T > 0 then lead = clamp(Rturn * math.tan(rad(min(dpsi, 150) / 2)) + S.gs * FR.rollT(bankLim), lead, max(lead, FR.ifC.T * 1.15)) end      -- (FR.ifTurn made the room for it)
    if B.name == "OUT1" then lead = 5 elseif at then lead = min(lead, at.R + S.gs * max(2, FR.rollT(bankLim))) end      -- (a lane is flown to its end)
    if togo < lead then
      if B.alt and (B.altType == "@" or B.altType == "B") and B.alt < (PLAN.crz or CFG.crzAlt) and B.kind == "wp" then M.desCap = B.alt end
      legIdx = legIdx + 1; msg("SEQ " .. (B.name or "")); return lnav(bankLim)
    end
  elseif togo < 0 and B.kind ~= "rwy" then
    legIdx = legIdx + 1; return lnav(bankLim)
  end
  local Rt = S.gs * S.gs / (11 * math.tan(rad(bankLim)))
  FR.xNow = abs(xtk)
  FR.inB = CFG.profile and bend ~= 0; local intercept = clamp(deg(atan2(xtk, FR.xtkD((M.lat == "LOC" or FR.inB) and 400 or (A.kind == "virt" and 800) or B.ar and 900 * max(1, S.V / 100) ^ 3 or max(600, Rt), bankLim))), -45, 45)
  if CFG.profile and abs(xtk) > 400 and M.lat ~= "LOC" then
    -- far off the line: head for it at 30 degrees or more, as long as there is room left to turn onto it
    local pss = clamp(CFG.ailEff * max(S.V, 8) * max(S.press or 1, 0.3) / max(CFG.pDamp, 0.02), 0.2, G.pmax)
    local tt = 2 * (bankLim / pss + 1) + 0.52 * S.V / (11 * math.tan(rad(0.7 * bankLim)))
    if abs(xtk) > 0.45 * S.V * tt and abs(intercept) < 30 then intercept = (xtk > 0) and 30 or -30 end
  end
  if CFG.profile and abs(xtk) > 60 and M.lat ~= "LOC" then
    -- Nearer than that: as steeply as it can still turn onto the line in time. The gentle curve alone left a big, slow aircraft 200 m beside the
    -- runway after 10 km: "not established" on every try, until the fuel was gone.
    -- (a final shortened by the pilot: firmer, with half as much to spare. Gently, two quick jets were still 100 m beside it after 4 km. Not one that rolls slowly: it swung across the line, 14 m beside it at touchdown)
    local sh = FR.ifC and FR.ifC.id == PLAN.dest and FR.ifC.T > 0 and FR.ifC.q < 4 and (B.kind == "faf" or B.kind == "rwy") and bend == 0
    local a, b = (sh and 0.6 or 0.7) * Rt, S.gs / FR.turnW(bankLim); local y = (sh and 0.8 or 0.6) * (abs(xtk) - (sh and 30 or 60))
    local q = min(deg((sqrt(b * b + 4 * a * y) - b) / (2 * a)), sh and 45 or 30); if q > abs(intercept) then intercept = (xtk > 0) and q or -q end
  end
  local want = crs - intercept
  local err = wrap180(want - S.trk); if CFG.profile and abs(err) > 135 and err * S.roll < 0 and abs(S.roll) > 8 and bend == 0 and M.lat == "LNAV" and M.phase == "AIR" then err = err - (err > 0 and 360 or -360) end
  if FR.hmId and not FR.hmOff and abs(err) > 100 and bend == 0 and M.lat == "LNAV" and M.phase == "AIR" and real.ra > 25 then local s = FR.arcPick(err, bankLim); if s and s * err < 0 then err = err + 360 * s end end
  FR.bendB = bend ~= 0 and abs(bend) or nil
  -- (only when it really sits beside the line: collected while it was still turning in, it pushed a slow roller 17 m to the side for the whole final)
  if CFG.profile and M.lat == "LOC" and bend == 0 and abs(xtk) < 80 and abs(err) < 3 and abs(S.gs * sin(rad(wrap180(S.trk - crs)))) < 0.5 and not real.onGround then
    FR.locI = clamp((FR.locI or 0) + 0.35 * FR.turnW(bankLim) * FR.ktrk(bankLim) * err * clamp(real.dt or 0.05, 0, 0.2), -4, 4)
  elseif M.lat ~= "LOC" or bend ~= 0 then FR.locI = 0 end
  local bk = clamp(FR.ktrk(bankLim) * err + bend + (CFG.profile and FR.locI or 0), -max(bankLim, abs(bend) + 5), max(bankLim, abs(bend) + 5)); FR.xNow = nil
  return bk, xtk, crs
end

-- ------------------------------------------------------------ keyboard ---
local KEY = {}
local function readKeys()
  if not TW then return end
  local ok, k = pcall(TW.getPressedKeyCodes)
  if ok and type(k) == "table" and next(k) ~= nil then FR.keyT = now() end
  rawKeys = (ok and type(k) == "table") and k or {}
end
local function keysNow()
  local p = {}
  for _, c in ipairs(rawKeys) do p[c] = true end
  return p
end; FR.keysNow = keysNow      -- (the control loop is at the limit of 60 outside variables)

-- ------------------------------------------------------------- logging ---
local LOG = {}
-- What is written: every line near the ground, few in steady flight, so that a whole flight fits. CFG.logAll = true writes every line (tests)
FR.lw = {}
function FR.logWant()
  local P, t, LW = M.phase, S.t, FR.lw
  local ground = P == "TAKEOFF" or P == "FLARE" or P == "ROLLOUT" or P ~= "PARKED" and (S.ra or 99) < 25
  local gap = ground and 0 or P == "PARKED" and 10 or P == "APPROACH" and 0.4 or 2
  local a = math.abs
  if CFG.logAll or not LW.t or t < LW.t or t - LW.t >= gap - 0.02 or P ~= LW.P or M.lat ~= LW.lat or M.vert ~= LW.vert or M.vph ~= LW.vph
    or P ~= "PARKED" and (a(S.roll - LW.roll) > 3 or a(S.pitch - LW.pitch) > 1.5 or a(S.V - LW.V) > 2 or a(S.y - LW.y) > 6) then
    LW.t, LW.P, LW.lat, LW.vert, LW.vph, LW.roll, LW.pitch, LW.V, LW.y = t, P, M.lat, M.vert, M.vph, S.roll, S.pitch, S.V, S.y
    return true
  end
end
function FR.logWrite()
  FR.lw.w = S.t; if #LOG == 0 then return end
  -- (a full disk must never reach the control loop: it started again every tenth of a second)
  local t = table.concat(LOG, "\n") .. "\n"; LOG = {}
  if not pcall(function()
    -- two files take turns, so there is always the last flight and not only the last minutes
    -- (together never more than four fifths of the space the programs leave)
    local a, b = fs.exists("/log.csv") and fs.getSize("/log.csv") or 0, fs.exists("/log.old") and fs.getSize("/log.old") or 0
    local room = (fs.getFreeSpace and tonumber(fs.getFreeSpace("/")) or 1e6) + a + b
    FR.lw.low = room < 25000
    if room < 25000 then if b > 0 then fs.delete("/log.old") end; if a > 0 then fs.delete("/log.csv") end; return end      -- (that little is kept for the settings)
    if a > 0 and a + #t > min(CFG.logMax or 200000, 0.4 * room) then if fs.exists("/log.old") then fs.delete("/log.old") end; fs.move("/log.csv", "/log.old") end
    local f = fs.open("/log.csv", "a"); f.write(t); f.close()
  end) then if fs.exists("/log.old") then pcall(fs.delete, "/log.old") else pcall(fs.delete, "/log.csv") end end
end
function FR.lrTick()
  if FR.dmpS and M.phase == "PARKED" then FR.dmpS = nil; saveT("/fms_learn.txt", LEARN) end
  if FR.lrW and not FR.lrS and (M.phase == "PARKED" or M.phase == "AIR" and S.clk - (FR.lrT or S.clk) > 15) then FR.lrS = true
    msg(({ landing = "LONGER LANDING THAN LEARNED", takeoff = "LONGER TAKEOFF THAN LEARNED" })[FR.lrW] or "THE WINGS LIFT DIFFERENTLY NOW") end
  if M.phase == "PARKED" then FR.lrL, FR.npB = nil, nil; if FR.lrW == "lift" and FR.lrS then FR.lrW = nil end end
  if M.phase ~= "AIR" then FR.lrT = nil else FR.lrT = FR.lrT or S.clk end
end
-- /log.csv is written only when the pilot switches the recording of the flights on (MORE > LOGBOOK, or /flightlog on): it would fill the disk. The logbook with the landings is always kept
function FR.logSize() local n = 0; for _, p in ipairs({ "/log.csv", "/log.old" }) do pcall(function() if fs.exists(p) then n = n + fs.getSize(p) end end) end; return n end
function FR.setLog(on)
  FR.set.log = on or nil; LOG = {}; FR.lw.t, FR.lw.low = nil, nil; saveT("/apset.txt", FR.set)
  return on and "FLIGHTS ARE RECORDED" or "FLIGHTS ARE NOT RECORDED"
end
function FR.logClear()
  LOG = {}; for _, p in ipairs({ "/log.csv", "/log.old" }) do pcall(function() if fs.exists(p) then fs.delete(p) end end) end
  return FR.logSize() == 0 and "RECORDED FLIGHTS DELETED" or "COULD NOT DELETE THEM"
end
function FR.logLine()
  if not FR.set.log then return end
  if FR.logWant() then
    LOG[#LOG + 1] = string.format("%.2f,%s,%s,%s,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.2f,%.2f,%.2f,%.1f,%.1f,%.2f,%.2f,%.2f,%.2f,%.1f,%.1f,%.1f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%.1f,%.3f,%.3f,%.2f,%.1f,%.2f,%.2f,%s,%.2f,%.2f,%.2f,%.2f",
      S.t, M.phase, M.lat, M.vert, S.x, S.y, S.z, S.V, S.hdg, S.trk, S.pitch, S.roll, S.fpa, S.vs, S.ra,
      surfCmd.pitch, surfCmd.roll, surfCmd.yaw, thrCmd, T.bank or 0, T.fpa or 0, NAV.xtk or 0, S.q,
      S.p, S.r, surfLvl.pitch, surfLvl.roll, surfLvl.yaw, round(M.spdSel or 0), NAV.hTgt or -1, S.dt, S.press,
      T.alpha or 0, CFG.liftN, I.gam.i, I.q.i, M.vph or "-", S.dnose or -1, S.dtail or -1, S.dwl or -1, S.dwr or -1)
  end
  if #LOG >= 40 or S.t - (FR.lw.w or 0) >= 5 then FR.logWrite() end      -- (after a crash the last seconds are the interesting ones)
end

-- ------------------------------------------------------ control laws ----
local PROT = {}     -- when each strike protection last held the controls back (for the screen and the log)
FR.nf = 2
local function pitchLaw(pitchT, alphaCmd)
  if FR.tune then pitchT = pitchT + (FR.tune.e or 0) end
  local mp = FR.mlOn() and FR.mlP; local pmax = mp and mp[2] or FR.syOn and 50 or FR.mtn and max(CFG.maxPitch, 32) or CFG.maxPitch
  if S.optOk and S.ra < 10 and not FR.em and not (FR.tw and S.onGround) then
    -- room left under the tail end (keeping 1.2 m), turned into how much further the nose may come up; the nose is
    -- still swinging when the limit is reached, so count where it will be in 0.7 s (the real plane swung to 0.6 m with 0.3 s)
    local arm = CFG.geom.tail + CFG.tailSensBack
    local room = S.dtail - CFG.tailSensBack * sin(rad(max(S.pitch, 0)))
      - (M.soft and (M.phase == "TAKEOFF" or M.liftT and S.ra < 4) and 1.05 or M.noseUp and S.onGround and 0.6 or CFG.tailMargin or 1.2)      -- stuck on its wheels at the lift-off speed: a little more nose frees it
    pmax = min(pmax, S.pitch + deg(room / arm)) - clamp(S.q * 0.7, 0, 5)
    if pitchT > pmax then PROT.tail = now() end
  end
  local pmin = FR.em and -35 or FR.syOn and -60 or mp and mp[1] or CFG.minPitch
  if S.optOk and not S.onGround and S.dnose < CFG.distPark.nose + 1.5 then
    pmin = max(pmin, 1.0)                    -- nose wheel within 1.5 m of the ground in the air: never nose-down
    if pitchT < pmin then PROT.nose = now() end
  end
  -- higher up: never lower than this elevator can raise it again before the wheels touch. A gust that lifts the plane in the
  -- flare is met with less thrust, not with the nose: small slow planes pushed it to -8 and came down on the nose wheel
  if CFG.profile and S.optOk and not S.onGround and (M.phase == "FLARE" or M.phase == "APPROACH" and S.ra < 30) and not FR.syOn and not FR.em then
    local tg = (max(S.ra, 0) - 0.5) / max(-S.vs, 0.9 + 0.15 * max(S.ra, 0))
    local acc = 0.7 * CFG.elEff * max(S.V, 10) * max(S.press, 0.3)      -- degrees a second, each second: half the time to start the nose, half to stop it
    -- (in gusts not close to the ground: told -1 at 4 m it swung through to -2.3 and hit nose wheel first)
    -- (one that floats far past its aim point or hangs above the glideslope, with more lift than its model says, flies with the nose lower than that: then it may)
    pmin = max(pmin, max(max(1.0, S.alphaFor and min(S.alphaFor(0) - (M.phase == "FLARE" and FR.flC and max(0.8, 66 / max(S.V, 10)) or 0.8) * max(1, 0.75 / CFG.liftB), 6) or 1.0) - (M.phase == "FLARE" and clamp(((FR.flPast or 0) - 12 * S.V) / (0.8 * S.V), 0, 7) or M.phase ~= "FLARE" and clamp(((NAV.gsDev or 0) - 2) * 1.5, 0, 12) or 0), M.phase == "FLARE" and (FR.flC and -1.0 or clamp(1.5 - 0.5 * S.ra, -1.0, 1.0)) or -12) - min(FR.nf * max(tg - (M.phase == "FLARE" and 3 - FR.flS.n * (M.flF or 0) or 1), 0), acc * tg * tg / 4))
  end
  local pt = clamp(pitchT, pmin, max(pmax, pmin))
  -- a nose held down by the tail protection: the elevator set in advance for the climb has to come down with it
  -- (go-around at 2 m: it pushed the nose past the limit, tail 0.28 m above the ground)
  if alphaCmd and S.ra < 10 and pt < pitchT then alphaCmd = max(alphaCmd - (pitchT - pt), min(alphaCmd, S.alpha)) end
  -- the same the other way: a nose held up by the floor above needs the elevator of that angle, not of the steeper one it was asked for (it pushed down by
  -- half its travel while the nose had to come up from -10 to 1 in the last 8 m, and the nose wheel hit first)
  if CFG.profile and alphaCmd and S.ra < 30 and pt > pitchT then alphaCmd = min(alphaCmd + (pt - pitchT), max(alphaCmd, 5)) end
  pitchT = pt
  if FR.emO() and FR.em then setSurface("pitch", FR.emEl(pitchT)); return end
  local qm = FR.em and FR.emP.q or FR.syOn and not FR.syLv and 18 or (FR.mtn or S.fpa < -11 and M.phase == "AIR") and 14 or G.qmax
  -- (another aircraft: only as fast as its elevator can stop the nose again, as with the ailerons. Without it a weak one went from stop to stop)
  if CFG.profile or FR.mlOn() and not FR.mtn then qm = min(qm, sqrt(2 * max(0.05, (CFG.profile and 0.3 or 0.15) * CFG.elEff * max(S.V, 20) * S.press) * abs(pitchT - S.pitch))) end
  -- (the same in the hard bends of a very steep approach: at 14 degrees a second the nose swung past, up and down four times; real flight 2026-12-22)
  if FR.syOn and not FR.syLv then qm = min(qm, sqrt(2 * FR.syT.br * 0.1 * max(S.V, 20) * S.press * abs(pitchT - S.pitch))) end
  local qCmd = clamp((FR.mlOn() and not CFG.profile and not FR.mtn and 0.65 or 1) * G.Kth * (pitchT - S.pitch), -qm, qm)
  -- turn compensation
  qCmd = qCmd + clamp(11 / max(S.V, 10) * math.tan(rad(S.roll)) * sin(rad(abs(S.roll))) * 57.3, 0, 4)
  local e = qCmd - S.q
  local sched = clamp(CFG.Vref / max(S.V, 20), 0.5, 2.2)       -- surface force is linear in V
  if M.phase == "FLARE" or M.phase == "APPROACH" then sched = sched * FR.vk() elseif CFG.profile and M.phase == "AIR" then sched = sched * clamp(1 / max(S.press, 0.3), 1, 2.5) end      -- and in the air pressure: at a runway at Y 150 the nose swung up and down through the flare (3 m/s at the touchdown)
  local late = FR.slow()
  if late then
    qCmd = clamp(qCmd, -FR.lateK / late * abs(pitchT - S.pitch) - 1, FR.lateK / late * abs(pitchT - S.pitch) + 1); e = qCmd - S.q
    sched = min(sched, FR.lateG / (CFG.elEff * max(S.V, 20) * max(S.press, 0.3) * late) / G.Kq)
  end
  -- trim feed-forward from the fitted pitch model (qdot = eE*el*V*p - eM*alpha*V*p + eC), on the *commanded* alpha
  local ff = 0
  if alphaCmd and S.V > 30 * FR.sv then
    local vp = max(S.V, 30 * FR.sv) * max(S.press, 0.3)
    if CFG.elCv then ff = clamp((CFG.elMa * alphaCmd - CFG.elCv) / CFG.elEff, -0.85, 0.85)      -- measured by the aircraft itself
    -- another aircraft before it has measured itself: the same share of its elevator as the first plane needs (elC there belongs to 88 m/s). Taken as it
    -- was, a plane of 20 m/s had the elevator 70 % down all through its first flight and 47 % at most to pull the nose up with
    elseif CFG.profile then ff = clamp((CFG.elMa * alphaCmd - CFG.elC / 88) / CFG.elEff, -0.7, 0.7)
    else ff = clamp((CFG.elMa * alphaCmd * vp - CFG.elC) / (CFG.elEff * vp), -0.7, 0.7) end
  end
  -- landing ahead on one engine: hard and exact. With the usual gain the nose follows a big change late and swings 8 degrees too far
  local kq = FR.em and FR.em.th and FR.emP.kq or FR.syOn and not FR.syLv and FR.syT.kq or G.Kq
  if FR.mlOn() and not CFG.profile then kq = 1.5 * kq end
  local u = ff + kq * e * sched + I.q.i
  if abs(u) < 1 or u * e < 0 then I.q.i = clamp(I.q.i + e * S.dt * G.Kqi * sched, -0.6, ((FR.prop or M.hard or M.soft) and M.phase == "TAKEOFF" and S.onGround) and 0.95 or M.soft and max(0.6, I.q.i - 0.3 * S.dt) or 0.6) end
  local el = ff + kq * e * sched + I.q.i
  -- the last metre and the first second on the wheels: the elevator never pushes the nose down. It stays where it was when the computer stops
  -- (restart: 1.6 s), and a nose left on its way down hit the runway at 80 m/s; left at zero or above, the plane sits down by itself
  -- (but after 2 s so low without touching it may: in the thin air of a high runway it stayed a metre up for 900 m, went round, and hit the ground
  -- doing it. Not earlier: a computer that stopped just then left the nose going down, 5 crashes in 250)
  if M.phase ~= "FLARE" or S.ra > 3 then FR.lowT = nil elseif S.ra < 1.4 then FR.lowT = FR.lowT or S.clk end
  if not CFG.profile and S.pitch < 4 and S.q < 2 and (M.phase == "FLARE" and (S.ra < 1.4 or PLAN.dest == "FIELD" and S.pitch < 1.5) or M.phase == "ROLLOUT" and M.td and now() - (M.tdT or 0) < 1) then el = max(el, FR.lowT and S.clk - FR.lowT > 2 and -clamp((S.vs + 0.3) * 0.5, 0, 0.3) or 0) end
  setSurface("pitch", el)
end
local function rollLaw(bankT)
  if FR.tune then bankT = bankT + (FR.tune.b or 0) end
  if FR.capOn then local m = FR.bankOut(); bankT = clamp(bankT, -m, m) end
  -- the elevator is at its stop and the nose still too low: in a bank of 20 degrees at 50 m/s the turn alone takes 1.6 degrees a second of it. Wings level first
  if CFG.profile and M.phase == "AIR" and FR.elS and FR.elS.u > 0.8 and FR.elS.n > 1 and S.vs < -1 then bankT = clamp(bankT, -4, 4) end
  -- a wing tip within sensor range: only bank as far as leaves 1.5 m under that tip (0.68 m per degree at the tip)
  local perDeg = CFG.halfSpan * sin(rad(1))
  local b0 = bankT
  -- each tip is checked alone against the height and bank the plane knows (within 1.5 m): in a bank the high tip
  -- and the nose are soon out of the sensors' 15 m, and the low tip is the one that matters
  local sr, tm = CFG.halfSpan * sin(rad(S.roll)), CFG.tipMargin or 1.5
  if S.dwr < 16 then bankT = min(bankT, S.roll + (S.dwr - tm) / perDeg) end
  if S.dwl < 16 then bankT = max(bankT, S.roll - (S.dwl - tm) / perDeg) end
  if bankT ~= b0 then PROT.wing = now() end
  local e = bankT - S.roll
  -- the ailerons are weak (full deflection ~4.5 deg/s): only roll as fast as we can still stop
  local acc = max(0.4, 0.5 * CFG.ailEff * max(S.V, 20) * S.press)
  local pCmd = (e >= 0 and 1 or -1) * min(G.pmax, G.Kphi * abs(e), sqrt(2 * acc * abs(e)))
  local late = FR.slow()
  if late then pCmd = clamp(pCmd, -FR.lateK / late * abs(e), FR.lateK / late * abs(e)) end
  e = pCmd - S.p
  local sched = clamp(CFG.Vref / max(S.V, 20), 0.5, 2.2)
  if late then sched = min(sched, FR.lateG / (CFG.ailEff * max(S.V, 20) * max(S.press, 0.3) * late) / G.Kp) end
  -- feed-forward from the fitted roll model: pdot = ailEff*V*p*u - pDamp*p
  local ff = pCmd * CFG.pDamp / (CFG.ailEff * max(S.V, 20) * max(S.press, 0.3))
  local u = ff + G.Kp * e * sched + I.p.i
  if abs(u) < 1 or u * e < 0 then I.p.i = clamp(I.p.i + e * S.dt * G.Kpi * sched * (CFG.profile and clamp(1.5 - abs(bankT - S.roll) / 3, 0, 1) or 1), CFG.profile and -0.15 or -0.3, CFG.profile and 0.15 or 0.3) end
  FR.rollU = ff + G.Kp * e * sched + I.p.i
  setSurface("roll", FR.rollU)
end
-- One engine out: the others push off-centre. Real flight 18 (2026-12-22): the speed hold tripled the thrust of the remaining
-- engine, that is three times what the full rudder can hold, and the plane spun round and dived to the ground. So the thrust
-- follows the rudder: down at once when the rudder or the slip nears its limit, up only slowly while there is rudder left.
FR.yawI = 0; FR.rgM, FR.rgB, FR.rgI = 5, 1, 0
-- The slip takes ailerons (1.3 degrees of bank for each degree of it are left out), and a bank takes thrust.
function FR.bankOut() return clamp(24 - 20 * abs(S.beta) / (FR.bA or 15), 8, ((FR.av or 1) > 1.12 * (FR.nd or 0)) and 20 or 15) end
-- Speed with an engine out: the steep part of the turn radius is the speed, and with the banks that are left a fast plane
-- misses the final. Not slower than the rudder needs to hold a quarter more thrust than level flight takes.
function FR.vOut()
  local v = (CFG.Vapp + 15) * FR.vk()
  if FR.capQ then v = max(v, 1.25 * (FR.nd or 0.5) / FR.capQ * 80 * FR.sv / max(S.press, 0.3)) end
  if FR.yf and FR.yf.VH then v = max(v, FR.yf.VH) end      -- (it was seen to stay up at this speed, not at a lower one)
  return v
end
function FR.asym()      -- 0 = the running engines push through the middle, 0.5 = one of two
  local n, live, all, lo, hi = #ENG, {}, {}, {}, {}
  local P = CFG.engines
  if FR.prop and FR.prSaw then return FR.propAsym() end
  if FR.prop then return FR.prYaw and FR.deadN > 0 and FR.deadN < n and FR.deadN / n or 0 end      -- (the profile names the place of the control, which need not be that of the propeller)
  if not P or n < 2 or FR.deadN >= n then return 0 end
  local best = 0
  for _, k in ipairs({ 1, 3 }) do
    local a, l, nl, mn, mx = 0, 0, 0, 1e9, -1e9
    for i = 1, n do local v = P[i] and P[i][k] or 0; a = a + v / n; mn = min(mn, v); mx = max(mx, v); if not FR.dead[i] then l = l + v; nl = nl + 1 end end
    if mx - mn > 1.5 then best = max(best, nl / n * abs(l / nl - a) / ((mx - mn) / 2)) end
  end
  return best
end
-- More than one engine left: the ones on the heavy side give way first and the others take over their share, so that the most
-- thrust comes with the least yaw. FR.arm = lever arm of each running engine, + = heavy side, 1 = the outermost.
FR.mixA = {}
function FR.armSet()
  FR.arm = nil; local n, P, bm = #ENG, CFG.engines, 0
  if FR.prop then P = FR.propPos() end
  if not P or n < 3 or FR.deadN < 1 or n - FR.deadN < 2 then return end
  for _, k in ipairs({ 1, 3 }) do
    local a, mn, mx, l, nl = 0, 1e9, -1e9, 0, 0
    for i = 1, n do local v = P[i] and P[i][k] or 0; a = a + v / n; mn = min(mn, v); mx = max(mx, v); if not FR.dead[i] then l = l + v; nl = nl + 1 end end
    local w = (mx - mn) / 2
    if w > 0.75 and abs(l / nl - a) / w > bm then
      bm = abs(l / nl - a) / w; local sg = (l / nl > a) and 1 or -1; FR.arm, FR.mixA = {}, {}
      for i = 1, n do if not FR.dead[i] then FR.arm[#FR.arm + 1] = { i = i, a = ((P[i] and P[i][k] or 0) - a) * sg / w } end end
    end
  end
  if FR.arm then table.sort(FR.arm, function(x, y) return x.a < y.a end) end
end
function FR.mix(t)      -- setting of each running engine for the mean setting t, and the yaw it leaves (1 = all of them at full power)
  local A = FR.arm; if not A then return nil, t end
  local l, M, full = {}, 0, 0
  for k, e in ipairs(A) do l[k] = t; M = M + t * e.a; full = full + e.a end
  local lo, hi = 1, #A
  while M > 1e-6 and lo < hi do
    local d = A[hi].a - A[lo].a; if d < 0.05 then break end
    local x = min(l[hi], 1 - l[lo], M / d); l[hi] = l[hi] - x; l[lo] = l[lo] + x; M = M - x * d
    if l[hi] < 1e-6 then hi = hi - 1 elseif l[lo] > 1 - 1e-6 then lo = lo + 1 else break end
  end
  local r = {}; for k, e in ipairs(A) do r[e.i] = l[k] end
  return r, (full > 1e-3) and max(M, 0) / full or 0
end
function FR.capT(x)      -- the highest mean setting that yaws no more than x
  if not FR.arm then return x end
  local lo, hi = 0, 1
  if select(2, FR.mix(1)) <= x then return max(x, 1) end
  for _ = 1, 12 do local c = (lo + hi) / 2; if select(2, FR.mix(c)) <= x then lo = c else hi = c end end
  return lo
end
-- The engines that still run turn the nose by thrust x arm / inertia. E0 = that at full power in deg/s2, R0 = what the rudder does at V x p = 80 x FR.sv: as much more or less than that of the
-- first aircraft as the elevator is, on the same tail. (24 and 5 were measured on that one, and a big aircraft with its engines near the middle has up to 36 times less)
function FR.yGeo(m)
  local E, R = 48 * m, FR.emR.yr
  if FR.emO() and not FR.prop and m > 0.05 then pcall(function()      -- (propellers: tried, no gain; their drag decides)
    local n, P, I, arm = #ENG, CFG.engines, sublevel.getInertiaTensor()[2][2], 0
    for _, k in ipairs({ 1, 3 }) do local a, l, nl = 0, 0, 0
      for i = 1, n do a = a + P[i][k] / n; if not FR.dead[i] then l, nl = l + P[i][k], nl + 1 end end
      arm = max(arm, abs(l / nl - a)) end
    local e = deg(CFG.thrustMax * arm / I); if e > 0 and e < 1e4 then E, R = clamp(e, 0.3, 60), clamp(FR.emR.yr * CFG.elEff / CFG.ref.elEff * FR.sv, 0.1, 10) end
  end) end
  return E, R
end
function FR.capStart()
  FR.armSet()
  local m, sd = FR.asym(); local E0, R0 = FR.yGeo(m)
  FR.capOn = m > 0.05
  FR.capQ = FR.capOn and not S.onGround and (FR.emO() and FR.emR.q0 * 48 / E0 * R0 / FR.emR.yr or 0.17 / m) or nil; FR.thrCap = FR.capQ and min(1, FR.capT(FR.capQ)) or nil
  if FR.thrCap then I.v.i = min(I.v.i, FR.thrCap) end
  local rr = S.r - ((S.V > 10) and deg(11 * math.tan(rad(S.roll)) / S.V) or 0)      -- yaw rate beyond that of the turn it is in
  FR.bOld, FR.bDot = nil, abs(rr)
  FR.yf = { m = m, E0 = E0, R0 = R0, n = 0, a = 0.04, b = 0, c = 0.16, d = 0.04 * 48 * m, e = 0.16 * 8, qi = 0 }      -- what engine and rudder do is guessed first (24 and 8 deg/s2)
  if FR.emO() or FR.emPr() then local Y, w = FR.yf, FR.emR.yw; Y.a, Y.c, Y.d, Y.e = w * 0.25, w, w * 0.25 * E0, w * R0 end
  -- the rudder that will be needed at once, to the side the nose is already swinging away from: waiting for the slip
  -- to build it up costs ten degrees
  if FR.capOn and not S.onGround and S.V > 20 * FR.sv then
    local d = S.beta * 0.3 - rr * 0.5
    if sd and CFG.profile then FR.yf.sure = true; d = -sd end
    if abs(d) > 0.4 then FR.yf.s = (d > 0) and -1 or 1; FR.yawI = -FR.yf.s * min(1, 4 * m * thrCmd) end
  end
end
-- How hard do the engines turn the nose, and how hard does the rudder hold against it? Both are read from the yaw rate
-- in the first second (least squares: rate change = E x thrust - R x rudder - 0.25 x slip). So the thrust that can be held
-- (capQ, at V x p = 80 scaled; it grows with speed and air pressure) is known before the slip has run away.
function FR.capTick(u)
  if FR.deadN == 0 or not FR.capOn or S.onGround then FR.thrCap, FR.capQ = nil, nil; if FR.deadN == 0 then FR.capOn, FR.bkO, FR.bA = nil, nil, nil end; return end
  local Y, m2, b, dt = FR.yf, 2 * FR.yf.m, abs(S.beta), S.dt
  FR.bDot = FR.bDot + ((b - (FR.bOld or b)) / dt - FR.bDot) * min(1, dt / 0.25); FR.bOld = b
  local bd = clamp(FR.bDot, -8, 10)
  local vk = clamp(S.V * max(S.press, 0.3) / (80 * FR.sv), 0.3, 1.6)
  local rr = S.r - deg(11 * math.tan(rad(clamp(S.roll, -45, 45))) / max(S.V, 10))
  -- with slip the engines push the plane sideways: this much bank flies straight on
  FR.bkO = (FR.bkO or 0) + (clamp(deg(atan2(thrCmd * CFG.thrustMax / S.mass * sin(rad(S.beta)), 11)), -10, 10) - (FR.bkO or 0)) * min(1, dt / 1.5)
  -- the slip also rolls the plane, and bA degrees of it need all the ailerons: about 15 on the test airliner, on another one it
  -- shows when the ailerons are at their stop and the bank still goes the other way
  if CFG.profile then
    local u = FR.rollU or 0; FR.bA = FR.bA or 15
    if abs(u) > 0.97 and b > 1 and u * S.beta > 0 and (T.bank - S.roll) * u > 3 then FR.bA = max(FR.bA - dt * 0.4 * max(FR.bA - 0.9 * b, 0), 2)
    elseif abs(u) < 0.6 then FR.bA = min(FR.bA + dt * 0.1, 15) end
    FR.bMax = min(FR.bMax, 0.65 * FR.bA)
  end
  if FR.emPr() and not FR.em then FR.bA = FR.emBa(); FR.bMax = min(FR.bMax, 0.65 * FR.bA); FR.emBL = FR.emQ.bl * FR.bA end
  local wr = Y.s and b > 4 and Y.s * S.beta > 0 and not (FR.emO() and FR.em or Y.sure); Y.wT = wr and (Y.wT or 0) + dt or 0
  if b > 1.5 and (not Y.s or wr and (not CFG.profile or not Y.wN or Y.wT > 1.5)) then      -- (guessed the wrong side: start again)
    if Y.s then Y.wN = true end
    Y.s = (S.beta > 0) and -1 or 1; Y.n, Y.a, Y.b, Y.c, Y.d, Y.e, FR.yawI = 0, 0.04, 0, 0.16, 0.04 * Y.E0, 0.16 * (FR.emO() and not FR.prop and Y.R0 or 8), -Y.s * 0.5
  end
  Y.th = (Y.th or thrCmd) + (thrCmd - (Y.th or thrCmd)) * min(1, dt / 0.3)      -- thrust and rudder follow their commands with a lag
  Y.u = (Y.u or 0) + (clamp(u, -1, 1) - (Y.u or 0)) * min(1, dt / 0.15)
  if Y.s and Y.r then
    local y = Y.s * ((rr - Y.r) / dt + 0.3 * rr - 0.25 * S.beta * Y.vk)
    local x1, x2 = Y.x1, Y.x2
    if FR.emO() and FR.em or FR.emPr() then      -- what it did in the first half second (thrust and rudder on their way) must not count for ever
      local k, q, n = 1 - dt / 2, dt / 2 * FR.emR.yq, Y.E0; Y.a, Y.b, Y.c, Y.d, Y.e = Y.a * k + q, Y.b * k, Y.c * k + q, Y.d * k + q * n, Y.e * k + q * Y.R0
    end
    if abs(y) < 40 then Y.a = Y.a + x1 * x1; Y.b = Y.b - x1 * x2; Y.c = Y.c + x2 * x2; Y.d = Y.d + x1 * y; Y.e = Y.e - x2 * y; Y.n = Y.n + dt end
    local D = Y.a * Y.c - Y.b * Y.b
    Y.E, Y.R = max((Y.d * Y.c - Y.b * Y.e) / D, FR.emO() and min(4, Y.E0 / 4) or 4), max((Y.a * Y.e - Y.b * Y.d) / D, FR.emO() and min(1, Y.R0 / 4) or 1)
  end
  local lv, g = nil, 1; if FR.emPr() then lv, g = FR.emLv(); Y.lv = (Y.lv or lv) + (lv - (Y.lv or lv)) * min(1, dt / 0.3); Y.th = Y.lv / g end
  Y.r, Y.vk, Y.x1, Y.x2 = rr, vk, (FR.arm and select(2, FR.mix(clamp(Y.th, 0, 1))) or Y.th) * g, -(Y.s or 0) * Y.u * vk
  local sat = abs(u) > 0.93 and u * S.beta > 0
  if Y.n > 0.3 then
    -- the rest is found by trying: more while the slip stays small, less when it grows although the rudder is at its stop
    Y.qi = clamp(Y.qi - dt * clamp(0.012 * (b + bd * 0.6 - FR.bMax), sat and -0.02 or -0.05, 0.1) / m2, -0.5, 0.5)
    FR.capQ = clamp((Y.R + 0.25 * FR.bMax) / (Y.E * g) + Y.qi, 0.1, 2)
  end
  if FR.prop then      -- propellers near the middle or a strong rudder: hardly any slip, so nothing to measure by. The guess at the start must not hold the thrust back then
    if b < 1.2 and bd < 1.5 and abs(u) < 0.6 then if thrCmd > 0.85 * (FR.thrCap or 1) then Y.up = min(max(Y.up or 0, FR.capQ or 0.34 / m2) + 0.5 * dt, 2) end elseif b > 2 then Y.up = nil end
    if Y.up then FR.capQ = max(FR.capQ or 0, Y.up) end
    if Y.RH and b < Y.bH + 2 then FR.capQ = max(FR.capQ or 0, FR.emHq()) end      -- (FR.emHold: it has been seen to hold this much)
  end
  if Y.qH and b < Y.bH + 2 then FR.capQ, FR.bMax = max(FR.capQ or 0, Y.qH), max(FR.bMax, Y.bH + 1) end
  local give = FR.emP.gv * max(b + bd * FR.emP.gd - FR.bMax, sat and -5 or 0) / m2
  FR.thrCap = clamp(FR.capT(max((FR.capQ or 0.34 / m2) * vk - give, 0)), b > 25 and 0 or 0.1, 1); I.v.i = min(I.v.i, FR.thrCap)
end
-- One propeller is left, the landing ahead has begun, and it stays up all the same: 14 of 104 failures flew on level like that for 25 minutes and up to 60 km, wings level,
-- away from every runway, because a slip that stays at 6 degrees (that is how it holds the propeller) counted as not under control. So for 6 seconds: neither height nor speed lost
-- (taken together), slip steady, rudder and ailerons not at their stops: that is flying. What rudder and slip held in that time (Y.RH, as strength of the rudder) counts from then on.
function FR.emHq() local Y = FR.yf; return Y.RH / max((Y.E or Y.E0) * select(2, FR.emLv()), 1) end
function FR.emHold()
  local E, Y, b = FR.em, FR.yf, abs(S.beta); local h = S.y + S.V ^ 2 / (2 * S.grav); local H = E.hH
  if FR.deadN >= #ENG or not Y or not Y.E or S.ra < 4 or (FR.emNo2 or 0) > 1 then E.hH = nil; return end
  if not H or b > 0.75 * FR.emBa() or abs(b - H.b) > 1.5 or abs(FR.yawU or 0) > 0.98 or abs(FR.rollU or 0) > 0.9 or abs(S.roll) > 8 then E.hH = { t = S.clk, h = h, b = b, y = S.y, m = 0, n = 0 }; return end
  H.c = (H.c or 0) + (Y.lv or 0) / max(select(2, FR.emLv()), 1e-3)
  H.m, H.n = H.m + (Y.lv or 0) * Y.E * (FR.arm and Y.x1 and Y.th > 0.01 and Y.x1 / select(2, FR.emLv()) / Y.th or 1) / max(Y.vk or 1, 0.1), H.n + 1
  if S.clk - H.t < 6 then return end
  E.hH = nil; if h < H.h - 0.5 or S.y < H.y - 3 then return end
  if FR.capOn then Y.RH, Y.bH = H.m / H.n, max(H.b, b) end
  Y.VH, Y.kN = S.V, clamp(H.c / H.n / max(FR.need(S.V) * CFG.thrustMax / FR.propGive(S.V, max(S.press, 0.3)), 0.1), 0.6, 1)      -- (and it takes this much of what the drag seen so far says)
  return true
end
function FR.emStay()
  local E, Y, b, h = FR.em, FR.yf, abs(S.beta), S.y + S.V ^ 2 / (2 * S.grav); local H = E.hH
  if FR.deadN >= #ENG or not Y or S.ra < 10 or (FR.emNo2 or 0) > 1 then E.hH = nil; return end
  if not H or abs(FR.rollU or 0) > 0.9 or abs(S.roll) > 8 then E.hH = { t = S.clk, h = h, b = b, y = S.y, m = 0, n = 0 }; return end
  H.f = H.f or b > 0.75 * FR.emBa() or abs(b - H.b) > 1.5 or abs(FR.yawU or 0) > 0.98
  H.m, H.n = H.m + thrCmd, H.n + 1; local d = S.clk - H.t; if d < 8 then return end
  E.hH = nil; if h < H.h + (H.f and 20 or -0.5) or S.y < H.y - 2 then return end      -- (rudder at its stop or a big slip: only if it climbs or gets faster clearly. planes60/48 just held its height like that, and crashed when it was allowed to turn)
  local t = H.m / H.n      -- the setting it had, and how much of that went into height and speed
  -- (and it holds that much: the limit learned before was 0.22 for planes60/11, which had just climbed on 0.85, and it stalled when it flew on)
  Y.capH, Y.bH = max(Y.capH or 0, t), max(Y.bH or 0, b, H.b); Y.qH = max(Y.qH or 0, (FR.arm and select(2, FR.mix(t)) or t) / max(Y.vk or 1, 0.1)); Y.kN = clamp((t - S.mass * S.grav * (h - H.h) / d / max(S.V, 10) / max(CFG.thrustMax, 1)) / max(FR.need(S.V), 0.05), 0.4, 1)
  return true
end
FR.bMax = 10
local function yawLaw(extra)
  local out = FR.deadN > 0 and S.V > 20 * FR.sv and not S.onGround
  local kb, kr = G.Kbeta, G.Kr
  if out then
    kb, kr = max(kb, 0.10), max(kr, 0.12); local g = CFG.profile and not FR.prop and FR.yf and clamp(max(CFG.ref.elEff / (CFG.elEff * FR.sv), FR.emR.yr / (FR.yf.R or 9)), 1, FR.rgM) or 1; kb, kr = kb * g ^ FR.rgB, kr * g
    if abs(FR.yawU or 0) < 1 or FR.yawU * S.beta < 0 then FR.yawI = clamp(FR.yawI + S.beta * S.dt * 0.10 * g ^ FR.rgI, -1, 1) end
  elseif CFG.profile and S.V > 20 * FR.sv and not S.onGround then
    -- another aircraft, all engines running: a slip that stays (engines not quite in the middle) is taken out with the rudder. One degree of it
    -- rolls a big aircraft with small ailerons as hard as they can push: with full aileron it slid on into its turn and rolled over
    kb, kr = max(kb, 0.10), max(kr, 0.12); FR.yawI = clamp(FR.yawI + S.beta * S.dt * 0.04, -0.5, 0.5)
  else FR.yawI = FR.yawI * (1 - min(S.dt, 1)) end
  local rCmd = 0
  if S.V > 10 then rCmd = deg(11 * math.tan(rad(S.roll)) / S.V) end
  local u = kb * S.beta + kr * (rCmd - S.r) + (extra or 0) + FR.yawI
  if FR.emO() and FR.em or out and FR.emPr() and FR.capOn then u = FR.emYaw() end
  FR.yawU = u; FR.capTick(u)
  local K = FR.kick
  if K then      -- rudder left, right, then nothing, to see what the rudder and the tail do
    local x = S.clk - K.t
    if x > 9 or abs(S.beta) > 15 or abs(S.roll) > 38 or not M.ap or FR.deadN > 0 or S.ra < 50 then FR.kick = nil; msg("RUDDER TEST " .. (x > 9 and "DONE" or "STOPPED"))
    else u = (x < 1.5 and K.a) or (x < 4 and -K.a) or (x < 5.5 and K.a) or 0 end
  end
  setSurface("yaw", u)
end
local function fpaLaw(fpaT, kgam, rate)      -- rate: the wanted angle itself changes by so many degrees a second
  -- commanded flight-path rate -> required lift -> angle of attack (inverse of the Sable wing model)
  local e, mh = fpaT - S.fpa, FR.mlOn() and FR.ml      -- (mh: flown by hand)
  local R = FR.fpaR or { t = S.clk, f = S.fpa, r = 0 }; FR.fpaR = R      -- how fast the climb angle is changing now (degrees a second)
  if S.clk - R.t > 0.3 then R.r = (S.clk - R.t < 1) and clamp((S.fpa - R.f) / (S.clk - R.t), -15, 15) or 0; R.t = S.clk; R.f = S.fpa end
  if mh then kgam = mh.k or FR.mlK[1]; rate = nil; if not S.onGround then I.gam.i = clamp(I.gam.i + clamp(e, -3, 3) * S.dt * FR.mlK[6], -5, 5) end; e = e - (R.r - mh.r1) * (mh.k == 0.5 and 0.8 or FR.mlK[5]) end
  if FR.mtn or S.clk - (FR.mtnEnd or -99) < 4 then e = e - R.r * 0.8 end      -- a hard pull has momentum: ease off before the target
  if FR.mtn then FR.mtnEnd = S.clk end
  if not S.onGround and S.ra > 3 and M.phase ~= "FLARE" and abs(e) < 4 and (not FR.syOn or FR.syLv) and not mh then
    I.gam.i = clamp(I.gam.i + e * S.dt * G.Kgami, -4, 4)
  end
  if FR.syOn and not FR.syLv then kgam = FR.syT.kg end
  local hard = not FR.syOn and S.fpa < -11 and M.phase == "AIR" and fpaT > S.fpa and not FR.em; if hard then kgam = 1.2 end      -- a go-around out of a very steep approach
  if FR.mtn and S.ra > 3 then kgam = 1.2 end      -- a mountain ahead: pull at once, up to 8 degrees a second
  -- how much more angle of attack it really needs than the wing model says, measured all the way down: the engines ease off, it gets slower, and with
  -- a tenth less lift than expected it sank 0.8 degrees too steeply and touched 200 m early (real landing, 2026-12-23)
  if rate and S.ra > 1 then local b = S.pitch - S.fpa - S.alphaFor(rad(R.r)) * cos(rad(clamp(S.roll, -60, 60))); I.gam.i = clamp(I.gam.i + (b - I.gam.i) * min(S.dt / (FR.fl.b * (1 + clamp(-(M.flareV or 0) - 5, 0, 4))), 1), -5, 5) end
  if rate then e = e - (R.r - rate) * FR.fl.p end      -- (what it is already doing counts: the plane answers a second late)
  local gdot = rad(FR.syOn and not FR.syLv and clamp(kgam * (e - (FR.syG or 0) - R.r * FR.syT.tp) + FR.syR, -10, 10) or clamp((kgam or G.Kgam) * e + (rate or mh and mh.ff or 0), FR.mlOn() and FR.mlP and (FR.mlP[3] and -10 or -4) or -2.5, FR.mlOn() and FR.mlP and (FR.mlP[3] and 10 or 4) or (FR.mtn or hard) and 8 or M.phase == "FLARE" and 2.5 + 2 * (M.flF or 0) or 2.5))
  T.alpha = S.alphaFor(gdot)
  if FR.syOn and FR.syA then      -- in the bends of a very steep approach: the angle of attack straight from the plan, corrected by how far the path is off
    T.alpha = clamp(FR.syA + (FR.syH1 or 0) + FR.syT.ka * clamp(e, -8, 8), FR.sy.amin, FR.sy.amax); pitchLaw(S.fpa + R.r * FR.syT.td + T.alpha, T.alpha); return
  end
  local cb = cos(rad(clamp(S.roll, -60, 60)))
  -- pitch from the *commanded* path: a model error or upset shows up directly as extra pitch
  pitchLaw(fpaT + T.alpha * cb + I.gam.i, T.alpha)  -- banked: pitch = fpa + alpha*cos(bank)
end
local function speedLaw(Vt, fpaT)
  T.spd = Vt      -- for the screens
  local e = Vt - S.V
  -- other aircraft: strong engines throw one off the runway far too fast (108 m/s where 68 were wanted), the thrust goes to nothing, the drag takes
  -- 10 m/s off it each second and the engines came back when it was 30 too slow: it fell into the ground. So look ahead 2.5 seconds (they need that long) while the
  -- speed falls that fast
  local D = FR.spdD or { t = S.clk, V = S.V, a = 0 }; FR.spdD = D
  if S.clk - D.t > 0.3 then D.a = (S.clk - D.t < 1) and (S.V - D.V) / (S.clk - D.t) or 0; D.t, D.V = S.clk, S.V end
  if CFG.profile and (M.phase == "AIR" or FR.lfDV() > 0 and (M.phase == "APPROACH" or M.phase == "FLARE" and S.ra > 5)) and not FR.em and D.a < -2 then e = e + 2.5 * min(-2 - D.a, 10) end
  local k = CFG.thrK                                 -- gains were tuned per unit of tuned thrust
  I.v.i = clamp(I.v.i + e * S.dt * G.Kvi * k, -0.2 * k, CFG.thrIMax)
  local ff = CFG.massG / CFG.thrustMax * sin(rad(fpaT or S.fpa))
  -- too slow to fly: the nose is let down to gain speed, and that is no descent to save thrust in. What the wind-up of a takeoff far too fast
  -- has taken off goes as well (a heavy aircraft sank from 60 m/s to 38 with a fifth of its thrust, into the ground)
  if M.phase == "AIR" and not FR.em and S.V < FR.vMin() - 2 * FR.sv then ff = max(ff, 0); I.v.i = max(I.v.i, 0) end
  local u = clamp(ff + G.Kv * (FR.prKv or 1) * k * e + I.v.i, CFG.thrIdle, (e > 0 and (M.phase == "APPROACH" or M.phase == "FLARE") and FR.gustV() > 0) and min(1, 1.6 * CFG.thrMax) or CFG.thrMax)
  if FR.syOn then      -- the steep part: thrust from the plan (or what holds the speed on this slope) and quickly
    I.v.i = 0; local m = S.mass / FR.sy.tk; local t = FR.syT0 or -1
    if t < 0 then t = FR.sy.dk * S.V * S.press + S.grav * sin(rad(S.fpa)) end
    setThrust(clamp(clamp((t + FR.syT.kv * e) * m, CFG.thrIdle, 1), thrCmd - 1.5 * S.dt, thrCmd + 1.5 * S.dt)); return
  end
  -- slew-limit thrust: a step in thrust is a step in lift (thrust*sin(alpha)) and in pitch trim
  -- (above 1.2 units of tuned thrust it may come down four times faster: that much is only ever a short push)
  local dn = (thrCmd > 1.2 * k) and 1.0 or 0.25
  -- an overpowered aircraft (tuned thrust = a small part of the engines) must lose a takeoff push within a second or two
  if CFG.profile and thrCmd > 1.2 * k then dn = max(dn, 0.6 / k) end
  setThrust(clamp(u, thrCmd - dn * k * S.dt, thrCmd + (CFG.profile and 1.0 or 0.4) * k * S.dt))
end

-- Can the engines that still run carry the aircraft? The drag is learned while all of them run; with one dead the thrust
-- it takes to stay level is compared with what the engines, or the rudder, allow. If that is not enough every second spent
-- holding the height burns the speed that is needed for a soft touchdown (this plane loses 17 m/s each second), so the
-- landing starts at once: see FR.emTick.
function FR.need(V, p0)      -- share of the running engines' thrust that holds level flight at speed V (p0: in air of that pressure, as a force)
  local p = max(p0 or S.press, 0.3)
  local a = clamp(deg(asin(clamp(((S.mass * S.grav) / (p * V * liftNat(S.press)) - CFG.liftA) / CFG.liftB, -0.2, 0.5))), -10, 30)
  return ((FR.kD or 0.19 * S.mass) * V * p + S.mass * S.grav * sin(rad(max(a, 0)))) / (p0 and 1 or CFG.thrustMax)
end
-- How rough the air is. Nothing measures the wind, but the wings feel it: the climb rate changes by more or less than this speed and this angle of attack
-- should give. That difference, without its slow part (a wrong lift model, a wrong weight), is the gust. FR.gu.r = its usual size in m/s2, about 0 in calm air;
-- FR.gustV() = how many m/s faster an approach has to be so that the wings still carry the plane when a gust takes twice that away.
FR.gu = { T = 0.6, r = 0, b = 0, v = 0, lo = 0.045, k = 8 }
function FR.gustTick()
  -- which flare it will be (FR.flV0): open until the approach; on it not close to the ground, it moves the glideslope
  if M.phase ~= "FLARE" and M.phase ~= "ROLLOUT" and (M.phase ~= "APPROACH" or S.ra > 30) then local c = FR.gu.r < (M.phase == "APPROACH" and FR.flC == false and 0.06 or 0.09); FR.flC = CFG.profile and (FR.gustV() <= 0 or c) or false end      -- (calm air measured 0.02 to 0.04 in three real flights, gusts of 2 m/s 0.1 to 0.2)
  local g = FR.gu; local air = not S.onGround and S.ra > 4 and (M.phase == "AIR" or M.phase == "APPROACH" or M.phase == "FLARE") and S.V > 10 and FR.deadN == 0 and not FR.em and not FR.syOn and not FR.tune
  local p = max(S.press, 0.2); local L = p * liftNat(p) * S.V * (CFG.liftA + CFG.liftB * sin(rad(S.alpha))) / S.mass * cos(rad(S.roll)) * cos(rad(S.fpa))
  -- (the hard pull into the climb after the takeoff is no gust: it was measured as one, 0.17, and kept the long flare and 4 m/s more speed for a minute)
  if not air then g.t = nil; if S.onGround then g.v, g.r, g.up = 0, 0, S.clk end return end
  if S.clk - (g.up or -99) < 10 then g.t, g.on = nil, nil; return end
  if not g.t or S.clk - g.t > 1 then g.t, g.vs, g.L, g.n = S.clk, S.vs, 0, 0; return end
  g.L, g.n = g.L + L, g.n + 1
  local d = S.clk - g.t; if d < 0.3 then return end
  local Lm = g.L / g.n; local x = (S.vs - g.vs) / d - (Lm - S.grav); g.t, g.vs, g.L, g.n = S.clk, S.vs, 0, 0
  if abs(S.roll) > 20 or abs(S.q) > 4 then return end      -- (in a hard manoeuvre the model is not good enough)
  if not g.on then g.on, g.b, g.Lb = true, x, Lm end
  g.b = g.b + (x - g.b) * min(d / g.T, 1); g.Lb = g.Lb + (Lm - g.Lb) * min(d / g.T, 1)
  local y = clamp(max(abs(x - g.b) - 0.3 * abs(Lm - g.Lb), 0), 0, 3)      -- (a lift model that is wrong by up to 30 % is no gust: it shows only while the lift changes)
  g.v = g.v + (y * y - g.v) * d / 15; g.r = sqrt(g.v)
end
function FR.gustV() if FR.gu.off and S.clk - FR.gu.off < 900 then return 0 end local r = max(FR.gu.r - FR.gu.lo, 0); return r > 0 and min(FR.gu.k * r * S.V / max(S.grav, 5), 0.18 * CFG.Vapp) or 0 end
-- An engine is out, it was allowed to fly on, but it cannot be steered: the bank grows although ailerons and rudder are at their stops (planes60/52: from 2 to 26 degrees in a
-- minute, then into the ground), or it gets no nearer to the next point for six minutes (planes60/49 can only turn one way, and flew off for 110 km). Then it lands ahead after all
function FR.emLost()
  local L = FR.emLs; if not L or S.clk - L.at > 2 then L = { at = S.clk, s = 0 }; FR.emLs = L end; L.at = S.clk
  local u, r = FR.rollU or 0, S.roll; if abs(u) > 1 and u * r < 0 and abs(r) > 4 and S.p * r > -abs(r) * 0.2 then L.s = L.s + S.dt else L.s = max(L.s - 2 * S.dt, 0) end
  if L.s > 6 then return "IT CANNOT BE HELD LEVEL" end
  local w = M.phase == "AIR" and M.lat == "LNAV" and M.ap and not M.hold and FR.legOf and FR.legOf(); if not w or w.hold or w.kind == "hold" then L.w = nil; return end
  local d = sqrt((w.x - S.x) ^ 2 + (w.z - S.z) ^ 2); if L.w ~= w or d < L.d - 100 then L.w, L.d, L.t = w, d, S.clk end
  if S.clk - L.t > 360 then return "IT CANNOT BE STEERED" end
end
function FR.holdTick()
  if FR.deadN > 0 then FR.cvOei() end
  FR.gustTick()
  local air = (M.phase == "AIR" or M.phase == "APPROACH" or M.phase == "FLARE") and (not S.onGround or FR.em ~= nil)
  local vd = (S.V - (FR.vOld or S.V)) / S.dt; FR.vOld = S.V
  if FR.deadN == 0 then
    FR.em, FR.emT, FR.emOk = nil, nil, nil; FR.bMax = 10
    if air and S.V > 40 * FR.sv and abs(S.roll) < 30 then
      local D = thrCmd * CFG.thrustMax - S.mass * (vd + S.grav * sin(rad(S.fpa)) + S.grav * sin(rad(clamp(S.alpha, 0, 20))))
      local k = clamp(D / (S.V * max(S.press, 0.3)), 0.02 * S.mass, 0.6 * S.mass)
      local k0 = FR.kDn or 0.19 * S.mass      -- (0.17 to 0.2 on every aircraft seen; the first second after liftoff measures twice that)
      FR.kDn = k0 + (k - k0) * min(1, S.dt / 3)
      -- (the last seconds do not count: an engine may be dead already without having been noticed)
      if S.clk - (FR.kDt or -9) > 3 then FR.kDt = S.clk; FR.kD, FR.kD1 = FR.kD1, FR.kDn end
    end
    return
  end
  if not air then FR.em, FR.emT, FR.emOk = nil, nil, nil; return end
  -- all dead, full power asked for, and the plane suddenly gets faster: they are back. The engine check needs a second to see it,
  -- and that second may be the last one. (If only one is back it notices that right after.)
  FR.emB = (FR.em and FR.deadN >= #ENG and vd > 5) and (FR.emB or 0) + S.dt or 0
  if FR.emB > 0.12 then
    FR.em, FR.emT, FR.emB = nil, nil, 0; FR.dead, FR.deadN, FR.eng = {}, 0, {}; thrApply(CFG.thrScale); FR.capStart(); M.fpaS = S.fpa; I.gam.i = 0
    msg("THRUST IS BACK - FLYING ON"); return
  end
  local Vq = min(S.V, max(FR.vMin(), CFG.Vcrz))      -- slower takes less thrust, but the rudder holds less as well
  local av, all, b = 1, FR.deadN >= #ENG, abs(S.beta)
  if all then av = 0
  elseif FR.capOn and FR.emPr() then local Y, g = FR.yf, select(2, FR.emLv()); g = max(g, 1e-3) * (1 - min(Vq / select(5, FR.emLv()), 0.95)) / (1 - min(S.V / select(5, FR.emLv()), 0.95))
    av = min(1, FR.emQ.am2 * FR.capT(((Y.R or Y.R0) + 0.25 * FR.bMax) / ((Y.E or Y.E0) * g) * Vq * max(S.press, 0.3) / (80 * FR.sv)))
    if Y.RH and b < Y.bH + 2 then av = max(av, min(1, FR.capT(Y.RH / ((Y.E or Y.E0) * g) * Vq * max(S.press, 0.3) / (80 * FR.sv)))) end
  elseif FR.capOn and FR.yf.n > 0.35 then av = min(1, FR.capT((FR.capQ or 1) * Vq * max(S.press, 0.3) / (80 * FR.sv)))
  -- another aircraft: not even with a rudder half as strong again as that of the first one. Every tenth of a second with the thrust on one side costs a degree of slip
  elseif FR.emO() and FR.capOn and not FR.em then av = min(1, FR.capT(FR.emR.q1 * 48 / FR.yf.E0 * FR.yf.R0 / FR.emR.yr * Vq * max(S.press, 0.3) / (80 * FR.sv))) end
  local nd = FR.need(Vq); FR.nd, FR.av = nd, av
  if FR.prop then nd = nd * CFG.thrustMax / FR.propGive(Vq, max(S.press, 0.3)) * (FR.yf and FR.yf.kN or 1); FR.nd = nd      -- (slower they pull more)
  elseif FR.yf and FR.yf.capH and not all then nd, av = nd * FR.yf.kN, max(av, abs(S.beta) < FR.yf.bH + 3 and FR.yf.capH or 0); FR.nd, FR.av = nd, av end
  if FR.em then
    FR.emOk = (not all and (FR.emPr() and av or FR.em.th and FR.thrCap or thrCmd) > 1.05 * nd and b < (FR.deadN > 0 and max(4, FR.emPr() and FR.emBL and FR.emBL + 2 or 0) or 11)) and (FR.emOk or 0) + S.dt or 0
    -- (with an engine still out it has to last: while the slip swings through the middle, the limit is far above what the rudder holds. After 1.5 s of
    -- that it flew on at 60 m, sinking at 12 m/s, pulled up, and had no speed left for the landing)
    if FR.prop then FR.emF = (not all and S.ra > 2 and abs(S.vs) < 0.7 and b < max(4, CFG.profile and FR.emBL and FR.emBL + 2 or 0)) and (FR.emF or 0) + S.dt or 0 end      -- it does hold the height, low as it is: no landing in the fields
    if FR.em.no and FR.deadN > 0 then      -- (it cannot be steered: no second try. Only if it was the bank, and for 15 seconds it does stay level and up)
      local E = FR.em; E.lvT = E.lv and FR.emLv1 ~= FR.deadN and abs(S.roll) < 4 and abs(S.p) < 1.5 and S.vs > -0.5 and b < 6 and S.ra > 50 and (E.lvT or 0) + S.dt or 0
      if E.lvT > 15 then FR.emLv1 = FR.deadN; FR.emNo2 = 0; FR.emF = 0; FR.em, FR.emT, FR.emOk = nil, nil, 0; M.fpaS = S.fpa; I.gam.i = 0; msg("FLYING ON") end
      return
    end
    if FR.emOk > (FR.deadN > 0 and 3 or 1.5) and S.ra > 25 or FR.prop and (FR.emF > 3 or CFG.profile and FR.emHold()) or not FR.prop and CFG.profile and FR.emStay() then if CFG.profile or FR.prop then FR.emNo2 = (FR.emNo2 or 0) + 1 end; FR.emF = 0; FR.em, FR.emT, FR.emOk = nil, nil, 0; M.fpaS = S.fpa; I.gam.i = 0; if FR.yf and FR.yf.capH then I.v.i = max(I.v.i, 0.97 * FR.yf.capH) end; msg("FLYING ON") end
    return
  end
  if FR.prop and not FR.prSaw and not all and not (FR.prW and FR.prW.sure and S.clk - (FR.prW.at or 0) > 1) then return end      -- (only inferred: a second look first)
  local lost = CFG.profile and not all and M.phase == "AIR" and not FR.drill and FR.emLost()
  if lost then FR.em = { t0 = S.clk, st = false, trk = S.trk, no = true, lv = lost:find("LEVEL") ~= nil }; FR.emNo2 = 9; FR.emOk, FR.emF = 0, 0; M.hold = nil; M.gaT = nil; M.liftT = nil; if FR.yf then FR.yf.capH = nil end; msg("ONE ENGINE: " .. lost .. " - LANDING AHEAD"); return end
  FR.emT = (av < 0.93 * nd) and (FR.emT or 0) + S.dt or max((FR.emT or 0) - S.dt, 0)
  -- low: at once. High up there is time to be sure
  -- (not measured yet, only guessed what the rudder holds: up to two seconds for that, as long as it is high and fast enough. A light twin that could have flown on
  -- dived at 23 degrees in the first second and came out of it too low)
  if FR.emO() and not all and FR.capOn and FR.yf and FR.yf.n <= 0.35 and FR.emT > 0 and FR.emT < 2 and S.ra > 40 and S.V > 1.1 * FR.vMin() then return end
  if (FR.emT > clamp(S.ra / 100 - 0.3, 0.1, 4) or FR.emO() and FR.emT > 0 and av < 0.7 * nd) and (M.phase ~= "FLARE" or S.ra > 5) then
    -- only a drill: the engine is fine, so give it back instead of landing in a field (it needs a moment to show its thrust again)
    if FR.drill then FR.drill.over = true; FR.drillT = S.clk; FR.emT = 0; msg("DRILL ENDED: CANNOT HOLD THE HEIGHT"); return end
    if S.clk - (FR.drillT or -9) < 2.5 then return end
    FR.em = { t0 = S.clk, st = FR.syW ~= nil or S.clk - (FR.divT or -99) < 40, trk = (M.phase == "FLARE" and FR.landRw) and FR.landRw.crs or S.trk }; FR.emLift = FR.emLift or M.liftT; M.hold = nil; M.gaT = nil; M.liftT = nil
    if FR.emO() then FR.emK = nil end      -- (what the last emergency left behind)
    msg(all and "NO THRUST - LANDING AHEAD" or "ONE ENGINE CANNOT HOLD THE HEIGHT - LANDING AHEAD")
  end
end
-- Landing straight ahead, wherever that is. The plan has four numbers: pitch on the way down (d), height where the nose comes
-- up (h), pitch for the touchdown (u), and height below which the engine gives everything (t): one second of full thrust under a
-- raised nose carries a good part of the weight, and the slip needs longer than that to build up. Every tick a few variations of
-- the plan are flown in a small calculation from where the plane is now, and the softest one is kept.
FR.emP = { q = 12.5, aq = 2.05, bM = 11.5, tw = 0.12, bw = 0.12, gv = 0.02, gd = 1.44, um = 15, dm = -27, bs = 14, lag = 0.6, n = 24, bv = 0, bd = 1.2, tm = 16, bx = 20, tj = 0.7, kq = 0.4 }
function FR.emTry(E)      -- how hard is the landing with this plan (m/s, attitude and slip counted in)
  local P, p, m, N = FR.emP, max(S.press, 0.2), S.mass, liftNat(S.press)
  local h, V, g, th, q, b, rb = S.ra, max(S.V, 5), rad(S.fpa), S.pitch, S.q, abs(S.beta), max(FR.bDot or 0, -8)
  local Y, all, dt, t = FR.yf, FR.deadN >= #ENG, (S.ra > 25) and 0.15 or 0.1, 0
  local cap, x = all and 0 or CFG.thrustMax, thrCmd
  local Q = FR.capQ or 0.3; if FR.arm then local v1 = V * p / (80 * FR.sv); Q = FR.capT(Q * v1) / v1 end      -- (near enough: taken as proportional to the speed)
  local kD, A0, vk0 = (FR.kD or 0.19 * m) * p, P.aq * CFG.elEff * p, p / (80 * FR.sv)
  local tl, s0, tJ = CFG.geom.tail + (CFG.tailSensBack or 0), sin(rad(CFG.parkPitch)), 0
  while t < 25 do
    local vk, w = V * vk0, 1
    local over = max(tl * (sin(rad(th)) - s0) - CFG.distPark.tail, 0)      -- how far the tail reaches below the wheels
    if over > 0 and h <= over and tJ == 0 then tJ = max(-V * sin(g), 0.1) end
    local burst = h - over < E.t
    if FR.capOn then w = min(1, Q * vk); if burst and b < P.bx then w = w + max(1 - w, 0) * clamp((-V * sin(g) - P.bv) / P.bd, 0, 1) end end
    x = x + (w - x) * min(1, dt / P.lag)
    if burst and FR.capOn then      -- the slip while the thrust is more than the rudder holds
      rb = rb + (Y.E * x - Y.R * vk - 0.25 * min(b, 12) * vk - 0.3 * rb) * dt; b = b + rb * dt
    else rb = rb * 0.9 end
    local Th, tc = cap * x, (h > E.h) and E.d or E.u
    q = q + clamp(clamp(G.Kth * (tc - th), -P.q, P.q) * 4 - q * 4, -A0 * V, A0 * V) * dt; th = th + q * dt
    local a = rad(th) - g; local sa, ca = sin(a), cos(a)
    local L = p * V * N * (CFG.liftA + CFG.liftB * sa)
    g = g + ((L * ca + Th * sa) / m - S.grav * cos(g)) / max(V, 10) * dt
    V = max(V + ((Th * ca - kD * V - L * sa) / m - S.grav * sin(g)) * dt, 8)
    local vs = V * sin(g); h = h + vs * dt; t = t + dt
    if h <= 0 then return max(-vs, tJ * P.tj, 0.8) + P.tw * max(th - 5, 0) + max(-0.5 - th, 0) + P.bw * max(b - P.bs, 0) end
  end
  return 60
end
-- With one engine left there is a better way, a real flare. With a fixed pitch 1 of 5 of these landings hit the ground at 4 to 7 m/s although the
-- plane came with 80 to 100 m/s, more than enough for a soft one: it held the nose up at first and burnt the speed (it loses 3 to 5 m/s each second),
-- then fell. So the nose goes down at once, which keeps the speed; from where v0 + k x height is less than the sink D that is followed to the ground.
FR.emL = { vw = 82, kd = 0.7, dm = 14, D = 14, k = 0.19, v0 = 1, kg = 0.4, dn = 4, up = 6, sl = 8, tl = 2.5, bt = 1.2, bh = 6, bm = 1.2, b0 = 1 }
-- after a very steep approach it starts high and slow: less height for speed and an earlier flare (17 -> 2.6 m/s there; for all other failures these numbers are worse)
FR.emS = setmetatable({ dm = 8, k = 0.12 }, { __index = FR.emL })
function FR.emLaw(D, k)      -- the pitch and the angle of attack for it
  -- slow and still high: nose down, height for speed. Without it the plane came down at 14 m/s with the nose up, slower and slower, until
  -- nothing was left for the flare (an engine out in a slow climb: 10 to 15 m/s on the ground)
  local L = FR.em and FR.em.st and FR.emS or FR.emL; D = D + clamp((L.vw * FR.vk() * FR.sv - S.V) * L.kd, 0, L.dm); local w = L.v0 + k * max(S.ra, 0); local gT = deg(asin(clamp(-min(D, w) / max(S.V, 8), -0.6, 0)))
  -- how fast the path has to turn: towards the wanted one, and the bend of the flare itself
  local a = S.alphaFor(rad(clamp(L.kg * (gT - S.fpa) + ((w < D) and deg(k * max(-S.vs, 0) / max(S.V, 8)) or 0), -L.dn, L.up)))
  -- the tail must not touch long before the wheels: this much nose up and no more
  return min(gT + a, deg(asin(clamp(sin(rad(CFG.parkPitch)) + (max(S.ra, 0) + CFG.distPark.tail) / (CFG.geom.tail + (CFG.tailSensBack or 0)), 0, 0.5))) + L.tl), a
end
FR.emV = { { 3, 0, 0, 0 }, { 0, 0.12, 0, 0 }, { 0, 0, 3, 0 }, { 0, 0, 0, 2 }, { -3, 0, 0, 0 }, { 0, -0.12, 0, 0 }, { 0, 0, -3, 0 }, { 0, 0, 0, -2 }, { 4, 0.1, 0, 0 }, { -4, -0.1, 0, 0 }, { 0, 0.08, -3, 0 }, { 0, -0.08, 3, 0 } }
FR.emNo = { divert = true, dest = true, hold = true, dir = true, ga = true, reroute = true, hdg = true, lnav = true }
-- ===== the same for any other aircraft =====
-- One plan for both cases (thrust left on one side, no thrust at all): pitch d, from height h pitch u, from height t all the thrust there is; until then w times the
-- thrust that the rudder can hold, less of it (a for each degree) with more than r1 degrees of bank. It is flown in the small calculation with what THIS aircraft
-- has: elevator, ailerons, rudder, drag, weight, and the air that gets thicker on the way down. The numbers of the first aircraft rolled planes60/31 on its back in 8
-- seconds and swung the nose of planes60/22 from stop to stop. (yw, yr, yq: how much the guess for engine and rudder counts; fw, fs: the same for the elevator;
-- q0, q1: thrust at once when an engine stops, and with which rudder at most it is hoped to fly on)
FR.emR = setmetatable({ fw = 0.1, fs = 0.35, yw = 1, yr = 5, yq = 0.3, q0 = 0.1, q1 = 0.15, w0 = 0.8, a0 = 0.1, wm = 2, am = 0.3, r1 = 20, ba = 0.3, bp = 0.7, b1 = 4, b2 = 8, bl = 0.5, vb = 2.5, dm = -30, um = 20, tm = 45, ts = 1.8, tw = 0.05, tj = 0.4, kq = 3, kt = 1.6, qa = 0.4, qm = 15, lag = 0.3, bs = 18, bw = 0.3, bx = 22, n = 13, sm = 1200 }, { __index = FR.emP })
FR.emR.V = { { 3, 0, 0, 0 }, { 0, 0.12, 0, 0 }, { 0, 0, 3, 0 }, { 0, 0, 0, 4 }, { 0, 0, 0, 0, 0.2 }, { -3, 0, 0, 0 }, { 0, -0.12, 0, 0 }, { 0, 0, -3, 0 }, { 0, 0, 0, -4 }, { 0, 0, 0, 0, -0.2 }, { 4, 0.1, 0, 0 }, { -4, -0.1, 0, 0 }, { 0, 0.08, -3, 0 }, { 0, -0.08, 3, 0 }, { 0, 0, 0, 0, 0.5 }, { 0, 0, 0, 0, -0.5 }, { 0, 0, 0, 0, 0, 0.05 }, { 0, 0, 0, 0, 0, -0.05 } }
-- Propellers: whether it can fly on is judged as before (planesprop/med2 with a strong rudder holds its height on one of two), but the landing ahead itself is this one. Their
-- pull gets less the faster they fly and follows the setting with a lag of up to 1.6 s, and both turn the nose, so: level = rpm share - speed / a0 (FR.emLv), and Y.E is what
-- one whole level does. 34 of 50 failures crashed before, with the numbers of the first aircraft: on one of two propellers all but one rolled over
FR.emQ = setmetatable({ q0 = 0.17, am2 = 0.9, o1 = 5, ng = 4, gj = 4, wm = 1, idh = 3, td = 2, tk = 0.3, dm = -36 }, { __index = FR.emR }); if FR.prop then FR.emR = FR.emQ end
function FR.emO() return CFG.profile and (not FR.prop or FR.em ~= nil) end
function FR.emPr() return FR.prop and CFG.profile and FR.deadN > 0 end
function FR.emLv()      -- propellers that run: level now, the level of the full setting (both x air pressure), that level standing still as an acceleration, lag, a0
  local s, f, a, tau, p = 0, 0, 0, 0, max(S.press, 0.2)
  for i, e in ipairs(ENG) do local w = e.F * (FR.deadN >= #ENG and 1 or FR.dead[i] and (e.lv or 0) or 1); s, f, a, tau = s + w * max((e.r or 0) - max(S.V, 0) / e.a0, 0), f + w, a + w * e.a0, tau + w * e.tau end
  a = a / max(f, 1e-6); return s / max(f, 1e-6) * p, max(1 - S.V / a, 0.05) * p, f * CFG.thrScale * p / S.mass, tau / max(f, 1e-6), a
end
function FR.emKnow()      -- turning force of the elevator at full travel, of the angle of attack (each per V x p), damping, the angle it flies by itself, the same of the ailerons and of the slip
  local X = FR.em and FR.em.X or FR.emX(); return X[1], X[2], X[3], X[4] / X[2], FR.id.aE or CFG.ailEff, FR.deadN > 0 and FR.id.sl and FR.id.sl.q and FR.id.sR or 1
end
function FR.emX() return { CFG.elEff, CFG.elMa, CFG.qDamp or 0.5 * (CFG.ref.mass / S.mass) ^ 0.25, CFG.elCv or CFG.elC / 88 } end
-- Elevons: each flap gets pitch plus and minus roll and stops at 1, so with both asked for in full each gets half of it (planes60/7: the nose did not come down while the wings were levelled)
function FR.elv(e, a)
  local M = CFG.mixer; if M and FR.emO() and M ~= FR.elvM then FR.elvM, FR.elvO = M, false; for _, m in ipairs(M) do if m.pitch and m.roll then FR.elvO = true end end end
  if not FR.elvO then return e, a end
  local l, r = clamp(e + a, -1, 1), clamp(e - a, -1, 1); return (l + r) / 2, (l - r) / 2
end
function FR.emSet()      -- what stays the same through all the small flights of this moment
  local p, m, Y, K, N = max(S.press, 0.2), S.mass, FR.yf, FR.emK or {}, liftNat(S.press); FR.emK = K
  local eE, eM, eD, a0, aE, sR = FR.emKnow(); local live, tl = FR.deadN < #ENG, CFG.geom.tail + (CFG.tailSensBack or 0)
  K.eE, K.eM, K.eD, K.a0, K.aE, K.pD = eE * p, eM * p, eD, a0, aE * p, CFG.pDamp
  K.kD, K.kA, K.kB, K.vk = (FR.kD or 0.19 * m) * p / m, p * N / m * CFG.liftA, p * N / m * CFG.liftB, p / (80 * FR.sv)
  K.cap, K.x = live and CFG.thrustMax / m or 0, live and (Y.th or thrCmd) or 0
  -- seen from the side the engine pushes to: b = slip, v = how fast it grows, r = bank that this slip makes bigger, w = how fast that grows
  K.yE, K.yR, K.bL = FR.capOn and (Y.E or Y.E0 or 0) or 0, Y.R or Y.R0 or FR.emR.yr, FR.capOn and FR.emBL or 0
  local sd = Y.s or 1; K.b, K.r, K.w = -sd * S.beta, sd * S.roll, sd * S.p
  K.v = sd * FR.emRr() + 0.08 * (K.yE * (Y.x1 or 0) - K.yR * (Y.x2 or 0))      -- (the measured rate runs a tick and a half behind; in the first second that was half of it)
  local ue, ua = FR.elv(surfLvl.pitch / 15 * (CFG.sign.pitch or 1), surfLvl.roll / 15 * (CFG.sign.roll or 1)); local k = min(1, S.dt / 0.25)      -- where elevator and ailerons are now
  K.ue = (K.ue or FR.id.ue) + (ue - (K.ue or FR.id.ue)) * k; K.ua = (K.ua or FR.id.ua) + (ua - (K.ua or FR.id.ua)) * k; K.ai = sd * K.ua * K.aE * max(S.V, 5)
  -- the air gets thicker on the way down: from 77 m above the ground to the ground by a third, and lift and controls with it (without that every plan looked 5 m/s too hard)
  local p1, p2 = pressAt(S.y), max(S.ra, 1); K.H = p2; local a, b = pressAt(S.y - p2 / 2) / p1 - 1, pressAt(S.y - p2) / p1 - 1; K.k1, K.k2 = (4 * a - b) / p2, 2 * (b - 2 * a) / p2 ^ 2
  K.x0 = FR.arm and min(FR.capT(0), 0.95) or 0      -- the setting at which the engines that run still balance each other (planes60/52: 4 engines)
  K.up = FR.em.no and S.clk - FR.em.t0 > 40 and clamp((S.clk - FR.em.t0 - 36) / 4, 1, 30) or nil      -- (it must come down now: staying up is no good plan any more)
  if FR.prop then      -- (K.yE for one whole level here, K.cs = its pull as an acceleration)
    local l, g, c, tau, a = FR.emLv(); K.up = clamp((S.clk - (FR.em.t0 or S.clk) - 40) / 10, 0, 8); K.r = min(l / max(S.press, 0.2) + max(S.V, 0) / a, 1.2); K.cs, K.tau, K.va = live and c or 0, tau, a; K.yE = K.yE * max(S.press, 0.2); K.pr = true
  end
  K.n = 0; K.on, K.tl, K.sR, K.s0 = FR.em.on, tl, sR, sin(rad(CFG.parkPitch)) + CFG.distPark.tail / tl
end
function FR.emFly(E)      -- how hard is the landing with this plan (m/s; attitude, bank and slip counted in)
  local P, K, h, V, g, th, q, el, t, dt = FR.emR, FR.emK, S.ra, max(S.V, 5), rad(S.fpa), S.pitch, S.q, FR.emK.ue, 0, (S.ra > 25) and 0.15 or 0.1
  local eE, eM, eD, a0, aE, pD, kD, kA, kB, vk0, cap, x = K.eE, K.eM, K.eD, K.a0, K.aE, K.pD, K.kD, K.kA, K.kB, K.vk, K.cap, K.x
  local b, v, r, w, ai, yE, yR, tl, s0, tJ, sR, full = K.b, K.v, K.r, K.w, K.ai, K.yE, K.yR, K.tl, K.s0, 0, K.sR, K.on; local eu, x0 = el, K.x0; local pr, u1, xv = K.pr, K.r, 0
  while t < 25 do
    local U = K.H - h; U = V * (1 + U * (K.k1 + U * K.k2))      -- speed x air pressure (as a share of the pressure up here)
    if pr then xv = min(V / K.va, 0.95); yE = K.yE * (1 - xv) * U / V; cap = K.cs * (1 - xv) * U / V end      -- (propellers: thrust and turning force of a full setting at this speed)
    local over = tl * (sin(rad(th)) - s0)      -- how far the tail reaches below the wheels
    if h <= over and tJ == 0 then tJ = max(-V * sin(g), 0.1) end
    do      -- bank and slip, flown by FR.emYaw and the ailerons
      local vk, B = U * vk0, aE * U
      if h - max(over, 0) < E.t then full = true end
      local u = min(sqrt((B + 3 * sR * vk) * abs(r)), 12); u = 2 * (clamp(-r, -u, u) - w) + pD * w
      local f = clamp((abs(r + P.bp * w) - P.b1) / P.b2, 0, 1); local f0 = f
      local c = min(x0 + (1 - x0) * E.w * yR / max(yE, 1) * vk * clamp(1 - (abs(r) - P.r1) * E.a, 0, 1), 1); if full and b + 0.4 * v < P.bx then local z = -V * sin(g) / P.vb; c = max(c * clamp(z, 0, 1), clamp(z - 0.5, 0, 1)) end
      if pr then c = c < 0.004 and 0.9 * xv or xv + c * (1 - xv); u1 = u1 + (c - u1) * min(1, dt / K.tau); x = max(u1 - xv, 0) / (1 - xv) else x = x + (c - x) * min(1, dt / P.lag) end; f = f * clamp((u - clamp(u, -P.ba * B, P.ba * B)) / (sR * vk), -8, 8) + (1 - f) * K.bL
      local st, y = 0.25 * vk * clamp(b, -12, 12), yE * max(x - x0, 0) / (1 - x0)
      v = v + (y - clamp(2.2 * (b - f) + 2.1 * v + y - st, -yR * vk, yR * vk) - st - 0.3 * v) * dt; b = b + v * dt
      u = clamp((u - sR * b * vk) / B, -1, 1); if FR.elvO then f0 = max(1 - abs(eu), f0); eu, u = FR.elv(eu, clamp(u, -f0, f0)) end; ai = ai + (u * B - ai) * min(1, dt / 0.25); w = w + (sR * b * vk + ai - pD * w) * dt; r = r + w * dt
    end
    local rs, rc = sin(rad(clamp(r, -75, 75))), cos(rad(clamp(r, -75, 75)))
    local al = clamp((th - deg(g) + b * rs) / rc, -60, 60)      -- with the wings banked by 30 degrees the slip and the turn take 2 to 3 degrees of nose each second: planes60/11 hit with 8 degrees less than planned
    do      -- pitch
      local e, A, tr = ((h > E.h) and E.d or E.u) - th, eE * U, deg(S.grav / V) * rs / rc
      local z = min(sqrt(2 * P.qa * A * abs(e)), P.qm); z = clamp(P.kt * e, -z, z) + clamp(tr * abs(rs), 0, 4)
      local s = eD * q + eM * U * (al - a0)
      el = el + (eu - el) * min(1, dt / 0.25); eu = clamp(((z - q) * P.kq + s) / A, -1, 1)
      q = q + (A * el - s) * dt; th = th + (q * rc - (tr + v) * rs) * dt
    end
    local a = rad(al); local sa, ca = sin(a), cos(a); local L = U * (kA + kB * sa)
    g = g + (L * ca * rc + cap * x * sa - S.grav * cos(g)) / V * dt
    V = max(V + (cap * x * ca - kD * U - L * sa - S.grav * sin(g)) * dt, 8)
    a = V * sin(g); h = h + a * dt; t = t + dt
    if h <= 0 then K.n = K.n + t / dt; return max(-a, tJ * P.tj, 0.8) + P.tw * max(th - 5, 0) + max(-0.5 - th, 0) + P.bw * max(abs(b) - P.bs, 0) + 0.5 * max(abs(r) - 8, 0) end
  end
  K.n = K.n + t / dt; return 1.5 + (K.up and (pr and K.up or K.up * clamp(h / K.H, 0, 2)) or 0) + max(-V * sin(g), 0) + P.bw * max(abs(b) - P.bs, 0) + 0.5 * max(abs(r) - 8, 0)      -- still up after 25 s: good (K.up: but not for ever)
end
-- All propellers dead: the same small flight without thrust, and so without slip; the wings come level at the speed the ailerons allow. It costs a third, so many more plans can be tried
function FR.emGl(E)
  local P, K, h, V, g, th, q, el, t, dt = FR.emR, FR.emK, S.ra, max(S.V, 5), rad(S.fpa), S.pitch, S.q, FR.emK.ue, 0, (S.ra > 25) and 0.15 or 0.1
  local eE, eM, eD, a0, kD, kA, kB, tl, s0, H, k1, k2, tJ, r = K.eE, K.eM, K.eD, K.a0, K.kD, K.kA, K.kB, K.tl, K.s0, K.H, K.k1, K.k2, 0, abs(K.r); local eu, dg = el, S.grav; local rr = min(r / 1.5, 12)
  while t < 25 do
    local U = H - h; U = V * (1 + U * (k1 + U * k2))
    local over = tl * (sin(rad(th)) - s0); if h <= over and tJ == 0 then tJ = max(-V * sin(g), 0.1) end
    r = max(r - rr * dt, 0); local rc, rs = 1, 0; if r > 1 then rc, rs = cos(rad(min(r, 75))), sin(rad(min(r, 75))) end
    local al = clamp((th - deg(g)) / rc, -60, 60)
    local e, A, tr = ((h > E.h) and E.d or E.u) - th, eE * U, deg(dg / V) * rs / rc
    local z = min(sqrt(2 * P.qa * A * abs(e)), P.qm); z = clamp(P.kt * e, -z, z) + clamp(tr * rs, 0, 4)
    local s = eD * q + eM * U * (al - a0)
    el = el + (eu - el) * min(1, dt / 0.25); eu = clamp(((z - q) * P.kq + s) / A, -1, 1)
    q = q + (A * el - s) * dt; th = th + (q * rc - tr * rs) * dt
    local a = rad(al); local sa = sin(a); local L = U * (kA + kB * sa)
    g = g + (L * cos(a) * rc - dg * cos(g)) / V * dt; V = max(V - (kD * U + L * sa + dg * sin(g)) * dt, 5)
    a = V * sin(g); h = h + a * dt; t = t + dt
    if h <= 0 then K.n = K.n + 0.35 * t / dt; return max(-a, tJ * P.tj, 0.8) + P.tw * max(th - 5, 0) + max(-0.5 - th, 0) + 0.5 * max(r - 8, 0) end
  end
  K.n = K.n + 0.35 * t / dt; return 1.5 + max(-V * sin(g), 0)
end
function FR.emBa() local _, _, _, _, aE, sR = FR.emKnow(); return clamp(aE * 80 * FR.sv / sR, FR.prop and 0.8 or 2, 15) end      -- degrees of slip that need all the ailerons
function FR.emAl() local r = rad(clamp(S.roll, -60, 60)); return (S.alpha - (S.beta or 0) * sin(r)) / cos(r) end      -- angle of attack of the wing (banked and slipping it is not pitch minus path)
function FR.emRr() return S.r - deg(S.grav * math.tan(rad(clamp(S.roll, -45, 45))) / max(S.V, 10)) end      -- yaw rate beyond that of the turn it is in
function FR.emEl(pt)      -- the elevator for it
  local P, vp = FR.emR, max(S.V, 15) * max(S.press, 0.2); local eE, eM, eD, a0 = FR.emKnow()
  local A, e = eE * vp, pt - S.pitch; local r = sqrt(2 * P.qa * A * abs(e)); r = clamp(P.kt * e, -min(r, P.qm), min(r, P.qm))
  r = r + clamp(deg(S.grav / max(S.V, 10)) * math.tan(rad(S.roll)) * sin(rad(abs(S.roll))), 0, 4)
  local u = ((r - S.q) * P.kq + eD * S.q + eM * vp * (FR.emAl() - a0)) / A + I.q.i
  if abs(u) < 1 or u * (r - S.q) < 0 then I.q.i = clamp(I.q.i + (r - S.q) * S.dt * P.kq * 0.3 / A, -0.4, 0.4) end
  FR.emU = clamp(u, -1, 1); return u
end
-- The bank with the ailerons, and what they cannot do with slip: one degree of it rolls a big aircraft with small ailerons as hard as they can push. An engine that stops in a
-- turn left it 6 degrees of slip, that rolled it on its back in 8 seconds. So the rudder makes the slip that rolls it level again.
function FR.emYaw()
  local P, Y, vp = FR.emR, FR.yf, max(S.V, 15) * max(S.press, 0.2); local vk = vp / (80 * FR.sv)
  local rr = FR.emRr()
  local _, _, _, _, aE, sR = FR.emKnow(); local B, pD = aE * vp, CFG.pDamp
  local e = (T.bank or 0) - S.roll; local pm = min(sqrt(2 * (0.5 * B + 1.5 * sR * vk) * abs(e)), 12); local x = 2 * (clamp(e, -pm, pm) - S.p) + pD * S.p
  local bc, f = clamp(-(x - clamp(x, -P.ba * B, P.ba * B)) / (sR * vk), -8, 8), clamp((abs(S.roll + P.bp * S.p) - P.b1) / P.b2, 0, 1)
  if not FR.em then local s = S.roll < 0 and -1 or 1; f = clamp((s * S.roll - max(s * (T.bank or 0), 0) + P.bp * s * S.p - FR.emQ.o1) / P.b2, 0, 1); if bc * s < 0 then f = 0 end end
  bc = f * bc - (1 - f) * (Y and FR.capOn and Y.s or 0) * (FR.emBL or 0); FR.emBc, FR.emW = bc, f      -- (nearly level: the slip that lets the rudder hold the most thrust)
  local E = FR.capOn and Y and Y.s and Y.s * (Y.E or Y.E0) * (FR.prop and select(2, FR.emLv()) or 1) * (FR.arm and select(2, FR.mix(clamp(Y.th or thrCmd, 0, 1))) or Y.th or thrCmd) or 0
  return -(2.2 * (bc - S.beta) + 2.4 * rr + E + 0.25 * S.beta * vk - 0.3 * rr) / ((Y and (Y.R or FR.emO() and Y.R0) or 6) * vk)
end
function FR.emOwn(E, phase, all)      -- wings level, plan, thrust, nose: every tick
  local P, Y, vk = FR.emR, FR.yf, S.V * max(S.press, 0.2) / (80 * FR.sv)
  T.bank = (phase == "APPROACH") and clamp(lnav(3), -3, 3) or 0; rollLaw(T.bank)
  local bA = FR.emBa(); FR.bMax, FR.emBL = 0.65 * bA, P.bl * bA
  if S.clk - (E.idT or -9) > 0.45 then E.idT = S.clk; E.X = FR.idNow() or E.X end      -- (now the elevator works hard and shows what it can do)
  yawLaw(0); FR.emSet(); FR.emPlan(E)
  local th, over = (S.ra <= E.p.h) and E.p.u or E.p.d, max((CFG.geom.tail + (CFG.tailSensBack or 0)) * (sin(rad(S.pitch)) - sin(rad(CFG.parkPitch))) - CFG.distPark.tail, 0)
  if all then setThrust(1, true); E.th = nil
  else
    E.th = th; local x0 = FR.emK.x0; local yE = FR.emK.yE; if FR.emK.pr then yE = yE * max(1 - S.V / FR.emK.va, 0.05) end; local c = min(x0 + (1 - x0) * E.p.w * FR.emK.yR / max(yE, 1) * vk * clamp(1 - (abs(S.roll) - P.r1) * E.p.a, 0, 1), 1)
    if S.ra - over < E.p.t and S.vs < 0 then E.on = true end
    if E.on and FR.emK.b + 0.4 * FR.emK.v < P.bx then c = max(c * clamp(-S.vs / P.vb, 0, 1), clamp(-S.vs / P.vb - 0.5, 0, 1)) end      -- (no more than it takes: with full thrust it bounced off and flew on sideways)
    -- What is left can be enough to climb for ever: 23 km high at 990 m/s, and never down. Faster than twice the approach speed no thrust, at 1.5 times all of it. Below 160 m a little more is
    -- allowed (the flare needs speed), but not everything: with full thrust again it dived at the ground, too fast to be held level in gusts
    local v2 = 2 * S.V * FR.vk() / max(CFG.Vapp, 1); c = c * max(clamp(4 - v2, 0, 1), clamp((160 - S.ra) / 40, 0, 1) * clamp(4.5 - v2, 0, 1))
    setThrust(c, true)
  end
  T.fpa, T.alpha = S.fpa, clamp(th - S.fpa, -8, 20); pitchLaw(th, T.alpha)
  -- elevons, and the wings are nearly level: the nose first (planes60/7 came down with half its elevator, the other half held 6 degrees of bank)
  if FR.elvO then local m, g = max(1 - abs(FR.emU), FR.emW), CFG.sign.roll or 1; if abs(surfCmd.roll) > m then setSurface("roll", clamp(surfCmd.roll * g, -m, m)) end end
end
function FR.emPlan(E)
  local P, h, try = FR.emO() and FR.emR or FR.emP, max(S.ra, 1), FR.emO() and FR.emFly or FR.emTry
  if FR.prop and P.ng and FR.deadN >= #ENG then try = FR.emGl end
  local best, bj = E.p, E.p and try(E.p) or 1e9; local up = try == FR.emFly and FR.emK.up
  if not best or up and up > 3 and S.ra > 60 and bj > up and S.clk - (E.re or -9) > 2 then E.re = S.clk      -- (it wants to come down and is still up: from time to time plans that are quite different)
    for _, d in ipairs({ -22, -12, -4, 3 }) do for _, f in ipairs({ 0.5, 0.8, 1.1 }) do for _, u in ipairs({ 9, 16 }) do
      local c = { d = d, h = h * f, u = u, t = 5 * (P.ts or 1), w = P.w0, a = P.a0 }; local J = P.V and FR.emK.n > 2 * P.sm and 1e9 or try(c); if J < bj then best, bj = c, J end
    end end end
  end
  -- Propellers: a few plans from all over in every tick as well. With small steps only it stayed with the first plan that came to its mind: nose up at 43 m until it stood still in the
  -- air (11 m/s on the ground, nose first), where the nose down for speed at once and one pull at the end gives 8
  if FR.prop and P.ng and (FR.deadN >= #ENG or bj > P.gj) then      -- (with thrust left the small steps land softer, as long as they find something)
    for _ = 1, P.ng do E.g = (E.g or 0) + 1; local g = E.g
      local c = { d = -36 + 42 * (g * 0.7549 % 1), h = h * 1.05 * (g * 0.5698 % 1), u = 3 + 17 * (g * 0.3247 % 1), t = 5 * (P.ts or 1), w = best.w, a = best.a }
      local J = try(c); if J < bj then best, bj = c, J end end
  end
  for _ = 1, E.p and P.n or FR.emO() and 0 or 24 do      -- (FR.emFly takes 2.3 times as long as FR.emTry: half as many, and at first only the ones above)
    if P.V and FR.emK.n > P.sm then break end      -- (steps of the small flights in one tick: a long glide takes four times as many as a short one, and there is time for it)
    E.i = (E.i or 0) + 1; local W = P.V or FR.emV; local v = W[(E.i - 1) % #W + 1]
    local f = (E.i % 5 == 0) and 2 or (E.i % 3 == 0) and 0.4 or 1
    local c = { d = clamp(best.d + v[1] * f, P.dm, 8), h = max(best.h + v[2] * f * h, 0), u = clamp(best.u + v[3] * f, 2, P.um), t = clamp(best.t + v[4] * f, 0, P.tm), w = P.w0 and clamp(best.w + (v[5] or 0) * f, 0, P.wm), a = P.w0 and clamp(best.a + (v[6] or 0) * f, 0, P.am) }
    if E.i % 4 == 0 then c.t = ({ 0, 4, 7, 10 })[E.i / 4 % 4 + 1] * (P.ts or 1) end      -- a short push does nothing, only a longer one shows what it is worth
    local J = try(c); if J < bj then best, bj = c, J end
  end
  E.p, E.j = best, bj
end
function FR.emTick(phase)
  local E = FR.em
  -- A propeller plane that touches with speed left takes off again: with the rollout begun at the first touch (rudder steering the wheels, no flare) it went up to 10 m and fell from there.
  -- So the landing goes on, without thrust and with a small sink, until the wheels stay down for a second or it is too slow to fly
  if FR.prop and CFG.profile and (S.onGround or E.td) then
    E.td = E.td or S.clk; E.gT = S.onGround and (E.gT or S.clk) or nil
    if S.ra > 8 then E.td, E.gT, E.on = nil, nil, nil
    elseif not (E.gT and (S.clk - E.gT > 1 or S.V < 0.8 * FR.vMin())) then
      T.bank = 0; rollLaw(0); yawLaw(0); setThrust(0)
      T.fpa = deg(asin(-min(FR.emQ.td, 0.6 + FR.emQ.tk * max(S.ra, 0)) / max(S.V, 8))); T.alpha = S.alphaFor(rad(clamp(T.fpa - S.fpa, -2.5, 6)))
      pitchLaw(max(T.fpa + T.alpha, CFG.parkPitch + 3, min(S.pitch - 2, 6)), T.alpha); return      -- (never onto the nose wheel, and no swing down to it)
    end
  end
  if S.onGround then
    M.phase = "ROLLOUT"; M.tdT = now(); M.td = nil; M.auto = false; FR.em = nil; FR.emTd = M.tdT; setThrust(0); msg("LANDED: ENGINE OUT"); return
  end
  if phase == "APPROACH" then setFlap(CFG.flapApp) end
  if FR.emO() then return FR.emOwn(E, phase, FR.deadN >= #ENG) end
  local bl = (S.ra < 60) and 3 or 8
  local b = (phase == "APPROACH") and lnav(bl) or clamp(wrap180(E.trk - S.trk) * 0.5, -bl, bl)
  T.bank = clamp(b, -bl, bl); rollLaw(T.bank); yawLaw(0)
  FR.bMax = FR.emP.bM
  local c, all = FR.thrCap or 1, FR.deadN >= #ENG
  local over = max((CFG.geom.tail + (CFG.tailSensBack or 0)) * (sin(rad(S.pitch)) - sin(rad(CFG.parkPitch))) - CFG.distPark.tail, 0)
  if not all then
    local L, x = E.st and FR.emS or FR.emL, 0; local th, a = FR.emLaw(L.D, L.k)
    th = clamp(th, (E.th or S.pitch) - L.sl * S.dt, (E.th or S.pitch) + L.sl * S.dt); E.th = th      -- (no jumps: the elevator went from stop to stop, and the nose swung through)
    -- sinking faster than the flare allows and nearly down: all the thrust there is, but for one second only. The nose is up, so it carries, and
    -- the slip needs longer than that to grow (after two seconds it was 25 degrees and rolled the plane)
    if S.vs < 0 and S.ra - over < min(-S.vs * L.bt, L.bh) and (E.bT or 0) < L.bm and abs(S.beta) < FR.emP.bx then x = clamp(-S.vs - L.v0 - L.k * max(S.ra - over, 0) - L.b0, 0, 1) end
    if x > 0.3 then E.bT = (E.bT or 0) + S.dt end
    -- not faster than for a landing: a rudder that holds a little more than expected let it speed up just above the ground, too fast to touch it,
    -- for minutes; and slower in the last 15 m, or it floats
    c = min(c, max((FR.nd or c) + ((CFG.Vapp - 14 * FR.sv * clamp(1 - S.ra / 15, 0, 1)) * FR.vk() - S.V) * 0.03 / FR.sv, 0))
    setThrust(c + (1 - c) * x, true)
    T.fpa, T.alpha = S.fpa, clamp(a, -8, 20); pitchLaw(th, T.alpha); return
  end
  E.th = nil; FR.emPlan(E); local P, up = FR.emP, S.ra <= E.p.h
  if S.ra - over < E.p.t and abs(S.beta) < P.bx then c = max(c, min(1, FR.capT((FR.capQ or 1) * S.V * max(S.press, 0.2) / (80 * FR.sv)))); c = c + (1 - c) * clamp((-S.vs - P.bv) / P.bd, 0, 1) end
  setThrust((FR.deadN >= #ENG) and 1 or c, true)      -- all dead: full power is asked for, so that an engine that comes back is noticed and pushes at once
  local th = up and E.p.u or E.p.d
  -- without any thrust and a crash whatever is tried: nose up and as long in the air as possible, an engine may come back
  if FR.deadN >= #ENG and E.j > 9 then th = 10 end
  T.fpa, T.alpha = S.fpa, clamp(th - S.fpa, -8, 20)
  pitchLaw(th, T.alpha)
end
-- Cruise speed. Owner: fuel is no problem, so cruise at full thrust (up to the top speed Vmo) and come back to the
-- normal speed only where it is needed: in time for a turn that would otherwise be too wide, before the descent,
-- for holds and for everything flown around an airport.
FR.set = loadT("/apset.txt", {})
FR.nrm = { bank = CFG.maxBank, Vmo = CFG.Vmo or 130, Vapp = CFG.Vapp }      -- without what the player changed
if FR.set.maxBank then CFG.maxBank = FR.set.maxBank end
CFG.Vmo = FR.set.Vmo or CFG.Vmo or 130
if FR.set.fast == nil then FR.set.fast = true end
-- The landing speed can be shifted a little (MORE > HOW IT FLIES). Kept as a difference (FR.set.dVapp) from what the computer
-- takes, which changes with the weight of the plane. Simulator, first aircraft: 6 % slower = 110 m shorter, sink 1.5 instead of
-- 1.0 m/s; 5 % faster = 80 m longer, 0.8 m/s. Outside that: a stall in a gust, or it lands on the nose wheel.
-- The speed really used (CFG.Vapp) is the normal one (FR.nrm.Vapp) and the difference for the runway it is going to. Set again all the time,
-- but not from the flare until it stands: what is learned there belongs to the speed it landed with.
FR.nrm.climbFpa, FR.nrm.descFpa = CFG.climbFpa, CFG.descFpa
-- ===== landing flaps =====
-- Flap bearings of their own (CFG.surfaces.flap, both wings alike). In this physics a flap is a piece of the wing that is tilted down: more lift at the
-- same angle of attack, and much more drag. How much depends on size, sails and on the angle set on the bearing, so it is measured, once: in the first
-- long level stretch after the controls were tuned they go down in five steps, and what the lift, the drag and the controls do is written down.
--   LEARN.fl = { F = {[level] = more lift, as an addition to CFG.liftA}, L = level for landing, why = why not }
-- While they are out CFG.liftA is that much higher: every law that asks for lift knows of it, so the nose goes down as they come out and it does not climb.
-- The approach is flown at the same angle of attack as without them, at most 12 % slower: should they not come out, it is still faster than it must be.
FR.A0 = CFG.liftA
FR.FLN = { 3, 6, 9, 12, 15 }
function FR.lfF(l)      -- more lift at level l
  local f = LEARN.fl and LEARN.fl.F; if not f or l <= 0 then return 0 end
  local i = min(floor(l / 3), 4); local a, b = i > 0 and f[i] or 0, f[i + 1] or 0; return a + (b - a) * (l / 3 - i)
end
function FR.lfL()      -- the level for landing, 0 = none
  local f = LEARN.fl; if not f or not CFG.surfaces.flap or FR.lfBad or FR.set.flL == 0 then return 0 end
  local L = f.L or 0      -- no more than the 12 % need (FR.lfDV): what is left over carried it 900 to 1300 m down the runway (strong flaps of symmetric sails)
  if L > 3 then local x = 0.592 * 73.3 * FR.sv / max(FR.nrm.Vapp, 1) * 0.136; for l = 3, L do if FR.lfF(l) >= x then L = l; break end end end
  return FR.set.flL == 1 and max(round(L / 2), 0) or L
end
function FR.lfDV()      -- how much slower it can come in
  if not CFG.surfaces.flap then return 0 end
  local l = (M.flapOvr and FR.flapEz == nil) and min(M.flapOvr, FR.lfL()) or FR.lfL(); if l < 1 then return 0 end
  local V = FR.nrm.Vapp; local x = 0.592 * 73.3 * FR.sv / max(V, 1)
  return max(round(V * min(1 - x / (x + max(FR.lfF(l), 0)), 0.12)), 0)
end
function FR.lfSay(s) msg(s); return s end
function FR.lfTick(dt)
  local ph, T, fl = M.phase, FR.lfT, LEARN.fl
  local L, want = FR.lfL(), 0; local half = max(round(L / 2), 0); local V9 = FR.vAt9 and FR.vAt9() or 0
  FR.lfWant = not fl and not T and ph == "AIR" and LEARN.tuned and FR.set.flL ~= 0
  if T then want = T.l
  elseif M.flapOvr then want = min(M.flapOvr, 15)
  elseif FR.syOn or FR.syUse then want = 0      -- a steep dive is worked out for the clean wing
  elseif ph == "TAKEOFF" then want = (S.V > V9 * 1.03 and S.ra > 40) and 0 or half
    -- fast enough to fly in under two seconds: they would only throw it up (real test: 20 degrees of climb for 14)
    if (FR.prop and FR.propGive and FR.propGive(V9 / 2, max(S.press or 1, 0.3)) or CFG.thrustMax) / max(S.mass, 1) * 2 > V9 then want = min(FR.lfLv, S.onGround and 0 or 15) end
  elseif ph == "APPROACH" then want = (S.V > 1.3 * CFG.Vapp * FR.vk()) and FR.lfLv or (S.V < 1.2 * CFG.Vapp * FR.vk() or S.ra < 120 * FR.sv) and L or half
  elseif ph == "FLARE" or ph == "ROLLOUT" then want = FR.lfLv
  elseif ph == "AIR" then want = (S.V < V9 * 1.03 and FR.lfLv > 0) and min(FR.lfLv, half) or 0 end
  -- both wings alike? Else the ailerons hold it: then they go up again, and it lands without
  local u = FR.lfAil(dt); FR.lfU = (FR.lfU or 0) + (u - (FR.lfU or 0)) * min(dt / 1.5, 1)
  -- (how much of that it uses with the flaps up: an aircraft that sways from side to side)
  if FR.lfLv == 0 and ph == "AIR" and not M.liftT then FR.lfUm = max(abs(FR.lfU), (FR.lfUm or 0) * (1 - dt / 90)) end; local um = min(FR.lfUm or 0, 0.5)
  if FR.lfLv > 0 and not S.onGround and not T and abs(FR.lfU) > 0.45 + um and S.p * (FR.lfU > 0 and 1 or -1) < 1.5 and FR.deadN == 0 then FR.lfUt = (FR.lfUt or 0) + dt
    if FR.lfUt > 0.6 and not FR.lfBad then FR.lfBad = true; if M.flapOvr then M.flapOvr = nil end; FR.lfSay("FLAPS UNEVEN: UP, LANDING WITHOUT") end
  else FR.lfUt = 0 end
  if FR.lfBad and ph == "PARKED" then FR.lfBad = nil end
  if FR.lfBad and not M.flapOvr then want = 0 end
  want = clamp(round(want), 0, 15)
  if want > FR.lfLv and not T and abs(FR.lfU) > 0.25 + um then want = FR.lfLv end      -- first see whether both wings follow
  if FR.lfLv ~= want then FR.lfC = (FR.lfC or 0) + dt
    if FR.lfC >= (FR.lfBad and 0.05 or 0.35) then FR.lfC = 0; FR.lfLv = FR.lfLv + (want > FR.lfLv and 1 or -1); FR.mixOut() end
  else FR.lfC = 0 end
  FR.lfA = (FR.lfA or 0) + (FR.lfLv - (FR.lfA or 0)) * min(dt / 0.3, 1)      -- (the bearing takes a moment)
  CFG.liftA = FR.A0 + (T and T.e or FR.lfF(FR.lfA))
end
function FR.vAt9() local p = max(S.press or 1, 0.2); return (S.mass * S.grav) / (p * liftNat(p) * (FR.A0 + CFG.liftB * sin(rad(9)))) end
function FR.lfAil(dt)      -- the aileron that a steady pull to one side costs: what is used to start and stop a roll is taken off
  if dt then local a = (S.p - (FR.lfP or S.p)) / max(dt, 0.02); FR.lfP = S.p; FR.lfPd = (FR.lfPd or 0) + (a - (FR.lfPd or 0)) * min(dt / 0.3, 1)
    local u = surfCmd.roll * (CFG.sign.roll or 1); FR.lfuF = (FR.lfuF or u) + (u - (FR.lfuF or u)) * min(dt / 0.45, 1) end      -- (as late as the measured roll rate)
  return clamp((FR.lfuF or 0) - (CFG.pDamp * S.p + (FR.lfPd or 0)) / max(CFG.ailEff * S.V * max(S.press, 0.2), 0.5), -1, 1)
end
function FR.lfMeas()      -- lift (as a number like liftA), drag (m/s2 of thrust), elevator, aileron: right now
  local cb = cos(rad(S.roll)); local a = rad(S.alpha / max(cb, 0.5)); local th = FR.prop and FR.propNow and FR.propNow() or thrCmd * CFG.thrustMax
  local L = S.mass * (S.grav * cos(rad(S.fpa)) + S.V * rad(S.fpaRate or 0)) / cb - th * sin(a)
  return L / (max(S.press, 0.2) * S.V * liftNat(S.press)) - CFG.liftB * sin(a), th / S.mass - S.grav * sin(rad(S.fpa)), surfCmd.pitch * (CFG.sign.pitch or 1), FR.lfAil()
end
-- the speed for trying the flaps: at the cruise speed of a fast aircraft strong ones braked it by 50 m/s, and no two steps had the same speed
function FR.lfVt() return max(1.25 * FR.nrm.Vapp * FR.vk(), FR.vMin() + 3 * FR.sv) end
function FR.lfTest()
  local T0 = T.bank
  local T, K = FR.lfT, FR.lfK
  local dest = PLAN.dest and AIRPORTS[PLAN.dest]
  local ok = M.phase == "AIR" and M.ap and not M.liftT and not M.gaT and not M.hold and not FR.tune and not M.flapOvr and FR.deadN == 0 and FR.clear() > (FR.hillOver() > 0 and 34 or 62) and abs(S.roll) < 4 and abs(T0 or 0) < 4
    and abs(S.vs) < max(1, 0.015 * S.V) and (M.lat ~= "LNAV" or (NAV.wpDist or 0) > S.V * 18 + 300) and not (M.lat == "LNAV" and dest and (NAV.dtg or 1e9) < S.V * 18 + 1.3 * CFG.fafDist + 1000)
  if not ok then FR.lfW = nil; return end
  if S.V > 1.05 * FR.lfVt() and not M.spdSelMode and M.athr == "SPD" and M.vert == "VNAV" then FR.lfSl, FR.lfW = S.clk, nil; return end
  if FR.lfSl then FR.lfSl = S.clk end
  FR.lfW = FR.lfW or S.clk; if S.clk - FR.lfW < 4 then return end
  FR.lfK = K or {}; FR.lfT = { l = 0, i = 0, t = S.clk, e = 0, c = {}, len = 4 * clamp(FR.sv, 1, 1.6) }; FR.lfWant = nil; msg("TRYING THE LANDING FLAPS")
end
function FR.lfRun()      -- every tick while they are tried
  local bk = abs(T.bank or 0); local T, K = FR.lfT, FR.lfK
  local bad = bk > 8 or M.phase ~= "AIR" or not M.ap or M.gaT or FR.deadN > 0 or FR.syOn or abs(S.roll) > 6 and T.i == 0
  local x, d, uP, uR = FR.lfMeas(); T.x = T.x and T.x + (x - T.x) * min(S.dt / 0.5, 1) or x; local B = T.b
  local ku = min(S.dt / 1.5, 1); T.u, T.w = (T.u or uR) + (uR - (T.u or uR)) * ku, (T.w or uP) + (uP - (T.w or uP)) * ku
  if B then T.e = clamp(T.x - B.x, -0.1, 0.4) end
  local t, c = S.clk - T.t, T.c; local sl = B and abs(T.l - (T.l0 or 0)) * 0.35 + 0.8 or 0.2
  if c.v0 and abs(S.V / max(c.v0, 1) - 1) > 0.04 then T.c = {}; c = T.c; T.t = S.clk - sl; t = sl end      -- it speeds up or slows down: this step from the beginning
  if t > sl then c.n = (c.n or 0) + 1; c.x, c.d, c.p, c.r = (c.x or 0) + x, (c.d or 0) + d, (c.p or 0) + uP, (c.r or 0) + uR; c.v0 = c.v0 or S.V; c.v = S.V; c.t0 = c.t0 or S.clk end
  local um = min(FR.lfUm or 0, 0.5); local why; if B then why = (abs(T.u - B.r) > 0.5 + um and S.p * (T.u > B.r and 1 or -1) < 1.5 or abs(S.roll) > 20) and "UNEVEN" or (abs(T.w) > 0.85 or abs(S.vs) > max(0.12 * S.V, 3)) and "PULL TOO HARD" or nil end
  local enough = bad and #K >= 3 and M.phase == "AIR" and M.ap and not M.gaT and FR.deadN == 0 and not FR.syOn
  if bad and not enough then FR.lfT, FR.lfW = nil, nil; FR.lfN = (FR.lfN or 0) + 1; if FR.lfN > 12 then LEARN.fl = { F = {}, L = 0, why = "NOT MEASURED" } end; msg("FLAPS: MEASURING GOES ON LATER"); return end      -- (what it has stays)
  if not enough and not why and t < (B and T.len + abs(T.l - (T.l0 or 0)) * 0.35 or T.len) then return end
  if B and not why and not enough then local P0 = K[T.i - 1]      -- what they give is only comparable at about the same speed: else one step back, a new reference there, and on
    if T.re then T.b = { x = c.x / c.n - (P0 and P0.x or 0), d = c.d / c.n - (c.v - c.v0) / max(S.clk - c.t0, 0.5) - (P0 and P0.d or 0), p = c.p / c.n - (P0 and P0.p or 0), r = c.r / c.n - (P0 and P0.r or 0), V = S.V }
      T.re = nil; T.l0, T.l = T.l, FR.FLN[T.i]; T.t = S.clk; T.c = {}; return
    elseif abs(S.V / max(B.V, 1) - 1) > 0.06 then T.re = true; T.l0, T.l = T.l, FR.FLN[T.i - 1] or 0; T.t = S.clk; T.c = {}; return end
  end
  if enough then K.stop = #K + 1; FR.lfW = nil
  elseif B then
    if why then K.stop, K.why = T.i, why
    else K[T.i] = { x = c.x / c.n - B.x, d = c.d / c.n - (c.v - c.v0) / max(S.clk - c.t0, 0.5) - B.d, p = c.p / c.n - B.p, r = c.r / c.n - B.r, V = S.V } end
  else T.b = { x = c.x / c.n, d = c.d / c.n - (c.v - c.v0) / max(S.clk - c.t0, 0.5), p = c.p / c.n, r = c.r / c.n, V = S.V }; T.x = T.b.x end
  local n, bx = #K, 0; for _, q in ipairs(K) do bx = max(bx, q.x) end      -- (past their best angle: a bearing that turns by 90 degrees pushes the wing down in the end)
  if n > 1 and K[n].x < 0.7 * bx then K.stop = n end
  if not K.stop and #K < 5 then T.i, T.re = #K + 1, nil; T.l0 = T.l; T.l = FR.FLN[T.i]; T.t = S.clk; T.c = {}; return end
  FR.lfT, FR.lfK, FR.lfSl = nil, nil, nil
  local F, L, top, end_ = {}, 0, 0, nil; why = K.why
  local V1 = FR.nrm.Vapp; local p = max(S.press, 0.3); local spare = max((FR.prop and FR.propGive(V1, p) or CFG.thrustMax) / S.mass - FR.need(V1, p) / S.mass, 0)
  for i = 1, 5 do local q = K[i]
    if not q then F[i] = F[i - 1] or 0
    else
      -- (the middle one of three: a nose that swings a little shows any elevator for a moment, a real pull grows from step to step)
      local p1, p3 = K[i - 1] and K[i - 1].p or 0, K[i + 1] and K[i + 1].p or q.p; local pm = max(min(p1, q.p), min(max(p1, q.p), p3))
      F[i] = clamp(q.x, -0.2, 0.4); q.D = q.d * V1 / max(q.V, 1)
      local w = abs(q.r) > 0.35 + um and "UNEVEN" or abs(pm) > 0.5 and "PULL TOO HARD" or q.D > 0.4 * spare and "TOO MUCH DRAG"
      if w then why = why or w; end_ = true elseif not end_ and F[i] > top * 1.08 + 0.002 then top = F[i]; L = FR.FLN[i] end
    end end
  if (F[2] < -0.012 or F[1] < -0.012) and top < 0.012 then why, L = "WRONG WAY ROUND", 0 elseif top < 0.012 then why, L = why or "TOO SMALL", 0 end
  LEARN.fl = { F = F, L = L, why = L == 0 and why or nil }; saveT("/fms_learn.txt", LEARN); FR.appC = nil
  msg(L > 0 and ("FLAPS TRIED: LANDING %d %% SLOWER"):format(round(100 * FR.lfDV() / max(FR.nrm.Vapp, 1))) or "FLAPS NOT USED: " .. why)
end
function FR.vapSync()
  if FR.vapWas and CFG.Vapp ~= FR.vapWas then FR.nrm.Vapp = CFG.Vapp end      -- typed in PRO, or fitted to another weight: the new normal one
  if not FR.vapNow or not (M.phase == "FLARE" or M.phase == "ROLLOUT") then
    local r = PLAN and PLAN.dest and AIRPORTS[PLAN.dest]
    local A1 = r and APP(r); FR.vapNow = A1 and A1.dV or FR.vapD(); FR.lfSub = (A1 and A1.stp or FR.syOn) and 0 or FR.lfDV()
  end
  CFG.Vapp = FR.nrm.Vapp + FR.vapNow - FR.lfSub; FR.vapWas = CFG.Vapp
end
-- on the final: nothing of the approach may change any more
function FR.late()
  if M.phase == "APPROACH" or M.phase == "FLARE" then return true end
  local w = not S.onGround and M.lat == "LNAV" and ROUTE and ROUTE[legIdx]; return w and (w.kind == "rwy" or w.kind == "faf" and (w.x - S.x) ^ 2 + (w.z - S.z) ^ 2 < 3000 ^ 2) or false
end
FR.setKey = { vclb = "vClb", vcrz = "vCrz", vdes = "vDes", clbang = "climbFpa", desang = "descFpa", gsstd = "gs", vr = "Vr", v2 = "V2", crzstd = "crzY" }
FR.SPD = { vClb = "CLIMB", vCrz = "CRUISE", vDes = "DESCENT" }
FR.ANG = { climbFpa = { "CLIMB ANGLE", 3, 9 }, descFpa = { "DESCENT ANGLE", 2, 5 } }
for k in pairs(FR.ANG) do if FR.set[k] then CFG[k] = FR.set[k] end end
-- takeoff speeds: when the nose comes up (Vr) and the speed of the first climb (V2). Limits as a share of the normal one
FR.TOS = { Vr = { "VR", 0.85, 1.25 }, V2 = { "V2", 0.85, 1.23 } }
FR.nrm.Vr, FR.nrm.V2 = CFG.Vr, CFG.V2
-- ===== OVERRIDE (off by itself): what the program would refuse becomes a warning, and the same order a second time is carried out =====
-- normal ends of a value, the outermost ones with OVERRIDE, and what may happen below and above the normal ones
FR.RKA = { gs = true, dV = true, vT = true, aim = true, ifDist = true, fafAgl = true, tch = true, patW = true }      -- what OVERRIDE lets out of its limits at one runway
-- A final shortened by the pilot and joined from the side: the turn onto it begins as early as this turn needs, so that it is lined up in time: 300 m and ten seconds before
-- the runway, one that rolls slowly earlier. (At 132 m/s in thin air the airliner turned 3.9 km wide, began 2 km before the line, and came 2.6 km past it.) Straight in it stays as short as he said
function FR.ifTurn(rw, a, q, id)
  if not FR.vAt or (S.mass or 0) <= 0 then return end
  local dx, dz = rwyDir(rw); local b = max(CFG.maxBank, 8); local t = rad(b)
  local v = 1.05 * max((CFG.Vapp + 8) * FR.airK(rw.elev), FR.vAt(FR.aLim(), pressAt(a.fafAlt + 20)) / math.cos(t))
  local R = v * v / (max(S.grav or 0, 5) * math.tan(t) * 0.9); local D, T, q8 = a.ifDist, 0, FR.rollT(b, v)      -- (one that rolls slowly swings past the line and needs longer to settle on it)
  local U = max(300 + 10 * v + 5 * v * clamp(q8 - 2, 0, 1) + 2.5 * v * max(q8 - 2, 0) + 4 * v * max(q8 - 4, 0), q8 > 2.7 and 1400 or 900)      -- (measured with twelve aircraft: agile ones are on the line after 800 m, slow rollers need 1400)
  if a.tfU or a.gs > 4.05 then U = max(U, a.fafDist + 3 * v) end      -- (down a steep path, or from the terrain line: lined up before it starts down. Later it was too high for the steep path)
  for _ = 1, 4 do
    local lx, lz = rw.x - dx * D - q.x, rw.z - dz * D - q.z; local L = max(sqrt(lx * lx + lz * lz), 1)
    local w = (a.via == "L" or a.via == "R") and 90 or min(deg(math.acos(clamp((lx * dx + lz * dz) / L, -1, 1))), 90); if w < 10 then T = 0; break end
    T = R * math.tan(rad(w / 2)) + v * q8
    D = max(a.ifDist, (a.stp and a.fafDist + 1500 or U) + T) end
  a.ifDist = D; FR.ifC = { id = id, D = D, T = T, v = v, R = R, q = q8, g = clamp(0.7 * U, 500, 1200) }      -- (g: not lined up this near: go round)
end
function FR.ifLO(a, risk)      -- (risk: also from below the terrain line) the shortest final at all: 300 m before the way down begins. That may begin lower than usual, but not below 40 m, nor below what a hill, the known terrain or a weak elevator needs, nor nearer than 600 m
  if a.vr then return a.cvD + 300 elseif a.stp then return a.fafDist + 300 end
  return min(a.fafDist, max(600, (max(40, a.obsNeed or 0, a.fafMin or 0, not risk and a.tfMin or 0) - a.tch) / a.tan - a.aim)) + 300 end
function FR.ifMin(r)      -- how long the final of this runway is by itself, the shortest one, the shortest from the usual height, whether a shorter one needs OVERRIDE, and the shortest with it
  if not r then return APPLIM.ifDist[1], APPLIM.ifDist[1] end
  local w, k, x = r.app, FR.set.risk, FR.ifX; local q = {}; for i, v in pairs(w or {}) do q[i] = v end; q.ifDist = 1
  r.app, FR.set.risk, FR.ifX, FR.ifQ = q, nil, nil, true; local ok, a = pcall(FR.APP0, r); r.app, FR.set.risk, FR.ifX, FR.ifQ = w, k, x, nil
  if not ok then return APPLIM.ifDist[1], APPLIM.ifDist[1] end
  return max(APPLIM.ifDist[1], round(a.ifDist)), math.ceil(FR.ifLO(a)), round((a.vr and a.cvD or a.fafDist) + 300), (a.vr or a.stp) and true or false, math.ceil(FR.ifLO(a, true))
end
function FR.vsTop(up)      -- the steepest climb, or descent, that is safe for this plane: the angle, m/s at this speed, the speed
  local g = up and min(CFG.climbFpa, FR.ANG.climbFpa[3]) or min(CFG.descFpa, FR.ANG.descFpa[3]) + 3; local V = S.onGround and CFG.Vcrz or max(S.V, 15)
  return g, max(floor(V * sin(rad(g)) * 10) / 10, 1), V end
function FR.lim(k, id)
  local n = FR.nrm
  if FR.TOS[k] then local q = FR.TOS[k]; return round(n[k] * q[2]), round(n[k] * q[3]), round(n[k] * 0.5), round(n[k] * 2), "TOO SLOW TO LIFT OFF, OR A STALL", "NEEDS MUCH MORE RUNWAY"
  elseif FR.ANG[k] then local q = FR.ANG[k]; return q[2], q[3], 0.5, 30, "VERY FLAT: HILLS MAY BE TOO HIGH", k == "climbFpa" and "SO STEEP IT MAY STALL" or "SO STEEP IT MAY GET TOO FAST"
  elseif k == "gs" then return APPLIM.gs[1], APPLIM.gs[2], 1, 20, "SO FLAT IT MAY HIT THE GROUND", "SO STEEP IT MAY HIT THE GROUND HARD"
  elseif k == "aim" then return APPLIM.aim[1], APPLIM.aim[2], 0, 2000, "", "MAY RUN OFF THE END"
  elseif k == "ifDist" then local lo, l1, _, hard, LO = FR.ifMin(id and AIRPORTS[id]); if not hard then lo = min(lo, l1) end; return lo, max(lo, APPLIM.ifDist[2]), LO or l1, 60000, hard and "TOO SHORT TO LINE UP: MAY MISS IT" or "UNDER THE TERRAIN LINE: MIND HILLS", "A VERY LONG WAY ROUND"
  elseif k == "fafAgl" then return APPLIM.fafAgl[1], APPLIM.fafAgl[2], 15, 600, "VERY LOW BEFORE THE RUNWAY", "THE AIR MAY BE TOO THIN THERE"
  elseif k == "tch" then return APPLIM.tch[1], APPLIM.tch[2], 0, 60, "", "LANDS MUCH FURTHER DOWN THE RUNWAY"
  elseif k == "patW" then return APPLIM.patW[1], APPLIM.patW[2], 300, 20000, "TOO NARROW TO TURN: MAY MISS IT", "A VERY LONG WAY ROUND"
  elseif k == "dVapp" or k == "dV" then local lo, hi = FR.vapLim(id and AIRPORTS[id] and APP(AIRPORTS[id]).gs); return lo, hi, -round(0.4 * n.Vapp), round(0.6 * n.Vapp), "SO SLOW IT MAY STALL ON FINAL", "IT MAY LAND ON THE NOSE WHEEL"
  elseif k == "maxBank" then return min(15, n.bank), FR.bankTop(), 3, 60, "WIDE TURNS: MAY MISS THE FINAL", "MAY LOSE HEIGHT IN TURNS"
  elseif k == "vmo" then return FR.spdLo(), 250, 5, 400, "SLOWER THAN IT FLIES: MAY STALL", "THE CONTROLS MAY GET TOO SHARP"
  elseif k == "vT" then return round(CFG.Vapp + 8), min(CFG.Vmo, 250), 3, 400, "SLOWER THAN IT FLIES: MAY STALL", "FASTER THAN ITS LIMIT (VMO)"
  elseif k == "rate" or k == "rfpa" then      -- how fast to the selected altitude: m/s, or the angle
    local up = (FR.M.altSel or 0) >= S.y; local g, v, V = FR.vsTop(up); local s = up and "SO STEEP IT MAY STALL" or "SO STEEP IT MAY GET TOO FAST"
    if k == "rfpa" then return 0.5, g, 0.5, 30, "", s end; return 0.5, v, 0.5, floor(V / 2), "", s
  elseif k == "vs" or k == "fpa" then      -- the same with a sign: - sinks
    local g, v, V = FR.vsTop(true); local g1, v1 = FR.vsTop(false); local a, b = "SO STEEP IT MAY GET TOO FAST", "SO STEEP IT MAY STALL"
    if k == "fpa" then return -g1, g, -30, 30, a, b end; return -v1, v, -floor(V / 2), floor(V / 2), a, b
  elseif FR.SPD[k] or k == "spd" then return FR.spdLo(), min(CFG.Vmo or 130, 250), 3, 400, "SLOWER THAN IT FLIES: MAY STALL", "FASTER THAN ITS LIMIT (VMO)" end
end
-- OVERRIDE by topics: FR.set.risk = the main switch, FR.set.ovN[topic] = stays inside its limits all the same
FR.OVL = { { "land", "RUNWAY REFUSED" }, { "takeoff", "TAKEOFF REFUSED" }, { "speed", "SPEEDS" }, { "vapp", "APPROACH SPEED" }, { "bank", "BANK" }, { "climb", "CLIMB AND DESCENT" }, { "alt", "ALTITUDE" }, { "gs", "GLIDESLOPE" }, { "final", "FINAL AND TOUCHDOWN" } }
FR.OVN = {}; for _, v in ipairs(FR.OVL) do FR.OVN[v[1]] = v[2] end
FR.OVK = { hyd = "takeoff", spd = "speed", vClb = "speed", vCrz = "speed", vDes = "speed", vmo = "speed", vT = "speed", Vr = "speed", V2 = "speed", flap = "speed", dV = "vapp", dVapp = "vapp", maxBank = "bank",
  climbFpa = "climb", descFpa = "climb", rate = "climb", rfpa = "climb", vs = "climb", fpa = "climb", alt = "alt", gs = "gs", ifDist = "final", fafAgl = "final", aim = "final", tch = "final", patW = "final", land = "land" }
function FR.ov(k)      -- may this value (or refusal) be overridden now? k: a name from FR.OVK, also as FR.ask gets it: "gs+CITY/36", "landCITY/36"
  local q = FR.set; if not q.risk then return false end; local n = q.ovN; if not n then return true end
  return not n[FR.OVK[k] or k:find("^land") and "land" or FR.OVK[k:match("^(%w+)[-+]") or ""] or k]
end
function FR.ask(k, s)      -- nil: go on (OVERRIDE is on, and this was ordered twice), else what to say
  if not FR.ov(k) then return s end
  local q, t = FR.rkQ, now()
  if q and q.k == k and t >= q.t and t - q.t < (q.ok and 30 or 20) then q.ok, q.t = true, t; return end
  FR.rkQ = { k = k, t = t }; return s .. ". AGAIN = GO"
end
function FR.over(k, v, id, no)      -- the same for a value; no = what to say without OVERRIDE
  local lo, hi, LO, HI, a, b = FR.lim(k, id); if v >= lo - 0.001 and v <= hi + 0.001 then return end
  if not FR.ov(k) then return no or "THAT IS THE LIMIT FOR THIS PLANE" end
  if v < LO - 0.001 or v > HI + 0.001 then return ("NOT EVEN WITH OVERRIDE: %g TO %g"):format(LO, HI) end
  return FR.ask(k .. (v < lo and "-" or "+") .. (id or ""), v < lo and a or b)
end
function FR.rkClamp(k, v, id) local lo, hi, LO, HI = FR.lim(k, id); if FR.ov(k) then lo, hi = min(lo, LO), max(hi, HI) end; return clamp(v, lo, hi) end
function FR.rkAdd(id)      -- this runway is landed on whatever speaks against it
  local z = FR.nfBad(id); if z then FR.nfSkip[z] = true; FR.nfUse(); for _, r in pairs(AIRPORTS) do r.hmK = nil end end
  FR.set.rk = FR.set.rk or {}; FR.set.rk[id] = true; saveT("/apset.txt", FR.set); FR.appC = nil
end
function FR.ovTidy()      -- everything that may not be overridden (any more) goes back inside the normal limits
  local q, M = FR.set, FR.M; local function c(k, s, id) if not s or FR.ov(k) then return s end; local lo, hi = FR.lim(k, id); return clamp(s, lo, hi) end
  M.rate, M.rateA = c("rate", M.rate), c("rfpa", M.rateA); if M.vert == "VS" then M.vsSel = c("vs", M.vsSel) elseif M.vert == "FPA" and not M.liftT then M.fpaSel = c("fpa", M.fpaSel) end
  if not FR.ov("land") then q.rk = nil end
  if q.Vmo then q.Vmo = c("vmo", q.Vmo); CFG.Vmo = q.Vmo end
  if q.maxBank and not FR.ov("maxBank") then q.maxBank = c("maxBank", q.maxBank); CFG.maxBank = q.maxBank; if CFG.profile then CFG.maxBank0 = max(FR.nrm.bank, CFG.maxBank) end end
  for _, k in ipairs({ "vClb", "vCrz", "vDes", "Vr", "V2", "climbFpa", "descFpa", "gs", "dVapp" }) do q[k] = c(k, tonumber(q[k])) end
  for k in pairs(FR.ANG) do CFG[k] = q[k] or FR.nrm[k] end; FR.tosPut()
  if M.spdSelMode then M.spdSel = c("spd", M.spdSel) end
  for id, r in pairs(AIRPORTS) do if r.app then for k in pairs(FR.RKA) do r.app[k] = c(k, tonumber(r.app[k]), id) end end end; saveApts()
end
function FR.ovPut() FR.appC = nil; saveT("/apset.txt", FR.set); FR.vapSync(); if FR.M.phase == "AIR" and PLAN.dest then FR.destNew = true end end
function FR.setRisk(on)
  if FR.late() then return "TOO LATE: ON FINAL APPROACH" end
  FR.set.risk = on or nil; FR.rkQ = nil; FR.ovTidy(); FR.ovPut()
  return on and (FR.set.ovN and FR.ovSay() or "OVERRIDE ON: WARNINGS CAN BE IGNORED") or "OVERRIDE OFF: NORMAL LIMITS AGAIN"
end
function FR.setOv(g, on)      -- one topic (nil = all of them): may OVERRIDE touch it?
  if FR.late() then return "TOO LATE: ON FINAL APPROACH" end
  local q = {}; for _, v in ipairs(FR.OVL) do local x = v[1]; if g == nil or g == x then q[x] = not on or nil else q[x] = FR.set.ovN and FR.set.ovN[x] or nil end end
  FR.set.ovN = next(q) and q or nil; FR.rkQ = nil; FR.ovTidy(); FR.ovPut()
  if not g then return on and "OVERRIDE MAY CHANGE EVERYTHING" or "EVERYTHING STAYS SAFE. NOW CHOOSE WHAT NOT" end
  return FR.OVN[g] .. (on and (FR.set.risk and ": LIMITS CAN BE IGNORED" or ": FREE WHEN OVERRIDE IS ON") or ": NORMAL LIMITS")
end
function FR.ovN() local n = 0; for _, v in ipairs(FR.OVL) do if not (FR.set.ovN and FR.set.ovN[v[1]]) then n = n + 1 end end; return n, #FR.OVL end
function FR.ovSay() local n, m = FR.ovN(); return "OVERRIDE IS " .. (FR.set.risk and "ON" or "OFF") .. (n < m and (", FOR %d OF %d"):format(n, m) or "") end
function FR.tosPut() for k, q in pairs(FR.TOS) do local n, v = FR.nrm[k], FR.set[k]; CFG[k] = v and round(FR.rkClamp(k, v)) or n end end
FR.tosPut()
function FR.spdOf(k)      -- the speed chosen for a part of the flight; nil = automatic
  local v = tonumber(FR.set[k]); if v and FR.ov(k) then return clamp(v, 3, 400) end; return v and clamp(v, FR.spdLo(), max(CFG.Vmo, FR.spdLo())) or nil
end
function FR.spdAuto(k) return (k == "vClb") and max(CFG.Vclb, FR.vMin()) or (k == "vDes") and FR.spdOf("vCrz") or FR.vCrzAuto() end
function FR.vCrzAuto()      -- what the computer would cruise at, in the air of the cruise altitude
  local p = pressAt(clamp(PLAN and PLAN.crz or CFG.crzAlt or 140, 0, CFG.ceiling)); local lo = max(CFG.Vcrz, min(FR.vAt(FR.aLim(), p), 160 * (FR.sv or 1)))
  local hi = FR.vAt(CFG.alphaCrz or -2, p); if FR.prop then hi = min(hi, 0.96 * (FR.propV(p) or 0)) end
  return FR.set.fast and clamp(hi, lo, max(CFG.Vmo, lo)) or lo
end
-- one setting of the whole plane: a speed (vClb vCrz vDes), an angle (climbFpa descFpa) or the usual glideslope (gs). v = nil: automatic.
-- Gives back what to say
-- the fastest it can hold level at the cruise altitude (faster, the wings lift so much that the nose would have to point down); higher up it is more
function FR.vCrzTop() local p = pressAt(clamp(PLAN and PLAN.crz or CFG.crzAlt or 140, 0, CFG.ceiling)); return max(min(FR.vAt(CFG.alphaCrz or -2, p), FR.prop and 0.96 * (FR.propV(p) or 0) or 1e9), CFG.Vcrz, FR.vAt(FR.aLim(), p)) end
function FR.setFly(k, v)
  local S1, A1 = FR.SPD[k], FR.ANG[k]
  if v and FR.ov(k) and (S1 or A1 or FR.TOS[k] or k == "gs" or k == "dVapp") then local e = FR.over(k, v); if e then return e end end
  if FR.TOS[k] then
    if FR.first then return "FIRST FLIGHT: IT FINDS THIS SPEED BY ITSELF" end
    if not S.onGround or M.phase == "TAKEOFF" or M.phase == "ROLLOUT" then return "ONLY BEFORE THE TAKEOFF" end
    local n, q = FR.nrm[k], FR.TOS[k]; if v then v = round(FR.rkClamp(k, v)); if v == round(n) then v = nil end end
    FR.set[k] = v; FR.tosPut(); saveT("/apset.txt", FR.set)
    return ("%s: %d m/s%s"):format(q[1], round(CFG[k]), v and "" or " (AUTO)")
  elseif k == "toThr" then
    if M.phase == "TAKEOFF" then return "NOT DURING THE TAKEOFF" end
    FR.set.toThr = v and "flex" or nil; saveT("/apset.txt", FR.set)
    return v and "T/O THRUST: FLEX WHEN THE RUNWAY IS LONG ENOUGH" or "T/O THRUST: ALWAYS FULL (TOGA)"
  elseif k == "crzY" then      -- one cruise altitude for every new trip instead of one that fits the distance
    FR.set.crzY = v and round(v) or nil; saveT("/apset.txt", FR.set)
    return v and ("NEW FLIGHT PLANS CRUISE AT Y %d"):format(round(v)) or "NEW FLIGHT PLANS: ALTITUDE FITS THE DISTANCE"
  end
  if S1 then
    if v then v = round(FR.rkClamp(k, v)) end
    FR.set[k] = v; saveT("/apset.txt", FR.set); 
    if v and k ~= "vClb" and v > FR.vCrzTop() + 1 then return ("%s SPEED %d: ONLY %d AT Y %d. FLY HIGHER"):format(S1, v, floor(FR.vCrzTop()), round(PLAN and PLAN.crz or CFG.crzAlt or 140)) end
    return S1 .. " SPEED: " .. (v and (v .. " m/s") or "AUTO")
  elseif A1 then
    if v then v = FR.rkClamp(k, round(v * 2) / 2); if v == FR.nrm[k] then v = nil end end
    FR.set[k] = v; CFG[k] = v or FR.nrm[k]; saveT("/apset.txt", FR.set); FR.destNew = (M.phase == "AIR" and PLAN.dest and not S.onGround) and true or FR.destNew
    return ("%s: %.1f deg%s"):format(A1[1], CFG[k], v and "" or " (NORMAL)")
  elseif k == "dVapp" then      -- the usual approach speed, as a difference from what the computer takes for the weight
    if FR.late() then return "TOO LATE: ON FINAL APPROACH" end
    local lo, hi = FR.vapLim(); if v == 0 then v = nil end
    if FR.ov(k) then lo, hi = -1e9, 1e9 end
    if v and v < lo then return "SLOWER IS NOT SAFE FOR THIS PLANE" elseif v and v > hi then return "FASTER IT WOULD LAND ON THE NOSE WHEEL" end
    FR.set.dVapp = v; saveT("/apset.txt", FR.set); FR.vapSync()
    return ("VAPP %d m/s%s"):format(round(FR.nrm.Vapp - (FR.lfSub or 0) + (v or 0)), not v and " (AUTO)" or v < 0 and ": SHORTER LANDING, A LITTLE HARDER" or ": NEEDS A LONGER RUNWAY")
  elseif k == "gs" then
    if FR.late() then return "TOO LATE: ON FINAL APPROACH" end
    if v then v = FR.rkClamp("gs", round(v * 10) / 10) end
    FR.set.gs = v; saveT("/apset.txt", FR.set); if M.phase == "AIR" and PLAN.dest then FR.destNew = true end
    return "STANDARD GLIDESLOPE: " .. (v and ("%.1f deg"):format(v) or "AUTO")
  end
end
-- one setting of one runway: gs (glideslope), dV (approach speed, a difference), vT (speed limit for the arrival) or any other value of the approach.
-- v = nil: automatic. Gives back what to say, and true if it was taken
function FR.appSet(id, k, v)
  local r = AIRPORTS[id]; if not r then return id and "NO RUNWAY " .. id or "NO DESTINATION CHOSEN" end
  if PLAN.dest == id and k ~= "maAlt" and FR.late() then return "TOO LATE: ON FINAL APPROACH" end      -- (that height is only used at a go-around)
  local L = APPLIM[k]; r.app = r.app or {}
  if v and FR.ov(k) and FR.RKA[k] and not (k == "gs" and v > L[2] and FR.set.ext) then local e = FR.over(k, v, id); if e then return e end end
  FR.appC = nil; if k == "gs" then r.app.sd = nil end
  if k == "gs" and v and v > L[2] and FR.set.ext then r.app.sd = round(clamp(v, 12, 45)); v = nil      -- a very steep one
  elseif k == "gs" and v then v = FR.rkClamp(k, round(v * 10) / 10)
  elseif k == "dV" and v then local lo, hi = FR.vapLim(); v = FR.ov(k) and FR.rkClamp(k, round(v)) or clamp(round(v), lo, hi)
  elseif k == "vT" and v then v = FR.rkClamp(k, round(v))
  elseif v and (k == "aim" or FR.ov(k) and FR.RKA[k]) then v = FR.rkClamp(k, v, id)
  elseif k == "maAlt" and v then v = round(clamp(v, r.elev + CFG.gearOffset + 50, CFG.ceiling - 10))
  elseif k == "ifDist" and v then local lo = FR.lim(k, id); v = clamp(v, lo, max(lo, L[2]))
  elseif L and v then v = clamp(v, L[1], L[2]) end
  if k == "cv" or k == "cvA" then r.app = r.app or {}; if v ~= r.app[k] then r.clr = nil; r.tn = r.tops and #r.tops or 0 end; if FR.unkOk == id then FR.unkOk = nil end end      -- another way in: other hills
  r.app[k] = v; if k == "cv" or k == "cvA" then FR.hillFit(r) end; if r.app and next(r.app) == nil then r.app = nil end
  saveApts(); if PLAN.dest == id and M.phase == "AIR" and k ~= "vT" and k ~= "maAlt" then FR.destNew = true end
  FR.vapSync(); local a = APP(r)
  if k == "gs" then
    if r.app and r.app.sd then
      if not a.stp and a.stNo == "WAIT" then return id .. ": STEEP APPROACH SAVED, WORKING OUT THE WAY DOWN" end
      if not a.stp then return id .. (a.stNo == "HEIGHT" and ": NO ROOM UNDER THE CEILING FOR THAT" or a.stNo == "SHORT" and ": RUNWAY TOO SHORT FOR THAT" or ": NOT POSSIBLE WITH A BEND"), true end
      return ("%s GLIDESLOPE: %d deg%s"):format(id, a.stp.g, a.stp.g < r.app.sd - 0.5 and " IS THE MOST UNDER THIS CEILING" or ", THEN AN EARLY PULL-UP"), true end
    if v and a.gs > v + 0.05 then return ("GLIDESLOPE %.1f: THE %s NEEDS IT"):format(a.gs, a.gsWhy or "RUNWAY"), true end
    return ("%s GLIDESLOPE: %s%.1f deg"):format(id, v and "" or "AUTO, ", a.gs), true
  elseif k == "dV" then return ("%s VAPP: %s%d m/s"):format(id, v and "" or "AUTO, ", round(a.vapp)), true
  elseif k == "ifDist" and a.gsT and not a.fafLow then return ("STEEPER, %.1f\176: STAYS ABOVE THE TERRAIN LINE"):format(a.gs), true
  elseif k == "ifDist" and a.fafLow then return "COMES IN LOWER THAN USUAL: MIND HILLS", true
  elseif k == "vT" then return ("%s ARRIVAL: %s"):format(id, v and ("MAX " .. v .. " m/s") or "NO SPEED LIMIT"), true end
  return id .. " APPROACH SAVED", true
end
function FR.normal()      -- all speeds and angles of the plane as they were at the start (those of single airports stay)
  if FR.late() then return "TOO LATE: ON FINAL APPROACH" end
  local q = FR.set; q.Vmo, q.maxBank, q.dVapp, q.fast, q.ext = nil, nil, nil, true, nil
  q.vClb, q.vCrz, q.vDes, q.climbFpa, q.descFpa, q.gs, q.Vr, q.V2 = nil, nil, nil, nil, nil, nil, nil, nil; q.crzY = nil; saveT("/apset.txt", q); FR.tosPut()
  CFG.maxBank, CFG.Vmo, CFG.climbFpa, CFG.descFpa = FR.nrm.bank, FR.nrm.Vmo, FR.nrm.climbFpa, FR.nrm.descFpa; FR.vapSync()
  if M.phase == "AIR" and PLAN.dest then FR.destNew = true end
  if CFG.profile then CFG.maxBank0 = FR.nrm.bank; FR.fit() end
  return "SPEEDS, ANGLES AND BANK ARE NORMAL AGAIN"
end
-- Extended limits (off unless the pilot wants them): what the autopilot MAY do when hills leave no other way in. Steeper than 10 degrees with an early
-- pull-up, bends at 33 degrees of bank, harder pulls. On an airliner the pilot may do that by hand, its autopilot does not
function FR.setExt(on)
  if on and CFG.profile then return "EXTENDED LIMITS: NOT FOR THIS AIRCRAFT YET" end
  if FR.late() then return "TOO LATE: ON FINAL APPROACH" end
  FR.set.ext = on or nil; if not on and (FR.set.maxBank or 0) > 30 then FR.set.maxBank = 30; CFG.maxBank = 30 end
  saveT("/apset.txt", FR.set); if M.phase == "AIR" and PLAN.dest then FR.destNew = true end
  return on and "EXTENDED LIMITS: USED WHEN HILLS NEED THEM" or "NORMAL LIMITS"
end
function FR.isNormal() local q = FR.set; return not (q.Vmo and q.Vmo ~= FR.nrm.Vmo or q.maxBank and q.maxBank ~= FR.nrm.bank or q.dVapp or q.fast == false
  or q.vClb or q.vCrz or q.vDes or q.climbFpa or q.descFpa or q.gs or q.Vr or q.V2 or q.crzY or q.ext) end
-- the room a landing needs goes with the square of the speed; what is learned is kept as at the normal speed
function FR.vapX(v) return FR.nrm and ((v or CFG.Vapp) / max(FR.nrm.Vapp, 1)) ^ 2 or 1 end
pcall(FR.vapSync)
-- The fastest sensible speed in this air. Lift grows with speed, so flying level faster means a lower nose; below
-- alphaCrz the wings would have to be held down. Thin air moves the limit up: higher = faster. Also never above Vmo.
function FR.thrNow() return thrCmd end
function FR.vAt(alpha, pr)        -- the speed at which this air carries the plane level at that angle of attack
  local p = max(pr or S.press or 1, 0.2)
  return (S.mass * S.grav) / (p * liftNat(p) * (CFG.liftA + CFG.liftB * sin(rad(alpha))))
end
-- Thin air: the same lift needs more speed (what a pilot sees as constant indicated airspeed). Never command less
-- than the speed that keeps the angle of attack at alphaClb, or the climb and the stall protection fight each other.
-- Never limited by the pilot's own top speed: with Vmo at 85 the plane sank 250 m in a turn at 600 (real flight 2026-12-22).
-- Capped at 160 (scaled) only because the lift value is learned and could be off.
-- How quickly this aircraft can change its bank decides how sharply it may be steered: turning commands that come
-- faster than it can roll make it weave across the line (random-aircraft test, 2026-12-22)
function FR.turnW(b)            -- heading loop speed, 1/s
  local V = max(S.V, 8)
  local pss = clamp(CFG.ailEff * V * max(S.press or 1, 0.3) / max(CFG.pDamp, 0.02), 0.2, G.pmax)      -- steady roll rate at full aileron
  if FR.xNow and FR.xNow < 400 then b = min(b or 20, max(FR.xNow / 25, 5, abs(S.roll))) end      -- close to the line only small banks are flown, and those are quick
  local tau = 0.6 * (b or 20) / pss + 0.5 / max(CFG.pDamp, 0.1)
  return min((FR.xNow and FR.xNow < 400) and 22 / V or 11 / V, 0.45 / tau)
end
function FR.rollT(b, v)      -- seconds until a turn has really begun (at speed v, else the present one)
  local pss = clamp(CFG.ailEff * max(v or S.V, 8) * max(S.press or 1, 0.3) / max(CFG.pDamp, 0.02), 0.2, G.pmax)
  return min(0.5 * b / pss + 0.5 / max(CFG.pDamp, 0.1), 8)
end
function FR.ktrk(b) if not CFG.profile and M.lat ~= "LOC" then return G.Ktrk end return FR.turnW(b) * max(S.V, 8) / 11 end
function FR.xtkD(d, b) if not CFG.profile then return (M.lat == "LOC") and 700 * max(1, S.V / 95) or d end      -- (400 made the real plane swing +-15 m around the centreline, 2026-12-22)
  return max(d * clamp(FR.sv, 0.3, 1), ((M.lat == "LOC" or FR.inB) and 2 + (clamp(1 + 0.45 / max(CFG.pDamp, 0.02), 2, 4) - 2) * clamp(1 - (FR.xNow or 0) / 60, 0, 1) or 3) * S.V / FR.turnW(b)) end      -- FR.xNow: distance from the line, set by LNAV
-- the highest angle of attack (and the steepest turn) the elevator can hold with some of its travel left over
function FR.aLim()
  if not CFG.elCv then return CFG.alphaClb or 9 end
  return clamp((0.55 * CFG.elEff + CFG.elCv) / CFG.elMa, 2, CFG.alphaClb or 9)
end
function FR.bankLim()
  if not (CFG.elCv and CFG.qDamp and CFG.qDamp > 0) then return CFG.maxBank0 end
  local V = max(CFG.Vcrz, 10); local q = 0.35 * CFG.elEff * V * 0.85 / CFG.qDamp      -- pitch rate from a third of the elevator
  return round(clamp(deg(sqrt(q * V / (11 * 57.3))), 8, CFG.maxBank0))
end
function FR.bankTop()      -- the most that can be asked for by hand
  local t = FR.set.ext and FR.ext.bank or 30; if not CFG.profile then return t end
  local b = CFG.maxBank0; CFG.maxBank0 = t; t = max(FR.bankLim() or t, min(15, FR.nrm.bank)); CFG.maxBank0 = b; return t
end
-- An elevator that stays near its stop cannot turn the nose any further: this is the angle of attack it can hold, whatever was
-- assumed about its strength. The speed keeps the plane inside these angles (nose-up stop: faster, nose-down stop: slower).
-- What was seen fades away again within a minute, so a moment of full elevator costs nothing.
function FR.elTick(dt)
  local E = FR.elS or { u = 0, a = S.alpha, n = 0 }; FR.elS = E
  E.u = E.u + (surfCmd.pitch * (CFG.sign.pitch or 1) - E.u) * min(dt / 1.5, 1); E.a = E.a + (S.alpha - E.a) * min(dt / 1.5, 1)
  E.n = abs(E.u) > 0.8 and E.n + dt or 0
  if E.hi then E.hi = E.hi + 0.1 * dt; if E.hi > 12 then E.hi = nil end end
  if E.lo then E.lo = E.lo - 0.1 * dt; if E.lo < -3 then E.lo = nil end end
  if E.n > 3 and E.u > 0 then E.hi = min(E.hi or 99, max(E.a - 0.3, 1)) elseif E.n > 3 then E.lo = max(E.lo or -99, E.a + 0.3) end
  if E.hi and E.lo and E.lo > E.hi - 0.6 then local m = (E.hi + E.lo) / 2; E.hi, E.lo = m + 0.3, m - 0.3 end
end
function FR.elV(Vt)      -- (the speed for an angle: from the lift there is right now, not from what the wings are believed to give)
  local E = FR.elS; if not E or FR.capOn then return Vt end
  local function v(a) return S.V * (CFG.liftA + CFG.liftB * sin(rad(E.a))) / (CFG.liftA + CFG.liftB * sin(rad(a))) end
  if E.lo then Vt = min(Vt, v(E.lo)) end
  if E.hi then Vt = max(Vt, min(v(E.hi), 1.3 * FR.vMin())) end
  return Vt
end
function FR.vMin() return min(FR.vAt(FR.aLim()), 160 * (FR.sv or 1)) end
-- the same in a turn: the wings carry 1/cos(bank) of the weight
function FR.vTurn(b) return min(FR.vAt(FR.aLim() + ((FR.aLim() >= 9) and (FR.set.ext and FR.ext.a or 2) or 0)) / cos(rad(min(abs(b or 0), 45))), 170 * (FR.sv or 1)) end
function FR.vMaxLevel() local lo = max(CFG.Vcrz, FR.vMin()); return max(clamp(min(FR.vAt(CFG.alphaCrz or -2), FR.prop and FR.propV() or 1e9), lo, max(CFG.Vmo, lo)), FR.ov("spd") and max(FR.spdOf("vCrz") or 0, FR.spdOf("vDes") or 0) or 0) end
-- ===== what propellers can do =====
-- Their thrust gets less the faster they fly and the thinner the air is, so they have a top speed, a steepest climb and a top height of their own.
function FR.propK0() local p = pressAt(CFG.groundY + CFG.gearOffset); local s = FR.propGive(0, p, true); return 43200 * (S.mass or CFG.mass or 2106) / CFG.ref.mass / s end      -- CFG.thrK standing on the ground
function FR.propUp(V, p) return deg(asin(clamp((0.96 * select(2, FR.propGive(V, p)) - FR.need(V, p)) / (S.mass * S.grav), -0.9, 0.9))) end      -- climb angle at full power, speed held
function FR.propV(p)      -- the fastest it can fly level; nil = not at all
  p = p or S.press or 1; local C, k, clk = FR.prC, round(p * 50), S.clk or 0
  if not C or clk - C.t > 5 or clk < C.t or C.n ~= FR.deadN then C = { t = clk, n = FR.deadN }; FR.prC = C end
  if C[k] == nil then
    local a, v, d = 0, nil, 0.5 * max(FR.sv, 0.3); for _, e in ipairs(ENG) do a = max(a, e.a0) end
    for x = a, max(0.97 * FR.vAt(FR.aLim(), p), 4), -d do if FR.propUp(x, p) >= 0 then v = x; break end end      -- (slower the wings do not carry it)
    C[k] = v or false
  end
  return C[k] or nil
end
function FR.propBest(p)      -- steepest climb between the lowest speed and the cruising speed: angle, speed
  local lo = FR.vAt(FR.aLim(), p) * 1.04; local b, bv = -90, lo
  for i = 0, 8 do local v = lo + (max(CFG.Vcrz, lo) - lo) * i / 8; local g = FR.propUp(v, p); if g > b then b, bv = g, v end end
  return b, bv
end
function FR.propTop()      -- the height up to which it still climbs a little
  if not (FR.prop and FR.ceil0 and (S.mass or 0) > 0) then return end
  if not LEARN.known then CFG.ceiling, AIR.ceil = FR.ceil0, FR.ceil0; return end      -- never flown: how fast it must be to fly is not known, so neither is this
  local c = CFG.groundY + 25
  for y = c + 5, FR.ceil0, 5 do if FR.propBest(pressAt(y)) < 0.8 then break end; c = y end
  FR.prLow = c < CFG.groundY + 50 or nil; c = min(FR.ceil0, max(c, CFG.groundY + 45))
  if FR.prCeil and FR.prCeil ~= c and abs(FR.prCeil - c) < 8 then c = min(FR.prCeil, FR.ceil0) end      -- (what is learned in flight moves it a little all the time)
  FR.prCeil = c; CFG.ceiling = c; AIR.ceil = c
end
function FR.propFit(ac)
  local p = pressAt(CFG.groundY + CFG.gearOffset); local tau = 0
  for _, e in ipairs(ENG) do tau = max(tau, e.tau) end
  FR.prKv = clamp(0.6 / max(tau, 0.1), 0.35, 1)      -- big propellers follow slowly: a gentler hand on the speed
  FR.prC = nil; FR.propTop(); if not LEARN.known then FR.prWeak = nil; return end
  local b, vb = FR.propBest(p); FR.prWeak = (b < 1.5 or FR.prLow) and b or nil
  local top = FR.propV(pressAt(clamp(CFG.crzAlt or 140, CFG.groundY, CFG.ceiling))) or 0; local lo = FR.vAt(FR.aLim(), p) * 1.03
  if not ac.Vcrz then CFG.Vcrz = round(max(min(CFG.Vcrz, 0.94 * top), lo)) end
  if not ac.Vdes then CFG.Vdes = round(max(min(CFG.Vdes, 0.94 * top), lo)) end
  if not ac.Vclb then CFG.Vclb = round(clamp(vb, lo, max(CFG.Vclb, lo))) end
  if not ac.Vapp then FR.nrm.Vapp = round(max(min(FR.nrm.Vapp, 0.94 * (FR.propV(p) or 0)), lo)); FR.vapWas = nil; FR.vapSync() end
  -- climbs are planned (hills, room to the cruise altitude) with what it can do
  FR.prClb = FR.prClb or { CFG.climbFpa, CFG.hillFpa or 12 }
  local up = max(0.85 * b, 0.5); FR.nrm.climbFpa = min(FR.prClb[1], up); CFG.climbFpa = min(FR.set.climbFpa or FR.prClb[1], up); CFG.hillFpa = min(FR.prClb[2], max(0.95 * b, 0.5))
end
function FR.propRun()      -- how much longer the takeoff roll is than with engines whose thrust stays the same
  local function run(f) local v, x, vt, dt = 0, 0, CFG.V2, 0.1; for _ = 1, 1200 do local a = f(v) - 0.2 * v; if v >= vt then return x end; if a < 0.15 then return x + (vt - v) * vt / 0.3 end; v = v + a * dt; x = x + v * dt end return x end
  local p, m = pressAt(CFG.groundY + CFG.gearOffset), S.mass; local u = 43200 / CFG.ref.mass
  return clamp(run(function(v) return min(FR.propGive(v, p, true) / m, u) end) / max(run(function() return u end), 1), 1, 8)
end
-- ===== fitting the laws to the aircraft =====
-- Everything below was tuned on one aircraft whose wings carry it at 73 m/s with 9 degrees angle of attack. For any
-- other one: FR.sv = how much faster (or slower) it flies than that one. Speeds go with sv, distances with sv^2 (same
-- bank, same acceleration), and the control gains with how strongly its surfaces answer.
FR.sv = 1
-- A slow aircraft needs less room: with the distances of the first one (final from 9 km, side leg 4.5 km, 12 km round after a go-around) an aircraft flying 20 m/s took
-- 27 minutes for one circuit. FR.dk = the share of them it gets: its turns (speed squared), 45 s to settle on the final, and what its heading loop needs. 1 for anything faster
FR.dk = 1
function FR.dkL() return FR.dk < 1 and clamp(12 * S.gs, 800 * FR.dk, 800) or 800 end      -- how gently it comes onto the extended centreline, in metres
function FR.dkFit(ac)
  if ac.ifDist then return end
  local V = S.V; S.V = CFG.Vcrz; local D = 3 * CFG.Vcrz / FR.turnW(CFG.maxBank); S.V = V
  FR.dk = clamp(max(FR.sv ^ 2, 45 * CFG.Vapp / 6500, 1.2 * D / 6500, CFG.Vapp ^ 2 / (max(S.grav or 0, 5) * math.tan(rad(max(CFG.maxBankApp or 15, 8)))) * 2.4 / 4500), 0.1, 1)
  if FR.dk < 1 then APPLIM.ifDist[1], APPLIM.patW[1] = max(1000, round(30 * FR.dk) * 100), max(300, round(15 * FR.dk) * 100) end      -- (what may be set by hand)
end
FR.V0 = { Vr = 48, V2 = 65, Vclb = 85, Vcrz = 85, Vdes = 85, Vapp = 88 }
FR.D0 = { aimDist = 80, flareH = 20, fafDist = 2500, ifDist = 9000 }
function FR.gains()
  local g, g0 = CFG.gains, CFG.gains0
  local kr = clamp(CFG.ref.ailEff * 65 / (CFG.ailEff * CFG.Vref), 0.05, 12)
  local ke = clamp(CFG.ref.elEff * 65 / (CFG.elEff * CFG.Vref), 0.05, 12)
  local kq = g0.Kq * ke * 1.5
  -- an aircraft that strongly wants to keep its own angle of attack needs a firmer hand, or it swings up and down by
  -- itself every half minute: twice the elevator that a degree of angle of attack costs, up to a rate loop of 2/s
  kq = max(kq, min(2.0 * CFG.elMa / CFG.elEff / g0.Kth, 2.0 / (CFG.elEff * CFG.Vref)))
  g.Kp, g.Kpi, g.Kq, g.Kqi = g0.Kp * kr, g0.Kpi * kr, kq, kq * 0.5
end
function FR.fit()
  if not CFG.profile then return end
  FR.appC = nil      -- (everything the approach is worked out from may change now)
  local ac = loadT("/aircraft.txt", {})
  local p0 = pressAt and pressAt(68) or 0.97
  local v9 = (S.mass * S.grav) / (p0 * liftNat(p0) * 0.592)
  FR.sv = clamp(v9 / 73.3, 0.15, 4)
  CFG.Vr, CFG.V2 = FR.nrm.Vr, FR.nrm.V2
  for k, v in pairs(FR.V0) do if not ac[k] then CFG[k] = round(v * FR.sv) end end
  if FR.A0 > 0.48 and not ac.Vapp then CFG.Vapp = min(CFG.Vapp, round(v9 * clamp(0.592 / (FR.A0 + CFG.liftB * 0.0243), 1.06, 1.2))) end      -- (much lift without an angle: any faster it would come in nose down and float)
  FR.nrm.Vr, FR.nrm.V2 = CFG.Vr, CFG.V2; FR.tosPut()
  for k, v in pairs(FR.D0) do if not ac[k] then CFG[k] = round(v * clamp(FR.sv ^ 2, 0.12, 4)) end end
  if not ac.Vapp then FR.nrm.Vapp = CFG.Vapp end; FR.vapWas = nil; FR.vapSync()
  if not ac.flareH then CFG.flareH = max(20 * FR.sv, 8) end
  if not ac.Vmo and not FR.set.Vmo then CFG.Vmo = round(clamp(130 * FR.sv, 1.5 * CFG.Vclb, 220)) end
  CFG.maxBank0 = CFG.maxBank0 or CFG.maxBank; CFG.maxBank = FR.ov("maxBank") and FR.set.maxBank or min(FR.set.maxBank or CFG.maxBank0, FR.bankLim()); CFG.maxBankApp = min(20, CFG.maxBank)
  -- weak elevators: normal speed must leave them some travel
  local va = v9 * 0.592 / (FR.A0 + CFG.liftB * sin(rad(max(FR.aLim() - 2, 1)))); if not ac.Vcrz then CFG.Vcrz = max(CFG.Vcrz, round(va)); CFG.Vclb = max(CFG.Vclb, CFG.Vcrz); CFG.Vdes = max(CFG.Vdes, CFG.Vcrz) end
  CFG.Vref = 65 * FR.sv; CFG.massG = S.mass * S.grav
  -- room to line up: a sluggish aircraft gets a longer straight before the descent
  if not ac.ifDist then local V = S.V; S.V = CFG.Vcrz; local D = 3 * CFG.Vcrz / FR.turnW(CFG.maxBank); S.V = V
    CFG.ifDist = max(CFG.ifDist, round(CFG.fafDist + 2.2 * D)) end
  FR.dkFit(ac)
  FR.gains(); thrApply(CFG.thrScale); if FR.prop then FR.propFit(ac) end
  -- (a choice made for another weight, or before the first flight with the speeds of another aircraft: 5 less than 17 was shown as 12, and the step back was refused)
  if FR.set.dVapp then local lo, hi = FR.vapLim(); local d = clamp(FR.set.dVapp, lo, hi); if d ~= FR.set.dVapp then FR.set.dVapp = d ~= 0 and d or nil; FR.vapSync() end end
  -- distances never flown on this aircraft: those of the first one, scaled with the speed
  FR.lperfFit()
end
function FR.lperfFit()
  for k in pairs(LPERF.def or {}) do
    local f = (k == "roll" or k == "rollS") and FR.sv or FR.sv ^ 2
    if k == "to" and FR.prop and LEARN.known then f = f * FR.propRun() end
    if LDEF[k] then LPERF[k] = { round(LDEF[k] * clamp(f, 0.05, 6)) } end
  end
end
function FR.setLift(N)          -- first liftoff of an unknown aircraft: its weight tells what the wings give
  N = min(N, FR.nTop or N); FR.nTop = nil
  local p0 = max(S.press or 1, 0.3)
  for i = 8, 20 do NP[i] = clamp(N, 3, 20000) end
  LEARN.NP = NP; LEARN.known = true; saveT("/fms_learn.txt", LEARN); FR.fit()
end
FR.wowFree = LEARN.wFree; if CFG.profile and LEARN.wFree then FR.wow.seenGnd = true end
FR.tw = CFG.profile and (CFG.steerSign or 1) < 0      -- main wheels ahead of the centre of gravity, the tail stands on a wheel of its own
FR.first = CFG.profile and not LEARN.known          -- never flown: the takeoff finds the flying speed by itself

-- ===== learning how the aircraft answers its controls =====
-- Rates are compared with what the surfaces, the angle of attack and the damping should have done to them over the
-- last second (sums instead of derivatives, so noise hardly matters):
--   pitch rate change = a * sum(elevator * V * p) - m * sum(alpha * V * p) - d * sum(q) + c * sum(V * p)
--   roll rate change  = a * sum(aileron * V * p) - b * sum(p) - k * sum(roll) + c * t
-- Checked on 142 000 lines of real flight: pitch explained to 88 %, the same numbers from every stretch.
do
local function solve(A, b)
  local n = #b
  for i = 1, n do
    local pv = i; for r = i + 1, n do if abs(A[r][i]) > abs(A[pv][i]) then pv = r end end
    A[i], A[pv] = A[pv], A[i]; b[i], b[pv] = b[pv], b[i]
    if abs(A[i][i]) < 1e-12 then return nil end
    for r = i + 1, n do local f = A[r][i] / A[i][i]; for c = i, n do A[r][c] = A[r][c] - f * A[i][c] end; b[r] = b[r] - f * b[i] end
  end
  local x = {}
  for i = n, 1, -1 do local v = b[i]; for c = i + 1, n do v = v - A[i][c] * x[c] end; x[i] = v / A[i][i] end
  return x
end
function FR.newFit(n) local o = { n = n, A = {}, b = {}, yy = 0, w = 0 }; for i = 1, n do o.A[i] = {}; o.b[i] = 0; for j = 1, n do o.A[i][j] = 0 end end; return o end
local function addFit(o, x, y) for i = 1, o.n do for j = 1, o.n do o.A[i][j] = o.A[i][j] + x[i] * x[j] end; o.b[i] = o.b[i] + x[i] * y end; o.yy = o.yy + y * y; o.w = o.w + 1 end
local function endFit(o)        -- values, their uncertainty for the first one, share explained
  if o.w < 12 then return nil end
  local function cp() local A = {}; for i = 1, o.n do A[i] = {}; for j = 1, o.n do A[i][j] = o.A[i][j] end end; return A end
  local b = {}; for i = 1, o.n do b[i] = o.b[i] end
  local x = solve(cp(), b); if not x then return nil end
  local sse = o.yy; for i = 1, o.n do sse = sse - x[i] * o.b[i] end
  local e1 = {}; for i = 1, o.n do e1[i] = (i == 1) and 1 or 0 end
  local c = solve(cp(), e1); if not c then return nil end
  return x, sqrt(max(c[1], 0) * max(sse, 0) / max(o.w - o.n, 1)), 1 - sse / max(o.yy, 1e-9)
end
FR.id = { buf = {}, ue = 0, ua = 0, s = { 0, 0, 0, 0, 0, 0, 0 }, pit = FR.newFit(4), rol = FR.newFit(4), t = 0 }
function FR.idTick()
  local D, T = FR.id, FR.tune
  if not (CFG.profile or T) then return end
  if (M.phase ~= "AIR" and M.phase ~= "APPROACH") or S.ra < (FR.prop and FR.em and CFG.profile and FR.emQ.idh or 15) or not FUEL.hydOk then D.buf = {}; return end
  local dt = min(S.dt, 0.3); local k = 1 - math.exp(-dt / 0.25)         -- the surfaces follow their signal in about 0.25 s
  local ue, ua = FR.elv(surfLvl.pitch / 15 * (CFG.sign.pitch or 1), surfLvl.roll / 15 * (CFG.sign.roll or 1)); D.ue = D.ue + (ue - D.ue) * k; D.ua = D.ua + (ua - D.ua) * k
  local vp = S.V * S.press; local s = D.s
  s[1] = s[1] + D.ue * vp * dt; s[2] = s[2] - (FR.emO() and FR.emAl() or S.alpha / max(cos(rad(S.roll)), 0.7)) * vp * dt; s[3] = s[3] - S.q * dt
  s[4] = s[4] + D.ua * vp * dt; s[5] = s[5] - S.p * dt; s[6] = s[6] - S.roll * dt; s[7] = s[7] + vp * dt; if CFG.profile then s[8] = (s[8] or 0) - (S.beta or 0) * vp / (80 * FR.sv) * dt end
  local B = D.buf
  B[#B + 1] = { S.t, S.q, S.p, s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8] }
  while S.t - B[1][1] > 1.05 do table.remove(B, 1) end
  local o = B[1]; local Tw = S.t - o[1]
  if Tw < 0.75 or S.t - D.t < 0.24 then return end
  D.t = S.t
  ue = (s[1] - o[4]) / max(s[7] - o[10], 1e-6)      -- mean elevator in this window
  local E = D.ex or { n = 0, m = 0, v = 0 }; D.ex = E; E.n = E.n + 1; local d0 = ue - E.m; E.m = E.m + d0 / E.n; E.v = E.v + d0 * (ue - E.m)
  addFit(D.pit, { s[1] - o[4], s[2] - o[5], s[3] - o[6], s[7] - o[10] }, S.q - o[2])
  if CFG.profile and o[11] then      -- how hard do the ailerons roll it, and a degree of slip? (needed when an engine stops; the guess from the size was wrong by up to 3)
    local R, k = D.sl or { 0, 0, 0, 0, 0 }, FR.deadN > 0 and 0.97 or 0.98; D.sl = R
    if FR.deadN == 0 then R.q = nil elseif not R.q then R.q = true; R[2], R[3], R[4], R[5] = 0, 0, R[1] * (D.aE or CFG.ailEff), 0 end      -- (flying straight says nothing about the slip)
    local x1, x2, y = s[4] - o[7], s[8] - o[11], S.p - o[3] - CFG.pDamp * (s[5] - o[8])
    R[1], R[2], R[3], R[4], R[5] = R[1] * k + x1 * x1, R[2] * k + x1 * x2, R[3] * k + x2 * x2, R[4] * k + x1 * y, R[5] * k + x2 * y
    local a, c, d, e = R[1] + 30, R[3] + 5, R[4] + 30 * CFG.ailEff, R[5] + 5; local q = a * c - R[2] * R[2]
    D.aE, D.sR = clamp((d * c - R[2] * e) / q, 0.15 * CFG.ailEff, 6 * CFG.ailEff), clamp((a * e - R[2] * d) / q, 0.1, 3)
  end
  if T then addFit(D.rol, { s[4] - o[7], s[5] - o[8], s[6] - o[9], Tw }, S.p - o[3]) end
  -- quiet flying says little about the elevator: the pitch values are taken over only when they are certain
  if D.pit.w >= 240 and not T then FR.idTake(false) end
end
function FR.idTake(roll)
  local D, txt = FR.id, {}
  -- the start value is an estimate from the size; on a real aircraft the ailerons turned out 7 times as strong (2026-12-22)
  local lim = roll and 12 or 4
  local function mix(old, new) return clamp(new, old / lim, old * lim) end
  local x, sd, r2 = endFit(D.pit)
  -- an elevator held at its stop all the time tells nothing about its strength (a weak one came out 30 times too strong)
  local E = D.ex; D.ex = nil; if CFG.profile and E and sqrt(E.v / max(E.n, 1)) < 0.03 then x = nil end
  if x and x[1] > 0 and sd < 0.12 * x[1] and r2 > 0.5 and x[2] > 0 then
    CFG.elEff = mix(CFG.elEff, x[1]); CFG.elMa, CFG.elCv = x[2] * CFG.elEff / x[1], x[4] * CFG.elEff / x[1]
    CFG.qDamp = clamp(x[3], 0.02, 20); LEARN.mdl = LEARN.mdl or {}; LEARN.mdl.qDamp = CFG.qDamp; LEARN.mdl.elEff, LEARN.mdl.elMa, LEARN.mdl.elCv = CFG.elEff, CFG.elMa, CFG.elCv; txt[#txt + 1] = "PITCH"
  end
  D.pit = FR.newFit(4)
  if roll then
    x, sd, r2 = endFit(D.rol)
    if x and x[1] > 0 and sd < 0.15 * x[1] and r2 > 0.5 then
      CFG.ailEff = mix(CFG.ailEff, x[1]); CFG.pDamp = clamp(x[2] * CFG.ailEff / x[1], 0.02, 20)      -- limited together: their ratio is the roll rate
      LEARN.mdl = LEARN.mdl or {}; LEARN.mdl.ailEff, LEARN.mdl.pDamp = CFG.ailEff, CFG.pDamp; txt[#txt + 1] = "ROLL"
    end
    FR.id.last = { x, sd, r2 }
    D.rol = FR.newFit(4)
  end
  if #txt > 0 then FR.fit(); FR.gains(); LEARN.mdl.t = now(); saveT("/fms_learn.txt", LEARN) end
  return table.concat(txt, " + ")
end
-- All it has seen of its elevator so far, together with what was known before (the less it has seen, the more that counts: 5 seconds after its first takeoff the
-- fit alone said 8 degrees for the highest angle of attack, planes60/22 can do 26)
function FR.idNow()
  local F, x0, P = FR.id.pit, FR.emX(), FR.emR
  for _, sd in ipairs({ 0.5, 0.1 }) do      -- (no sensible damping: then the usual one)
    local A, b = {}, {}
    for i = 1, 4 do A[i] = {}; for j = 1, 4 do A[i][j] = F.A[i][j] end; local l = P.fw / (P.fs * (i == 3 and sd or 1) * x0[i]) ^ 2; A[i][i] = A[i][i] + l; b[i] = F.b[i] + l * x0[i] end
    local x = solve(A, b); if x and x[1] > 0.2 * x0[1] and x[2] > 0.2 * x0[2] and x[3] > 0.1 * x0[3] and x[4] > 0 then return x end
  end
  -- Propellers, first flight: the guess for the elevator is 2 to 9 times too weak, and what it has done in the first climb does not yet show four numbers (a damping below zero came
  -- out, and the guess was kept until 3 seconds before the ground). Damping and the angle it flies by itself as guessed then, only the two strong ones from the flight
  if FR.prop then
    local A, a0, d = F.A, x0[4] / x0[2], x0[3]; local l1, l2 = P.fw / (P.fs * x0[1]) ^ 2, P.fw / (P.fs * x0[2]) ^ 2
    local x = solve({ { A[1][1] + l1, A[1][2] + a0 * A[1][4] }, { A[1][2] + a0 * A[1][4], A[2][2] + 2 * a0 * A[2][4] + a0 * a0 * A[4][4] + l2 } },
      { F.b[1] - d * A[1][3] + l1 * x0[1], F.b[2] + a0 * F.b[4] - d * (A[2][3] + a0 * A[3][4]) + l2 * x0[2] })
    if x and x[1] > 0.2 * x0[1] and x[2] > 0.2 * x0[2] then return { x[1], x[2], d, x[2] * a0 } end
  end
end
end
if LEARN.mdl and CFG.profile then for _, k in ipairs({ "elEff", "elMa", "elCv", "ailEff", "pDamp", "qDamp" }) do CFG[k] = tonumber(LEARN.mdl[k]) or CFG[k] end end
-- TUNE: half a minute of small, quick bank and pitch changes in level flight, then the laws are set from the answers
function FR.tuneStart()
  if M.phase ~= "AIR" or not M.ap or M.liftT or FR.clear() < (FR.hillOver() > 0 and 32 or FR.prop and 42 or 60) or abs(S.roll) > 6 or abs(S.fpa) > 2 then return FR.prop and "TUNE: FLY STRAIGHT AND LEVEL ABOVE 42 M FIRST" or "TUNE: FLY STRAIGHT AND LEVEL ABOVE 60 M FIRST" end
  FR.tune = { t0 = now() }; FR.id.pit, FR.id.rol, FR.id.buf, FR.id.ex = FR.newFit(4), FR.newFit(4), {}, nil
  return "TUNING: SMALL BANK AND PITCH CHANGES, 30 S"
end
-- a new aircraft measures itself: on the first long, straight, level stretch, without being asked
-- (once more after the update to 3.5.18: until 3.5.16 the time came from the real clock, and on a slow server the controls seemed up to four times too weak. The rolling was never put
-- right by itself. LEARN.mdl.ck = measured by the clock of the game. Not with learning switched off: then the values stay as they are)
function FR.again() local m = LEARN.mdl; return LEARN.tuned and m and not m.ck and FR.lrn() or false end
function FR.autoTune()
  if not CFG.profile or LEARN.tuned and not FR.again() or FR.tune or (FR.atN or 0) >= 4 then return end
  local ok = M.phase == "AIR" and M.ap and not M.liftT and not M.gaT and not M.hold and FR.clear() > (FR.hillOver() > 0 and 34 or 62) and abs(S.roll) < 4 and abs(S.vs) < max(1, 0.015 * S.V)
    and (M.lat ~= "LNAV" or (NAV.wpDist or 0) > S.V * 34 + 600)
  if not ok then FR.atT = nil; return end
  FR.atT = FR.atT or S.clk
  if S.clk - FR.atT < 6 then return end
  FR.atT = nil; FR.atN = (FR.atN or 0) + 1
  local r = FR.tuneStart(); if FR.tune then msg("GETTING TO KNOW THE CONTROLS: 30 S") else msg(r) end
end
function FR.tuneTick()          -- returns extra bank and extra pitch
  local T = FR.tune; if not T then return 0, 0 end
  local t = now() - T.t0
  -- A propeller out: the slip that holds the others rolls it as well, and the roll damping came out at 0.11 instead of 0.27. With that it steered so gently that four engines with one
  -- stopped never got onto the final (40 m beside it each time, round and round, 25 minutes) - and it was kept for all later flights. So only the elevator is looked at, and the rest next time
  local one = FR.prop and CFG.profile and FR.deadN > 0; if one and not T.one then T.one = true; if t < 16 then T.t0 = now() - 16; t = 16; FR.id.pit, FR.id.ex = FR.newFit(4), nil end end
  if M.phase ~= "AIR" or not M.ap or S.ra < 40 or abs(S.roll) > 32 then FR.tune = nil; msg("TUNING STOPPED"); return 0, 0 end
  if M.gaT or M.phase == "APPROACH" then FR.tune = nil; return 0, 0 end
  if t > 30 then
    local was = string.format("%.4f/%.4f", CFG.elEff, CFG.ailEff)
    local r = FR.idTake(not one); FR.tune = nil; LEARN.tuned = not one and #r > 0 or LEARN.mdl and not LEARN.mdl.ck and LEARN.tuned or nil; if one then FR.atN = 4 end
    local m = LEARN.mdl; if m and not one then m.n = (m.n or 0) + 1; if r:find("PITCH") and r:find("ROLL") or m.n >= 3 then m.ck, m.n = 1, nil end end; saveT("/fms_learn.txt", LEARN)
    msg(#r > 0 and ("TUNED: " .. r) or "TUNING: NO CLEAR ANSWER"); return 0, 0
  end
  local b = (t < 16) and ((floor(t / 2) % 2 == 0) and 10 or -10) or 0
  local e = (t >= 17 and t < 29) and ((floor((t - 17) / 1.5) % 2 == 0) and 2 or -2) or 0
  return b, e
end
function FR.crzSpeed(bankLim)
  local w = ROUTE[legIdx]
  local slow = max(CFG.Vcrz, FR.vMin())
  if FR.deadN > 0 or not (FR.set.fast or FR.set.vCrz) or not w or M.hold or M.gaT or w.kind == "faf" or w.kind == "rwy" or w.kind == "ma" then return slow end
  local V, dec = FR.vMaxLevel(), CFG.crzDec or 2.5
  -- a radar in the nose sees 256 m: over land not yet known the plane must be slow enough to use that warning
  if FR.noseR and FR.mapNew() then return slow end
  local vTop = V
  local function cap(Vend, dist) V = min(V, sqrt(Vend * Vend + 2 * dec * max(0, dist - S.V * 3))) end
  local gt = (S.grav or 11) * math.tan(rad(bankLim or CFG.maxBank))
  local ax, az, dAcc = S.x, S.z, 0
  FR.slowFor = nil
  -- still turning towards the next point: it can only be reached if it lies outside the turning circle, whose radius
  -- grows with the square of the speed (circle through a point d away and phi off the nose: R = d / (2 sin phi))
  local dB = sqrt((w.x - S.x) ^ 2 + (w.z - S.z) ^ 2)
  local phi = abs(wrap180(deg(atan2(w.x - S.x, -(w.z - S.z))) - S.trk))
  if phi > 12 and dB > 200 then
    local vt = sqrt(0.8 * gt * dB / (2 * sin(rad(min(phi, 90)))))
    if vt < V then V = max(vt, slow); FR.slowFor = "TURN TO " .. (w.name or "") end
  end
  for k2 = legIdx, #ROUTE do
    local B, C = ROUTE[k2], ROUTE[k2 + 1]; if not C then if not (B.hold or B.spd) then break end; C = B end      -- (a hold at the very end: it came in 25 m/s too fast, and its circle was 9 km wide)
    local l1 = sqrt((B.x - ax) ^ 2 + (B.z - az) ^ 2); dAcc = dAcc + l1
    local l2 = sqrt((C.x - B.x) ^ 2 + (C.z - B.z) ^ 2)
    local Vend, lead, why
    if B.spd then Vend, lead, why = B.spd, 0, "SPEED AT " .. (B.name or "")
    elseif B.hold then Vend, lead, why = slow, B.hold.orb and FR.orbR(B) + 1.5 * slow * slow / gt or 0, "HOLD"
    elseif B.kind == "if" or B.kind == "faf" or (B.kind == "pat" and (C.kind == "if" or C.kind == "pat")) then Vend, lead, why = slow, 1500, "APPROACH"
    else
      -- a turn: how fast can it be flown and still end on the next leg?
      local c1 = (k2 == legIdx and NAV.crs) or deg(atan2(B.x - ax, -(B.z - az)))
      local dpsi = abs(wrap180(deg(atan2(C.x - B.x, -(C.z - B.z))) - c1))
      local tn = math.tan(rad(min(dpsi, 150) / 2))
      lead = clamp(0.45 * min(max(l1, 800), l2), 300, 9000)
      if tn > 0.02 then Vend = max(sqrt(lead * gt / tn), slow); why = "TURN AT " .. (B.name or "") end
    end
    if Vend and Vend < V then
      local v0 = V; cap(Vend, dAcc - lead)
      if V < v0 - 1 then FR.slowFor = why end
    end
    if B.spd or B.hold or B.kind == "if" or dAcc > 12000 then break end
    ax, az = B.x, B.z
  end
  return clamp(V, min(slow, V), vTop)
end
-- --------------------------------------------- ground steering helper ---
FR.pull, FR.pullK = { i = 0, t = 0 }, 2
local function steerToLine(rw, steerGain, xtkK)
  -- centerline tracking for runway rw ({x,z,crs})
  local dx, dz = rwyDir(rw)
  local px, pz = S.x - rw.x, S.z - rw.z
  local xtk = px * (-dz) + pz * dx
  NAV.locDev = xtk
  -- aim at the centreline a fixed time ahead (3 s, at least 19 m): 3 degrees per metre standing still, 0.26 at
  -- 74 m/s. The old fixed 3 deg/m asked for 15 degrees of intercept at takeoff speed and made the plane weave
  -- (28 m off the centreline at liftoff on the built runway, 2026-12-21).
  local want = rw.crs - clamp(xtk * 57.3 / max(19, S.V * 3), -15, 15) * (xtkK or 1)
  local herr = wrap180(want - S.hdg)
  -- the nose swings on after the wheel is centred (takeoff from the built runway, 2026-12-21: 6 degrees askew at
  -- the start became 12 degrees the other way at 74 m/s): steer on where the nose will be in 0.6 s
  local s = clamp((herr - clamp(S.r * 0.6, -8, 8)) * (steerGain or G.Ksteer), -1, 1)
  if S.V > 15 then s = s * min(1, (15 / S.V) ^ 1.5) end
  -- A rolling plane pulls to one side all the time (this one to the right, by 0.4 to 0.8 degrees a second: 74 real takeoffs and landings). Steered only by how
  -- far it is off, it ends where both cancel out, 10 to 18 m beside the line at liftoff. So what it takes to go straight is found and held, as a pilot does.
  -- It is kept from one roll to the next; the nose wheel (while it is on the ground) and the rudder share it.
  local R = FR.pull; if S.clk - R.t > 1 or S.clk < R.t then R.t = S.clk end
  if S.onGround and S.V > 12 then R.i = clamp(R.i + clamp(herr * 0.06 - S.r * 0.12, -0.3, 0.3) * FR.pullK * (S.clk - R.t), -0.6, 0.6) end; R.t = S.clk
  local k = S.onGround and clamp((S.V - 12) / 20, 0, 1) or 0      -- (in the air nothing pulls)
  setSteer(clamp(s + R.i * 0.1 * k, -1, 1))
  -- rudder: heading error + yaw-rate damping
  setSurface("yaw", clamp(herr * 0.06 - S.r * 0.12 + R.i * k, -0.8, 0.8))
  return xtk, herr
end

-- -------------------------------------------------- engage helpers -------

-- known runway (with a length) the plane is standing on, facing along it: id, runway, metres left ahead
local function rwyUnder(latMax, hdgMax)
  local bi, br, brem, bl
  for id, rw in pairs(AIRPORTS) do
    if rw.len and abs(wrap180(S.hdg - rw.crs)) < (hdgMax or 25) then
      local dx, dz = rwyDir(rw)
      local along = (S.x - rw.x) * dx + (S.z - rw.z) * dz
      local lat = (S.x - rw.x) * (-dz) + (S.z - rw.z) * dx
      lat = abs(lat)      -- (of two side by side the nearer one; of two in the same place the one with more room)
      if lat < (latMax or 40) and along > -80 and along < rw.len and (not br or lat < bl - 8 or lat < bl + 8 and rw.len - along > brem) then
        bi, br, brem, bl = id, rw, rw.len - max(along, 0), lat
      end
    end
  end
  return bi, br, brem
end; FR.rwyUnder = rwyUnder
local function startTakeoff(force, dry)      -- dry: only look, change nothing: gives back what a takeoff now would be refused or warned with
  local function no(s) if dry then return s end; if s then msg(s) end end
  if not FUEL.hydOk then if dry or not FR.ov("hyd") then return no("NO CONTROL POWER - takeoff refused") end; local e = FR.ask("hyd", "CONTROLS HAVE NO POWER: IT WILL CRASH"); if e then return no(e) end end
  if FR.prop then for i, e in ipairs(ENG) do if not e.w and not e.find() then return no("SPEED CONTROL OF PROPELLER " .. i .. " NOT FOUND") end end end
  if not S.onGround then return no("not on ground") end
  local vt = not force and FR.ao and FR.aoAll("veto", "takeoff"); if vt then return no(vt) end
  -- what the self-test found: said once, the same command again within 20 s goes. Only a missing control surface refuses
  local sw, never = FR.stWarn()
  if sw and dry then return sw end
  if never and FR.ov("hyd") then never = nil; sw = sw .. ". AGAIN = GO" end
  if sw and not force and (never or FR.stW ~= sw or now() - (FR.stT or 0) > 20) then FR.stW, FR.stT = sw, now(); msg(sw); return end
  FR.hmPre(); local thin = FR.thin(PLAN.dest and AIRPORTS[PLAN.dest])
  if thin and dry then return thin end
  if not dry then FR.keepY = nil end
  if thin and not force and not (FR.thinT and now() - FR.thinT < 20) then FR.thinT = now(); msg(thin .. " (AGAIN = GO)"); return end
  if not dry then M.roRw = nil end
  if FR.vt and FR.vt.wants() then return no(FR.vt.go(force, dry)) end
  local rid, rrw, rem = rwyUnder(15, 30)   -- beside it (taxiway, apron) = not on it: roll straight ahead. Askew on it = line up first
  local tox = FR.toPick(rid and rem or nil)
  if rid and not tox and dry then return "T/O RWY SHORT" end
  if rid and not tox and not force then
    -- warn; the same command again within 15 s overrides
    if M.toWarnT and now() - M.toWarnT < 15 then force = true
    else M.toWarnT = now(); msg(string.format("T/O RWY SHORT %d<%d", round(rem), toNeedMin())); return end
  end
  local lv = FR.toLevels()
  if not dry then M.depHill = nil end
  if rid then
    local warn
    if rrw.app and rrw.app.noTo then warn = "NO TAKEOFF THIS WAY" .. (rrw.app.note and (": " .. rrw.app.note) or "") end
    -- the hill before the opposite landing direction is the hill ahead of this takeoff
    local opp = FR.oppRwy(rid); local oa = opp and AIRPORTS[opp].app
    local mh; if FR.hmId then mh = FR.hmHill(rem, (pmax(LPERF[FR.toKey(tox or lv[#lv])] or LPERF.to) or 600) * FR.farK(groundY, 0.8), rrw.crs or S.hdg) end
    if mh or not FR.hmT and oa and oa.obsD and oa.obsH and oa.obsH > 0 then
      local hill = mh or { d = rem + oa.obsD, h = AIRPORTS[opp].elev + oa.obsH + (CFG.obsClear or 15) + CFG.gearOffset, x0 = S.x, z0 = S.z }
      local run = (pmax(LPERF[FR.toKey(tox or lv[#lv])] or LPERF.to) or 600) * FR.farK(groundY, 0.8)
      -- the hill is entered as one point; its slope starts earlier and the climb takes a few seconds to build up
      hill.est = groundY + CFG.gearOffset + max(0, hill.d - run - (mh and FR.hmPull() or 550)) * math.tan(rad(CFG.hillFpa or 12))
      if mh then hill.est = min(hill.est, CFG.ceiling - 20) end
      if hill.est < hill.h and not warn then warn = string.format("HILL AHEAD: CLIMB REACHES %d, NEEDS %d", round(hill.est), round(hill.h))
        if mh and opp then local o = AIRPORTS[opp]; local b = FR.hmHill(o.len or rem, run, o.crs, o.x, o.z)
          if (not b or groundY + CFG.gearOffset + max(0, b.d - run - FR.hmPull()) * math.tan(rad(CFG.hillFpa or 12)) >= b.h) and not (o.app and o.app.noTo) then warn = "HILL AHEAD: TAKE OFF THE OTHER WAY, " .. opp end end end
      if not dry then M.depHill = hill end
    end
    if dry then return warn end
    if warn and not force then
      if M.toWarnT and now() - M.toWarnT < 15 then force = true
      else M.toWarnT = now(); M.depHill = nil; msg(warn); return end
    end
  end
  if dry then return end
  FR.lg, FR.lgAuto, FR.lgNo, FR.lgRun = nil, nil, nil, true      -- (several landings: this run of the program has seen the takeoff)
  M.toX = not FR.twOn() and tox or lv[#lv]; M.flex, M.toMix, M.fxH = nil, nil, nil; local noFx
  if FR.set.toThr == "flex" and not FR.twOn() and not (dry or M.depHill or force and not tox) then
    local x, w = FR.toFlex(rid, rem); if x then M.toX = x; M.flex = true else noFx = w end
  end
  M.toWarnT = nil
  rwyDep = { x = S.x, z = S.z, crs = S.hdg, elev = groundY }
  -- the ground under the wheels right now is the truth; a runway entry that is a little off is shifted to it
  FR.gnd.off = (rid and S.V < 3) and (groundY - FR.rwElev(rrw, S.x, S.z)) or nil
  if rid then rwyDep = { x = rrw.x, z = rrw.z, crs = rrw.crs, elev = rrw.elev, len = rrw.len, id = rid } end; M.toForce = force
  M.toPos = (S.V < 3) and { x = S.x, z = S.z } or nil
  resetI(); I.v.i = 0
  FR.mainSteer(0, true); M.phase = "TAKEOFF"; M.lat = "RWY"; M.vert = "TO"; M.athr = "TOGA"; M.ap = true; FR.nearNo = nil; FR.hotD, FR.hotNo = nil, nil; FR.missN = FR.missN and 1; FR.miss0 = FR.missN; FR.appC = nil      -- (what one trip missed makes the next final a little longer, not more and more)
  FR.drv = nil; FR.st.went = {}; for _, p in ipairs(FR.st.bad) do FR.st.went[p.id] = true end
  M.sgOk = FR.st.rec and not FR.st.chg and not FR.noRot      -- it has landed by itself with the controls as they are
  M.toT = now(); M.full = nil; M.try1 = nil; M.try0 = nil; M.askN = nil; FR.nwR = nil; M.noNose = nil; M.rotate = false; M.verify = {}; M.lineUp = nil; M.rotT = nil; M.vT = nil; M.noseUp = nil; M.soft = nil; M.quick = nil; M.desCap = nil; M.fpaS = nil; M.spdSelMode = false; M.hold = nil
  buildRoute(S.x + sin(rad(S.hdg)) * 300, S.z - cos(rad(S.hdg)) * 300)
  if #ROUTE >= 2 then table.insert(ROUTE, 1, { x = S.x, z = S.z, name = "RWY", kind = "dep" }) end
  legIdx = 2
  msg(string.format("TAKEOFF %03d %s %d%%", round(S.hdg), M.flex and "FLEX" or "TOGA", round(min(1, M.toX * CFG.thrK) * 100)) .. (noFx and " (NO FLEX: " .. noFx .. ")" or ""))
end

function FR.isShortTO(rw)
  local v, c = max(S.V, 76 * FR.vk()), rad(rw.crs)
  return rw.len - ((S.x - rw.x) * sin(c) - (S.z - rw.z) * cos(c)) < 6.5 * v + stopD(v) + CFG.geom.nose + 40
end
-- units of tuned thrust for this speed on the wheels: tox until shortly before the lift-off speed, then down to 1
function FR.easeX(tox)
  -- FLEX holds back only at the start: in the last seconds before the lift-off it is the same takeoff as with full thrust (held to the end, it flew off at 115 m/s)
  if M.flex then
    if M.fxH and S.onGround then return tox end
    local L = FR.toLevels(); M.flex = nil; local x = FR.easeX(L[#L]); M.flex = true; return min(tox, x)
  end
  local v = max(76 * FR.sv, CFG.profile and (LEARN.vlo or 0) + 4 * FR.sv or 0) * FR.vk()
  -- in thin air the wheels hold it back more, as it must be faster: at a runway at Y 130 it stayed at 98 m/s with the thrust eased, and never lifted off
  if not CFG.profile and FR.vk() > 1.01 then v = v + 55 * (FR.vk() - 1) end
  return 1 + (tox - 1) * clamp((v - S.V) / (12 * FR.sv), 0, 1)
end
function FR.toDry() return startTakeoff(nil, true) end

-- Hills before a runway. The computer cannot see the ground. In a world with normal land the first real flight followed the glideslope into a hilltop
-- 865 m before the runway (2026-12-22); of 3000 places there only 4 % were clear at 3.5 degrees, 19 % at 4.5. So it has to be told, once per runway
-- and direction; a landing there counts as an answer (rw.clr = true: all low; a number: landed at that angle).
function FR.unkR(r)
  local k = FR.terr and FR.terr.kind; if not r or r.tmp or not (k == "hills" or k == "mountains") or FR.hfNo == r then return false end
  if not r.hmNo and not (r.clr or r.tops) and FR.hmKnows(r) then return false end      -- the terrain map knows
  if r.tops then return not (r.clr or #r.tops > (r.tn or 0)) end      -- tops typed for this way in (another way chosen since: asked again)
  return not (r.clr or r.app and (r.app.obsD and not r.hmPt or r.app.gs))
end
function FR.unk(id) FR.hmDo(id); return id ~= nil and id ~= "FIELD" and FR.unkR(AIRPORTS[id]) end
-- of all hilltops typed for a runway: which one decides on the way it comes in now (straight or round a bend). Those beside that way do not count
function FR.hillFit(r)
  local T, G = r.tops, FR.hmT and not r.hmNo; if (not T or #T == 0) and not G then
    if (r.hmOk or r.hmPt) and not FR.hmT then r.hmOk, r.hmPt = nil, nil; if r.app then r.app.obsD, r.app.obsH = nil, nil; if next(r.app) == nil then r.app = nil end end end      -- a hill from a terrain map that is gone (a real flight took a bend of 45 km because of it)
    return FR.nfFit(r) end; T = T or {}
  local a = r.app or {}; r.app = a
  -- Begun with the way as it would be without any hill: a steeper way is higher, so faster in the bend and wider, and a hill that the gentle
  -- one passes at the side would then be in the way, and seem to need the steep one
  FR.appC = nil; a.obsD, a.obsH = nil, nil; FR.hfNo = r; local A = APP(r)
  for _ = 1, 4 do
    local B, D, H = 0, nil, nil
    local L = T; if G then L = {}; for _, t in ipairs(T) do L[#L + 1] = t end; for _, t in ipairs(FR.hmTops(r, A).T) do L[#L + 1] = t end end
    for _, t in ipairs(L) do
      local d, c = FR.cvAt(r, A, t[1], t[3]); local h = round(t[2] - (r.elev or CFG.groundY) - max(0, abs(c) - 60 - d * 0.1)); local e = max(round(d - 50 - max(h, 0) * 0.5), 20)
      if d >= 0 and d <= 9000 and h > 0 and (h + 12) / (e + 80) > B then B, D, H = (h + 12) / (e + 80), e, min(h, APPLIM.obsH[2]) end
    end
    local same = D == a.obsD and H == a.obsH; a.obsD, a.obsH = D, H; if same then break end; A = APP(r)
  end
  A = APP(r); local sw
  for _ = 1, 8 do      -- (landing further in, another hill than the worst one may decide)
    if A.stp or not a.obsD or A.obsBad then break end
    local L, v, D, H = T, 0.5, nil, nil; if G then L = {}; for _, t in ipairs(T) do L[#L + 1] = t end; for _, t in ipairs(FR.hmTops(r, A).T) do L[#L + 1] = t end end
    for _, t in ipairs(L) do
      local d, c = FR.cvAt(r, A, t[1], t[3]); local h = round(t[2] - (r.elev or CFG.groundY) - max(0, abs(c) - 60 - d * 0.1)); local e = max(round(d - 50 - max(h, 0) * 0.5), 20)
      if d >= 0 and d <= 9000 and h > 0 then local w = h + (CFG.obsClear or 15) - min(A.tch + (e + A.aim) * math.tan(rad(A.gs)), A.fafAgl); if w > v then v, D, H = w, e, h end end
    end
    if not D then break end
    if not sw and H <= APPLIM.obsH[2] then sw = { a.obsD, a.obsH }; a.obsD, a.obsH = D, H else if sw and (sw[2] + 12) / (sw[1] + 80) > (a.obsH + 12) / (a.obsD + 80) then a.obsD, a.obsH = sw[1], sw[2] end; sw = sw or {0, 0}; a.obsH = min(a.obsH + math.ceil(v), APPLIM.obsH[2]) end
    A = APP(r)
  end
  if G then r.hmOk = FR.hmTops(r, A).known >= 0.95 and FR.hmId or nil; r.hmPt = not r.hmOk and #T == 0 and a.obsD and true or nil end
  FR.hfNo = nil; FR.appC = nil; if next(a) == nil then r.app = nil end; FR.nfFit(r)
end
-- the ways in for a runway behind hills, straight and round a bend from either side, with the tops known: the one that needs the least runway
function FR.cvBest(id)
  local r = AIRPORTS[id]; if not r then return end
  r.app = r.app or {}; local c0, w0 = r.app.cv, r.app.cvA; local best, bs
  for _, q in ipairs({ { nil, nil }, { "L", 45 }, { "R", 45 }, { "L", 60 }, { "R", 60 }, { "L", 90 }, { "R", 90 } }) do
    FR.appC = nil; r.app = r.app or {}; r.app.cv, r.app.cvA = q[1], q[2]; FR.hillFit(r); local A = APP(r)
    if not (A.obsBad or A.tooShort or A.legBad) then local n = (A.short and A.needS or A.need) + (q[1] and 60 or 0); if not bs or n < bs - 5 then best, bs = q, n end end
  end
  r.app = r.app or {}; r.app.cv, r.app.cvA = c0, w0; FR.hillFit(r)
  return best
end
function FR.hillNone(id) local r = AIRPORTS[id]; if not r then return "NO RUNWAY " .. id end
  if r.app and r.app.cv and r.tops and #r.tops > 0 then r.clr = true; FR.hillFit(r); saveApts(); return "NO MORE HILLS ON THE WAY TO " .. id end      -- round a bend: the tops typed before may still be in the way
  r.clr = true; r.tops = nil; r.hmNo = FR.hmT and true or nil; if r.app then r.app.obsD, r.app.obsH = nil, nil end; saveApts(); return "NO HILLS BEFORE " .. id end
function FR.hillTop(id, x, y, z)      -- the top of a hill as F3 shows it when one stands on it
  local r = AIRPORTS[id]; if not (r and x and y and z) then return "HILL: RUNWAY X Y Z" end
  if PLAN.dest == id and FR.late() then return "TOO LATE: ON FINAL APPROACH" end
  local d, c = FR.cvAt(r, APP(r), x, z); c = abs(c); local h = round(y - (r.elev or CFG.groundY))
  if d < 0 then return "THAT TOP IS NOT BEFORE THIS RUNWAY" elseif d > 9000 then return "THAT TOP IS FAR FROM THE WAY IN" end
  local beside = d > 9000 or c > 60 + d * 0.1 + max(h, 0)
  d = max(round(d - 50 - max(h, 0) * 0.5), 20); local a = r.app or {}      -- its slope towards the runway
  if h <= 0 then r.clr = r.clr or true; saveApts(); return "THAT TOP IS LOWER THAN THE RUNWAY: NO PROBLEM", true end
  if not r.tops or #r.tops == 0 then r.tops = {}      -- (a hill set by hand on the RULES page becomes the first one)
    if (a.obsH or 0) > 0 and a.obsD then local tx, tz = FR.cvP(r, APP(r), a.obsD + 50 + a.obsH * 0.5); r.tops[1] = { round(tx), a.obsH + r.elev, round(tz) } end end
  if #r.tops >= 30 then table.remove(r.tops, 1) end; r.tops[#r.tops + 1] = { x, y, z }; r.app = a
  local d0, h0 = a.obsD, a.obsH; FR.hillFit(r); a = r.app or {}
  if beside then saveApts(); return "SAVED, BUT IT IS BESIDE THE WAY IN: NO PROBLEM", true end
  if d0 and d0 == a.obsD and h0 == a.obsH then saveApts(); return "THE HILL SAVED BEFORE IS WORSE: THAT ONE COUNTS", true end
  saveApts(); if PLAN.dest == id and M.phase == "AIR" then FR.destNew = true end
  local A = APP(r)
  if A.obsBad or A.tooShort then return FR.cvBest(id) and "TOO HIGH: TAP BEST WAY IN" or "TOO HIGH: LAND FROM THE OTHER SIDE" end
  return ("HILL SAVED: GLIDESLOPE %.1f, LANDS %d m IN"):format(A.gs, FR.tdOf(A)), true
end
function FR.hmPass(r, A)      -- r: runway, A: its approach: is the way in itself clear of everything the map knows? (hills typed in by hand: no answer)
  if not FR.hmT or FR.hmOff or r.hmNo or r.tops and #r.tops > 0 or A.nfBad or not A.tan or not A.fafDist then return false end
  local e, any = r.elev or groundY, false; local top = max(A.hiAlt or 0, A.fafAlt) - CFG.gearOffset
  for d = 300, max(A.fafDist + 3000 * FR.dk, 6000 * FR.dk), 60 do local y = min(e + (d + A.aim) * A.tan, d < A.fafDist and A.fafAlt - CFG.gearOffset or top); local W = min(60 + 0.1 * d, 150)
    local x, z = FR.cvP(r, A, d); local x1, z1 = FR.cvP(r, A, d + 10); local ux, uz = (x1 - x) / 10, (z1 - z) / 10
    for o = -W, W, W / 2 do local h = FR.hAt(x - uz * o, z + ux * o); if h then any = true; if h > y - ((d < 900 or abs(o) > 100) and 5 or 20) then return false end end end end
  return any
end
function FR.othEnd(id)      -- " (TRY LAKE/22)", if the other end of this runway will do, else ""
  local n = id:match("^(.-)/"); if n then for k in pairs(AIRPORTS) do if k ~= id and k:match("^(.-)/") == n and not FR.noUse(k) then return " (TRY " .. k .. ")" end end end
  return "" end
function FR.hmWall(id)      -- a hill of the map (not one typed in) that no way in passes; true, and the message, if so
  if FR.ov("land") and FR.set.rk and FR.set.rk[id] then return false end
  local z = not S.onGround and FR.nfBad(id); if z then msg("NO-FLY ZONE " .. z .. " BEFORE " .. id .. ": NOT FLOWN THERE" .. FR.othEnd(id)); return true end
  local r = AIRPORTS[id]; if not r or not FR.hmT or r.hmNo or r.tops and #r.tops > 0 then return false end
  FR.hmDo(id); local A = APP(r); if not A.obsBad or A.nfBad then return false end
  local a, e, hit = FR.cvNow(r), r.elev or groundY, false      -- (obsBad alone is careful: planes60/4, 31, 32 and 41 pass such hills 38 to 75 m clear. Only a way that goes INTO the hill counts)
  for d = 600, 9000, 100 do local x, z = FR.cvP(r, a, d); local h = FR.hAt(x, z); if h and h > min(e + (d + A.aim) * A.tan, (A.hiAlt or A.fafAlt) - CFG.gearOffset) - 5 then hit = true; break end end
  if not hit then return false end
  msg("THE MAP SHOWS A HILL BEFORE " .. id .. ": NOT FLOWN THERE" .. FR.othEnd(id)); return true
end
function FR.tsGo(rw, A)      -- too short, nobody knew that when this runway was chosen, and there is another one
  if not (A.tooShort and M.auto and S.ra > 60) or FR.tsK == PLAN.dest or FR.em or FR.deadN > 0 or FR.fuel.low or FR.short == rw then return false end
  for k, r in pairs(AIRPORTS) do if r ~= rw and not r.tmp and r.len and not (r.app and r.app.noLdg) then local B = APP(r); if not B.tooShort and (not B.obsBad or FR.hmPass(r, B)) then return true end end end
  return false
end
function FR.startAuto(force)
  if #PLAN.wps == 0 and not PLAN.dest then msg("no flight plan"); return end
  if S.onGround and not force and FR.unk(PLAN.dest) and FR.unkOk ~= PLAN.dest then
    FR.unkOk = PLAN.dest; msg("HILLS BEFORE " .. PLAN.dest .. "? SAY SO, OR AGAIN = GO"); return end
  local pa = S.onGround and FR.patAsk(); if pa then msg(pa); return end
  if S.onGround and PLAN.dest and FR.hmWall(PLAN.dest) then return end
  if S.onGround and not force and FR.nfAsk() then return end
  local r0 = PLAN.dest and AIRPORTS[PLAN.dest]; if r0 and S.onGround and not force and FR.hbOk ~= PLAN.dest and APP(r0).obsBad and not FR.hmPass(r0, APP(r0)) then
    FR.hbOk = PLAN.dest; msg("HILL BEFORE " .. PLAN.dest .. " TOO HIGH" .. FR.othEnd(PLAN.dest) .. ". AGAIN = GO"); return end
  M.auto = true; if r0 and S.onGround then FR.tsK = APP(r0).tooShort and PLAN.dest or nil end
  if S.onGround then
    startTakeoff(force)
    if M.phase ~= "TAKEOFF" and M.phase ~= "VERT" then M.auto = false end
  else
    if M.lat ~= "LNAV" then resumeRoute() end
    if M.phase ~= "APPROACH" then M.phase = "AIR" end
    M.ap = true; M.lat = "LNAV"; M.vert = "VNAV"; M.athr = "SPD"; M.spdSelMode = false
  end
end

-- High up the wings, the engines' push against the drag and the elevator all give less: an aircraft that cannot take off there may well fly from a
-- lower runway. That is easier to try than building it anew, so it is said first.
function FR.thinS() return CFG.profile and (S.press or 1) < 0.9 and ", THIN AIR" or "" end
-- Tail wheel: the drag of the main wheels, far under the centre of gravity, lifts the tail and in the end tips the plane on its nose. The
-- elevator holds the tail down from the start; if the tail comes up all the same, stop at once, while slowing down still brings it back.
function FR.twTick(dt)
  if S.V < 8 or not FR.twB then FR.twB = max(S.pitch, FR.twB0 or -90); FR.twB0 = FR.twB end      -- how it stands (after a stopped takeoff its tail may still be on the way down)
  local up = surfCmd.pitch * (CFG.sign.pitch or 1)
  FR.twT = (S.onGround and S.V > 8 and S.pitch < FR.twB - (LEARN.flown and 1.5 or 0.5) and S.q < -0.3 and up > 0.9) and (FR.twT or 0) + dt or 0
  local H = FR.twH or {}; FR.twH = H; H[#H + 1] = { S.clk, S.q }; while #H > 1 and S.clk - H[1][1] > 0.32 do table.remove(H, 1) end      -- (how fast the tail came up in the last 0.3 s)
  if FR.twT < 0.08 then return end
  if (M.sgOk or LEARN.flown or FR.elOk()) and not FR.prop then FR.twF = true end
  M.phase = "ROLLOUT"; M.tdT = now(); M.td = nil; FR.twAu = M.auto and M.tdT or nil; M.auto = false; FR.twT = 0; setThrust(0); msg("RTO: TAIL CAME UP" .. FR.thinS())
  local a = S.clk > H[1][1] and (S.q - H[1][2]) / (S.clk - H[1][1]) or 0
  if not (M.sgOk or LEARN.flown or FR.elOk()) and a < 0.5 then FR.twA = { id = M.tdT, t = S.clk, q = S.q, a = a, q1 = S.q, t1 = 0 } end; FR.elK = nil      -- (not in the middle of a bounce: that tells nothing)
  return true
end
-- The elevator is up and the tail comes up all the same: is it connected the wrong way round, or too weak? Sums alone got it wrong both ways (a gust, an elevator
-- three times weaker than setup thinks), and an elevator turned round by mistake noses the plane over. So the plane is asked while it slows down: the elevator goes
-- the other way, and within a third of a second the tail comes up faster or slower than before. A weak one shows too little of that: then it goes back again, and
-- what the nose did in between counts against before and after (that leaves out what the falling speed does).
-- The same with a nose wheel: the other way is being tried (M.try1). true = look on. The springs of the wheels give a little: the nose goes up or down with the
-- elevator long before it leaves the ground (FR.nwD = how far, against how it moved before)
function FR.nwAsk()
  local t = S.clk - M.try1; local D = S.pitch - FR.nwP - clamp(FR.nwQ, -1, 1) * min(t, 0.4)
  if M.try0 ~= 1 then return S.pitch < FR.rotP[1] + 0.3 and t < 4 and (t < 2.5 or S.q > 0.1) and S.ra < 1.5 end
  if t < 0.33 then FR.nw1, FR.nw2 = S.q, t end
  if t > 0.2 and (D > 0.12 and S.q > FR.nwQ + 0.5 or D < -0.17 and t < 0.46) then FR.nwD = D; return end
  if t > 0.5 and not FR.nwB then      -- too little to see in the angle: does the nose go down faster than before, or slower?
    FR.nwB = (S.q - FR.nw1) / (t - FR.nw2) - FR.nwA
    if FR.nwB > 0.6 then FR.nwD = 0.12; return end
  end
  if t > 0.5 and (S.pitch < FR.nwP - 0.05 or S.q < -0.05) then FR.nwD = -0.01; return end      -- (it sinks slowly, as before: the drag of the wheels does that too. Nothing is proven, and nothing gained by going on)
  return S.pitch < FR.rotP[1] + 0.3 and t < 4 and (t < 2.5 or S.q > 0.1) and S.ra < 1.5
end
-- stopped in the middle of the trial: back as it was (it stayed the other way round, and the next takeoff began with a reversed elevator)
function FR.tryOff()
  if M.try1 and M.try1 > 0 then CFG.sign.pitch = -(CFG.sign.pitch or 1); I.q.i = 0; M.try1 = -1 end
end
-- The trial told nothing, the elevator is back as it was. Does the nose now go down faster than during the trial (from 0.35 s on, the surface needs that long)? Then it is reversed.
-- (Going down is not enough: a heavy nose does that against a good elevator too)
function FR.nwAft()
  local R = FR.nwR; local t = S.clk - R.t
  if t < 0.35 or not R.q then R.q, R.tq = S.q, t; return end
  if t < 0.78 then return end
  local b = (S.q - R.q) / (t - R.tq)
  local d = b - FR.nwB - FR.nwA; local bad = d < -0.45 and b < -0.35 and S.q < -0.3
  if bad then CFG.sign.pitch = -(CFG.sign.pitch or 1); I.q.i = 0; saveT("/fms_cfg.txt", { sign = CFG.sign }); msg("ELEV SIGN FLIPPED") end
  if bad or d > 0.45 then FR.elK = true end
  if FR.elK or t > 1.1 then FR.nwR = nil end
end
-- why it does not fly, for the player who built it. nil = the runway is just too short
function FR.noFly(stuck)
  local at = " AT " .. round(S.V) .. FR.thinS()
  if not FR.prop and not FR.tw and FR.rotP and FR.rotP[2] < FR.rotP[1] + 0.7 and (FR.upT or 0) > 1 and (stuck or S.V > 1.1 * CFG.Vr * FR.vk()) then return "RTO: NOSE STAYS DOWN" .. (stuck and ", STUCK" or "") .. at end
  return stuck and ("RTO: TOO LITTLE THRUST, STUCK AT %d M/S%s"):format(round(S.V), FR.thinS())
end
function FR.elOk() return FR.elK and not FR.st.chg end      -- proven right since the computer started (not saved: after a stopped takeoff the player may connect it the other way round)
function FR.twAsk()
  local A = FR.twA; if not A then return end
  if A.id ~= M.tdT or not S.onGround then FR.twA = nil; return end
  local t = S.clk - A.t; local D = S.q - A.q - min(A.a, 0) * t
  if t > 0.04 and t < 0.12 and D > 0.8 then FR.twA = nil; return end      -- (sooner than the surface can do anything: it hops on its wheels)
  if t < 0.3 then A.q1, A.t1 = S.q, t elseif t < 0.62 then A.b, A.d = (S.q - A.q1) / (t - A.t1), D
  elseif t < 0.98 then A.q2, A.t2 = S.q, t end
  if t >= 0.62 and not A.t3 then A.q3, A.t3 = S.q, t end
  if t < 0.62 and (t < 0.18 or abs(D) < (t < 0.3 and 1.2 or 0.7)) then setSurface("pitch", -1); return true
  elseif t >= 0.62 then
    if t < 1.3 and S.q < 0 then setSurface("pitch", 1); return true end
    if not A.b or not A.t2 or t > 1.6 then D = 0      -- (the computer lagged)
    elseif S.q < 0 then D = A.b - (A.a + (S.q - A.q2) / (t - A.t2)) / 2
    elseif t - A.t3 < 0.15 then D = A.d      -- (the tail sinks again already: the first half has to do)
    else D = A.b - (S.q - A.q3) / (t - A.t3) end      -- (and here: did it begin to sink with the nose-up command?)
  end
  FR.twA = nil; if abs(D) < 0.12 then return end
  if D > 0 and not FR.set.fix then FR.sgSay("pitch", "RTO: "); return end
  if D > 0 then CFG.sign.pitch = -(CFG.sign.pitch or 1); I.q.i = 0; saveT("/fms_cfg.txt", { sign = CFG.sign }); msg("RTO: ELEV SIGN FLIPPED, ONCE MORE") end
  if abs(D) > 0.22 then FR.elK = true; if D < 0 and not FR.prop then FR.twF = true end end      -- (plain enough: the next takeoff does not ask)
end
-- The wheels' drag grows with the speed, and so does the elevator, but the drag more: from some speed on the tail comes up, until the wings carry the plane. Rolling slowly
-- through that it goes over on its nose; at full power it is through before the tail has come up far (0 to 4 degrees with those that can do it). So once the tail has come up
-- with an elevator that is known to be right, it takes off like that: full power, elevator up from the start (FR.twF; LEARN.twF = it flew that way).
function FR.twOn() return FR.tw and not FR.prop and (FR.twF or LEARN.twF) and not FR.st.chg and true or false end
-- And it is watched: how fast the tail comes up is a straight line over the speed (b - s x V, 0 where it began to move, s fitted to what the nose did since). That tells how far the nose will be down when
-- the wings carry the plane, and how far it would go down if it stopped now. How much the wings carry is known from a flight or
-- from the desktop program; without them the plane shows it as its wheels come out of their springs. Will the nose get too low: stop. Not known yet: go on, but only as long as stopping still helps.
function FR.twFast(dt)
  if S.V < 8 or not FR.twB then FR.twB = max(S.pitch, FR.twB0 or -90); FR.twB0 = FR.twB end
  local R = FR.twR; if not R or R.id ~= M.toT then R = { id = M.toT, h = {}, bad = 0, y = S.y }; FR.twR = R end
  local h = R.h; h[#h + 1] = { S.clk, S.V }; while #h > 1 and S.clk - h[1][1] > 0.32 do table.remove(h, 1) end
  if S.V < 1 then R.y = S.y end
  if not S.onGround or S.q > -0.02 or S.V < 8 or surfCmd.pitch * (CFG.sign.pitch or 1) < 0.9 then R.t0, R.v0, R.t, R.x, R.bad, R.a, R.b = S.clk, S.V, S.clk, 0, 0, 0, 0; return end
  if S.q < -0.05 and R.q and S.q - R.q < -2 * max(S.clk - R.t, 0.04) then R.on = true end; R.q = S.q      -- (a small quick plane: no time to look on)
  R.x = R.x + (S.clk - R.t) * S.V; R.t = S.clk; local t = S.clk - R.t0; local z = R.x - (R.v0 - 1) * t
  R.a, R.b = R.a + z * z, R.b - z * S.q
  if t < 0.18 or S.q > -0.12 or R.a < 1e-6 or S.clk - h[1][1] < 0.15 then return end
  local s = max(R.b / R.a, 0); local b = s * (R.v0 - 1)
  local a = (S.V - h[1][2]) / (S.clk - h[1][1]); local top = FR.thrKnown and CFG.thrustMax / S.mass / 0.3 or S.V + a / 0.3      -- (the speed at which full power gets it no faster: drag takes 0.3 of the speed away each second)
  -- how much the wings carry: known from flying, or from how far the plane has risen on its springs (the nose going down about the main wheels lifts it a little too: they
  -- stand about 2 blocks ahead). 115 real takeoffs: it rises evenly from the start, 0.1 m at half the lift-off speed, 0.2 at 0.8. Neither: count on small wings
  local k, sure = max(S.press, 0.3) * liftNat(S.press) / (S.mass * S.grav), LEARN.flown or abs(liftNat(S.press) / (535 * (CFG.mass or 2106.25) / 2106.25) - 1) > 0.02
  local seen; if not sure then k = 0.78 * k
    local up = (S.y - R.y - 2 * (sin(rad(FR.twB)) - sin(rad(S.pitch)))) / clamp(1.51 - (type(CFG.wheelPark) == "number" and CFG.wheelPark or 1.25), 0.15, 0.5)
    up = up - thrCmd * CFG.thrustMax / (S.mass * S.grav) * sin(rad(max(S.pitch, 0)))      -- (the engines push it up a little as well)
    if up > 0.2 then seen = true; k = min(up, 1) / (S.V * (CFG.liftA + CFG.liftB * sin(rad(S.pitch)))) end
  end
  -- (the nose going down brings the main wheels back under the middle: the weight holds the tail down less and less. b is what it does as the plane stands, wheels 2 blocks ahead)
  local H, sB = CFG.gearOffset or 5, sin(rad(FR.twB)); local c = max(b, 0) * H / max(2 + H * sB, 0.5)
  local function run(go, v0)      -- all answers: degrees the nose comes down from how it stands. v0: rolling out after a landing at that speed
    local up, vy = 0, 0; local v, q, th = S.V + 0.2 * a, S.q + 0.2 * (b - s * S.V), S.pitch + 0.2 * S.q; if v0 then v, q, th = v0, 0, FR.twB end; local lo = th
    for _ = 1, 100 do
      local st = sin(rad(clamp(th, -30, 20))); local L = v * (CFG.liftA + CFG.liftB * st) * k
      if go and L > 1 then vy = vy + S.grav * (L - 1) * 0.05; up = up + vy * 0.05; if up > 0.6 then return FR.twB - lo end end      -- (off the ground once it is lifted out of its springs: with the nose still going down the lift hardly grows)
      if th >= FR.twB and q > 0 then q = 0 end; if not go and q >= 0 and (th < FR.twB or v < 5) then break end
      v = v + 0.3 * ((go and top or 0) - v) * 0.05; q = q + (b - s * v - 0.3 * q + c * ((st - sB) * max(1 - L, 0) + (go and max(0.15 * v / S.grav - 5.5 * max(1 - L, 0), 0) or 0))) * 0.05; th = min(th + q * 0.05, FR.twB); lo = min(lo, th)
    end
    return go and 99 or FR.twB - lo
  end
  local room = deg(math.atan(max(CFG.distPark.nose or 3, 0.5) / max(CFG.noseLen or 40, 1)))      -- until the nose touches
  local go, stop = run(true), run(); R.go, R.stop, R.room, R.k, R.sure = go, stop, room, 1 / k / 0.475, sure
  -- (0.28 of the room: found with 115 made-up aircraft; with 0.6 four of them went over after all. Too fast to stop: it only goes on, stopping would be the end of it for certain)
  local late = stop > 0.7 * room
  -- (and it has to land: what the tail does after a touchdown at 0.8 of the speed that carries it. Above 0.36 of the room it went over there or nearly did (4 of 14 aircraft that had taken off): better not to leave)
  local land = run(nil, 0.8 / (k * (CFG.liftA + CFG.liftB * sB))) / room; land = land > (sure and 0.36 or seen and 0.9 or 99) or land > 0.55 and stop > 0.3 * room      -- (with the lift only guessed it waits a little for a better number)
  R.bad = (go > (late and 1 or 0.28) * room and stop > (sure and 0.2 or 0.4) * room or land and not late) and R.bad + 1 or 0
  if go <= 0.28 * room and not land then R.on = true end
  if R.bad < 2 then return end
  FR.twF = nil; FR.twNo = true; FR.twAu = nil
  M.phase = "ROLLOUT"; M.tdT = now(); FR.twUp = M.tdT; M.td = nil; M.auto = false; setThrust(0); msg("RTO: TAIL CAME UP" .. FR.thinS())
  return true
end
-- it has stopped: once more by itself, if the autopilot had the takeoff and the runway is long enough (it needs little: full power)
function FR.twMore()
  local A = FR.twAu; FR.twAu = nil
  if not A or A ~= M.tdT or not FR.twF or FR.twNo then return end
  if not rwyDep.len or FR.rwyRem() < 500 then msg("RTO: TAIL CAME UP, GO BACK AND ONCE MORE"); return end
  FR.stT, FR.thinT = now(), now()      -- (what was confirmed for this takeoff stays confirmed)
  FR.startAuto(); if M.phase == "TAKEOFF" then msg("ONCE MORE AT FULL POWER") end
end
-- Will it still fly before the runway ends? Asked at the last place where it can stop (V1 of an airliner). The speed it gains
-- each second falls evenly with the speed (drag), so two measurements tell how far it is to the speed it lifted off at before.
function FR.accTick()
  local A = FR.ac
  if not A or A.id ~= M.toT or M.lineUp or thrCmd < 0.5 * min(1, (M.toX or 1) * CFG.thrK) then FR.ac = { id = M.toT, t = S.clk, v = S.V }; return end
  if S.clk - A.t < 1 then return end
  local a = (S.V - A.v) / (S.clk - A.t); A.t, A.v = S.clk, S.V
  A.a = A.a and 0.5 * (A.a + a) or a
  if (A.a0 or -1) < a then A.a0, A.v0 = a, S.V end      -- the best second, soon after the start
end
function FR.rwyRem()      -- metres of runway still ahead
  local dx, dz = rwyDir(rwyDep); return rwyDep.len - ((S.x - rwyDep.x) * dx + (S.z - rwyDep.z) * dz)
end
function FR.liftD()      -- metres to the lift-off; endless = never, or not known (first flight)
  local A = FR.ac; if not A or not A.a or CFG.profile and not LEARN.vlo then return 1e9 end
  local v, vl = S.V, (CFG.profile and LEARN.vlo or 80) * FR.vk()
  if v >= vl then return 0.6 * v end      -- (it was two seconds: called off in the last one before the lift-off, it left the end at 70 m/s)
  if A.a < 0.05 then return 1e9 end
  local k = clamp((A.a0 - A.a) / max(v - A.v0, 1), 0.001, 1); local top = v + A.a / k      -- no faster than that, ever
  if top < vl + 0.5 then return v > 0.97 * vl and 0.6 * v or 1e9 end
  return (top * math.log((top - v) / (top - vl)) - (vl - v)) / k
end

-- Is the fuel too short for the usual way round after a failed approach, and one more try after it? Then the short way: a small
-- circuit and a short final, about 4 minutes instead of 7. Only then: a short final leaves little time to line up.
function FR.shortWay(rw, W, ok)
  local e = FR.fuel.endur
  if not ok or not e then return FR.short == rw end
  local D = 2 * W + 18000 + APP(rw).ifDist      -- out, across, back and in: 7 minutes
  if e < FR.timeTo(D) * 1.15 + 240 then FR.short = rw end
  return FR.short == rw
end

-- Climb to the MSA first. What stands round an airport is not known, and the way leads over ground up to the terrain line: when the climb does not reach the MSA
-- within 3 km of the runway (or under a final of which the pilot has said what stands there), it circles up over the airport and then goes on.
function FR.inApt(x, z, L)
  for _, r in pairs(L or AIRPORTS) do if not r.tmp and (x - r.x) ^ 2 + (z - r.z) ^ 2 < 1.7e8 then
    local dx, dz = rwyDir(r); local len = r.len or 1000; local a, c = (x - r.x) * dx + (z - r.z) * dz, abs((x - r.x) * -dz + (z - r.z) * dx)
    local e = max(-a, a - len, 0); if e * e + c * c <= (CFG.clrR or 3000) ^ 2 then return true end
    if a < 0 and c < 60 - 0.1 * a and r.clr and -a < APP(r).fafDist + 300 then return true end
  end end
  return false
end
function FR.clbTick()
  if S.t - (FR.clbT or -9) < 1 and S.t >= FR.clbT then return end; FR.clbT = S.t
  local F, C, w = FR.terrFloor(), FR.clb, ROUTE[legIdx]; local m, thin = FR.msa()
  if C then
    if w ~= C or M.lat ~= "LNAV" then FR.clb = nil; if S.y < (m or -1e9) then FR.clbNo = true end; return end      -- (the pilot chose something else)
    if M.holdExit then FR.clbNo = true end      -- EXIT HOLD: his order
    C.hold.alt = max(C.hold.alt or 0, C.up)      -- (a lower height given to this circle: it would never get out of it)
    if S.y < min((m or -1e9) + 15, C.up - 5) then
      if S.clk - C.t0 > 300 and not C.said then C.said = true; msg("MOUNTAIN TOO HIGH: CIRCLING. CHOOSE ANOTHER WAY") end; return end
    do local n = ROUTE[legIdx + 1]; if n and n.name == "MA1" and not n.hold then n = ROUTE[legIdx + 2] or n end      -- on in the same turn: rolling over into the other one it sinks
      if n and (((C.hold.turn == "L") and -1 or 1) * (deg(atan2(n.x - S.x, -(n.z - S.z))) - S.trk)) % 360 > 150 then return end end
    FR.lowCl = true; FR.clT = S.clk + 20      -- (rolling out of the steep turn into the next one it sank 8 to 13 m: it goes on climbing for a while)
    FR.clb = nil; M.hold = nil; table.remove(ROUTE, legIdx); ROUTE[legIdx - 1] = { x = S.x, z = S.z, name = "PPOS", kind = "ppos" }
    local n = ROUTE[legIdx]; if n and n.name == "MA1" and not n.hold and ROUTE[legIdx + 1] then table.remove(ROUTE, legIdx) end      -- (it lies behind now)
    msg("MSA REACHED"); return
  end
  if not F or not m or thin or not FR.terr.top or S.y >= m then FR.clbNo = nil; return end
  if S.y > m - 40 then return end      -- (a little too low: that is climbed on the way)
  if FR.clbNo or M.phase ~= "AIR" or not M.ap or M.lat ~= "LNAV" or M.vert ~= "VNAV" or M.hold or M.liftT and M.depHill or not w or w.hold or w.kind == "faf" or w.kind == "rwy" or FR.em or FR.back or FR.deadN > 0 or FR.fuel.low then return end
  local L = {}; for _, r in pairs(AIRPORTS) do if (S.x - r.x) ^ 2 + (S.z - r.z) ^ 2 < 1.7e8 then L[#L + 1] = r end end
  if not FR.inApt(S.x, S.z, L) then return end      -- out there already: straight on is as good as anything
  local x, z, d, out = S.x, S.z, 0, nil
  for i = legIdx, #ROUTE do local q = ROUTE[i]; local l = sqrt((q.x - x) ^ 2 + (q.z - z) ^ 2); local n = max(1, math.ceil(l / 200))
    for k = 1, n do if not FR.inApt(x + (q.x - x) * k / n, z + (q.z - z) * k / n, L) then out = d + l * (k - 1) / n; break end end
    d = d + l; x, z = q.x, q.z; if out or d > 9000 then break end end
  -- (the last metres are climbed gently: that takes about 250 m more)
  if not out or S.y + max(out - 250, 0) * math.tan(rad(CFG.climbFpa * 0.8)) >= m - 3 then return end
  local t, R = rad(S.trk), 1700; local fx, fz = S.x + sin(t) * 250, S.z - cos(t) * 250
  local function top(s)      -- the highest ground known on that side
    local cx, cz, h = fx + s * R * cos(t), fz + s * R * sin(t), -1e9
    for dx = -R, R, 128 do for dz = -R, R, 128 do h = max(h, FR.mapAt(cx + dx, cz + dz) or -1e9) end end
    for _, r in ipairs(L) do for _, q in ipairs(r.tops or {}) do if (q[1] - cx) ^ 2 + (q[3] - cz) ^ 2 < (R + 500) ^ 2 then h = max(h, q[2]) end end end
    return h
  end
  local s = (wrap180(deg(atan2(w.x - S.x, -(w.z - S.z))) - S.trk) >= 0) and 1 or -1; if top(s) > top(-s) + 10 then s = -s end
  local up = round(min(F + 25, CFG.ceiling - 10))
  C = { x = fx, z = fz, name = "MSA CLIMB", up = up, t0 = S.clk, kind = "hold", clb = true, spd = round(FR.vMin() + 4), hold = { crs = round(S.trk) % 360, turn = (s > 0) and "R" or "L", legT = 5, alt = up } }
  table.insert(ROUTE, legIdx, C); table.insert(ROUTE, legIdx, { x = S.x, z = S.z, name = "PPOS", kind = "ppos" }); legIdx = legIdx + 1
  FR.clb = C; msg("CLIMBING TO MSA " .. m .. " OVER THE AIRPORT")
end

local function goAround(why)
  local W = FR.syW
  if W and M.vert == "GS" and M.phase == "APPROACH" and S.fpa < -8 and (W.st == "B" or W.st == "D" or W.st == "U" or W.st == "P") then
    if not W.ga then W.ga = why or ""; W.st = "P"; local i = W.L.nP; while i > 3 and W.L[i].g > -S.fpa do i = i - 1 end; W.s = W.L[i].s; msg("PULLING UP, THEN GO-AROUND: " .. (why or "")) end
    return
  end
  FR.syW = nil
  FR.bootLow, FR.upF = nil, nil; M.hold = nil; FR.lgNo = FR.lgNo or "IT NEEDED MORE THAN ONE TRY"
  M.gaGndT = now()      -- the wheels may brush the ground while the engines spool up: that is not a landing
  M.roRw = nil
  if FR.mlOn() then FR.keyT = nil; M.spdSelMode = false; if PLAN.dest and AIRPORTS[PLAN.dest] then M.auto = true end end      -- (flown by hand so far: the autopilot takes the trip up again)
  M.phase = "AIR"; M.ap = true; I.gam.i = 0; M.athr = "SPD"; M.desCap = nil; FR.ifX = nil
  setFlap(CFG.flapTO)
  local rw = PLAN.dest and AIRPORTS[PLAN.dest]
  if FR.rsAt and not M.auto and rw then      -- (just restarted, the trip not taken up again yet: it flew straight on for ever)
    local r = loadT("/resume.txt", nil); if r and r.on and r.dest == PLAN.dest then M.auto = true; FR.rsAt = nil end
  end
  if M.auto and rw then
    -- missed approach: fly out along the runway, then a right-hand pattern back to the IF
    local c = rad(rw.crs); local dx, dz, rx, rz = sin(c), -cos(c), cos(c), sin(c)
    local A = APP(rw); local sd = (A.side == "L") and -1 or 1
    local maAlt = min(max(A.maAlt or max(A.fafAlt, PLAN.crz or CFG.crzAlt), A.maMin or -1e9, FR.terrFloor() or -1e9, (rw.elev or groundY) + CFG.gearOffset + 50), max(CFG.ceiling - 10, A.fafAlt))      -- (never lower than the hill in front of this runway: the circle passes near it)
    local function P(a, r, n) return { x = rw.x + dx * a + rx * r * sd, z = rw.z + dz * a + rz * r * sd, name = n, kind = "ma", alt = maAlt, altType = "A" } end
    -- as wide as two turns (it gets a sixth faster in them): 5 km were too narrow for a fast aircraft, "not established" on every try
    if A.vr and FR.cvPk and abs(FR.cvPk) > 20 * max(1, FR.sv) then FR.cvLs = clamp((FR.cvLs or 0) + FR.cvK * FR.cvPk / max(S.V, 10), -4, 6) end; FR.cvPk = nil
    local W = clamp(2.7 * S.V ^ 2 / (max(S.grav or 0, 5) * math.tan(rad(max(CFG.maxBank, 8)))), 5000 * FR.dk, 12000)
    local saved = PLAN.wps
    PLAN.wps = {}
    buildRoute(S.x, S.z)
    PLAN.wps = saved
    if FR.shortWay(rw, W, not A.tooShort and not (A.maHold and A.maHold ~= 0)) then
      why = (why or "") .. ", SHORT WAY ROUND (FUEL)"
      A = APP(rw); maAlt = A.hiAlt; W = 2.1 * A.R; PLAN.wps = {}; FR.hmOff = true; buildRoute(S.x, S.z); PLAN.wps = saved
    end
    local tail = { ROUTE[#ROUTE - 2], ROUTE[#ROUTE - 1], ROUTE[#ROUTE] }
    -- it turns back as soon as it has climbed (the way round was 44 km = 8 minutes, now about 10 km less); a circle there stays 5 km away
    local m1 = 5000 * FR.dk; if not (A.maHold and A.maHold ~= 0) and not A.tooShort then m1 = clamp((S.x - rw.x) * dx + (S.z - rw.z) * dz + 30 * S.V, 2000 * FR.dk, 5000 * FR.dk) end
    ROUTE = { { x = S.x, z = S.z, name = "PPOS", kind = "ppos" },
      P(m1, 0, "MA1"), P(m1 + (m1 < 5000 * FR.dk and 0 or 1500 * FR.dk), W, "MA2"), P(-3000 * FR.dk, W, "MA3"),
      -- always 3 km behind the start of the final: that of a fast aircraft is longer than 12 km, it turned away again there
      P(-max(12000 * FR.dk, A.ifDist + 3000 * FR.dk), W - 500 * FR.dk, "MA4"), tail[1], tail[2], tail[3] }
    if (A.maHold and A.maHold ~= 0) or A.tooShort then
      -- hold at MA1 (inbound = runway course, turns to the missed-approach side) before re-approaching;
      -- a runway too short for this plane: hold until the pilot picks another one
      ROUTE[2].hold = { crs = rw.crs, turn = A.side, legT = 60, laps = (not A.tooShort and A.maHold ~= "H") and A.maHold or nil, alt = maAlt }
    end
    -- (as close as any landing near by: 4 minutes instead of 6)
    if FR.near == rw and not A.R and not A.tooShort and not (A.maHold and A.maHold ~= 0) then A = APP(rw); if A.Rn then
      ROUTE = { ROUTE[1], P(m1, 0, "MA1"), P(m1, 2.3 * A.Rn, "MA2"), P(-A.ifDist, 2.3 * A.Rn, "MA4"), tail[1], tail[2], tail[3] }
    end end
    if A.vr then
      local r, h = FR.cvGa(rw, A, maAlt, m1, W, rw.app and rw.app.side and sd or A.cvS)      -- (round on the side the bend comes from, unless the pilot chose one)
     ; PLAN.wps = {}; FR.hmOff = true; buildRoute(r[#r].x, r[#r].z); PLAN.wps = saved
      for k = 2, #ROUTE do local w = ROUTE[k]; if w.kind == "pat" then w.kind, w.alt, w.altType, w.soft = "ma", maAlt, "A", nil end; r[#r + 1] = w end
      local H = (A.maHold and A.maHold ~= 0) or A.tooShort
      if H then r[h].hold = { crs = rw.crs, turn = A.side, legT = 60, laps = (not A.tooShort and A.maHold ~= "H") and A.maHold or nil, alt = maAlt } end
      ROUTE = r
    end
    if A.R then
      local a = max((S.x - rw.x) * dx + (S.z - rw.z) * dz, 0)
      ROUTE = { ROUTE[1], P(a + 1.2 * A.R, 0, "MA1"), P(a + 1.2 * A.R, W, "MA2"), P(-A.ifDist, W, "MA4"), tail[1], tail[2], tail[3] }
    end
    FR.hmGa(rw, A, maAlt)
    legIdx = 2
    M.lat = "LNAV"; M.vert = "VNAV"; M.gaT = now(); FR.gaAt = S.clk
  else
    M.lat = "HDG"; M.hdgSel = round(S.hdg); M.vert = "ALT"
    M.altSel = round(max(groundY + CFG.gearOffset + 80, FR.terrFloor() or -1e9)); M.spdSel = CFG.V2 + 5
  end
  msg("GO AROUND" .. (why and (": " .. why) or ""))
  if M.auto and rw and APP(rw).tooShort then msg("RWY TOO SHORT: HOLDING. PICK ANOTHER") end      -- (it said "trying again" and then circled until somebody asked why)
  if (why and why ~= "LEVER" and why ~= "ENGINE BACK" or rw and APP(rw).tooShort) and M.auto and PLAN.dest then      -- only the computer's own failed tries count
    local T = FR.try; if not T or T.dest ~= PLAN.dest then T = { dest = PLAN.dest, n = 0 }; FR.try = T end
    T.n = T.n + 1
  end
end

function FR.groundTick()
  local ph, G0 = M.phase, FR.gnd
  local rw
  if FR.lh and not FR.mlOn() and ph ~= "ROLLOUT" then FR.lh = nil end
  if ph == "TAKEOFF" then rw = rwyDep and rwyDep.id and AIRPORTS[rwyDep.id]
  elseif ph == "APPROACH" or ph == "FLARE" then rw = PLAN.dest and AIRPORTS[PLAN.dest]
  elseif ph == "ROLLOUT" then rw = (M.roRw and M.roRw.elev and M.roRw) or nil end
  if rw then
    groundY = FR.rwElev(rw, S.x, S.z)
    -- the wheels are on it: that is where the runway really is (a wrong height entry corrects itself)
    if S.wowOk and S.wow and abs(S.pitch - CFG.parkPitch) < 1 and ph ~= "APPROACH" then G0.off = S.y - CFG.gearOffset - groundY end
    if ph ~= "APPROACH" and G0.off and abs(G0.off) < 8 then groundY = groundY + G0.off end
    return
  end
  -- driving: the ground goes along, up and down a slope. The wheels are only believed after a flight in this run: restarted since, the plane
  -- "was in the air" 1.2 m higher up, and drove on for minutes with thrust and steering left as they were
  if ph == "TAXI" and S.V < 16 * min(FR.sv, 1) and abs(S.vs) < 0.7 and abs(S.ra) < 3 and FR.wow.raw ~= false then groundY = S.y - CFG.gearOffset end
  if ph ~= "AIR" and ph ~= "APPROACH" and ph ~= "FLARE" and (S.onGround or S.V < 0.5) then
    G0.off = nil
    if S.V < 0.5 and abs(S.vs) < 0.2 and not (S.wowOk and not S.wow) then G0.n = G0.n + 1 else G0.n = 0 end
    if G0.n > 20 or (S.wowOk and S.wow and abs(S.pitch - CFG.parkPitch) < 1) then
      groundY = S.y - CFG.gearOffset                      -- standing or rolling on the wheels: the ground is right here
      if G0.n > 20 then G0.here = { x = S.x, z = S.z, elev = groundY } end
    end
    return
  end
  G0.n = 0
  if FR.lh and ph == "AIR" then groundY = FR.lh.y or groundY; return end
  if ph == "AIR" and FR.gd and FR.gd.y and S.t - FR.gd.t < 2.5 then groundY = FR.gd.y; return end      -- radar: at once
  if ph == "AIR" and (now() - G0.t > 1 or FR.em and S.ra < -1.5) then
    G0.t = now(); G0.off = nil
    local best, bd = nil, 1e18
    local h = G0.here
    -- far from an airport its height says little; ground above the plane cannot be right there
    local top = S.y - CFG.gearOffset - 30
    -- a height is believed if it lies 30 m below the plane, or right next to the airport, or if it is the ordinary height
    -- of the land here (where the plane last stood, or the world's plain): low over flat land the plane must know how low it is
    local plain = h and h.elev or CFG.groundY
    local function ok(e, d) return e <= top or (e <= top + 31 and (d < 1e6 or abs(e - plain) < 20 or abs(e - CFG.groundY) < 20)) end
    if h and not ok(h.elev, (h.x - S.x) ^ 2 + (h.z - S.z) ^ 2) then h = nil end
    if h then bd = (h.x - S.x) ^ 2 + (h.z - S.z) ^ 2; best = h.elev end
    for _, r in pairs(AIRPORTS) do
      local d = (r.x - S.x) ^ 2 + (r.z - S.z) ^ 2
      if d < bd and ok(r.elev or CFG.groundY, d) then bd = d; best = FR.rwElev(r, S.x, S.z) end
    end
    best = best or min(CFG.groundY, top + 27)
    if bd > 9e6 then local m = FR.mapAt(S.x, S.z, true); if m and m <= top and m > best then best = m end end
    local gd = FR.gd      -- a radar under the belly knows better than any list
    if gd and S.t - gd.t < 2.5 then groundY = gd.y or min(best, gd.below or best); return end
    if M.liftT and rwyDep and rwyDep.elev then best = nil end      -- still climbing out: keep the departure ground
    -- landing outside an airport: the best guess stays as it was when the landing was planned; only when the plane has sunk
    -- through it without touching anything the ground must be lower
    if FR.em then best = (S.ra < -1.5) and groundY - 8 or nil end
    if best then groundY = best end
  end
end
-- ===== what the aircraft can find out about the terrain =====
-- (1) Radar Mk.1 blocks (Create: Avionics; optional): one straight beam of 256 m each. One looking down gives the true ground
-- height, one looking ahead warns of mountains. (2) Every height found is kept per 128 m square in /ground.txt, so a way flown
-- once is known the next time. (3) The game tells sea level and the top of the world.
FR.radars, FR.map, FR.mapN = nil, {}, 0
function FR.worldInfo()
  local W0 = {}; FR.world = W0
  pcall(function()
    local d = aero and aero.getDefault and aero.getDefault() or nil; if not d then return end
    W0.dim = tostring(d.dimension); local p = d.pressureFunction.getPoints()
    for _, q in ipairs(p) do if abs(q.value - 1) < 1e-6 then W0.sea = q.altitude end end
    if p[#p] and p[#p].value <= 1e-6 then W0.top = p[#p].altitude end
  end)
end
function FR.mapLoad()
  local p = fs.exists("/ground.txt") and "/ground.txt" or "/ground.txt.tmp"; local f = fs.exists(p) and fs.open(p, "r"); if not f then return end
  for l in (f.readAll() or ""):gmatch("([^\n]+)\n") do      -- (a line without its end was cut off: 120 had become 12)
    local k, h = l:match("^(%-?%d+,%-?%d+)=(%-?%d+)$"); if k then FR.map[k] = tonumber(h); FR.mapN = FR.mapN + 1 end end
  f.close()
end
function FR.mapSave()
  if not FR.mapDirty or not FR.set.ground then return end; FR.mapDirty = nil      -- (written only when the pilot wants it: up to 70 KB. Until the restart it knows them anyway)
  local t = {}; for k, h in pairs(FR.map) do t[#t + 1] = k .. "=" .. h end
  -- (written beside it first: on a full disk the old heights stay, they were all lost)
  local p = "/ground.txt.tmp"; local function put() local f = fs.open(p, "w"); f.write(table.concat(t, "\n") .. "\n"); f.close() end
  if not pcall(put) then pcall(fs.delete, "/log.old"); if not pcall(put) then pcall(fs.delete, p); return end end
  pcall(function() if fs.exists("/ground.txt") then fs.delete("/ground.txt") end; fs.move(p, "/ground.txt") end)
end
function FR.mapDel() for _, p in ipairs({ "/ground.txt", "/ground.txt.tmp" }) do pcall(function() if fs.exists(p) then fs.delete(p) end end) end end
function FR.setGround(on)
  FR.set.ground = on or nil; saveT("/apset.txt", FR.set)
  if on then FR.mapDirty = next(FR.map) ~= nil; FR.mapSave() else FR.mapDel() end
  return on and "GROUND HEIGHTS ARE SAVED" or "GROUND HEIGHTS ARE NOT SAVED"
end
function FR.mapPut(x, z, y)
  local k = floor(x / 128) .. "," .. floor(z / 128); y = floor(y + 0.5)
  local o = FR.map[k]
  if not o then if FR.mapN >= 6000 then return end; FR.mapN = FR.mapN + 1 elseif o >= y then return end
  FR.map[k] = y; FR.mapDirty = true
end
function FR.mapAt(x, z, g) local a, b = FR.map[floor(x / 128) .. "," .. floor(z / 128)], (g and FR.hGr or FR.hLo)(x, z); return a and b and max(a, b) or a or b end
-- /heights.dat: the terrain map made by the desktop program from Distant Horizons or the world itself. Several maps one after the other: a text line
-- "PPH1 cell x0 z0 w h bytes name", then runs of 2 bytes (value, how often), row by row from the north-west. Value v = highest ground there at most -64 + 2 v, 0 = not known
FR.hm = {}
function FR.hmLoad()
  FR.hm = {}; local f = fs.exists("/heights.dat") and fs.open("/heights.dat", "rb"); if not f then FR.hmT = nil; FR.nfUse(); return end
  local s = f.readAll() or ""; f.close(); local i, id, char = 1, 0, string.char
  while i <= #s and #FR.hm < 40 do
    local e = s:find("\n", i, true); if not e then break end
    local c, x, z, w, h, n, nm = s:sub(i, e - 1):match("^PPH1 (%d+) (%-?%d+) (%-?%d+) (%d+) (%d+) (%d+) ?(.*)$"); if not c then break end
    c, x, z, w, h, n = tonumber(c), tonumber(x), tonumber(z), tonumber(w), tonumber(h), tonumber(n)
    if c < 8 or c > 4096 or w * h > 400000 or e + n > #s then break end      -- (cut off or damaged: what came before it counts)
    local t, k, u = {}, 0, 0; for j = e + 1, e + n - 1, 2 do local v, q = s:byte(j, j + 1); t[#t + 1] = char(v):rep(q); k = k + q; u = (u * 7 + v * q) % 1000003 end
    if k == w * h then FR.hm[#FR.hm + 1] = { c = c, x = x, z = z, w = w, h = h, d = table.concat(t), name = nm }; id = (id * 31 + n + k + x + z + u) % 1000003 end
    i = e + n + 1
  end
  FR.hmT = #FR.hm > 0 and id or nil; FR.hmP = nil; FR.nfUse()
end
function FR.hGr(x, z)
  for _, m in ipairs(FR.hm) do local i, k = floor((x - m.x) / m.c), floor((z - m.z) / m.c)
    if i >= 0 and k >= 0 and i < m.w and k < m.h then local v = m.d:byte(k * m.w + i + 1); if v and v > 0 then return 2 * v - 64, m.c end end end
end
-- ----- no-fly zones (guns): circles or areas with corners that it goes round like a peak. /zones.txt: { n = name, x, z, r | p = { { x, z }, ... }, top = Y or nil (any height), off } -----
-- FR.nfL: all of them. FR.nfA: those in use, ready to be asked. FR.nfSkip: those the pilot wants to cross this once
function FR.nfIn(a, x, z)
  if x < a.x0 or x > a.x1 or z < a.z0 or z > a.z1 then return false end
  if a.r2 then return (x - a.x) ^ 2 + (z - a.z) ^ 2 <= a.r2 end
  local P, i = a.p, false; local q = P[#P]; for _, w in ipairs(P) do if (w[2] > z) ~= (q[2] > z) and x < (q[1] - w[1]) * (z - w[2]) / (q[2] - w[2]) + w[1] then i = not i end; q = w end
  return i
end
function FR.nfOn(x, z, all)      -- the highest zone over that place: 9999 = any height, and its name (all: also those it is in right now)
  local h, n; for _, a in ipairs(FR.nfA) do if (all or not a.out) and a.h > (h or -1e9) and FR.nfIn(a, x, z) then h, n = a.h, a.n end end; return h, n
end
function FR.hLo(x, z)      -- ground, and zones low enough to fly over
  local h = FR.hGr(x, z); if FR.nfA[1] and not FR.nfNo then local n = FR.nfOn(x, z); if n and n < CFG.ceiling - 60 then return max(h or -64, n) end end; return h
end
function FR.hAt(x, z)
  local h, c = FR.hGr(x, z); if FR.nfA[1] and not FR.nfNo then local n = FR.nfOn(x, z); if n then return max(h or -64, min(n, CFG.ceiling + 60)), c or 32 end end; return h, c
end
function FR.nfUse()      -- after every change
  local A, id = {}, 0; for _, q in ipairs(FR.nfL) do if not q.off and not FR.nfSkip[q.n] then
    local a = { n = q.n, h = q.top or 9999 }; id = (id * 31 + a.h + 7) % 1000003
    if q.p then a.p = q.p; a.x0, a.x1, a.z0, a.z1 = 1e9, -1e9, 1e9, -1e9; for _, w in ipairs(q.p) do a.x0, a.x1, a.z0, a.z1 = min(a.x0, w[1]), max(a.x1, w[1]), min(a.z0, w[2]), max(a.z1, w[2]); id = (id * 31 + w[1] * 3 + w[2]) % 1000003 end
    else a.x, a.z, a.r2 = q.x, q.z, q.r * q.r; a.x0, a.x1, a.z0, a.z1 = q.x - q.r, q.x + q.r, q.z - q.r, q.z + q.r; id = (id * 31 + q.x * 3 + q.z * 5 + q.r) % 1000003 end
    A[#A + 1] = a end end
  FR.nfA = A; FR.hmId = (FR.hmT or #A > 0) and (FR.hmT or 0) * 1000003 + (#A > 0 and floor(id) + 1 or 0) or nil; FR.hmC, FR.nfP = nil, nil; if FR.nfMark then FR.nfMark() end
end
function FR.nfEdge(a, st, f)      -- f(x, z) along the edge of a zone, a place every st metres
  if a.r2 then local r = sqrt(a.r2); local n = max(12, math.ceil(6.3 * r / st)); for i = 0, n - 1 do local w = i / n * 2 * math.pi; f(a.x + r * sin(w), a.z - r * cos(w)) end; return end
  local q = a.p[#a.p]; for _, w in ipairs(a.p) do local dx, dz = w[1] - q[1], w[2] - q[2]; local n = max(1, math.ceil(sqrt(dx * dx + dz * dz) / st)); for i = 0, n - 1 do f(q[1] + dx * i / n, q[2] + dz * i / n) end; q = w end
end
function FR.nfCells()      -- FR.nfP[k][i] = the highest zone in a square of 256 m, as FR.hmP for the ground
  local P = {}; for _, a in ipairs(FR.nfA) do if not a.out then
    local function put(i, k) local L = P[k]; if not L then L = {}; P[k] = L end; if a.h > (L[i] or -1e9) then L[i] = a.h end end
    FR.nfEdge(a, 64, function(x, z) put(floor(x / 256), floor(z / 256)) end)
    for k = floor(a.z0 / 256), floor(a.z1 / 256) do for i = floor(a.x0 / 256), floor(a.x1 / 256) do if FR.nfIn(a, i * 256 + 128, k * 256 + 128) then put(i, k) end end end end end
  FR.nfP = P
end
function FR.nfMark()      -- it is in a zone (it stands there, or came in): that one does not count until it is out, or it could go nowhere
  local ch; for _, a in ipairs(FR.nfA) do local i = S.x ~= nil and FR.nfIn(a, S.x, S.z) or false; if i ~= (a.out or false) then a.out = i; ch = true end end
  if ch then FR.nfP = nil end; return ch
end
-- the way in to runway r, flown in thought: metres before the threshold where it comes into a zone, and its name
function FR.nfWay(r, A, last)
  if not FR.nfA[1] or not A.tan then return end; local e = r.elev or CFG.groundY or 63; local hi = max(A.hiAlt or 0, A.fafAlt) - CFG.gearOffset; local n; local e0 = A.fafDist + 300
  for d = 0, last or 9000, 40 do local x, z = FR.cvP(r, A, d); local x1, z1 = FR.cvP(r, A, d + 8); local ux, uz = (x1 - x) / 8, (z1 - z) / 8; local W = min(60 + 0.1 * d, 150); local y = min(e + (d + A.aim) * A.tan, d <= e0 and A.fafAlt - CFG.gearOffset or hi)
    for o = -W, W, W / 2 do local h; h, n = FR.nfOn(x - uz * o, z + ux * o, true); if h and h > y - 15 then return d, n end end end
end
function FR.nfFit(r)
  local a = r.app; local D, n; if FR.nfA[1] then FR.appC = nil; D, n = FR.nfWay(r, APP(r)) end
  if D then r.app = a or {}; r.app.nfD, r.app.nfN = D, n elseif a then a.nfD, a.nfN = nil, nil; if next(a) == nil then r.app = nil end end; FR.appC = nil
end
function FR.nfBad(id)      -- the zone that no way in to runway id avoids, or nil
  local r = AIRPORTS[id]; if not r then return end; FR.hmDo(id); return r.app and r.app.nfD and APP(r).nfBad and r.app.nfN or nil
end
function FR.nfOver(x0, z0, x1, z1)      -- the first zone on a straight line
  local d = sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2); local n = max(1, min(600, math.ceil(d / 60))); for i = 0, n do local h, m = FR.nfOn(x0 + (x1 - x0) * i / n, z0 + (z1 - z0) * i / n); if h and h >= CFG.ceiling - 60 then return m end end
end
function FR.nfTxt(s)      -- the words for peaks, when it is a zone
  if not FR.nfA[1] or not (s:find("PEAK") or s:find("HILLS")) then return s end
  if not FR.hmT then return (s:gsub("THE PEAKS", "THE NO-FLY ZONE"):gsub("PEAK AHEAD", "NO-FLY ZONE AHEAD"):gsub(": HILLS ON", ": ZONE ON"):gsub(": HILLS AT", ": ZONE AT")) end
  return (s:gsub("THE PEAKS", "PEAKS AND ZONES"):gsub("PEAK AHEAD", "PEAK OR ZONE AHEAD"))
end
function FR.nfSave(s) saveT("/zones.txt", FR.nfL); FR.nfUse(); for _, r in pairs(AIRPORTS) do r.hmK = nil end; if M.phase == "AIR" and not S.onGround then if PLAN.dest then FR.destNew = true elseif not M.hold then FR.replan() end end; return s end
function FR.nfFind(n) for i, q in ipairs(FR.nfL) do if q.n == n then return q, i end end end
-- puts a zone in, or a changed one in place of the old. q: as in /zones.txt. Gives back a message, and true if it was taken
function FR.nfPut(q, old)
  q.n = tostring(q.n or ""):upper():gsub("[^%w]", ""):sub(1, 8); if q.n == "" then local i = 1; while FR.nfFind("NF" .. i) do i = i + 1 end; q.n = "NF" .. i end
  if q.p then
    if #q.p < 3 then return "A ZONE NEEDS 3 CORNERS OR MORE" elseif #q.p > 40 then return "NOT MORE THAN 40 CORNERS" end
    local x0, x1, z0, z1, A = 1e9, -1e9, 1e9, -1e9, 0; local v = q.p[#q.p]; for _, w in ipairs(q.p) do w[1], w[2] = round(w[1]), round(w[2]); A = A + v[1] * w[2] - w[1] * v[2]; v = w; x0, x1, z0, z1 = min(x0, w[1]), max(x1, w[1]), min(z0, w[2]), max(z1, w[2]) end
    if abs(A) < 5000 then return "THESE CORNERS ENCLOSE NOTHING" elseif max(x1 - x0, z1 - z0) > 60000 then return "A ZONE IS AT MOST 60 km WIDE" end; q.x, q.z, q.r = nil, nil, nil
  else if not (tonumber(q.x) and tonumber(q.z) and tonumber(q.r)) then return "ZONE: NAME X Z RADIUS" end; q.x, q.z, q.r = round(q.x), round(q.z), clamp(round(q.r), 50, 30000) end
  local cross; if q.p then local n = #q.p; local function sd(a, b, c) return (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1]) end
    for i = 1, n - 2 do for k = i + 2, n do if not (i == 1 and k == n) then local a, b, c, d = q.p[i], q.p[i + 1], q.p[k], q.p[k % n + 1]; if sd(a, b, c) * sd(a, b, d) < 0 and sd(c, d, a) * sd(c, d, b) < 0 then cross = true end end end end end
  if q.top then q.top = clamp(round(q.top), -60, 2000); if q.top > (CFG.ceiling or 300) + 60 then q.top = nil end end
  local _, i = FR.nfFind(old or q.n); local _, j = FR.nfFind(q.n); if j and j ~= i then return "THERE IS A ZONE " .. q.n .. " ALREADY" end
  if not i and #FR.nfL >= 40 then return "40 ZONES ARE THE MOST" end
  FR.nfL[i or #FR.nfL + 1] = q; FR.nfSkip[q.n] = nil; FR.nfSave()
  local t = "ZONE " .. q.n .. " SAVED" .. (q.top and ": UP TO Y " .. q.top or ": ANY HEIGHT"); if FR.nfOn(S.x, S.z, true) and select(2, FR.nfOn(S.x, S.z, true)) == q.n then t = t .. ". YOU ARE IN IT" end
  local d = PLAN.dest and FR.nfBad(PLAN.dest); if d == q.n then t = "ZONE " .. q.n .. " BLOCKS THE WAY IN TO " .. PLAN.dest end
  if cross then t = "ZONE " .. q.n .. ": ITS SIDES CROSS, SO IT HAS HOLES. TAP THE CORNERS IN ORDER ROUND IT" end; return t, true
end
function FR.nfCmd(a)      -- zone NAME X Z R [TOP] | NAME corner X Z | NAME top Y|any | NAME r N | NAME on|off|del | clear | (nothing: the list)
  local n = (a[2] or ""):upper(); local k = (a[3] or ""):lower()
  if n == "" or n == "LIST" then local L = {}; for _, q in ipairs(FR.nfL) do L[#L + 1] = q.n .. (q.off and " OFF" or "") end; return #L == 0 and "NO ZONES. TYPE zone NAME X Z RADIUS" or "ZONES: " .. table.concat(L, ", ") end
  if n == "CLEAR" then if #FR.nfL == 0 then return "NO ZONES" end; FR.nfL, FR.nfDr = {}, nil; return FR.nfSave("ALL ZONES DELETED") end
  local q, i = FR.nfFind(n)
  if tonumber(a[3]) then return (FR.nfPut({ n = n, x = tonumber(a[3]), z = tonumber(a[4]), r = tonumber(a[5]), top = tonumber(a[6]) })) end
  if k == "corner" and tonumber(a[4]) and tonumber(a[5]) then local w = { round(tonumber(a[4])), round(tonumber(a[5])) }; local D = FR.nfDr; if D and #D.p >= 3 and not D.no and not (q and q.p and #q.p == #D.p) then D = nil end      -- (that zone is gone or was changed since: corners of three old zones once became one of 19 km)
    if not D or D.n ~= n then D = { n = n, p = {}, top = q and q.top }; for _, v in ipairs(q and q.p or {}) do D.p[#D.p + 1] = { v[1], v[2] } end; FR.nfDr = D end
    if #D.p >= 40 then return "NOT MORE THAN 40 CORNERS" end; D.p[#D.p + 1] = w; if #D.p < 3 then return n .. ": CORNER " .. #D.p .. ", THE NEXT ONE" end
    local c = {}; for _, v in ipairs(D.p) do c[#c + 1] = { v[1], v[2] } end; local t, ok = FR.nfPut({ n = n, p = c, top = D.top, off = q and q.off }); D.no = not ok or nil; return t end      -- (no: refused, three corners in a line for instance: kept for the next one)
  if not q then return "NO ZONE " .. n end
  if k == "del" then table.remove(FR.nfL, i); FR.nfSkip[n], FR.nfDr = nil, nil; return FR.nfSave("ZONE " .. n .. " DELETED") end
  if k == "off" or k == "on" then q.off = k == "off" or nil; FR.nfSkip[n] = nil; return FR.nfSave("ZONE " .. n .. (q.off and " IS OFF" or " IS ON")) end
  if k == "top" then local v = tonumber(a[4]); if not v and a[4] ~= "any" then return "zone " .. n .. " top Y, OR top any" end; q.top = v; return (FR.nfPut(q)) end
  if k == "r" and tonumber(a[4]) and q.r then q.r = tonumber(a[4]); return (FR.nfPut(q)) end
  return "ZONE " .. n .. (q.r and (": %d %d R %d"):format(q.x, q.z, q.r) or ": " .. #q.p .. " CORNERS") .. (q.top and " UP TO Y " .. q.top or "") .. (q.off and " OFF" or "")
end
-- before the takeoff: does the way in, or the trip, cross a zone? Asked once; the second time it is flown through (for this flight only)
function FR.nfAsk()
  if not FR.nfA[1] or not PLAN.dest then return end
  local z = FR.nfBad(PLAN.dest); local t = z and "NO-FLY ZONE " .. z .. " BEFORE " .. PLAN.dest .. FR.othEnd(PLAN.dest)
  if not z then FR.hmPre(); if (FR.hmWay or ""):find("^NO WAY") then
    local r = AIRPORTS[PLAN.dest]; local x, y = S.x, S.z; for _, w in ipairs(PLAN.wps) do z = z or FR.nfOver(x, y, w.x, w.z); x, y = w.x, w.z end; z = z or FR.nfOver(x, y, r.x, r.z); t = z and "NO WAY TO " .. PLAN.dest .. " ROUND NO-FLY ZONE " .. z end end
  if not z then return end
  if FR.nfOk == z .. PLAN.dest then FR.nfOk = nil; FR.nfSkip[z] = true; FR.nfUse(); for _, r in pairs(AIRPORTS) do r.hmK = nil end; msg("FLIES THROUGH NO-FLY ZONE " .. z .. " THIS TIME"); return FR.nfAsk() end
  FR.nfOk = z .. PLAN.dest; msg(t .. ". AGAIN = GO"); return true
end
-- the nearest way out of the zone it is in: a point 400 m outside, if going on along the route would take clearly longer
function FR.nfExit(a)
  local b, bx, bz = 1e9, nil, nil; FR.nfEdge(a, 100, function(x, z) local d = sqrt((x - S.x) ^ 2 + (z - S.z) ^ 2); local w = d < 50 and 0 or abs(wrap180(deg(atan2(x - S.x, -(z - S.z))) - S.trk)); local c = d + w / 57 * S.gs * S.gs / (11 * math.tan(rad(max(CFG.maxBank - 3, 8)))) * 0.7; if c < b then b, bx, bz = c, x, z end end)
  if not bx then return end; local d = max(sqrt((bx - S.x) ^ 2 + (bz - S.z) ^ 2), 1); local w = ROUTE[legIdx]; if not w then return end
  local on, x, z = 0, S.x, S.z; for i = legIdx, #ROUTE do local q = ROUTE[i]; local l = sqrt((q.x - x) ^ 2 + (q.z - z) ^ 2); local n = max(1, math.ceil(l / 100)); for k = 1, n do if not FR.nfIn(a, x + (q.x - x) * k / n, z + (q.z - z) * k / n) then n = 0; break end; on = on + l / n end; if n == 0 then break end; x, z = q.x, q.z end
  if on < b * 1.3 + 500 then return end; local ux, uz = (bx - S.x) / d, (bz - S.z) / d
  for k = 400, 1600, 400 do local x1, z1 = bx + ux * k, bz + uz * k; if not FR.nfIn(a, x1, z1) then return x1, z1 end end
end
function FR.nfTick()
  if not FR.nfA[1] or not S.x then return end
  if S.onGround then FR.nfMark(); if M.phase == "PARKED" and FR.nfAir then FR.nfAir = nil; if next(FR.nfSkip) then FR.nfSkip = {}; FR.nfUse(); for _, r in pairs(AIRPORTS) do r.hmK = nil end end end; return end; FR.nfAir = true
  local was = {}; for _, a in ipairs(FR.nfA) do was[a] = a.out end; FR.nfMark()
  local I; for _, a in ipairs(FR.nfA) do if a.out and a.h > S.y - CFG.gearOffset then I = a end end
  if I then
    if not was[I] and FR.nfSay ~= I.n then msg("IN NO-FLY ZONE " .. I.n) end; FR.nfSay = I.n
    if M.phase == "AIR" and M.ap and M.lat == "LNAV" and not M.hold and not FR.em and S.ra > 60 and FR.deadN == 0 and S.clk - (FR.nfT or -99) > 20 and not FR.late() then FR.nfT = S.clk
      local x, z = FR.nfExit(I); local w = ROUTE[legIdx]; if x and w and w.kind ~= "rwy" and w.kind ~= "faf" and w.name ~= "EXIT" then table.insert(ROUTE, legIdx, { x = x, z = z, name = "EXIT", kind = "avd", pi = w.pi }); msg("IN NO-FLY ZONE " .. I.n .. ": SHORTEST WAY OUT") end end
    return end
  if FR.nfSay then msg("OUT OF NO-FLY ZONE " .. FR.nfSay); FR.nfSay = nil end
  -- flown by hand or on a chosen heading nobody goes round it: a warning 30 s before
  if not (M.ap and M.lat == "LNAV") and M.phase ~= "APPROACH" and M.phase ~= "FLARE" and S.gs > 5 and S.clk - (FR.nfW or -99) > 25 then local t = rad(S.trk)
    for s = 2, 30, 2 do local h, n = FR.nfOn(S.x + sin(t) * S.gs * s, S.z - cos(t) * S.gs * s); if h and h > S.y - CFG.gearOffset + min(S.vs, 0) * s then FR.nfW = S.clk; msg(("NO-FLY ZONE %s IN %d s: TURN AWAY"):format(n, s)); return end end end
end
-- what the map says about the way in to runway r: the tops in it (as if typed), and how much of it is known. Up to 9 km out, as wide as hillFit looks
function FR.hmTops(r, A)
  local key = tostring(A.vr and r.app.cv) .. "/" .. tostring(A.vr and (r.app.cvA or 60)) .. "/" .. r.x .. "," .. r.z .. "," .. r.crs .. "," .. tostring(r.elev)
  FR.hmC = FR.hmC or {}; local q = FR.hmC[r]; if q and q.key == key and q.id == FR.hmId then return q end
  q = { key = key, id = FR.hmId, T = {}, P = {} }; FR.hmC[r] = q
  local e, known, all, last = r.elev or CFG.groundY, 0, 0, 9000; local d = 0
  while d <= last do
    local x, z = FR.cvP(r, A, d); local x2, z2 = FR.cvP(r, A, d + 8); local ux, uz = (x2 - x) / 8, (z2 - z) / 8
    local _, c = FR.hGr(x, z); local st = clamp((c or 32) * 0.7, 16, 60); local W = 60 + d * 0.1; local bx, bh, bz
    for o = -W, W, st do local px, pz = x - uz * o, z + ux * o; local h = FR.hGr(px, pz); all = all + 1
      if h then known = known + 1; h = h - e; if h > 4 and (not bh or h > bh) then bx, bh, bz = px, h, pz end end end
    if bh then q.P[#q.P + 1] = { d, bh }; local b = floor(d / 300); local o = q.T[b]; local v = (bh + 12) / (d + 80); if not o or v > o[4] then q.T[b] = { bx, bh + e, bz, v } end end
    d = d + st
  end
  local T = {}; for b = 0, 30 do if q.T[b] then T[#T + 1] = q.T[b] end end; q.T = T; q.known = all > 0 and known / all or 0
  return q
end
-- (kept with the runway: asked while its approach is worked out, so it must not work out the approach itself)
function FR.hmKnows(r) return FR.hmId ~= nil and r.hmOk == FR.hmId and not r.hmNo end
-- takes the hills before runway id from the map, once per map and runway; if they are too high straight ahead and nobody chose a way in, the best one is taken
function FR.hmDo(id)
  local r = AIRPORTS[id]; if not r or r.tmp or FR.hmIn or not FR.nfA[1] and (not FR.hmId or r.hmNo) and not (r.app and r.app.nfD) and not (r.cvM and not FR.hmId) and not ((r.hmOk or r.hmPt) and not FR.hmT) then return end
  local k = tostring(FR.hmId) .. "/" .. r.x .. "," .. r.z .. "," .. r.crs .. "," .. tostring(r.elev) .. "," .. tostring(r.len)
  if r.hmK == k or PLAN.dest == id and (M.phase == "APPROACH" or M.phase == "FLARE" or M.phase == "AIR" and FR.late()) then return end
  FR.hmIn = true; r.elev = r.elev or CFG.groundY; r.hmK = k
  local ok, e = pcall(function() if r.app and r.app.cv and r.cvM == r.app.cv .. tostring(r.app.cvA) then r.app.cv, r.app.cvA = nil, nil end; r.cvM = nil
    FR.hillFit(r); local A = APP(r)
    if (A.obsBad or A.tooShort or A.legBad) and not (r.app and r.app.cv) and (r.hmOk or A.nfBad or A.legBad and FR.nfA[1]) then local w = FR.cvBest(id); if w and w[1] then r.app = r.app or {}; r.app.cv, r.app.cvA = w[1], w[2]; r.cvM = w[1] .. tostring(w[2]); FR.hillFit(r) end end end)
  FR.hmIn, FR.hfNo, FR.appC = nil, nil, nil; if not ok then FR.hmErr = e end
  if PLAN.dest == id and M.phase == "AIR" then FR.destNew = true end
  saveApts(); return true
end
-- ----- round the peaks: where a leg would cross ground that this plane cannot get over, points are put into the route that lead round it -----
-- FR.hmP[k][i] = highest known ground of a square of 256 m
function FR.hmCoarse()
  local P = {}; for _, m in ipairs(FR.hm) do local n = 0
    for rr = 0, max(1, floor(m.c / 256)) - 1 do for k = 0, m.h - 1 do local pk = floor((m.z + k * m.c) / 256) + rr; local L = P[pk]; if not L then L = {}; P[pk] = L end
      for i = 0, m.w - 1, 64 do local e = min(i + 64, m.w); local V = { m.d:byte(k * m.w + i + 1, k * m.w + e) }
        for q = 1, #V do local v = V[q]; if v > 0 then v = 2 * v - 64; local a = floor((m.x + (i + q - 1) * m.c) / 256); if v > (L[a] or -99) then L[a] = v end; if m.c > 256 then for u = 1, m.c / 256 - 1 do if v > (L[a + u] or -99) then L[a + u] = v end end end end end end end end end
  FR.hmP = P
end
-- a way from A to B (x, z) that keeps c squares away from ground above lim: list of points between them, {} = straight on, nil = there is none
function FR.hmPath(A, B, lim, c, cl)      -- cl: still climbing at A: { y = ground it may be over there, run = metres until it climbs, k = slope }
  if not FR.nfP then FR.nfCells() end; local P, N = FR.hmP, not FR.nfNo and FR.nfP or {}; local ex = max(abs(A.x - B.x), abs(A.z - B.z)); local m = max(5000, ex * 0.35); local s = max(1, math.ceil((ex + 2 * m) / 256 / 90)); local g = 256 * s
  local memo = {}
  local function blk(i, k)      -- 1 = too high (or too close to it), 2 = nothing known there, 0 = free
    local id = i * 65536 + k; local v = memo[id]; if v then return v end; v = 2; local lim = lim
    if cl then lim = min(lim, cl.y + max(0, sqrt(((i + .5) * g - A.x) ^ 2 + ((k + .5) * g - A.z) ^ 2) - cl.run) * cl.k) end
    for z = k * s - c, k * s + s - 1 + c do local L = P[z]; if L then for x = i * s - c, i * s + s - 1 + c do local h = L[x]; if h then if h > lim then v = 1; break end; v = 0 end end end; if v == 1 then break end
      L = N[z]; if L then for x = i * s - c, i * s + s - 1 + c do local h = L[x]; if h and h > lim then v = 1; break end end end; if v == 1 then break end end
    -- where the leg begins and ends the plane has to be anyway
    if v == 1 then local x, z = (i + .5) * g, (k + .5) * g; local e = (c + 1.5) * 256 + g * 0.5; if (x - A.x) ^ 2 + (z - A.z) ^ 2 < e * e or (x - B.x) ^ 2 + (z - B.z) ^ 2 < e * e then v = 3 end end
    memo[id] = v; return v end
  local function clear(x0, z0, x1, z1) local d = sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2); local n = max(1, math.ceil(d / 100)); for j = 0, n do if blk(floor((x0 + (x1 - x0) * j / n) / g), floor((z0 + (z1 - z0) * j / n) / g)) == 1 then return false end end return true end
  if clear(A.x, A.z, B.x, B.z) then return {} end
  local i0, i1, k0, k1 = floor((min(A.x, B.x) - m) / g), floor((max(A.x, B.x) + m) / g), floor((min(A.z, B.z) - m) / g), floor((max(A.z, B.z) + m) / g)
  local si, sk, ti, tk = floor(A.x / g), floor(A.z / g), floor(B.x / g), floor(B.z / g)
  local H, G, from, done = {}, {}, {}, {}      -- H: heap of { cost, i, k }
  local function push(e) local n = #H + 1; H[n] = e; while n > 1 do local u = floor(n / 2); if H[u][1] <= H[n][1] then break end; H[u], H[n] = H[n], H[u]; n = u end end
  local function pop() local t = H[1]; local n = #H; H[1] = H[n]; H[n] = nil; n = n - 1; local a = 1; while true do local b = 2 * a; if b > n then break end; if b < n and H[b + 1][1] < H[b][1] then b = b + 1 end; if H[a][1] <= H[b][1] then break end; H[a], H[b] = H[b], H[a]; a = b end return t end
  local function far(i, k) return sqrt((i - ti) ^ 2 + (k - tk) ^ 2) end
  local s0 = si * 65536 + sk; G[s0] = 0; push({ far(si, sk), si, sk }); local goal = ti * 65536 + tk; local n = 0
  while #H > 0 do local e = pop(); local id = e[2] * 65536 + e[3]
    if not done[id] then done[id] = true; n = n + 1; if n % 8 == 0 then FR.hmBrk(24) end; if id == goal then break end; if n > 9000 then return nil end
      for di = -1, 1 do for dk = -1, 1 do if di ~= 0 or dk ~= 0 then local i, k = e[2] + di, e[3] + dk
        if i >= i0 and i <= i1 and k >= k0 and k <= k1 then local v = blk(i, k); if v ~= 1 then
          local q = i * 65536 + k; local w = G[id] + ((di ~= 0 and dk ~= 0) and 1.414 or 1) * (v == 2 and 1.6 or v == 3 and 2 or 1)
          if not done[q] and w < (G[q] or 1e18) then G[q] = w; from[q] = id; push({ w + far(i, k), i, k }) end end end end end end end end
  if not done[goal] then return nil end
  local W = {}; local q = goal; while q and q ~= s0 do local i = floor((q + 32768) / 65536); table.insert(W, 1, { x = (i + .5) * g, z = (q - i * 65536 + .5) * g }); q = from[q] end
  W[#W] = { x = B.x, z = B.z }      -- as few points as possible: from each one straight to the furthest that can be reached
  local out, x, z, j = {}, A.x, A.z, 1
  while j <= #W do local b = j; for t = #W, j + 1, -1 do if clear(x, z, W[t].x, W[t].z) then b = t; break end end
    if b >= #W then break end; out[#out + 1] = W[b]; x, z = W[b].x, W[b].z; j = b + 1 end
  return out
end
function FR.hmV(y, v) return max(v or 0, FR.vAt(FR.aLim(), pressAt(y)) * 1.01) end      -- about the speed it flies with up there
-- flies the points R[a]..R[b] in thought, with the same rule for beginning a turn as lnav: how close it comes to the ground, before which point, where
function FR.hmFly0(R, a, b, x, z, t)
  FR.hmBm = FR.capOn and FR.deadN > 0 and min(CFG.maxBank, max(FR.bankOut() - abs(FR.bkO or 0), 8)) or CFG.maxBank      -- (what is left for turning with an engine out)
  FR.hmTp = CFG.ceiling - 10; local V = FR.hmV(FR.hmTp, S.onGround and 0 or S.V) * (FR.hmVk or 1); local g = 11 * math.tan(rad(clamp(FR.hmBm - 2, 8, 30))); local Rt = V * V / g
  local low, at, lx, lz, len = 1e9, nil, nil, nil, 0; local rl = CFG.profile and V * FR.rollT(FR.hmBm, V) or V * 1.5; local bk = (x == S.x and z == S.z and not S.onGround) and clamp(S.roll, -45, 45) / max(FR.hmBm, 5) or 0
  for i = a, b do local A, B, C = R[i - 1], R[i], R[i + 1]; if B.hold and B.hold.orb then break end
    local rw = B.kind == "faf" and (R[#R].kind == "rwy" and AIRPORTS[R[#R].name] or PLAN.dest and AIRPORTS[PLAN.dest])      -- (the runway of this way: FR.hmElse asks for another one than the destination)
    local ap = rw and APP(rw)
    if ap and ap.vr then local bx, bz = FR.cvP(rw, ap, ap.cvD); B, C = { x = bx, z = bz, kind = "faf", alt = B.alt }, nil end      -- (the bend itself: hmLeg)
    if ap and A.kind ~= "if" then local dx, dz = rwyDir(ap.vr or rw); if abs((A.x - B.x) * -dz + (A.z - B.z) * dx) > 30 then A = { x = B.x - dx * 20000, z = B.z - dz * 20000, kind = "virt" } end end
    local ux, uz = B.x - A.x, B.z - A.z; local L = max(sqrt(ux * ux + uz * uz), 1); ux, uz = ux / L, uz / L; local crs = deg(atan2(ux, -uz)); local lead = 5
    if C then local cx, cz = C.x - B.x, C.z - B.z; local d = abs(wrap180(deg(atan2(cx, -cz)) - crs)); lead = clamp(Rt * math.tan(rad(min(d, 150) / 2)), 5, max(2000, min(9000, 0.45 * min(L, sqrt(cx * cx + cz * cz))))); lead = max(lead, min(lead + rl, 0.6 * L)) end
    local y = FR.hmTp; if A.kind == "pat" and B.alt then y = min(y, B.alt) end; local yL = rw and B.alt
    local n = 0
    while n < 1100 do n = n + 1; if n % 16 == 0 then FR.hmBrk(16) end; local st = (FR.hmFine and len < 4000) and 40 or V < 60 and 50 or 100
      local px, pz = x - A.x, z - A.z; local along = px * ux + pz * uz; if L - along < lead then break end
      local xt = px * -uz + pz * ux; local w, kt = FR.hmLaw(xt, max(FR.hmBm, 5), Rt); w = wrap180(crs - w - t); local m = deg(st / Rt); if CFG.profile and abs(w) > 135 and w * bk < 0 and abs(bk) * FR.hmBm > 8 then w = w - (w > 0 and 360 or -360) end
      local want = w / m; kt = kt * w / max(FR.hmBm, 5); if abs(kt) < abs(want) then want = kt end; want = clamp(want, -1, 1); FR.hmXt = abs(xt); if (FR.hmRl or FR.hmFine and len < 4000) and CFG.profile then bk = FR.hmRoll(want, bk, st / V, len == 0) else bk = bk + clamp(want - bk, -st / max(rl * 1.6, 1), st / max(rl * 1.6, 1)) end; t = t + (abs(bk) > 1 and (bk < 0 and -1 or 1) * math.tan(rad(abs(bk) * max(FR.hmBm, 5))) / math.tan(rad(max(FR.hmBm, 5))) or bk) * m      -- (a big one takes its time to bank; steeper than usual it turns by the tangent)
      x, z = x + sin(rad(t)) * st, z - cos(rad(t)) * st; len = len + st
      if FR.hmUp and FR.hmUp.y < FR.hmTp then local U = FR.hmUp      -- climbing: 8 s to stop the sink, then with the angle, but only as high as the speed carries it (that rises by 2 m/s each second)
        U.t = U.t + st / U.V; U.V = max(U.V0 + 2 * max(U.t - 10, 0), 5); local c = min(U.y0 + max(0, len - 8 * U.V0) * U.k, FR.hmTp); while U.y + 4 <= c and FR.hmV(U.y + 4) * 1.04 <= U.V do U.y = U.y + 4 end; if U.y + 4 > FR.hmTp then U.y = FR.hmTp end; y = min(y, U.y) end
      if yL and (abs(xt) < FR.hmW() and abs(wrap180(crs - t)) < 30 or L - along < max(y - yL, 0) * 20 + 6 * V) then y = min(y, yL + FR.hmStep(ap, L - along)); if y <= yL then yL = nil end end
      local W = B.kind == "faf" and 100 or 180      -- (on the way the prediction is not exact to 100 m: a peak that far beside it counts)
      for o = -W, W, W == 100 and 100 or 90 do local h = FR.hAt(x + cos(rad(t)) * o, z + sin(rad(t)) * o); if h and y - CFG.gearOffset - h < low then low, at, lx, lz = y - CFG.gearOffset - h, i, x, z end end
      if low < 0 and FR.hmQuick then return low, at, lx, lz, len end
      if low < 8 and FR.hmFine and len < (FR.hmHit or 1e9) then FR.hmHit = len end
      if FR.hmMax and len > FR.hmMax then return low, at, lx, lz, len, x, z, t end
    end
  end
  return low, at, lx, lz, len, x, z, t
end
function FR.hmFly(...)
  if not S.onGround or not CFG.profile then return FR.hmFly0(...) end
  local v, g, q, w = S.V, S.gs, S.press, FR.hmGr; if not w or abs(S.t - w.t) > 1 then w = { t = S.t, p = pressAt(CFG.ceiling - 10), v = FR.hmV(CFG.ceiling - 10) }; FR.hmGr = w end
  S.V, S.gs, S.press = w.v, w.v, w.p; local r = table.pack(pcall(FR.hmFly0, ...)); S.V, S.gs, S.press = v, g, q
  if not r[1] then error(r[2], 0) end; return table.unpack(r, 2, r.n)
end
function FR.hmRoll(want, bk, dt, new)      -- the roll law and the roll model of the aircraft itself, in steps of half a second (bk: part of the largest bank)
  if new then FR.hmRp = S.onGround and 0 or S.p end; local b, w, P, B = bk * max((FR.hmBm or CFG.maxBank), 5), want * max((FR.hmBm or CFG.maxBank), 5), FR.hmRp or 0, CFG.ailEff * max(S.V, 20) * max(S.press or 1, 0.3)
  local n = max(1, floor(dt / 0.6 + 0.5)); dt = dt / n; local A = FR.ailM and B * FR.ailM / CFG.ailEff or B
  for _ = 1, n do local e = w - b; local c = min(G.pmax, G.Kphi * abs(e), sqrt(max(0.8, B) * abs(e))); if e < 0 then c = -c end
    P = P + dt * (clamp((c - P) / dt + CFG.pDamp * P, -A, A) - CFG.pDamp * P); b = b + P * dt end
  FR.hmRp = P; return b / max((FR.hmBm or CFG.maxBank), 5)
end
function FR.hmLaw(xt, bl, Rt)      -- xt: metres beside the leg. The angle it goes back to it with, and the bank for each degree off course
  -- (worked out once a second for steps of 25 m, 200 m further out: it is asked for thousands of times)
  local C = FR.hmIc; if not C or abs(S.t - C.t) > 1 or C.R ~= Rt then C = { t = S.t, R = Rt, i = {}, k = {} }; FR.hmIc = C end
  local ax = abs(xt); local n = ax < 1000 and floor(ax / 25) or 35 + floor(ax / 200); local c = C.i[n]; if c then return xt > 0 and c or -c, C.k[n] end; local x0 = xt; xt = ax
  local ib = FR.inB; FR.xNow, FR.inB = abs(xt), nil; local kt = FR.ktrk(bl); local ic = clamp(deg(atan2(xt, FR.xtkD(max(600, Rt), bl))), -45, 45)
  if CFG.profile and abs(xt) > 60 then
    if abs(xt) > 400 then local pss = clamp(CFG.ailEff * max(S.V, 8) * max(S.press or 1, 0.3) / max(CFG.pDamp, 0.02), 0.2, G.pmax)
      if abs(xt) > 0.45 * S.V * (2 * (bl / pss + 1) + 0.52 * S.V / (11 * math.tan(rad(0.7 * bl)))) and abs(ic) < 30 then ic = (xt > 0) and 30 or -30 end end
    local a, b = 0.7 * Rt, max(S.gs, 8) / FR.turnW(bl); local q = min(deg((sqrt(b * b + 2.4 * a * (abs(xt) - 60)) - b) / (2 * a)), 30); if q > abs(ic) then ic = (xt > 0) and q or -q end
  end
  FR.xNow, FR.inB = nil, ib; C.i[n], C.k[n] = ic, kt; return x0 > 0 and ic or -ic, kt
end
function FR.hmMore(R, i, a0, last, low, x, z, t)      -- the best extra point near R[i] (or in its place); x z t: where the plane comes from
  local f, e, P = max(a0, i - 1), min(last, i + 2), R[i]
  local r0 = FR.hmV(CFG.ceiling - 10) ^ 2 / (11 * math.tan(rad(clamp(CFG.maxBank - 2, 8, 30)))); local best, bc, bl
  local _, _, _, _, len0 = FR.hmFly(R, f, e, x, z, t); FR.hmQuick = true
  for _, q in ipairs({ 0.6, 1.2, 2 }) do for w = 0, 330, 30 do for how = 1, 3 do
    if (how == 1 and P.kind == "avd" and i > a0 - 1) or (how == 2 and i >= a0 and P.kind ~= "faf") or (how == 3 and i < last and R[i + 1].kind ~= "faf") then
      local T = {}; local Q = { x = P.x + sin(rad(w)) * q * r0, z = P.z - cos(rad(w)) * q * r0, name = "RND", kind = "avd", pi = P.pi }
      for k = 1, #R do if k == i and how == 2 then T[#T + 1] = Q end; T[#T + 1] = (k == i and how == 1) and Q or R[k]; if k == i and how == 3 then T[#T + 1] = Q end end
      local l, _, _, _, len = FR.hmFly(T, f, min(e + #T - #R, #T), x, z, t); local c = min(l, 30) * 400 - (len - len0)
      if l > low + 3 and (not bc or c > bc) then best, bc, bl = T, c, l end
    end end end; if bl and bl >= 28 then break end end
  FR.hmQuick = nil; return best
end
function FR.hmTurns(R)      -- where a turn swings over a peak one more point begins it elsewhere (or a point of the way round is moved)
  local function faf() local l = #R; while l > 2 and R[l].kind ~= "faf" do l = l - 1 end; if R[l] and R[l].kind ~= "faf" then l = #R; for i = 2, #R do if R[i].hold then l = i - 1; break end end end; return l end      -- (no runway: as far as the first circle)
  local a0, n, tried = 2, 0, {}; while R[a0] and R[a0].kind == "ppos" do a0 = a0 + 1 end
  local function start(i) local A, B = R[i - 1], R[i]; if not S.onGround and i <= a0 then return S.x, S.z, S.trk end; return A.x, A.z, deg(atan2(B.x - A.x, -(B.z - A.z))) end
  if S.onGround then a0 = a0 + 1 end      -- (the first turn after the takeoff is worked out at the liftoff: hmOut)
  for _ = 1, 5 do
    local last = faf(); if last < 3 or a0 > last then break end
    local low, at = FR.hmFly(R, a0, last, start(a0)); if low >= 25 or not at or n >= 4 then return n, low end
    at = max(at - 1, 2); if tried[R[at]] then return n, low end; tried[R[at]] = true      -- the point whose turn it is
    local best = FR.hmMore(R, at, a0, last, low, start(max(a0, at - 1))); if not best then return n, low end
    n = n + 1; while #R > 0 do R[#R] = nil end; for k, v in ipairs(best) do R[k] = v end
    local c = 0; for _, v in ipairs(R) do if v.kind == "avd" then c = c + 1; v.name = "RND" .. c end end
  end
  return n
end
function FR.hmSet(R)
  local f = #R; while f > 2 and R[f].kind ~= "faf" do f = f - 1 end; local I, F = R[f - 1], R[f]; local rw = PLAN.dest and AIRPORTS[PLAN.dest]
  if not CFG.profile or f < 4 or I.kind ~= "if" or F.kind ~= "faf" or not rw or APP(rw).vr then return end
  local a = max(2, f - 3); local P, Q = R[a - 1], R[a]; local x, z, t = P.x, P.z, deg(atan2(Q.x - P.x, -(Q.z - P.z))); if a == 2 and not S.onGround then x, z, t = S.x, S.z, S.trk end
  local dx, dz = rwyDir(rw); FR.hmRl = true; local l0 = FR.hmFly(R, a, f, x, z, t); local o0, best, bo = FR.hmXt or 0, nil, nil; if o0 < 50 then return end
  bo = 0.6 * o0
  for _, k in ipairs({ 1500, 3000, 5000, 8000, 12000 }) do local N = {}; for q, v in pairs(I) do N[q] = v end; N.x, N.z = I.x - dx * k, I.z - dz * k; R[f - 1] = N
    local l = FR.hmFly(R, a, f, x, z, t); local o = FR.hmXt or 0; if l >= min(l0, 30) and o < bo then best, bo = N, o; if o < 50 then break end end end
  R[f - 1] = best or I; FR.hmSd = ("%.0f>%.0f"):format(o0, best and bo or o0)
end
function FR.hmRound()
  if not FR.hmP then FR.hmCoarse() end
  FR.hmWay, FR.hmCov = nil, nil; local R, n, no = { ROUTE[1] }, 0, false; local top = CFG.ceiling - 10 - CFG.gearOffset
  local ob; for i = 2, #ROUTE do local A, B = ROUTE[i - 1], ROUTE[i]; ob = ob or B.hold and B.hold.orb      -- (a circle and what comes after it: worked out again when it leaves the circle)
    if ob then
    elseif B.kind == "wp" or B.kind == "pat" or B.kind == "if" or B.kind == "ma" then local lim, W = top - 40, nil
      if A.kind == "pat" and B.alt then lim = min(lim, B.alt - CFG.gearOffset - 25) end      -- (already low there)
      if not ((A.x - B.x) ^ 2 + (A.z - B.z) ^ 2 > 200000 ^ 2) then
        local cl; if i == 2 and A.kind == "ppos" and S.y < top then cl = { y = (S.onGround and groundY or S.y - CFG.gearOffset) - 25, run = S.onGround and 1200 or 0, k = math.tan(rad(CFG.climbFpa * 0.75)) } end
        for _, q in ipairs({ { 0, 2, cl }, { 0, 1, cl }, { 15, 1, cl }, { 0, 1 }, { 15, 1 } }) do W = FR.hmPath(A, B, lim + q[1], q[2], q[3]); if W then break end end
        if not W then no = true end
        for _, w in ipairs(W or {}) do n = n + 1; R[#R + 1] = { x = w.x, z = w.z, name = "RND" .. n, kind = "avd", pi = B.pi, alt = B.kind == "ma" and B.alt or nil, altType = B.kind == "ma" and B.altType or nil } end end end
    R[#R + 1] = B end
  FR.hmQuick = nil; local okT, more, lw = pcall(FR.hmTurns, R); if okT then n = n + more; FR.hmLow = lw else FR.hmErr = more; FR.hmQuick = nil end
  local okS, eS = pcall(FR.hmSet, R); FR.hmRl = nil; if not okS then FR.hmErr = eS end
  if PLAN.dest and AIRPORTS[PLAN.dest] and APP(AIRPORTS[PLAN.dest]).legBad then no = true end
  local all, un = 0, 0
  local rv = PLAN.dest and AIRPORTS[PLAN.dest]; local av = rv and APP(rv); if not (av and av.vr) then av = nil end
  for i = 2, #R do local A, B = R[i - 1], R[i]; if av and B.kind == "faf" then for d = av.fafDist, av.ifDist, 200 do all = all + 1; if not FR.hGr(FR.cvP(rv, av, d)) then un = un + 1 end end; A = B end
    local d = sqrt((A.x - B.x) ^ 2 + (A.z - B.z) ^ 2); local m = max(1, min(400, floor(d / 200))); for j = 0, m do all = all + 1; if not FR.hGr(A.x + (B.x - A.x) * j / m, A.z + (B.z - A.z) * j / m) then un = un + 1 end end end
  FR.hmCov = not no and un <= all * 0.03 and FR.hmId or nil
  ROUTE = R; FR.hmWay = no and "NO WAY ROUND THE PEAKS" or n > 0 and "ROUTE GOES ROUND THE PEAKS" or nil
  if FR.hmWay and not FR.hmMute and FR.hmWayS ~= (PLAN.dest or "") .. FR.hmWay then FR.hmWayS = (PLAN.dest or "") .. FR.hmWay; msg(FR.hmWay) end
end
-- after a go-around: the side and the length of the climb straight ahead that keep it clear of the ground (R: the pattern as laid out). nil = no map, or as it is
function FR.hmGa(rw, A, alt)
  if not FR.hmId then return end; local R0 = ROUTE; for _, w in ipairs(R0) do if w.hold then return end end
  local dx, dz = rwyDir(rw); local f = #R0; while f > 2 and R0[f].kind ~= "faf" do f = f - 1 end
  local function make(m, d) local R = {}
    for i, w in ipairs(R0) do if w.kind == "ma" then local v = {}; for k, q in pairs(w) do v[k] = q end
      local a, o = (w.x - rw.x) * dx + (w.z - rw.z) * dz, (w.x - rw.x) * -dz + (w.z - rw.z) * dx; if m then o = -o end; if a > 0 then a = a + d end
      v.x, v.z = rw.x + dx * a - dz * o, rw.z + dz * a + dx * o; w = v end; R[i] = w end
    return R end
  local function low(R) local e = #R; while e > 2 and R[e].kind ~= "faf" do e = e - 1 end
    local y0 = S.y + min(S.vs, 0) * 4; FR.hmUp = { y = y0, y0 = y0, V0 = max(S.V - 4, 5), V = max(S.V, 5), t = 0, k = math.tan(rad(CFG.climbFpa * 0.75)) }; local ok, l, _, _, _, len = pcall(FR.hmFly, R, 2, e, S.x, S.z, S.trk); FR.hmUp = nil; if not ok then FR.hmErr = l; return 1e9, 0 end; return l, len end
  local best, bl, bn = R0, low(R0)
  if bl < 30 then for _, d in ipairs({ 0, 2000, 4000, 7000 }) do for m = 0, (A.vr or rw.app and rw.app.side) and 0 or 1 do if d > 0 or m > 0 then
    local R = make(m == 1, d * FR.dk); local l, n = low(R); if min(l, 30) * 400 - n > min(bl, 30) * 400 - bn then best, bl, bn = R, l, n end end end end end
  ROUTE = best
  if bl < 30 then local mu, w0 = FR.hmMute, FR.hmWay; FR.hmMute = true; local ok, e = pcall(FR.hmRound); FR.hmMute = mu; if not ok then FR.hmErr = e; ROUTE = best else local l = low(ROUTE); if l <= bl then ROUTE = best; FR.hmWay = w0 else bl = l end end end
  FR.hmGaL = bl
end
-- C: just lifted off: turn at once, or straight on first, or round the other way? Each way is flown in thought over the map; the shortest one that stays 30 m clear counts
function FR.toGo()
  if not FR.toJ then FR.toJ = S.clk; FR.hmSl = true; local ok, e = pcall(buildRoute, S.x, S.z); FR.hmSl = nil; if not ok then FR.toJ = nil; error(e, 0) end end
  if (FR.hmLt or FR.hmCo) and S.clk - FR.toJ < 8 and S.clk >= FR.toJ then return end      -- (straight on until the way round the peaks is worked out)
  FR.toJ = nil; M.lat = "LNAV"; local ok, w = pcall(FR.hmOut); if not ok then FR.hmErr = w; w = nil end; msg(w or "LNAV")
end
function FR.hmOut()
  FR.stpT = nil; local W = ROUTE[legIdx]; if not FR.hmId or not W then return end
  local V = max(S.V, 15) * 1.05; local R = V * V / (max(S.grav or 0, 5) * math.tan(rad(clamp(CFG.maxBank - 3, 8, 30)))); local k = math.tan(rad(CFG.climbFpa * 0.8)); local up = CFG.ceiling - 10
  local want = wrap180(deg(atan2(W.x - S.x, -(W.z - S.z))) - S.trk); local q0 = want >= 0 and 1 or -1
  local gd = (FR.hAt(S.x, S.z) or groundY) + 8
  local function fly(s, q, f)
    local W, j = W, legIdx; local x, z, t, y, low, turned, st = S.x, S.z, S.trk, S.y, 1e9, 0, 60; s = s + V * 2.5; local d = 0
    while d < 16000 do local R = R; if y > S.y + 30 then local v = FR.hmV(y, V); R = v * v / (max(S.grav or 0, 5) * math.tan(rad(clamp(CFG.maxBank - 1.5, 8, 30)))) end; R = R * f
      if d >= s then local w = wrap180(deg(atan2(W.x - x, -(W.z - z))) - t); local m = deg(st / R)
        if turned < 330 and abs(w) > m and (turned > 0 or q == q0 or abs(want) > 5) then local e = (abs(w) < 60 and turned > 30) and (w > 0 and 1 or -1) or q; t = t + e * m; turned = turned + m else t = t + w end end
      x, z = x + sin(rad(t)) * st, z - cos(rad(t)) * st; d = d + st; y = min(up, y + st * k); 
      local C, wx, wz = ROUTE[j + 1], W.x - x, W.z - z; local L = sqrt(wx * wx + wz * wz)
      if W.hold and W.hold.orb and L < FR.orbR(W) + R then break end
      if L < 9000 and d > s then local cx, cz, e = 0, 0, 0; if C then cx, cz = C.x - W.x, C.z - W.z; e = abs(wrap180(deg(atan2(cx, -cz)) - deg(atan2(wx, -wz)))) end
        if L < clamp(R * math.tan(rad(min(e, 150) / 2)), 300, max(2000, min(9000, 0.45 * min(L, sqrt(cx * cx + cz * cz))))) then if not C or C.kind == "rwy" or C.hold and C.hold.orb or j > legIdx + 1 then break end; W, j = C, j + 1; turned = 31 end end
      for o = -180, 180, 60 do local h = FR.hAt(x + cos(rad(t)) * o, z + sin(rad(t)) * o); if h and h > gd then low = min(low, y - CFG.gearOffset - h) end end end
    return low
  end
  local b, bs, bq
  for i = 1, 2 do
  if i == 2 then b = nil; k = math.tan(rad(min(CFG.hillFpa or 12, 1.5 * CFG.climbFpa))); FR.stpT = S.clk + 45 end      -- (the usual climb is not enough: steeply for a while)
  for _, s in ipairs({ 0, 600, 1200, 2000, 3000 }) do for _, q in ipairs({ q0, -q0 }) do local c = min(fly(s, q, 0.83), 45); if c > (b or 0) then c = min(c, fly(s, q, 0.93), fly(s, q, 1.08)) end; if not b or c > b + 1 then b, bs, bq = c, s, q end end; if b >= 45 then break end end
  if b >= 30 then break end end
  b = b or 45; FR.hmO = b; FR.hmDir = S.clk + 240; if bs == 0 and bq == q0 then return end
  local a = rad(S.trk); local x, z = S.x + sin(a) * (bs + V * 2), S.z - cos(a) * (bs + V * 2); local P = {}
  if bs > 0 then P[1] = { x = x, z = z, name = "OUT1", kind = "avd", pi = W.pi } end
  local v = FR.hmV(up, V); R = (R + v * v / (max(S.grav or 0, 5) * math.tan(rad(clamp(CFG.maxBank - 3, 8, 30))))) / 2
  if bq ~= q0 then P[#P + 1] = { x = x + sin(a) * R + cos(a) * bq * 1.5 * R, z = z - cos(a) * R + sin(a) * bq * 1.5 * R, name = "OUT2", kind = "avd", pi = W.pi } end
  local function put() for i = #P, 1, -1 do table.insert(ROUTE, legIdx, P[i]) end end
  local rw = PLAN.dest and AIRPORTS[PLAN.dest]
  if #P > 0 and rw and FR.near == rw and W.kind ~= "wp" then
    local L, B0 = P[#P], P[#P - 1] or S; local t = deg(atan2(L.x - B0.x, -(L.z - B0.z)))
    for i = #ROUTE, legIdx, -1 do if ROUTE[i].kind == "pat" or ROUTE[i].kind == "avd" then table.remove(ROUTE, i) end end
    local B = FR.nearBase(rw, APP(rw), L.x, L.z, t); if B then table.insert(ROUTE, legIdx, B) end; put()
    local e = #ROUTE; while e > 2 and ROUTE[e].kind ~= "faf" do e = e - 1 end; local ok, l = pcall(FR.hmFly, ROUTE, legIdx + #P, e, L.x, L.z, t); FR.hmOl = ok and l or nil
    if not ok or l < 25 then FR.nearNo, FR.near = rw, nil; buildRoute(S.x, S.z); put() end
  else put() end
  return bq ~= q0 and (bq > 0 and "TURNING RIGHT: HILLS ON THE LEFT" or "TURNING LEFT: HILLS ON THE RIGHT") or "STRAIGHT ON FIRST: HILLS AT THE SIDE"
end
-- metres from the end of the takeoff run until the steep climb stands: seen in 17 takeoffs, 40 to 130; more as long as no takeoff was measured
function FR.hmPull() local _, n = FR.toRun(1); return n > 0 and 140 or 300 end
-- A: the hill that decides after a takeoff straight ahead: d = metres from here, h = height to be reached there. rem: runway left, run: takeoff run
function FR.hmHill(rem, run, crs, x0, z0)
  if not FR.hmId then return end
  x0, z0 = x0 or S.x, z0 or S.z; local a = rad(crs); local best, B, any; local q = FR.hmPull()
  for d = rem + 60, run + 3500, 40 do local W = 40 + 0.08 * (d - rem); local h
    for o = -W, W, 40 do local v = FR.hLo(x0 + sin(a) * d + cos(a) * o, z0 - cos(a) * d + sin(a) * o); if v and v > (h or -99) then h = v end end
    if h and h > groundY + 4 then local need = h + (CFG.obsClear or 15) + CFG.gearOffset; local w = need - (groundY + CFG.gearOffset + max(0, d - run - 300) * math.tan(rad(CFG.hillFpa or 12)))
      if groundY + CFG.gearOffset + max(0, d - run - q) * math.tan(rad(CFG.climbFpa * 0.85)) < need then any = true end
      if not best or w > best then best = w; B = { d = d, h = need, x0 = x0, z0 = z0 } end end end
  return any and B or nil      -- (the usual climb gets over all of it: nothing special)
end
function FR.cornL(A, rw, L0)      -- how long the corner into the glideslope may be: as long as this aircraft needs, but 30 m clear of the ground under it
  local c = FR.cnC; if c and c.A == A and abs(c.v - S.gs) < 8 then return max(c.L, L0) end
  local W = S.gs * min(13 * sqrt(A.gs / max(CFG.elEff * A.vapp, 0.05)), 20); local dI = (A.fafAlt - A.elevC) / A.tan
  local know = FR.hmKnows(rw); local flat = not (FR.terrTop() or A.obsD or rw.tops); if flat then W = max(min(W, 2 * (dI - 28 * S.gs)), L0) elseif not know then W = min(W, 96 / A.tan) end      -- (hills, but no map: at most 12 m under the corner)
  while know and W > L0 do local ok = true
    for i = 0, 24 do local u = W * i / 24; local d = dI + W / 2 - u - A.aim; if d < 0 then break end
      local x, z = FR.cvP(rw, A, d); local x2, z2 = FR.cvP(rw, A, d + 8); local ux, uz = (x2 - x) / 8, (z2 - z) / 8
      for o = -60, 60, 60 do local h = FR.hAt(x - uz * o, z + ux * o); if not h or A.fafAlt - A.tan * u * u / (2 * W) - CFG.gearOffset - h < 30 then ok = false end end end
    if ok then break end; W = W * 0.85 end
  FR.cnC = { A = A, v = S.gs, L = W }; return max(W, L0)
end
function FR.pushH(a)      -- how high over the ground a big aircraft with a weak elevator has to begin a descent this steep
  local qa = max(CFG.elEff * a.vapp, 0.05); local v = 1.1 * a.vapp * sin(rad(a.gs)); return max(CFG.flareH, (v - 0.9) / 0.15) + v * 6 * sqrt(a.gs / qa) end
function FR.hotIn(r, a, h, by)      -- is the glideslope too short to slow down on it? (idle takes off about 2.5 m/s each second, the slope gives some of it back; seen: 1.6 to 2.5)
  if not CFG.profile or FR.prop or (S.mass or 0) <= 0 then return false end
  local tf = FR.terrFloor(); if tf then local hi = min(tf, CFG.ceiling - 15) - (r.elev or 0) - CFG.gearOffset; h = max(h or 0, FR.hmFin(r, a, hi) or hi) end      -- (where the descent really begins)
  h = min(max(a.fafAgl, h or 0, FR.pushH(a)), CFG.ceiling - 15 - (r.elev or 0) - CFG.gearOffset); local v = FR.vAt(FR.aLim(), pressAt((r.elev or 0) + CFG.gearOffset + h)) + 3
  local w = 1.12 * a.vapp; if by then return v > by * a.vapp end; return v > w and (v * v - w * w) / (2 * max(2.5 - (S.grav or 11) * sin(rad(a.gs)), 0.4)) > (h - a.tch) / math.tan(rad(a.gs))
end
-- The way in to runway r begins at the terrain line (hi metres over the runway). On the last straight leg the map knows every hill: the lowest height that stays
-- 40 m over them, and how long a level piece it needs before the glideslope. In thin air up there the aircraft is far too fast for the short way down (plane 20: 134 instead of 90 m/s)
function FR.hmFin(r, a, hi)
  if not FR.hmT or FR.hmOff or a.fafAgl > hi - 25 or FR.short == r or FR.near == r or FR.capOn or a.cv == "L" or a.cv == "R" then return end
  local L = max(1200 * FR.dk, CFG.Vapp * 14); local key = ("%s/%s/%s/%s/%.0f/%.1f/%.0f/%.0f/%.0f/%s"):format(r.x, r.z, r.crs, r.elev, hi, a.gs, a.aim, a.fafAgl, L, FR.hmId); FR.hmFc = FR.hmFc or {}
  local c = FR.hmFc[key]; if c then return c.lo, L end; if (FR.hmFn or 0) > 150 then FR.hmFc, FR.hmFn = {}, 0 end; c = {}; FR.hmFc[key] = c; FR.hmFn = (FR.hmFn or 0) + 1
  local dx, dz = rwyDir(r); local e, tn = r.elev or CFG.groundY, math.tan(rad(a.gs)); local W = clamp(CFG.Vapp * 5, 150, 450); local lo = a.fafAgl
  for _ = 1, 12 do
    local d0 = max((lo - a.tch) / tn - a.aim, 600); local top, all, no = -1e9, 0, 0
    for d = d0 - 300, d0 + L + (hi - lo) / 0.052 + 1500 * FR.dk, 60 do for o = -W, W, 60 do local h = FR.hAt(r.x - dx * d - dz * o, r.z - dz * d + dx * o); all = all + 1; if h then top = max(top, h) else no = no + 1 end end end
    if no > all * 0.03 then return nil, L end
    local need = top - e + (CFG.terrClear or 40)
    if need <= lo then c.lo = lo; return lo, L end
    lo = max(lo + 10, need); if lo > hi - 25 then return nil, L end
  end
end
-- highest ground under the last straight leg, metre by metre outwards, from the map; shortens a.ifDist; true: no length is clear
function FR.hmLeg(rw, a)
  if not FR.hmId or FR.hmOff or (a.cv == "L" or a.cv == "R") and not a.vr or not FR.vAt or (S.mass or 0) <= 0 then return end
  local W, st = FR.hmW(), 60; local key = ("%s/%s/%s/%s/%.0f/%s"):format(rw.x, rw.z, rw.crs, rw.elev, W, a.vr and ("%s/%d/%d/%.2f/%s"):format(a.cv, a.cvF, a.cvR, a.cvW, FR.hmId) or FR.hmId); FR.hmLc = FR.hmLc or {}; local q = FR.hmLc[key]
  if not q then if (FR.hmLm or 0) > 40 then FR.hmLc, FR.hmLm = {}, 0 end; q = {}; FR.hmLc[key] = q; FR.hmLm = (FR.hmLm or 0) + 1 end
  local dx, dz = rwyDir(rw)
  local function top(k) local t = q[k]; if a.vr and not t then      -- along the bend
      t = -1e9; local w = min(W, 60 + 0.1 * k * st); local x, z = FR.cvP(rw, a, k * st); local x1, z1 = FR.cvP(rw, a, k * st + 10); local ux, uz = (x1 - x) / 10, (z1 - z) / 10
      for o = -w, w, max(min(st, w / 3), 20) do t = max(t, FR.hAt(x - uz * o, z + ux * o) or -1e9) end; q[k] = t end
    if not t then t = -1e9; local w = min(W, 60 + 0.1 * k * st); for o = -w, w, max(min(st, w / 3), 20) do t = max(t, FR.hAt(rw.x - dx * k * st - dz * o, rw.z - dz * k * st + dx * o) or -1e9) end; q[k] = t end; return t end
  local y = max(a.hiAlt or 0, a.fafAlt) - CFG.gearOffset - 20; local k0 = math.ceil((a.fafDist + 300) / st); local k1 = floor((a.ifDist + 1000) / st); local ko
  for k = k0, min(k1, 700) do if top(k) > y then ko = k; break end end
  if not ko then return end
  local V = FR.hmV(y); local R = V * V / (11 * math.tan(rad(clamp(CFG.maxBank - 2, 8, 30)))); local D = ko * st - 1000
  if D >= max(a.fafDist, a.vr and a.cvD or 0) + max(3 * R, 3000 * FR.dk, a.hiAgl and a.hiL or 0) then a.ifDist = D; return end
  return true
end
function FR.hmW() return clamp(CFG.Vapp * 5, 150, 450) end      -- half the width of the strip hmFin looks at
function FR.hmStep(A, d)      -- d metres before the FAF: how much higher than there
  if not FR.hmId or FR.hmOff or not A or not A.hiAgl or not A.hiL then return 0 end; return clamp((d - A.hiL) * 0.052, 0, max(A.hiAlt - A.fafAlt, 0))
end
function FR.hmHigh(A, rw, rem, crz)      -- still turning onto the last leg: not yet down to the height that is only safe on it
  local w = ROUTE[legIdx]; if not FR.hmId or FR.hmOff or FR.M.phase ~= "AIR" or not w or w.kind ~= "faf" or not A.hiAgl then FR.hmLnd = nil; return false end
  if FR.hmLnd == w then return false end
  local dx, dz = rwyDir(rw); local xt = (S.x - rw.x) * -dz + (S.z - rw.z) * dx
  if abs(xt) < FR.hmW() and abs(wrap180(S.trk - rw.crs)) < 30 or rem < max(crz - A.fafAlt, 0) / math.tan(rad(CFG.descFpa)) + 6 * S.gs then FR.hmLnd = w; return false end
  return true
end
-- the climb rate at which it still levels off in d metres
function FR.hmVs(d) return sqrt(6 * max(d - 6, 0.5)) end
-- the terrain line: taken from the map when nobody has set one, and raised when the map knows higher ground
function FR.hmLine()
  if not FR.hmT then return end
  local L, key = {}, FR.hmT .. (FR.terr.kind and "" or "?")      -- L: the places with runways, 2 km apart or more
  for _, r in pairs(AIRPORTS) do if not r.tmp then local a = rad(r.crs); local x, z = r.x + sin(a) * (r.len or 0) / 2, r.z - cos(a) * (r.len or 0) / 2; local new = true
    for _, q in ipairs(L) do if (q[1] - x) ^ 2 + (q[2] - z) ^ 2 < 4e6 then new = false; break end end; if new and #L < 40 then L[#L + 1] = { x, z } end end end
  local sx, sz = 0, 0; for _, q in ipairs(L) do sx, sz = sx + q[1], sz + q[2] end; key = ("%s/%d/%.0f/%.0f"):format(key, #L, sx / 2000, sz / 2000)
  if FR.hmLn == key then return end; FR.hmLn = key
  local all, un = 0, 0      -- how much of the land between them is not on the map (one place alone: 10 km round it)
  for i = 1, #L do for j = i + 1, #L do local dx, dz = L[j][1] - L[i][1], L[j][2] - L[i][2]; local d = sqrt(dx * dx + dz * dz); local n = min(60, math.ceil(d / 400))
    for k = 0, n do local u = k / n * d; if u > 3000 and d - u > 3000 then all = all + 1; if not FR.hGr(L[i][1] + dx * k / n, L[i][2] + dz * k / n) then un = un + 1 end end end end end
  if #L == 1 then for i = -10, 10 do for k = -10, 10 do all = all + 1; if not FR.hGr(L[1][1] + i * 1000, L[1][2] + k * 1000) then un = un + 0.3 end end end end
  local part = #L == 0 or un > all * 0.03
  if part and FR.terr.map and FR.terr.map == tostring(FR.terr.kind) .. tostring(FR.terr.top) then FR.terr = {}; saveT("/terrain.txt", FR.terr); FR.hmLn = nil; msg("THE MAP SHOWS ONLY A PART: HOW HIGH IS THE LAND?") end      -- (taken from the map, and now there is a runway farther away)
  local hi = 0; for _, m in ipairs(FR.hm) do for i = 1, #m.d, 4096 do hi = max(hi, max(m.d:byte(i, i + 4095))) end end; hi = 2 * hi - 64; FR.hmTop = hi
  local t = tonumber(FR.terr.top); if t and t >= hi or not t and FR.terr.kind == "flat" then return end
  if part and not FR.terr.kind then      -- (the question stays, but the hills on the map count at once)
    if hi >= (CFG.groundY or 63) + 15 then FR.terr.top = hi; msg("THE MAP SHOWS HILLS UP TO Y " .. hi .. ", BUT NOT ALL THE LAND: HOW HIGH IS IT?") end; return end
  local g = CFG.groundY or 63; FR.terr.auto = nil
  if hi < g + 15 and not t then FR.terr.top, FR.terr.kind = nil, "flat" else FR.terr.top = hi; FR.terr.kind = hi - (FR.world and FR.world.sea or 63) > 110 and "mountains" or "hills" end
  FR.terr.map = not t and tostring(FR.terr.kind) .. tostring(FR.terr.top) or nil
  msg(FR.terrSet())
end
function FR.hmFree(w)      -- may the way be changed now?
  if not FR.hmId or M.phase ~= "AIR" or not M.ap or M.lat ~= "LNAV" or M.hold or S.ra < (FR.deadN > 0 and 30 or 60) or FR.em or not w then return false end
  return not (w.kind == "rwy" or w.kind == "hold" or w.hold or w.kind == "faf" and (w.cv or sqrt((w.x - S.x) ^ 2 + (w.z - S.z) ^ 2) < 5000 * FR.dk))
end
-- (never more than 105 deg to a side: further round, a small drift decides whether it turns left or right, and it turned the other way than thought: planes60/57)
-- a place for the circle that keeps it clear of the peaks: x, z, course, side (1 right), clearance. The usual one (straight ahead) if that is clear
function FR.hmPlace(s0, y, hx, hz, hc, lt)
  if not FR.hmP then FR.hmCoarse() end
  local k1 = CFG.profile and min(FR.sv or 1, 1) or 1; local gs = max(S.gs * (k1 < 1 and 1.1 or 1), 60 * k1); local R = gs * gs / (11 * math.tan(rad(max(CFG.maxBank - 3, 5)))); y = y - CFG.gearOffset; local b, B = -999, nil; local leg = 12 * S.gs; local wd = CFG.profile and max(0, 0.5 * CFG.maxBank / clamp((FR.ailM or CFG.ailEff) * max(S.V, 8) * max(S.press or 1, 0.3) / max(CFG.pDamp, 0.02), 0.2, G.pmax) + 0.5 / max(CFG.pDamp, 0.1) - 5) * S.gs / R or 0
  local function top(x, z, c, q) local m = -99; local a = rad(c); local ux, uz, vx, vz = sin(a), -cos(a), cos(a) * q, sin(a) * q      -- the racetrack from the point x z on the course c, with room inside and outside
    if not FR.nfP then FR.nfCells() end; local P, N = FR.hmP, not FR.nfNo and FR.nfP or {}; local function at(u, v) local X, Z = x + ux * u + vx * v, z + uz * u + vz * v; local L = P[floor(Z / 256)]; m = max(m, L and L[floor(X / 256)] or y - 29); L = N[floor(Z / 256)]; m = max(m, L and L[floor(X / 256)] or -99) end      -- (unknown land: taken only when nothing known is clear by more) (the highest ground of each 256 m: nothing slips through between two points)
    for k = 0.78, 1.2 + 115 / R + wd, max(min(115 / R, 0.14), 0.01) do if y - m <= b then return m end; local n = max(18, math.ceil(6.3 * R * k / 220)); for i = 0, n - 1 do local t = i / n * 2 * math.pi; local u = sin(t) * R * k; if u <= 0 then u = u - leg end; at(u, R - cos(t) * R * k) end
      for i = 0, math.ceil(leg / 220) do for _, v in ipairs({ R - R * k, R + R * k }) do at(-min(i * 220, leg), v) end end end
    return m end
  local function try(x, z, c, q)
      local g = y - top(x, z, c, q)
      if g > b then FR.hmRl = true; local T = { { x = S.x, z = S.z, kind = "ppos" }, { x = x, z = z, kind = "avd" }, { x = x + sin(rad(c)) * 100, z = z - cos(rad(c)) * 100, kind = "avd" } }
        if CFG.profile then for _, k in ipairs({ 1.07, 0.92 }) do if g > b then FR.hmVk = k; local ok, l = pcall(FR.hmFly, T, 2, 2, S.x, S.z, S.trk); FR.hmVk = nil; if not ok then error(l, 0) end; g = min(g, l) end end end
        if g > b then g = min(g, (FR.hmFly(T, 2, 2, S.x, S.z, S.trk))) end; FR.hmRl = nil; if CFG.profile and FR.hmXt > 200 + 0.15 * R then g = min(g, 11) end end      -- (still beside the way there: the circle would lie elsewhere)
      if g > b then b = g; B = { x, z, c, q } end; return b > 30 end
  if hx then leg = lt * S.gs; if try(hx, hz, hc, s0) then return B, b, true end; leg = 12 * S.gs; if B and b >= 28 then B[5] = true else b, B = -999, nil end end      -- (the usual place)
  for _, f in ipairs({ 800, 800 + R, 800 + 2 * R }) do for _, d in ipairs({ 0, 30, -30, 60, -60, 85, -85, 105, -105 }) do if d == 0 or f > 800 then
    local c = S.trk + d; for _, q in ipairs({ s0, -s0 }) do if try(S.x + sin(rad(c)) * f, S.z - cos(rad(c)) * f, c, q) then return B, b end end end end end
  return B, b, B and B[5] and true or nil
end
-- the search for a way takes up to half a second in the game's computer: in the air it is done in slices beside the flying, one each turn of the loop
function FR.hmBrk(w) local C = FR.hmCo; if C and C.on then C.n = C.n + w; if C.n > ((FR.hmSeeD or 1e9) < max(6000, 45 * S.V) and 2000 or 800) then C.n = 0; coroutine.yield() end end end
function FR.hmJob(R, done) FR.hmCo = { co = coroutine.create(function() FR.hmRound() end), r = ROUTE, i = legIdx, t = S.t, n = 0, done = done, v = { r = R, i = 2 } } end
function FR.hmRun()
  local C = FR.hmCo; if C.r ~= ROUTE or C.i ~= legIdx or S.t < C.t or S.t - C.t > 30 or S.onGround or M.phase ~= "AIR" then FR.hmCo = nil; return end      -- (the route is another one now: forget it)
  local v = C.v; local a, b, c, d, e, f, g, h = ROUTE, legIdx, FR.hmWay, FR.hmCov, FR.hmLow, FR.hmDir, FR.hmMute, FR.hmQuick
  ROUTE, legIdx, FR.hmWay, FR.hmCov, FR.hmLow, FR.hmDir, FR.hmMute, FR.hmQuick = v.r, v.i, v.w, v.c, v.l, v.d, true, v.q
  local rl, rp = FR.hmRl, FR.hmRp; FR.hmRl, FR.hmRp = v.rl, v.rp
  C.on = true; local ok, er = coroutine.resume(C.co); C.on = false; v.rl, v.rp = FR.hmRl, FR.hmRp; FR.hmRl, FR.hmRp = rl, rp
  v.r, v.i, v.w, v.c, v.l, v.d, v.q = ROUTE, legIdx, FR.hmWay, FR.hmCov, FR.hmLow, FR.hmDir, FR.hmQuick
  ROUTE, legIdx, FR.hmWay, FR.hmCov, FR.hmLow, FR.hmDir, FR.hmMute, FR.hmQuick = a, b, c, d, e, f, g, h
  if not ok then FR.hmErr = er end
  if not ok or coroutine.status(C.co) == "dead" then FR.hmCo = nil; C.done(ok, v) end
end
-- takes the way found, if it stays clear by m flown from where the plane is now; else everything as it was
function FR.hmTake(ok, v, m)
  if not ok then return false, -99 end
  local a, b, c, d, e, f = ROUTE, legIdx, FR.hmWay, FR.hmCov, FR.hmLow, FR.hmDir; local q = v.r[1]; if q.kind == "ppos" then v.r[1] = { x = S.x, z = S.z, name = "PPOS", kind = "ppos" } end
  ROUTE, legIdx, FR.hmWay, FR.hmCov, FR.hmLow, FR.hmDir = v.r, 2, v.w, v.c, v.l, nil; local okn, en = pcall(FR.hmNew); if not okn then FR.hmErr = en end; local l = okn and FR.hmLow or -99
  if l >= m then return true, l end
  ROUTE, legIdx, FR.hmWay, FR.hmCov, FR.hmLow, FR.hmDir = a, b, c, d, e, f; return false, l
end
-- from here, looking closely: with the speed it has now and 10 % slower (a turn costs speed, and slower it turns tighter: planes60/59 flew 200 m beside the way it had thought). The worse one counts
function FR.hmBoth(R, a, b)
  local U = FR.hmUp; local U2 = U and { y = U.y, y0 = U.y0, V0 = U.V0, V = U.V, t = U.t, k = U.k }
  FR.hmFine, FR.hmHit = true, nil; local ok, l, i, x, z = pcall(FR.hmFly, R, a, b, S.x, S.z, S.trk); FR.hmUp = U2; FR.hmVk = 0.9; local ok2, l2, i2, x2, z2 = pcall(FR.hmFly, R, a, b, S.x, S.z, S.trk); FR.hmFine, FR.hmVk = nil, nil
  if not ok then error(l, 0) elseif not ok2 then error(l2, 0) end
  if l2 < l then return l2, i2, x2, z2 end; return l, i, x, z
end
function FR.hmLate()
  local R = FR.hmLt; FR.hmLt = nil; if R ~= ROUTE or legIdx ~= 2 or S.onGround then return end
  local C = {}; for i, w in ipairs(R) do C[i] = w end
  FR.hmJob(C, function(ok, v) if FR.hmTake(ok, v, -1e9) and FR.hmWay then msg(FR.hmWay) end end)
end
-- From far away there is a way, from close by there is none, a little further on there is one again: like this it went round and round for 35 minutes before a runway with a no-fly zone
-- on its final. Four times nothing, for more than 4 minutes, and never 2 km nearer to the place than before: that is no way
function FR.hmLoop(no)
  local rw = PLAN.dest and AIRPORTS[PLAN.dest]; if not rw then FR.hmLp = nil; return false end
  local L, d = FR.hmLp, sqrt((rw.x - S.x) ^ 2 + (rw.z - S.z) ^ 2)
  if not L or L.dest ~= PLAN.dest or S.t < L.t or d < L.d - 2000 then L = { dest = PLAN.dest, t = S.t, d = d, n = 0 }; FR.hmLp = L end
  if no and S.t - (L.tn or -99) > 15 then L.n, L.tn = L.n + 1, S.t; L.go = L.n >= 4 and S.t - L.t > 240 end
  return L.go
end
function FR.hmStop()
  local lp = FR.hmLoop()
  if not (FR.hmWw or lp) or FR.fuel.low or not lp and ((FR.hmSee or 99) >= 3 or FR.hmSt == ROUTE) or not FR.hmFree(ROUTE[legIdx]) then return end      -- (only for a peak that is really hit, not for the warning)
  local w = ROUTE[legIdx]; local R = S.gs * S.gs / (11 * math.tan(rad(max(CFG.maxBank - 6, 6)))); if (FR.hmSeeD or 0) > 3 * R + 2500 and not lp or S.t - (FR.hmSt0 or -99) < 5 then return end
  local ar = FR.arCur(); local at = FR.arRec(ar); if at then      -- a lane of an area with something in the way: the next one
    if (FR.hmWt or -99) <= (FR.hmNo or -99) then return end      -- (the search took a while, and the plane has climbed since: look once more first)
    FR.hmSt0 = S.t; at.k = ar.ar + 1 - (at.nd or 0); at.done = at.k > at.n; at.fly = nil; FR.hmWw, FR.hmBad = nil, 0; FR.hmSl = true; buildRoute(S.x, S.z, ar.pi); FR.hmSl = nil; msg("LANE " .. ar.ar .. " BLOCKED: " .. (at.done and "AREA FLOWN" or "NEXT ONE")); return end
  FR.hmSt0 = S.t; local _, b = FR.hmPlace(1, S.y); if b < 12 then return end      -- (no room for the circle here: on, and look again)
  FR.hmSt = ROUTE; local k = w.kind; if k == "faf" then w.kind = "fax" end; FR.cmd("hold here force"); FR.askH = ROUTE[legIdx]; w.kind = k; FR.hmHeld = { r = ROUTE, t = S.t, k = 0, dest = PLAN.dest, lp = lp, n0 = lp and 18 or nil }; FR.hmLp = nil; msg("NO WAY ROUND THE PEAKS: CIRCLING. WHERE TO?")
end
-- nobody answered for 5 minutes: is there a clear way to the first straight leg of another runway? Then there (the fuel does not last for ever)
function FR.hmElse(H)
  local L = {}; for id in pairs(AIRPORTS) do if id ~= PLAN.dest and not FR.noUse(id) and not FR.unk(id) then L[#L + 1] = { id, FR.wayTo(id) } end end
  if #L == 0 then return end; table.sort(L, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end; return a[1] < b[1] end); H.q = (H.q or 0) % #L + 1; local id, w = L[H.q][1], L[H.q][2]
  local U = FR.fuel; if U.endur and U.endur < FR.timeTo(w) * 1.25 + 60 then return end
  local rw = AIRPORTS[id]; local A = APP(rw); local dx, dz = rwyDir(rw); local d = max(A.ifDist, (A.hiL or 0) + 3000)
  FR.hmJob({ { x = S.x, z = S.z, name = "PPOS", kind = "ppos" }, { x = rw.x - dx * d, z = rw.z - dz * d, name = "IF", kind = "if", alt = A.hiAlt, altType = "@" },
    { x = rw.x - dx * A.fafDist, z = rw.z - dz * A.fafDist, name = "FAF", kind = "faf", alt = A.fafAlt, altType = "@" }, { x = rw.x, z = rw.z, name = id, kind = "rwy" } }, function(ok, v) if FR.hmHeld ~= H or not M.hold then return end
    local a, b, c, e, f, g = ROUTE, legIdx, FR.hmWay, FR.hmCov, FR.hmLow, FR.hmDir; local go = FR.hmTake(ok, v, 25); ROUTE, legIdx, FR.hmWay, FR.hmCov, FR.hmLow, FR.hmDir = a, b, c, e, f, g
    if go then local was = PLAN.dest; FR.hmHeld, FR.hmWw, FR.hmBad, FR.hmSt, FR.askH, M.hold, M.holdExit = nil, nil, 0, nil, nil, nil, false; FR.cmd("divert " .. id); msg("NO WAY TO " .. tostring(was or "THAT PLACE") .. ", NO ANSWER: GOING TO " .. id) end end)
  return true
end
-- in that circle: every 8 s, from another place and heading, it looks again for a way, straight on or by one place at the side
function FR.hmBack()
  local H = FR.hmHeld; if H.r ~= ROUTE or H.dest ~= PLAN.dest or M.phase ~= "AIR" or not M.ap or M.lat ~= "LNAV" or FR.em or not ROUTE[legIdx] or ROUTE[legIdx].kind ~= "hold" then FR.hmHeld = nil; return end
  if not M.hold or S.t - H.t < 8 then return end
  H.t = S.t; H.k = H.k + 1; H.n0 = (H.n0 or 0) + 1; if H.n0 > 37 and H.k % 3 == 0 and FR.hmElse(H) then return end; if H.lp then return end; local o, oi = ROUTE, legIdx; local T = { { x = S.x, z = S.z, name = "PPOS", kind = "ppos" } }
  if H.k % 2 == 0 then local R = S.gs * S.gs / (11 * math.tan(rad(max(CFG.maxBank - 2, 8)))); local d = ({ 0, 60, -60, 100, -100 })[floor(H.k / 2) % 5 + 1]; local f = ({ 1.5, 3, 5 })[floor(H.k / 2) % 3 + 1]; local c = rad(S.trk + d)
    T[2] = { x = S.x + sin(c) * R * f, z = S.z - cos(c) * R * f, name = "RND0", kind = "avd", pi = o[oi + 1] and o[oi + 1].pi }; if FR.hmFly({ T[1], T[2], o[oi + 1] or T[2] }, 2, 2, S.x, S.z, S.trk) < 20 then return end end
  for i = oi + 1, #o do if not (o[i].name or ""):find("^RND") and not (o[i].name or ""):find("^OUT") then T[#T + 1] = o[i] end end
  local rw = PLAN.dest and AIRPORTS[PLAN.dest]; for k = 2, #T do if T[k].kind == "faf" and rw and T[k - 1].kind ~= "if" and not T[k].cv then
    local A = APP(rw); local dx, dz = rwyDir(rw); table.insert(T, k, { x = rw.x - dx * A.ifDist, z = rw.z - dz * A.ifDist, name = "IF", kind = "if", alt = A.hiAlt, altType = "@" }); break end end
  if #T < 2 or T[#T].kind == "avd" or T[2].kind == "faf" then return end
  FR.hmJob(T, function(ok, v) if FR.hmHeld ~= H or not M.hold then return end
    if FR.hmTake(ok, v, 25) then FR.hmHeld, FR.hmWw, FR.hmBad, FR.hmSt, M.hold, M.holdExit = nil, nil, 0, nil, nil, false; msg("FOUND A WAY ROUND THE PEAKS: GOING ON") end end)
end
-- the route now in place, made from here: how close does it really come to the ground, flown from exactly here? (FR.hmLow begins at its first point)
function FR.hmUpNow()
  if not S.onGround and M.vert == "ALT" and M.altSel < CFG.ceiling - 12 and S.y < CFG.ceiling - 12 then return { y = max(S.y, M.altSel), y0 = max(S.y, M.altSel), V0 = max(S.V - 4, 5), V = max(S.V, 5), t = 0, k = 0 } end
  if not S.onGround and S.y < CFG.ceiling - 12 then local y0 = S.y + min(S.vs, 0) * 4; return { y = y0, y0 = y0, V0 = max(S.V - 4, 5), V = max(S.V, 5), t = 0, k = FR.deadN > 0 and max(S.vs, 0) * 0.7 / max(S.V, 10) or math.tan(rad(CFG.climbFpa * 0.3)) } end
end
function FR.hmNew()
  local f = #ROUTE; while f > 2 and ROUTE[f].kind ~= "faf" do f = f - 1 end; if ROUTE[f].kind ~= "faf" then f = #ROUTE end; for i = 2, f do if ROUTE[i].kind == "hold" or ROUTE[i].hold or ROUTE[i].kind == "rwy" then f = i - 1; break end end
  FR.hmUp = FR.hmUpNow(); local okf, l = pcall(FR.hmBoth, ROUTE, 2, max(f, 2)); FR.hmUp = nil; if not okf then error(l, 0) end; if f < 2 then l = 1e9 end; FR.hmLow = min(FR.hmLow or (PLAN.dest and -99 or l), l)
end
-- moving the points a little did not help: first somewhere else, and the way round from there. One place each second: 27 of them, the ones with the smallest turn first
function FR.hmNeed(K)
  if K.l >= 3 or not K.d then return 20 end
  return clamp(0.8 * (K.d / max(S.V, 10) - (S.t - K.t)), 8, 20)
end
function FR.hmSeek()
  local K = FR.hmK; if K.o ~= ROUTE or K.oi ~= legIdx or S.t - K.t > 90 or S.t < K.t then FR.hmK = nil; return end
  local R = S.gs * S.gs / (11 * math.tan(rad(max(CFG.maxBank - 2, 8)))); 
  while K.i < 27 do K.i = K.i + 1; local d, f = ({ 0, 25, -25, 50, -50, 80, -80, 105, -105 })[floor((K.i - 1) / 3) + 1], ({ 1.3, 2.4, 4 })[(K.i - 1) % 3 + 1]
    local c = rad(S.trk + d); local Q = { x = S.x + sin(c) * R * f, z = S.z - cos(c) * R * f, name = "RND0", kind = "avd", pi = K.rest[1] and K.rest[1].pi }; local T = { { x = S.x, z = S.z, name = "PPOS", kind = "ppos" }, Q }; for i = 1, #K.rest do T[#T + 1] = K.rest[i] end
    FR.hmUp = FR.hmUpNow(); local okq, lq = pcall(FR.hmFly, T, 2, 2, S.x, S.z, S.trk); FR.hmUp = nil; if not okq then error(lq, 0) end; if lq >= FR.hmNeed(K) then
      FR.hmJob(T, function(ok, v) if FR.hmTake(ok, v, FR.hmNeed(K)) then FR.hmK, FR.hmWw, FR.hmBad = nil, nil, 0; msg("ROUTE GOES ROUND THE PEAKS") end end)
      return end end
  FR.hmK = nil; if K.l < 3 then FR.hmWay, FR.hmWw = "NO WAY ROUND THE PEAKS", true; FR.hmLoop(true) end; FR.hmNo = S.t      -- (nothing: FR.hmStop circles)
end
function FR.hmWatch()
  if FR.hmCo then return end
  if FR.hmK then if FR.hmFree(ROUTE[legIdx]) then FR.hmSeek() else FR.hmK = nil end; return end
  if S.t - (FR.hmWt or -9) < 3 and S.t >= FR.hmWt or not FR.hmFree(ROUTE[legIdx]) then return end
  FR.hmWt = S.t; local w = ROUTE[legIdx]
  if FR.hmDir and abs(S.roll) <= 8 and abs(wrap180(deg(atan2(w.x - S.x, -(w.z - S.z))) - S.trk)) > 120 then return end      -- (the turn after the takeoff goes round a chosen way: hmFly does not know it)
  local f = legIdx; while ROUTE[f] and ROUTE[f].kind ~= "faf" do if ROUTE[f].kind == "hold" or ROUTE[f].kind == "rwy" or ROUTE[f].hold then break end; f = f + 1 end
  if not ROUTE[f] or ROUTE[f].kind ~= "faf" then f = f - 1 end; if f < legIdx or legIdx < 2 then return end
  FR.hmUp = FR.hmUpNow()      -- (not up yet)
  FR.hmMax = 13000; local okf, l, _, x, z = pcall(FR.hmBoth, ROUTE, legIdx, f); FR.hmUp, FR.hmMax = nil, nil; if not okf then error(l, 0) end; FR.hmSee, FR.hmSeeD = l, x and min(sqrt((x - S.x) ^ 2 + (z - S.z) ^ 2), FR.hmHit or 1e9); if l >= 3 and FR.hmWw then FR.hmWay, FR.hmWw = nil, nil end      -- (past it)
  local n = l < 15 and (FR.hmBad or 0) + 1 or 0; FR.hmBad = n; if l >= 3 then FR.hmWw = nil end
  if n < 2 and not (l < 3 and FR.hmSeeD < 7000) or w.kind == "faf" and l >= 0 or FR.hmSeeD > 12000 or S.t - (FR.hmWr or -99) < clamp(0.25 * FR.hmSeeD / max(S.V, 10), 3, 15) then return end
  FR.hmWr = S.t; local o, oi = ROUTE, legIdx; local R = { { x = S.x, z = S.z, name = "PPOS", kind = "ppos" } }
  if w.kind == "faf" then for i = oi - 1, 1, -1 do if o[i].kind == "if" then R[2] = o[i]; break end end;       -- (on the long last leg: back to its beginning. After a go-around there may be none in the route)
    local rw = PLAN.dest and AIRPORTS[PLAN.dest]; if not R[2] and rw then local A = APP(rw); local dx, dz = rwyDir(rw); R[2] = { x = rw.x - dx * A.ifDist, z = rw.z - dz * A.ifDist, name = "IF", kind = "if", alt = A.hiAlt, altType = "@" } end; if not R[2] then return end end
  for i = oi, #o do if not (o[i].name or ""):find("^RND") and not (o[i].name or ""):find("^OUT") then R[#R + 1] = o[i] end end
  FR.hmJob(R, function(ok, v)
    local got, l2 = FR.hmTake(ok, v, l + 5); if got then if FR.hmWay then msg(FR.hmWay); if FR.hmWay:find("^NO WAY") then FR.hmLoop(true) end end else FR.hmSt = nil end
    if not got or l2 < 15 then local q = {}; for i = 2, #R do q[#q + 1] = R[i] end; FR.hmK = { o = ROUTE, oi = legIdx, i = 0, t = S.t, l = l, rest = q, d = FR.hmSeeD } end end)
end
-- clearance of a turn by d degrees at the bank b (from the roll it has now, the ailerons give pr deg/s2), then straight on
function FR.escFly(d, b, pr, D)
  local x, z, t, ph, P, V = S.x, S.z, S.trk, S.roll, S.p, max(S.gs, 10); local y = S.y - CFG.gearOffset + min(S.vs, 0) * 3; local lo, L, q, left = 999, 0, d < 0 and -1 or 1, abs(d); local t1 = 1; local pd = max(CFG.pDamp, 0.02)      -- (a sluggish one takes 6 s before its bank changes at all: rolled as rollLaw does)
  D = D or min(9000, max(60 * V, 3000))
  while L < D do
    if left <= 0 and t1 <= 0 and abs(ph) < 1.5 and abs(P) < 0.5 then local ux, uz = sin(rad(t)), -cos(rad(t)); local st = max(V * 0.5, 60)      -- (straight on)
      while L < D and lo >= -40 do L = L + st; x, z = x + ux * st, z + uz * st; for o = -130, 130, 130 do local h = FR.hAt(x - uz * o, z + ux * o); if h and y - h < lo then lo = y - h end end end; break end
    local want = (t1 > 0 and S.roll) or (left > 0 and q * b) or 0; t1 = t1 - 0.5
    for _ = 1, 2 do local e = want - ph; local c = (e < 0 and -1 or 1) * min(G.pmax, G.Kphi * abs(e), sqrt(max(pr, 0.4) * abs(e))); P = P + 0.25 * (clamp((c - P) / 0.25 + pd * P, -pr, pr) - pd * P); ph = ph + 0.25 * P end
    local w = deg(11 * math.tan(rad(ph)) / V) * 0.5; t = t + w; left = left - q * w; if left <= 0 then L = L + V * 0.5 end
    local ux, uz = sin(rad(t)), -cos(rad(t)); x, z = x + ux * V * 0.5, z + uz * V * 0.5
    for o = -130, 130, 130 do local h = FR.hAt(x - uz * o, z + ux * o); if h and y - h < lo then lo = y - h end end
    if lo < -40 then break end
  end
  return lo
end
function FR.escB()      -- bank the wings can carry here (level), and how hard it can roll
  local nz = clamp(CFG.maxAlpha / max(S.alpha, 2) / max(cos(rad(S.roll)), 0.5) * 0.85, 1, 1.3)
  local b = clamp(deg(math.acos(1 / nz)), CFG.maxBank, 35); if FR.capOn then b = min(b, max(FR.bankOut() - abs(FR.bkO or 0), 8)) end
  return b, (FR.ailM or CFG.ailEff) * max(S.V, 8) * max(S.press or 1, 0.3) * 0.85
end
function FR.escBest(b, pr, l0)
  local bl, bd = l0, nil
  for _, a in ipairs({ 40, 60, 80, 100, 120, 140, 165 }) do for _, q in ipairs({ 1, -1 }) do if bl < 25 then local l = FR.escFly(q * a, b, pr); if l > bl then bl, bd = l, q * a end end end end
  return bd, bl
end
function FR.hmEsc()
  local E = FR.esc
  if E then
    local w = ROUTE[legIdx]; if E.q and not FR.back and M.ap and M.phase == "AIR" and M.lat == "LNAV" and not M.hold and not FR.em and w and w.kind ~= "rwy" and not w.hold and ROUTE[legIdx + 1] then      -- (another way was chosen: is it clear?)
      FR.hmUp = FR.hmUpNow(); FR.hmMax = 6000; local ok, q = pcall(FR.hmBoth, ROUTE, legIdx, ROUTE[legIdx + 1].kind == "rwy" and legIdx or legIdx + 1); FR.hmUp, FR.hmMax = nil, nil; if not ok then error(q, 0) end
      if q < 15 then FR.hmCo, FR.hmK = nil, nil; FR.back = E.b; M.lat = "HDG"; M.hdgSel = E.h; msg("PEAK AHEAD: FIRST THE TURN, THEN THE NEW WAY") end
    end
    if FR.back ~= E.b or M.lat ~= "HDG" or M.hdgSel ~= E.h or not M.ap then FR.esc = nil; return end      -- (the pilot chose something else, or another watch took over)
    -- the heading hold flattens the bank long before its aim: it is told a heading beyond it until the turn is nearly done
    if E.q then local left = E.q * wrap180(E.g - S.trk); if left < 8 and left > -90 or S.clk - E.t > 60 then E.q = nil; E.h = E.g else E.h = round(S.trk + E.q * clamp(left + 45, 45, 150)) % 360 end; M.hdgSel = E.h end
    if E.q or FR.hmCo or S.clk - (E.t2 or -99) < 2 then return end
    -- on the clear heading: straight on until a way is found that really is clear (at once back to the route turned it into the same peak again: planes60/32)
    E.t1 = E.t1 or S.clk; E.t2 = S.clk; local el = S.clk - E.t1; local b, pr = FR.escB()
    if FR.escFly(0, b, pr, 1.2 * S.gs * S.gs / (11 * math.tan(rad(b))) + 6 * S.gs) < 15 then local bd, bl = FR.escBest(b, pr, -30); if bd and bl > 0 then E.g, E.q, E.t = round(S.trk + bd) % 360, bd > 0 and 1 or -1, S.clk; return end end
    if el > 120 then FR.esc, FR.back = nil, nil; M.lat = E.lat; FR.cmd("hold here force"); FR.askH = ROUTE[legIdx]; FR.hmHeld = { r = ROUTE, t = S.t, k = 0, dest = PLAN.dest }; msg("NO WAY ROUND THE PEAKS: CIRCLING. WHERE TO?"); return end
    local R = { { x = S.x, z = S.z, name = "PPOS", kind = "ppos" } }
    for i = legIdx, #ROUTE do if not (ROUTE[i].name or ""):find("^RND") and not (ROUTE[i].name or ""):find("^OUT") then R[#R + 1] = ROUTE[i] end end
    if #R < 2 then return end
    local rw = PLAN.dest and AIRPORTS[PLAN.dest]; if R[2].kind == "faf" and rw then local A = APP(rw); local dx, dz = rwyDir(rw); local q; for i = legIdx, 1, -1 do if ROUTE[i].kind == "if" then q = ROUTE[i]; break end end
      table.insert(R, 2, q or { x = rw.x - dx * A.ifDist, z = rw.z - dz * A.ifDist, name = "IF", kind = "if", alt = A.hiAlt, altType = "@" }) end
    FR.hmJob(R, function(ok, v) if FR.esc ~= E or FR.back ~= E.b or M.lat ~= "HDG" or M.hdgSel ~= E.h then return end
      if FR.hmTake(ok, v, el < 45 and 20 or 8) then FR.esc, FR.back = nil, nil; M.lat = E.lat; FR.hmWt, FR.hmWr, FR.hmBad, FR.hmWw, FR.hmK, FR.hmSt, FR.hmSee = nil, nil, 0, nil, nil, nil, nil; msg("CLEAR OF THE PEAKS: GOING ON") end end); return
  end
  local w = ROUTE[legIdx]; local dF = w and w.kind == "faf" and legIdx > 1 and ROUTE[legIdx - 1].kind == "if" and (M.phase == "AIR" or M.phase == "APPROACH") and M.ap and (M.lat == "LNAV" or M.lat == "LOC") and not M.hold and not FR.em and S.ra > (FR.deadN > 0 and 30 or 60) and sqrt((w.x - S.x) ^ 2 + (w.z - S.z) ^ 2) or nil
  if FR.back or not dF and not FR.hmFree(w) or S.t - (FR.escT or -99) < 2 and S.t >= FR.escT then return end; FR.escT = S.t
  local see, far
  if dF then      -- (the straight leg to the beginning of the final, level: nobody else looks there when the final is a slanted one)
    local rb = w.cv and PLAN.dest and AIRPORTS[PLAN.dest]; local A = rb and APP(rb)
    if A and A.vr then      -- (the leg as it is flown to the beginning of the bend, then the bend)
      if abs(S.roll) > 8 then return end; local b, pr = FR.escB(); far = 1.2 * S.gs * S.gs / (11 * math.tan(rad(b))) + 6 * S.gs; local bx, bz = FR.cvP(rb, A, A.cvD); local d0 = sqrt((bx - S.x) ^ 2 + (bz - S.z) ^ 2)
      FR.hmUp = S.y < CFG.ceiling - 12 and { y = S.y, y0 = S.y, V0 = max(S.V - 4, 5), V = max(S.V, 5), t = 0, k = 0 } or nil; FR.hmMax = far; local ok, q = pcall(FR.hmBoth, ROUTE, legIdx, legIdx); FR.hmUp, FR.hmMax = nil, nil; if not ok then error(q, 0) end; see = q
      if abs(wrap180(deg(atan2(bx - S.x, -(bz - S.z))) - S.trk)) < 30 then for d = A.cvD, max(A.cvD - (far - d0), 600), -60 do local x, z = FR.cvP(rb, A, d); local x2, z2 = FR.cvP(rb, A, d + 8); local ux, uz = (x2 - x) / 8, (z2 - z) / 8
        local y = min(S.y, d >= A.fafDist and A.fafAlt or A.elevC + (d + A.aim) * A.tan) - CFG.gearOffset; for o = -60, 60, 60 do local h = FR.hAt(x - uz * o, z + ux * o); if h and y - h < see then see = y - h end end end end
      if see >= 3 then return end; far = 0
    elseif dF < 300 or abs(S.roll) > 8 or abs(wrap180(deg(atan2(w.x - S.x, -(w.z - S.z))) - S.trk)) > 15 then return
    else
    local b, pr = FR.escB(); far = min(1.2 * S.gs * S.gs / (11 * math.tan(rad(b))) + 6 * S.gs, dF); see = FR.escFly(0, b, pr, far); if see >= 3 then return end
    FR.hmUp = S.y < CFG.ceiling - 12 and { y = S.y, y0 = S.y, V0 = max(S.V - 4, 5), V = max(S.V, 5), t = 0, k = 0 } or nil; FR.hmMax = far; local ok, q = pcall(FR.hmBoth, ROUTE, legIdx, legIdx); FR.hmUp, FR.hmMax = nil, nil; if not ok then error(q, 0) end; if q >= 3 then return end; see = min(see, q); far = 0 end
  else
  if not FR.hmCo and not FR.hmK and (FR.hmSee or 99) >= 3 then return end      -- (the watch looks itself every 3 s, except while it searches)
  local f = legIdx; while ROUTE[f + 1] and (ROUTE[f].kind == "wp" or ROUTE[f].kind == "avd" or ROUTE[f].kind == "if" or ROUTE[f].kind == "pat") and not ROUTE[f].hold do f = f + 1 end; if ROUTE[f].kind ~= "faf" then f = f - 1 end; if f < legIdx or legIdx < 2 then return end
  FR.hmUp = FR.hmUpNow(); FR.hmMax = 8000; local ok, q, _, hx, hz = pcall(FR.hmBoth, ROUTE, legIdx, f); FR.hmUp, FR.hmMax = nil, nil; if not ok then error(q, 0) end; see = q; if see >= 3 or not hx then return end
  far = min(sqrt((hx - S.x) ^ 2 + (hz - S.z) ^ 2), FR.hmHit or 1e9)
  end
  local b, pr = FR.escB(); local R = S.gs * S.gs / (11 * math.tan(rad(b))); local late = far <= 1.2 * R + 6 * S.gs; if not late and far > 1.2 * R + (4 + 2 * sqrt((abs(S.roll) + b) / max(pr, 0.2))) * S.gs then return end
  local bd, bl = FR.escBest(b, pr, max(see, -40) + 10); if not late and bl >= 80 then return end      -- (there is time yet: the search may still find a way)
  if (not bd or bl < 6) and FR.nfA[1] then FR.nfNo = true; local ok; ok, bd, bl = pcall(FR.escBest, b, pr, -30); local g = FR.escFly(0, b, pr, 8000); FR.nfNo = nil; if not ok then error(bd, 0) end; if g >= 6 then return end end      -- (only a zone, and it cannot be missed any more: straight through)
  if not bd or bl < 6 then return end
  FR.hmCo, FR.hmK, FR.hmLt = nil, nil, nil; FR.mtnTurn = S.clk; FR.esc = { t = S.clk, lat = M.lat, g = round(S.trk + bd) % 360, q = bd > 0 and 1 or -1, h = round(S.trk + bd) % 360, b = { lat = M.lat, hdg = M.hdgSel, h0 = S.hdg, esc = true } }; FR.back = FR.esc.b; if E == nil and FR.esc.lat ~= "LNAV" then FR.esc.lat, FR.back.lat = "LNAV", "LNAV" end; if M.phase == "APPROACH" then M.phase = "AIR"; M.vert = "VNAV" end
  M.lat = "HDG"; M.hdgSel = FR.esc.h; msg("PEAK AHEAD: TURNING " .. (bd > 0 and "RIGHT" or "LEFT"))
end
function FR.legOf() return ROUTE[legIdx] end
function FR.hmTick() if FR.esc and not FR.hmId then local E = FR.esc; if FR.back == E.b then FR.back = nil; if M.lat == "HDG" and M.hdgSel == E.h then M.lat = E.lat; msg("NO TERRAIN MAP ANY MORE: GOING ON") end end; FR.esc = nil end
  if FR.hmId and not S.onGround then local ac = FR.appC; FR.appC = ac or {}; local ok, e = pcall(FR.hmWatch); FR.appC = ac; if ok and not FR.hmCo then ok, e = pcall(FR.hmStop) end; if ok then ok, e = pcall(FR.hmEsc) end; if ok and FR.hmHeld and not FR.hmCo then ok, e = pcall(FR.hmBack) end; if not ok then FR.hmErr = e; if FR.hmErrM ~= e then FR.hmErrM = e; msg("TERRAIN CHECK FAULT: WATCH THE PEAKS") end; FR.hmQuick = nil end end; if FR.hmId then if not S.onGround and not FR.hmLn then return end; FR.hmLine(); for id in pairs(AIRPORTS) do if FR.hmDo(id) then return true end end end end
-- highest known ground on the way (up to 8 km ahead, not into the approach), and how much of the way is known
function FR.mapAhead()
  local H = FR.mapH or { t = -9 }; FR.mapH = H
  if S.t - H.t < 1 and S.t >= H.t then return H.h end
  H.t, H.h = S.t, nil
  local x, z, left = S.x, S.z, 8000
  local function run(x1, z1)
    local d = sqrt((x1 - x) ^ 2 + (z1 - z) ^ 2); local n = max(1, floor(min(d, left) / 100))
    for i = 0, n do
      local f = (d > 1) and min(i * 100 / d, 1) or 0; local px, pz = x + (x1 - x) * f, z + (z1 - z) * f
      for _, o in ipairs({ { 0, 0 }, { 90, 0 }, { -90, 0 }, { 0, 90 }, { 0, -90 } }) do local h = FR.mapAt(px + o[1], pz + o[2]); if h and h > (H.h or -1e9) then H.h = h end end
    end
    left = left - d; x, z = x1, z1
  end
  if M.lat == "LNAV" and not M.hold then
    for i = legIdx, #ROUTE do local w = ROUTE[i]; if w.kind == "faf" or w.kind == "rwy" or left <= 0 then break end; run(w.x, w.z) end
  elseif M.hold and M.hold.ok and M.hold.R and ROUTE[legIdx] then local w, r, s = ROUTE[legIdx], M.hold.R, M.hold.s; local a, d, q = atan2(S.x - w.x, -(S.z - w.z)), sqrt((S.x - w.x) ^ 2 + (S.z - w.z) ^ 2), min(500, 0.4 * M.hold.R)      -- (round the place, not straight on: a peak beside the circle made it climb)
    for i = 1, min(floor(4000 / q), math.ceil(6.3 * r / q)) do local u = r + (d - r) * max(1 - i * q / 2000, 0); run(w.x + sin(a + s * i * q / r) * u, w.z - cos(a + s * i * q / r) * u) end
  else local a = rad(S.trk or S.hdg); run(S.x + sin(a) * 4000, S.z - cos(a) * 4000) end
  return H.h
end
function FR.mapNew()      -- is the ground 1.5 km ahead still unknown?
  local a = rad(S.trk or S.hdg); for _, d in ipairs({ 500, 1000, 1500 }) do if not FR.mapAt(S.x + sin(a) * d, S.z - cos(a) * d) then return true end end
  return false
end
function FR.mapFloor() local h = FR.mapAhead(); return h and min(h + (CFG.terrClear or 40) + CFG.gearOffset, CFG.ceiling - 10) end
-- where the beam of radar R starts, and the height of a point d along it (S.F/R/U = the aircraft's axes in the world)
function FR.beam(R, d)
  local F, Q, U = S.F, S.R, S.U; local D = (R.dir == "down") and { -U[1], -U[2], -U[3] } or F
  local function at(i) return R.f * F[i] + R.r * Q[i] + R.u * U[i] + D[i] * d end
  return S.x + at(1), S.y + at(2), S.z + at(3), D[2]
end
-- look for radars around the known parts; 120 places per tick, so a parked aircraft does not feel it
function FR.radarFind()
  local lo, hi = { 0, 0, 0 }, { 0, 0, 0 }
  local function add(o) if type(o) == "table" and tonumber(o[1]) then for i = 1, 3 do lo[i] = min(lo[i], o[i]); hi[i] = max(hi[i], o[i]) end end end
  for _, l in ipairs({ CFG.engines or {}, CFG.mainWheels or {}, { CFG.noseWheel } }) do for _, o in pairs(l) do add(o) end end
  local long = (hi[1] - lo[1] >= hi[3] - lo[3]) and 1 or 3
  for i = 1, 3 do local m = (i == 2) and 8 or (i == long) and 36 or 16; lo[i] = max(lo[i] - m, -120); hi[i] = min(hi[i] + m, 120) end
  local jobs, found = {}, {}
  local function flush() if #jobs > 0 then parallel.waitForAll(table.unpack(jobs)); jobs = {} end end
  for x = lo[1], hi[1] do for y = lo[2], hi[2] do for z = lo[3], hi[3] do
    jobs[#jobs + 1] = function() local ok, ty = pcall(PR.getType, x, y, z); if ok and ty == "radar" then found[#found + 1] = { x, y, z } end end
    if #jobs >= 120 then flush(); if M.phase ~= "PARKED" then FR.radarWant = true; return 0 end end      -- (the search takes up to 50 s: not into the takeoff)
  end end end
  flush(); saveT("/radar.txt", { at = found }); FR.radarSet(found); return #found
end
function FR.radarSet(list)
  FR.radars = {}
  local ok, com = pcall(sublevel.getCenterOfMass); if not ok or not com then return end
  local af, ar = FR.axF[CFG.frameK + 1], FR.axR[CFG.frameK + 1]
  for n, o in ipairs(list or {}) do
    local okw, w = pcall(PR.wrap, o[1], o[2], o[3])
    if okw and w and w.getContact and w.__ccr_bx then
      local b = { w.__ccr_bx + 0.5 - com.x, w.__ccr_by + 0.5 - com.y, w.__ccr_bz + 0.5 - com.z }
      FR.radars[#FR.radars + 1] = { w = w, n = n, f = b[1] * af[1] + b[2] * af[2] + b[3] * af[3], r = b[1] * ar[1] + b[2] * ar[2] + b[3] * ar[3], u = b[2], off = 0 }
    end
  end
end
function FR.radarSave()
  local r = loadT("/radar.txt", { at = {} }); r.dir, r.off = {}, {}
  for i in ipairs(r.at or {}) do r.dir[i], r.off[i] = "?", 0 end
  for _, R in ipairs(FR.radars) do r.dir[R.n] = R.dir or "?"; r.off[R.n] = R.off end      -- by the place in the list: a radar that is gone must not pass its job to the next one
  saveT("/radar.txt", r)
end
function FR.radarRead()
  for _, R in ipairs(FR.radars or {}) do
    local ok, c = pcall(R.w.getContact)
    local d = ok and type(c) == "table" and c.kind == "terrain" and tonumber(c.distance) or nil
    R.bad = not ok or (type(c) == "table" and c.kind == "obstructed") or nil
    -- rolling: a beam that does not meet the ground under the aircraft looks ahead (parked in front of a wall it was taken for the other)
    if R.dir == "down" and not R.bad and S.onGround and S.V > 10 and abs(S.pitch - CFG.parkPitch) < 3 then
      R.nd = (d and abs(d - CFG.gearOffset - R.u) < 3) and 0 or (R.nd or 0) + 1
      if R.nd >= 2 then R.dir, R.off, R.saved, FR.gd = "fwd", 0, "fwd", nil; FR.radarSave() end
    end
    if M.phase == "PARKED" and S.V < 0.5 then
      -- standing: a beam that meets the ground exactly where the wheels stand looks down; anything else is taken for the one ahead
      local h = CFG.gearOffset + R.u
      if d and abs(d - h) < 2 then R.dir = "down"; local _, y = FR.beam(R, d); R.off = y - groundY
      elseif not R.dir then R.dir = "fwd" end
      if R.dir ~= R.saved then R.saved = R.dir; FR.radarSave() end
    elseif R.dir == "down" and not R.bad then
      local x, y, z, dy = FR.beam(R, d or 256)
      if dy < -0.8 then      -- in a steep bank the beam looks sideways
        y = y - R.off; if FR.world and FR.world.sea and y < FR.world.sea then y = FR.world.sea end      -- it sees through water
        local o = FR.gd      -- how fast the ground under the aircraft rises (m/s), from one radar picture to the next
        -- (measured over half a second at least, whatever the computer's pace: a step of one block is no slope)
        local H, v, low = FR.gdH or {}, 0, y; FR.gdH = H
        while H[1] and (S.t - H[1].t > 3 or S.t < H[1].t) do table.remove(H, 1) end
        local q1, v2 = nil, 0      -- q1 = the picture half a second ago, v2 = the slope of the half second before that one
        for _, q in ipairs(H) do low = min(low, q.y); if d and S.t - q.t > 0.4 and S.t - q.t < 1.5 then q1 = q; v = (y - q.y) / (S.t - q.t) end end
        if q1 then for _, q in ipairs(H) do if q1.t - q.t > 0.4 and q1.t - q.t < 1.5 then v2 = (q1.y - q.y) / (q1.t - q.t) end end end
        if d and (not H[1] or S.t - H[#H].t > 0.2) then H[#H + 1] = { t = S.t, y = y } end
        -- trees, houses and steps are no mountain: with the plane well above them a small rise counts only when it goes on
        if v > 0 and v2 < 0.4 * v and y - low < 22 and S.y - CFG.gearOffset - y > 45 then v = 0 end
        FR.gd = { t = S.t, y = d and y or nil, below = (not d) and y or nil, v = clamp(v, -60, 60) }
        if d then FR.mapPut(x, z, y) end
      end
    elseif R.dir == "fwd" and not R.bad then
      if d and S.F[2] > -0.5 then local x, y, z = FR.beam(R, d); FR.ga = { t = S.t, d = d, y = y }; FR.mapPut(x, z, y) else FR.ga = nil end
    end
  end
  FR.noseR = nil; for _, R in ipairs(FR.radars or {}) do if R.dir == "fwd" and not R.bad then FR.noseR = true end end
  if M.phase == "PARKED" and S.onGround and S.V < 0.5 then FR.mapPut(S.x, S.z, groundY) end
end
-- a mountain ahead: climb as steeply as possible, and turn round where the air is too thin to get over it
function FR.ahead(fpaT)
  local A = FR.ga
  if not A or S.t - A.t > 1.5 or M.phase ~= "AIR" or M.vert == "MAN" then if FR.mtn and S.clk - FR.mtn > 1 then FR.mtn = nil end
  elseif A.d < max(S.V, 20) * 9 then
    if not FR.mtn then msg("MOUNTAIN AHEAD: CLIMBING") end; FR.mtn = S.clk
  end
  -- too high for this air? The turn back at 35 degrees of bank needs its radius of room, and the ground goes on rising meanwhile.
  local gd, B = FR.gd, FR.back
  if M.phase ~= "AIR" or M.vert == "MAN" and not (B and B.esc and FR.esc) or M.lat == "MAN" or M.lat == "LOC" then FR.back = nil; FR.steep = nil
  elseif not B then
    local high = FR.mtn and S.clk - FR.mtn < 0.3 and S.y > CFG.ceiling - 20
    if gd and gd.y and S.t - gd.t < 1.5 and gd.v > 3 then
      local r = S.V * S.V / (S.grav * 0.7)
      if gd.y + 0.5 * r * gd.v / max(S.V, 20) > CFG.ceiling - 20 then FR.steep = FR.steep or S.clk else FR.steep = nil end
    else FR.steep = nil end
    if (high or (FR.steep and S.clk - FR.steep > 1.5)) and S.clk - (FR.mtnTurn or -99) > 25 then
      FR.mtnTurn = S.clk; FR.back = { lat = M.lat, hdg = M.hdgSel, h0 = S.hdg }
      M.lat = "HDG"; M.hdgSel = round(S.hdg + 180) % 360; msg("MOUNTAIN TOO HIGH: TURNING BACK")
    end
  elseif M.lat ~= "HDG" then FR.back = nil      -- the pilot chose something else
  elseif B.esc then if not FR.esc then FR.back = nil end      -- (that turn is watched by the map: FR.hmEsc)
  elseif abs(wrap180(S.hdg - B.h0)) < 70 and gd and S.t - gd.t < 1.5 and S.ra > 45 and (not gd.y or gd.v < -4) and not (A and S.t - A.t < 1.5) then
    FR.back = nil; M.lat = B.lat; M.hdgSel = B.hdg or M.hdgSel; msg("OVER THE MOUNTAIN: GOING ON")
  elseif abs(wrap180(S.hdg - M.hdgSel)) < 12 then
    if S.clk - FR.mtnTurn > 45 then FR.back = nil; FR.cmd("hold here force"); msg("MOUNTAIN TOO HIGH: CIRCLING. CHOOSE ANOTHER WAY") end
  end
  if FR.back and gd and gd.y and S.t - gd.t < 2.5 and S.ra < 130 then      -- turning away: whatever height the speed can still buy
    fpaT = max(fpaT, clamp(deg(atan2(gd.v, max(S.V, 20))) + (130 - S.ra) * 0.05, 0, S.V > CFG.Vclb and 14 or 5))
  end
  if FR.mtn then
    -- as steep as the engines can keep up (drag takes about 0.19 of the speed each second), at most 25 degrees
    local a = (0.85 * CFG.thrustMax * (FR.thrCap or 1)) / S.mass - 0.22 * S.V * max(S.press or 1, 0.3)
    fpaT = max(fpaT, clamp(deg(asin(clamp(a / S.grav, 0, 0.9))), CFG.hillFpa or 12, 25))
    if FR.mtnUp and not (A and S.t - A.t < 1.5) then fpaT = min(fpaT, max(FR.mtnUp, 6)) end
  else FR.mtnUp = nil
  end
  return fpaT
end
-- The half minute of small bank changes (TUNE) tells well how hard the ailerons push, but not always how much the wings hold against it: a real airliner came out with a
-- damping of 0.87 instead of 2.4, was steered as if it rolled three times as fast, swung 13 m to both sides of the runway and had to go around (2026-12-26). In every
-- turn it can be seen: push of the ailerons = damping x roll rate + something constant. That is measured all the time, and the learned value follows it.
function FR.dampTick(y, dt)
  local D = FR.dmp; if not D or D.e ~= CFG.ailEff then D = { e = CFG.ailEff, p = S.p, y = y, t = 0, w = 0, sp = 0, sy = 0, pp = 0, py = 0, yy = 0 }; FR.dmp = D end
  local g, k = min(dt / 1.5, 1), 1 - min(dt / 90, 1); D.p, D.y = D.p + (S.p - D.p) * g, D.y + (y - D.y) * g
  D.w, D.sp, D.sy = D.w * k + dt, D.sp * k + D.p * dt, D.sy * k + D.y * dt
  D.pp, D.py, D.yy = D.pp * k + D.p * D.p * dt, D.py * k + D.p * D.y * dt, D.yy * k + D.y * D.y * dt
  D.t = D.t + dt; if D.t < 25 or not (LEARN.mdl and LEARN.mdl.ailEff) or FR.tune then return end
  D.t = D.t - 2
  local vp, vy = D.pp / D.w - (D.sp / D.w) ^ 2, D.yy / D.w - (D.sy / D.w) ^ 2; local c = D.py / D.w - D.sp * D.sy / D.w ^ 2
  if vp < 0.12 * min(FR.sv or 1, 1) or c <= 0 or c * c < 0.75 * vp * vy then return end      -- (too little rolling, or something else rolls it)
  local d = clamp(c / vp, 0.05, 20); D.d = d; if abs(d / CFG.pDamp - 1) < 0.12 then return end
  CFG.pDamp = CFG.pDamp + clamp(d - CFG.pDamp, -0.2 * CFG.pDamp, 0.3 * CFG.pDamp); FR.ailA, FR.ailM = nil, nil
  if FR.lrn() then LEARN.mdl.pDamp = CFG.pDamp; FR.dmpS = true end
end
function FR.reversed(uR, uP, dt)
  local R = FR.rev
  if not R or S.clk - R.t > 0.5 then R = { q = S.q, p = S.p, uR = uR, uP = uP, a = 0, b = 0, c = 0, d = 0 }; FR.rev = R end
  R.t = S.clk; if dt <= 0 then return false, false end
  local vp, f, g = max(S.V, 20) * max(S.press or 1, 0.2), min(dt / 0.3, 1), min(dt / 0.7, 1)
  R.uR = R.uR + (uR - R.uR) * f; R.uP = R.uP + (uP - R.uP) * f      -- the surfaces need a moment to get there
  local mP = (CFG.elCv and (S.q - R.q) / dt + vp * (CFG.elMa * S.alpha - CFG.elCv)) or ((S.q - R.q) / dt + CFG.elMa * S.alpha * vp - (CFG.profile and CFG.elC / 88 * vp or CFG.elC))
  if CFG.profile then mP = mP + (CFG.qDamp or 0.3) * S.q end      -- a fast steady swing against the elevator is no small matter: the damping holds it steady
  local mR = (S.p - R.p) / dt + CFG.pDamp * S.p
  if CFG.profile and FR.deadN == 0 and abs(S.beta) < 8 and not S.onGround then FR.dampTick(CFG.ailEff * vp * R.uR - (S.p - R.p) / dt, dt) end
  R.q, R.p = S.q, S.p
  local xP, xR = CFG.elEff * vp * R.uP, CFG.ailEff * vp * R.uR
  R.a = R.a + (mR * xR - R.a) * g; R.b = R.b + (xR * xR - R.b) * g
  R.c = R.c + (mP * xP - R.c) * g; R.d = R.d + (xP * xP - R.d) * g
  if CFG.profile and R.b > 0.02 and FR.deadN == 0 and abs(S.beta) < 8 then      -- how strong the ailerons really are: FR.ailM (for the prediction of the way, not for the control)
    local A = FR.ailA; if not A or A.e ~= CFG.ailEff then A = { e = CFG.ailEff, a = 0, b = 0, t = 0 }; FR.ailA = A end
    local k = 1 - min(dt / 120, 1); A.a = A.a * k + R.a * dt; A.b = A.b * k + R.b * dt; A.t = A.t + dt; if A.t > 5 then FR.ailM = A.e * clamp(A.a / A.b, 0.25, 2.5) end
  end
  -- seconds the ailerons have answered the right way in this flight, less those they seemed not to
  if R.b > 0.02 and M.liftT == nil then FR.rightR = min((FR.rightR or 0) + (R.a > 0.3 * R.b and dt or R.a < -0.3 * R.b and -dt or 0), 30) end
  return R.a < -0.3 * R.b and abs(S.beta or 0) < 8, R.c < -0.3 * R.d      -- a big slip rolls the plane by itself
end
-- -------------------------------------------------------- main control ---
-- ===== controls check =====
-- A ground run at about 45 m/s (far below flying speed) that moves each control both ways and measures how the plane
-- answers: nose up / down on the wheels, a wing down, the nose swinging. An axis that answers the wrong way round has
-- its two signal faces swapped (saved in /frame.txt). Needed after a rebuild: the bearings may take their signals on
-- other faces, and a reversed aileron cannot be told from a working one while parked.
FR.seq = { { "pitch", 0, 1.0 }, { "pitch", 0.3, 1.2 }, { "pitch", -0.3, 1.2 }, { "pitch", 0.3, 1.2 }, { "pitch", -0.3, 1.2 }, { "pitch", 0, 0.8 },
           { "roll", 0.5, 1.2 }, { "roll", -0.5, 1.2 }, { "roll", 0.5, 1.2 }, { "roll", -0.5, 1.2 }, { "roll", 0, 0.5 },
           { "yaw", 0.5, 0.8 }, { "yaw", -0.5, 0.8 }, { "yaw", -0.5, 0.8 }, { "yaw", 0.5, 0.8 }, { "pitch", 0, 0.3 } }
FR.chkMin = { pitch = 0.10, roll = 0.08, yaw = 0.12 }     -- smallest answer that counts (deg, deg, deg/s)
function FR.chkStart()
  if not FUEL.hydOk then msg("NO CONTROL POWER - check refused"); return end
  if not S.onGround or not (M.phase == "PARKED" or M.phase == "TAXI" or M.phase == "MANUAL") then msg("CONTROL CHECK: ONLY WHEN PARKED"); return end
  if FR.first then msg("CONTROL CHECK: AFTER THE FIRST FLIGHT"); return end      -- its flying speed is not known yet
  resetI(); I.v.i = 0
  rwyDep = { x = S.x, z = S.z, crs = S.hdg, elev = groundY }
  FR.chk = { t0 = now(), x = S.x, z = S.z, crs = S.hdg, step = 0, m = {}, i = 0 }
  M.phase = "CHECK"; M.lat = "RWY"; M.vert = "MAN"; M.athr = "OFF"; M.thrMan = 0; M.ap = false; M.auto = false; M.roRw = nil
  msg("CONTROL CHECK: ROLLING STRAIGHT AHEAD")
end
function FR.chkEnd(why)
  M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; M.athr = "OFF"; M.thrMan = 0
  setThrust(0); setSurface("pitch", 0); setSurface("roll", 0); setSurface("yaw", 0)
  M.roMsg = why; M.roNeutral = true; msg(why)
end
function FR.chkDone()
  local c = FR.chk
  local inv, txt, chg, res, bad = FR.file.inv or {}, {}, false, {}, false
  for _, ax in ipairs({ "pitch", "roll", "yaw" }) do
    local a, b = c.m[ax .. "+"], c.m[ax .. "-"]
    local v = (a and b and a.n > 0 and b.n > 0) and (a.s / a.n - b.s / b.n) or 0
    res[ax] = round(v * 1000) / 1000
    if abs(v) < FR.chkMin[ax] then txt[#txt + 1] = ax:upper() .. " NO ANSWER"
    elseif v > 0 then txt[#txt + 1] = ax:upper() .. " OK"
    else
      if not FR.set.fix then bad = true; FR.sgS = FR.sgS or {}; FR.sgS[ax] = S.clk; txt[#txt + 1] = ax:upper() .. " IS REVERSED"
      else
        if inv[ax] then inv[ax] = nil else inv[ax] = true end
        chg = true; txt[#txt + 1] = ax:upper() .. " WAS REVERSED"
      end
    end
  end
  c.res = res
  FR.file.inv = inv; FR.file.k = CFG.frameK; FR.file.chk = { pitch = res.pitch, roll = res.roll, yaw = res.yaw, t = now() }
  saveT("/frame.txt", FR.file)
  if chg then FR.surf() end
  -- everything answers: a plane that was changed is accepted as it is now (a missing part stays missing)
  if FR.st.s == "CHANGED" and not bad and not table.concat(txt):find("NO ANSWER") then FR.stKeep(true) end
  FR.chkEnd("CONTROLS: " .. table.concat(txt, ", ") .. (chg and " - CORRECTED" or bad and " - TURN IT ROUND ON CONTROLS" or ""))
end
function FR.chkTick(dt)
  local c = FR.chk
  if not c then FR.chkEnd("CONTROL CHECK STOPPED"); return end
  local t, d = now() - c.t0, sqrt((S.x - c.x) ^ 2 + (S.z - c.z) ^ 2)
  local herr = wrap180(c.crs - S.hdg)
  local why = (not FUEL.hydOk and "NO CONTROL POWER") or (S.ra > 1.5 and "LIFTING OFF") or (abs(S.roll) > 5 and "ROLL") or (S.pitch - max(CFG.parkPitch or 0, 0) > 4 and "PITCH")
    or (abs(herr) > 12 and "OFF HEADING") or (d > 2200 and "TOO FAR") or (t > 75 and "TOO LONG")
  if why then FR.chkEnd("CONTROL CHECK STOPPED: " .. why); return end
  local Vc = (CFG.chkV or 40) * min(FR.sv, 1)      -- well below the flying speed, also of a slow aircraft
  setBrake(0); setFlap(0)
  local e = Vc - S.V
  if abs(e) < 10 then c.i = clamp(c.i + e * dt * 0.03, 0, 1) end
  setThrust(min(1, clamp(e * 0.10 + c.i, 0, 1) * 1.5 * CFG.thrK))
  local cur = FR.seq[c.step]
  local ax, u = cur and cur[1], cur and cur[2] or 0
  -- steered by the nose wheel alone: the rudder is one of the things under test (wheel centred while it is pulsed)
  local st = clamp(herr * G.Ksteer, -1, 1); if S.V > 15 then st = st * min(1, (15 / S.V) ^ 1.5) end
  setSteer(ax == "yaw" and 0 or st)
  setSurface("pitch", ax == "pitch" and u or 0); setSurface("roll", ax == "roll" and u or 0); setSurface("yaw", ax == "yaw" and u or 0)
  if c.step == 0 then
    if S.V >= Vc - 3 then c.step = 1; c.ts = now() end
    return
  end
  local ts = now() - c.ts
  local k = ax .. (u > 0 and "+" or "-")
  -- pitch and roll: how far the attitude moved during the pulse; rudder: the yaw rate in its second half.
  -- A strong answer ends the pulse early (the plane must not rotate or lean far); the next pulse brings it back.
  local v = (ax == "pitch") and S.pitch or S.roll
  local off = (ax == "pitch") and (S.pitch - CFG.parkPitch) or S.roll
  local rate = (ax == "pitch") and S.q or S.p
  local big = u ~= 0 and ax ~= "yaw" and abs(off) > ((ax == "pitch") and 0.8 or 1.5) and off * rate > 0
  if u ~= 0 and ax == "yaw" and ts > cur[3] * 0.5 then
    c.m[k] = c.m[k] or { s = 0, n = 0 }; c.m[k].s = c.m[k].s + S.r; c.m[k].n = c.m[k].n + 1
  end
  if ts >= cur[3] or big then
    if u ~= 0 and ax ~= "yaw" then
      c.m[k] = c.m[k] or { s = 0, n = 0 }; c.m[k].s = c.m[k].s + (v - (c.v0 or v)); c.m[k].n = c.m[k].n + 1
    end
    c.step = c.step + 1; c.ts = now()
    local nx = FR.seq[c.step]
    c.v0 = nx and ((nx[1] == "pitch") and S.pitch or S.roll) or nil
    if not nx then FR.chkDone() end
  end
end

-- ===== the page CONTROLS: look at one group or one flap while parked, turn it round, put a single number of the setup right =====
-- Without the whole setup, and without losing what the aircraft has learned.
FR.ctN = { pitch = "NOSE UP", roll = "ROLL RIGHT", yaw = "NOSE RIGHT", flap = "FLAPS DOWN" }
function FR.ctWhy() if M.phase ~= "PARKED" or not S.onGround or S.V > 0.5 then return "ONLY WHEN PARKED" end end
function FR.ctList()      -- every flap once: where it is, seen from the balance point, and what it does
  local by, L = {}, {}; local af, ar, o0 = FR.axF[CFG.frameK + 1], FR.axR[CFG.frameK + 1], CFG.rrOff or { 0, 0, 0 }
  for _, ax in ipairs({ "pitch", "roll", "yaw", "flap" }) do for _, s in ipairs(CFG.surfaces[ax] or {}) do
    local k = s[1] .. "," .. s[2] .. "," .. s[3]; local e = by[k]
    if not e then local x, z = s[1] - o0[1], s[3] - o0[3]
      e = { k = k, ax = ax, f = x * af[1] + z * af[3], r = x * ar[1] + z * ar[3], rev = FR.file.fl and FR.file.fl[k] or false }; by[k] = e; L[#L + 1] = e end
  end end
  local lo, hi = 1e9, -1e9; for _, e in ipairs(L) do lo, hi = min(lo, e.r), max(hi, e.r) end      -- (the router need not stand in the middle)
  for _, e in ipairs(L) do local r = e.r - (lo + hi) / 2; e.side = abs(r) < 1 and "in the middle" or round(abs(r)) .. (r < 0 and " left" or " right") end
  return L
end
function FR.ctRev(ax) return ((FR.file.inv or {})[ax] or false) ~= ((CFG.sign[ax] or 1) < 0) end      -- turned round since setup, by whom ever
function FR.ctAny() for _, ax in ipairs({ "pitch", "roll", "yaw" }) do if FR.ctRev(ax) then return true end end; return next(FR.file.fl or {}) ~= nil or CFG.frameK ~= (tonumber(CFG.k0) or 0) % 4 end
function FR.ctEnd() if FR.ct then FR.ct, FR.ctO, FR.ctAx = nil, nil, nil; setSurface("pitch", 0); setSurface("roll", 0); setSurface("yaw", 0) end end
function FR.ctTick(phase, stick)
  local c = FR.ct; if phase ~= "PARKED" or stick or S.V > 0.5 or now() > c.till or now() < c.till - 9 then return FR.ctEnd() end
  if c.one or c.ax == "flap" then FR.ctO, FR.ctAx = c.one or "*", c.ax == "flap" and "lf" or c.ax; FR.mixOut() else setSurface(c.ax, 1) end
end
function FR.ctMove(ax, one)      -- 6 seconds the way the autopilot moves it for NOSE UP, ROLL RIGHT, NOSE RIGHT
  local w = FR.ctWhy(); if w then return w end
  if not FUEL.hydOk then return "NO CONTROL POWER: THE FLAPS CANNOT MOVE" end
  FR.ctEnd(); FR.ct = { ax = ax, one = one, till = now() + 6 }; if FR.wake then FR.wake() end
  return FR.ctN[ax] .. ": " .. ({ pitch = "REAR EDGE AT THE TAIL MUST BE UP", roll = "RIGHT WING REAR EDGE UP, LEFT DOWN", yaw = "RUDDER REAR EDGE TO THE RIGHT", flap = "REAR EDGES MUST BE DOWN" })[ax]
end
function FR.ctKeep() FR.elK, FR.sgS, FR.noseT = nil, nil, nil; FR.file.own = FR.ctAny() or nil; FR.rev = nil; FR.file.k = CFG.frameK; saveT("/frame.txt", FR.file); FR.surf() end
function FR.ctTurn(ax)
  local w = FR.ctWhy(); if w then return w end
  local r = not FR.ctRev(ax); FR.file.inv = FR.file.inv or {}; FR.file.inv[ax] = r or nil
  CFG.sign[ax] = 1; saveT("/fms_cfg.txt", { sign = CFG.sign }); FR.ctEnd(); FR.ctKeep(); FR.ctMove(ax)
  return FR.ctN[ax] .. (r and " IS TURNED ROUND. LOOK: IS IT RIGHT NOW?" or " IS AS IN SETUP AGAIN. LOOK AT IT")
end
function FR.ctOne(k, ax)
  local w = FR.ctWhy(); if w then return w end
  local t = FR.file.fl or {}; FR.file.fl = t; t[k] = not t[k] or nil; if next(t) == nil then FR.file.fl = nil end
  FR.ctEnd(); FR.ctKeep(); FR.ctMove(ax, k); return "THIS FLAP IS " .. (FR.file.fl and FR.file.fl[k] and "TURNED ROUND" or "AS IN SETUP AGAIN") .. ". LOOK AT IT"
end
function FR.ctNose(n)      -- quarter turns to the right
  local w = FR.ctWhy(); if w then return w end
  CFG.frameK = (CFG.frameK - n) % 4; FR.ctEnd(); FR.ctKeep(); return "THE NOSE IS NOW READ A QUARTER TURN FURTHER RIGHT"
end
function FR.ctBack()
  local w = FR.ctWhy(); if w then return w end
  FR.file.inv, FR.file.fl = nil, nil; for _, ax in ipairs({ "pitch", "roll", "yaw" }) do CFG.sign[ax] = 1 end; saveT("/fms_cfg.txt", { sign = CFG.sign })
  CFG.frameK = (tonumber(CFG.k0) or 0) % 4; FR.ctEnd(); FR.ctKeep(); return "THE CONTROLS ARE AS IN SETUP AGAIN"
end
-- single numbers of the setup: they go into /aircraft.txt (the old one stays as aircraft.old), the computer restarts, and nothing learned is lost
FR.ctV = { { "span", "To wing tip", 1, 1, 300 }, { "tipH", "Tip height", 0.5, 0.2, 60 }, { "tail", "To tail end", 1, 1, 300 }, { "tailH", "Tail height", 0.5, 0.2, 60 },
  { "nose", "To nose tip", 1, 1, 300 }, { "noseH", "Nose height", 0.5, 0.2, 60 }, { "steer", "Nose wheel", 0, -1, 1 } }
function FR.ctVal(P)      -- the numbers as they are in a profile
  local D, G = P.distPark or {}, P.geom or {}
  return { span = P.halfSpan, tipH = D.wr, tail = G.tail or P.tailArm, tailH = D.tail, nose = G.nose or P.noseLen, noseH = D.nose, steer = P.steerSign or 1 }
end
function FR.ctNow() local P = loadT("/aircraft.txt", nil); return P and FR.ctVal(P) or "THIS AIRCRAFT HAS NO SETUP FILE" end
function FR.ctSave(new)
  local w = FR.ctWhy(); if w then return w end
  local P = loadT("/aircraft.txt", nil); if not P then return "THIS AIRCRAFT HAS NO SETUP FILE" end
  local V, n = FR.ctVal(P), 0
  for _, q in ipairs(FR.ctV) do local k, x = q[1], tonumber(new[q[1]])
    if x and x ~= V[k] then
      if k == "steer" then x = x < 0 and -1 or 1 elseif x < q[4] or x > q[5] then return q[2]:upper() .. (": %g TO %g"):format(q[4], q[5]) end
      n = n + 1; P.distPark, P.geom = P.distPark or {}, P.geom or {}
      if k == "span" then P.halfSpan = x elseif k == "tipH" then P.distPark.wr, P.distPark.wl = x, x; P.tipMargin = max(min(1.5, x * 0.3), 0.4)
      elseif k == "tail" then P.tailArm, P.geom.tail = x, x elseif k == "tailH" then P.distPark.tail = x; P.tailMargin = max(min(1.2, x * 0.4), 0.3)
      elseif k == "nose" then P.noseLen, P.geom.nose = x, x elseif k == "noseH" then P.distPark.nose = x else P.steerSign = x end
    end
  end
  if n == 0 then return "NOTHING WAS CHANGED" end
  local ok = pcall(function() if fs.exists("/aircraft.old") then fs.delete("/aircraft.old") end; local h = fs.open("/aircraft.old", "w"); local f = fs.open("/aircraft.txt", "r"); h.write(f.readAll()); f.close(); h.close() end)
  saveT("/aircraft.txt", P); if LOST.full and LOST.full["/aircraft.txt"] then return "NO ROOM ON THE COMPUTER: NOTHING CHANGED" end
  FR.ctBoot = now() + 1.5; return "SAVED. THE COMPUTER RESTARTS"
end
function FR.ctCmd(a)      -- controls | controls move|turn pitch|roll|yaw | controls flap N [turn] | controls nose | controls setup | controls set NAME VALUE
  local w, x = (a[2] or ""):lower(), (a[3] or ""):lower(); local ax = ({ pitch = "pitch", roll = "roll", yaw = "yaw", flap = CFG.surfaces.flap and "flap" })[x]
  if w == "move" and ax then return FR.ctMove(ax) elseif w == "turn" and ax and ax ~= "flap" then return FR.ctTurn(ax)
  elseif w == "flap" then local e = FR.ctList()[tonumber(x) or 0]; if not e then return "FLAPS: 1 TO " .. #FR.ctList() end; if (a[4] or ""):lower() == "turn" then return FR.ctOne(e.k, e.ax) end; return FR.ctMove(e.ax, e.k)
  elseif w == "nose" then return FR.ctNose(1) elseif w == "setup" then return FR.ctBack()
  elseif w == "set" and tonumber(a[4]) then for _, q in ipairs(FR.ctV) do if q[1]:lower() == x then return FR.ctSave({ [q[1]] = tonumber(a[4]) }) end end; return "NAMES: SPAN TIPH TAIL TAILH NOSE NOSEH STEER" end
  local L = {}; for _, q in ipairs({ "pitch", "roll", "yaw" }) do if FR.ctRev(q) then L[#L + 1] = FR.ctN[q] end end; for i, e in ipairs(FR.ctList()) do if e.rev then L[#L + 1] = "FLAP " .. i end end
  return #L > 0 and "TURNED ROUND SINCE SETUP: " .. table.concat(L, ", ") or "CONTROLS: AS IN SETUP"
end
-- ===== FLYING BY HAND: NORMAL LAW =====
-- As in an Airbus: the keys (or the stick) ask for a turn rate and for a gentle pull or push, not for a position of the surfaces. Let go, the plane keeps its path. Every
-- protection has a switch of its own (FR.set.mlN[k] = off); they belong to flying by hand only and have nothing to do with OVERRIDE.
FR.mlK = { 0.1, 1.6, 0.27, 0.9, 2, 0.2, 0, 0.6 }      -- path by hand: how hard it follows, how slowly the nose swings; soft landing: sink allowed per metre of height, and on the ground; how much the present bend counts; how fast it trims
FR.MLP = { { "bank", "BANK" }, { "nose", "NOSE ANGLE" }, { "slow", "TOO SLOW" }, { "fast", "TOO FAST" }, { "g", "HARD PULLS" }, { "soft", "SOFT LANDING" }, { "gnd", "PULL UP" } }
FR.MLN = {}; for _, v in ipairs(FR.MLP) do FR.MLN[v[1]] = v[2] end
-- (PULL UP is the other way round: near the ground it only warns, and steers away by itself when he switches that on. Flying close to hills is his business)
function FR.mp(k) if k == "gnd" then return FR.set.mlG == true end; return not (FR.set.mlN and FR.set.mlN[k]) end      -- is this protection on?
function FR.setMp(k, on)      -- k = nil: all of them
  if k == "gnd" then FR.set.mlG = on or nil; saveT("/apset.txt", FR.set); return on and "PULL UP ON: IT STEERS AWAY FROM THE GROUND" or "PULL UP OFF: IT ONLY WARNS" end
  if k == nil then FR.set.mlG = nil end
  local q = {}; for _, v in ipairs(FR.MLP) do local x = v[1]; if x == "gnd" then elseif k == nil or k == x then q[x] = not on or nil else q[x] = not FR.mp(x) or nil end end
  FR.set.mlN = next(q) and q or nil; saveT("/apset.txt", FR.set)
  return (k and FR.MLN[k] or "ALL") .. " PROTECTION" .. (k and "" or "S") .. (on and " ON" or " OFF: IT CAN CRASH")
end
function FR.mlSay() local n = 0; for _, v in ipairs(FR.MLP) do if v[1] ~= "gnd" and FR.mp(v[1]) then n = n + 1 end end; return ("PROTECTIONS BY HAND: %d OF %d ON, PULL UP %s"):format(n, #FR.MLP - 1, FR.mp("gnd") and "ON" or "OFF") end
function FR.mlOn() return M.lat == "MAN" and M.vert == "MAN" and M.phase == "AIR" end
function FR.mlTake()      -- the pilot takes it: from the bank and the path it has now, without a jump
  if M.phase == "APPROACH" then setFlap(CFG.flapTO) end
  M.ap = false; M.auto = false; M.apprArmed = false; M.lat = "MAN"; M.vert = "MAN"; M.hold = nil; M.liftT = nil; M.gaT = nil; FR.keyT = now()
  M.bankT, M.fpaT, M.fpaS = S.roll, S.fpa, S.fpa; FR.ml = nil; if M.phase == "APPROACH" then M.phase = "AIR" end
  if M.athr ~= "OFF" then M.athr = "SPD"; local hi = floor((CFG.Vmo or 130) - 4); M.spdSel = clamp(round(S.V), min(round(FR.vTurn(0) * 1.1), hi), hi) end
  msg("YOU ARE FLYING")
end
-- the runway he is lining up with: near its line, flying its way, not too high for it. With the ground protection off, or here, nothing keeps the plane off the ground
function FR.mlRwy()
  local b, bd, al, off; local h = max(S.ra, 0)
  for id, r in pairs(AIRPORTS) do if r.len and not r.tmp then
    local dx, dz = rwyDir(r); local a, l = (S.x - r.x) * dx + (S.z - r.z) * dz, (S.x - r.x) * (-dz) + (S.z - r.z) * dx
    local far = max(-a, 0); local e = abs(wrap180(S.trk - r.crs))
    if a > -7000 * FR.sv and a < r.len and abs(l) < 40 + far * 0.12 and e < 12 + min(far / 60, 25) and S.y - (r.elev or S.y) - CFG.gearOffset < 60 + (far + 300) * 0.16 and (not bd or abs(l) + far * 0.02 < bd) then b, bd, al, off = id, abs(l) + far * 0.02, a, l end end end
  return b, b and AIRPORTS[b], al, off
end
function FR.mlDev()      -- the runway he is lining up with: id, metres before it, metres right of its line, metres above the glide path
  local L = FR.ml; if not (L and L.ldg and FR.mlOn() and L.rw) then return end
  local A = APP(L.rw); local d = -(L.al or 0); return L.id, d, L.off or 0, S.y - ((A.elevC or S.y) + max(d + (A.aim or 200), 0) * (A.stp and 0.0524 or A.tan or 0.0524))
end
function FR.mlOff() local t = {}; for _, v in ipairs(FR.MLP) do if v[1] ~= "gnd" and not FR.mp(v[1]) then t[#t + 1] = v[2] end end; return t end      -- the protections that are switched off
function FR.mlBank()      -- how far it banks: kept hands off, and with the key held (what the wings and the elevator can hold at this speed and height, at most 67)
  if not FR.mp("bank") then return 80, 80 end
  local b = deg(math.acos(clamp(1.05 * FR.vSlow() / clamp(S.V, 5, CFG.Vmo or 130), 0, 1)))
  if CFG.elCv and CFG.qDamp and CFG.qDamp > 0 then b = min(b, deg(sqrt(max(0.5 * CFG.elEff * S.V * max(S.press, 0.3) / CFG.qDamp, 0) * S.V / (11 * 57.3)))) end
  b = clamp(b, 15, 67); return min(33, b), b
end
-- near the ground by hand: words only. Sinking towards it, or a hill ahead that a radar in the nose or the height map knows
function FR.mlWarn(ldg)
  if FR.mlWt and S.clk - FR.mlWt < 0.4 and S.clk >= FR.mlWt then return end; FR.mlWt = S.clk
  local w = not ldg and S.ra > -1 and S.vs < -2 and S.ra < 150 and S.ra / -S.vs < 5 and "PULL UP" or nil
  if not ldg and not w then
    local A = FR.ga; if A and S.t - A.t < 1.5 and A.d < max(S.V, 20) * 6 then w = "HILL AHEAD" end
    local D = FR.gd; local up = D and D.y and S.t - D.t < 2.5 and (D.v or 0) - S.vs or 0; if up > 3 and (D.v or 0) > 1 and S.ra / up < 6 then w = "HILL AHEAD" end      -- (the ground below comes up)
    local vx, vz = S.V * cos(rad(S.fpa)) * sin(rad(S.trk)), -S.V * cos(rad(S.fpa)) * cos(rad(S.trk))
    if not w and S.V > 10 then for i = 1, 6 do local h = FR.hGr(S.x + vx * i, S.z + vz * i); if h and h > S.y - CFG.gearOffset + S.vs * i then w = "HILL AHEAD"; break end end end end
  if w and w ~= FR.mlWs and S.clk - (FR.mlWm or -99) > 5 then FR.mlWm = S.clk; msg(w) end
  FR.mlWs = w; M.pullUp = w ~= nil
end
-- LAND HERE: down on open ground, anywhere, with the same help as above a runway. How high the ground is there: a radar below knows it, else the
-- height map, else the height of the land where it stood last. He can correct it; and below that height it goes on sinking gently until the wheels touch
function FR.lhSet(a, v)
  if a == "off" then local on = FR.lh; FR.lh = nil; return on and "LAND HERE IS OFF" or "LAND HERE WAS NOT ON" end
  if not FR.mlOn() then return "LAND HERE: ONLY WHEN YOU FLY BY HAND" end
  local H = FR.lh or { t = S.clk }; FR.lh = H
  if a == "y" and v then H.y = floor(clamp(v, -64, CFG.ceiling)); H.src = "you"; H.un = nil
  elseif a == "by" and v then H.y = floor(clamp((H.y or groundY) + v, -64, CFG.ceiling)); H.src = "you"; H.un = nil
  elseif not H.y then local m = FR.hGr(S.x, S.z); H.y = floor((m and m < S.y - CFG.gearOffset and m or groundY) + 0.5); H.src = m and "map" or "guess" end
  return ("LAND HERE: GROUND AT Y %d%s"):format(H.y, H.src == "guess" and ", A GUESS: CHECK IT" or "")
end
function FR.mlTick(ix, iy, dt)      -- ix: -1 left .. 1 right, iy: -1 nose down .. 1 nose up. Gives back the angle of the path it flies
  local L = FR.ml; if not L then L = { rb = 0, rf = 0, r1 = 0, b = S.roll, f = S.fpa, fx = S.fpa }; FR.ml = L; M.bankT, M.fpaT = S.roll, S.fpa end
  if abs(M.bankT - L.b) > 0.01 then L.b = M.bankT end; if abs(M.fpaT - L.f) > 0.01 then L.f = M.fpaT; L.fx = L.f; L.r1, L.rf = 0, 0 end      -- (set from outside)
  -- near the ground and lined up with a runway: he is landing
  if not L.rt or S.clk - L.rt > 0.5 or S.clk < L.rt then L.rt = S.clk; L.id, L.rw, L.al, L.off = FR.mlRwy() end
  if ix ~= 0 or iy ~= 0 then L.tx = S.clk end
  local lh = FR.lh; if lh then L.id, L.rw, L.al, L.off = nil, nil, 0, 0
    if FR.gd and FR.gd.y and S.t - FR.gd.t < 2.5 then lh.y, lh.src, lh.un = floor(FR.gd.y + 0.5), "radar", nil; groundY = FR.gd.y
    else
      if lh.src ~= "you" then local m = FR.hGr(S.x, S.z); if m and m < S.y - CFG.gearOffset + 1 then lh.y, lh.src = floor(m + 0.5), "map" elseif lh.src == "radar" then lh.src = "guess" end end
      if S.y - CFG.gearOffset - lh.y < -1 then lh.y = floor(S.y - CFG.gearOffset); lh.un = S.clk end      -- (sunk through it and nothing touched: the ground is lower, and nobody knows how much)
      if lh.un then S.optOk = false end      -- (so the tail and nose wheel limits, reckoned from that height, may not hold the nose)
      groundY = lh.y end
    S.ra = S.y - CFG.gearOffset - groundY end
  local rw = L.rw; if rw and rw.elev and (L.al > -2500 or S.ra < 60) then groundY = FR.rwElev(rw, S.x, S.z); S.ra = S.y - CFG.gearOffset - groundY end
  local ldg = rw and S.ra < 25 + max(-(L.al or 0), 0) * 0.16 or lh and S.ra < 120 or false; L.ldg = ldg
  local up0 = S.clk - (FR.mlUp or -99) < 10      -- just off the ground
  if not ldg and not up0 then S.optOk = false end      -- (flying low is no landing: the limits for the tail and the nose wheel would hold the nose, over ground whose height is often only a guess)
  local low = S.ra < 25 and (ldg or up0)
  -- bank: the rate builds up in half a second, and stops where the plane is when he lets go
  local B0, B1 = FR.mlBank(); if low and FR.mp("bank") then B1 = min(B1, clamp(10 + S.ra, 10, 33)); B0 = min(B0, B1) end
  -- banked further than the plane can carry itself there (the elevator at its stop, or it sinks below the path he wants): the limit comes back until it holds, and opens again slowly
  if FR.mp("bank") then
    local bad = abs(S.roll) > 28 and (S.fpa < min(L.f, 0) - 0.8 or (surfCmd.pitch or 0) * (CFG.sign.pitch or 1) > 0.92 and S.fpa < L.f - 0.5)
    L.bw = bad and (L.bw or 0) + dt or 0; L.bx = L.bw > 0.4 and max(min(L.bx or 90, abs(S.roll) + 1) - 9 * dt, 28) or min((L.bx or 90) + (abs(S.roll) < 25 and 15 or 1) * dt, 90)
    B1 = min(B1, L.bx); if FR.mp("gnd") and not ldg then B1 = min(B1, clamp(18 + (S.ra - 12) * 1.1, 18, 90)) end
    if L.gb and S.clk - L.gb < 1.5 then B1 = min(B1, L.gm or 20) end; B0 = min(B0, B1) end
  L.B0, L.B1 = B0, B1
  local pr = clamp(min(G.pmax * 1.5, 0.7 * CFG.ailEff * max(S.V, 8) * max(S.press, 0.3) / max(CFG.pDamp, 0.02)), 4, 15)
  if ix ~= 0 then
    L.rb = L.rb + (ix * pr - L.rb) * min(dt / 0.4, 1); local lim = B0 + (B1 - B0) * abs(ix); local b = L.b + L.rb * dt
    if abs(b) > lim and b * ix > 0 then b = max(lim, abs(L.b) - pr * dt) * (b > 0 and 1 or -1) end
    L.b = clamp(b, S.roll - 3 * pr, S.roll + 3 * pr); if L.b * ix < min(S.roll * ix, lim) then L.b = min(S.roll * ix, lim) * ix end; L.hb = ix
  else
    if L.hb then local p = (S.p or 0) * L.hb > 0 and S.p or 0; L.hb = nil; local c = S.roll + clamp(p * 1.2, -12, 12); L.b = clamp(L.b, c - 3, c + 3) end; L.rb = 0      -- (where it rolls out to by itself)
    if abs(L.b) > B0 then L.b = max(abs(L.b) - 0.6 * pr * dt, B0) * (L.b > 0 and 1 or -1) elseif abs(L.b) < 3 then L.b = L.b * (1 - min(dt, 1)) end
  end
  -- path: a pull of a quarter of the weight (without HARD PULLS: up to one and a half times it)
  local hard = not FR.mp("g"); local V = max(S.V, 15); local pf = clamp(57.3 * S.grav * (hard and 0.9 or 0.25) / V, hard and 4 or 1.2, hard and 10 or 4)
  if ldg and S.ra < 40 and not hard then pf = max(pf * FR.mlK[8], 0.8) end      -- (finer near the runway: the nose has to swing six degrees for a quarter of the weight, and that takes its time)
  -- what the plane can really do: the nose swings first (that takes tau seconds), then the path bends. fx is where the path should be now, f where it ends up when he lets go now
  local tau = clamp(FR.mlK[2] * sqrt(max(S.alphaFor(rad(pf)) - S.alphaFor(0), 0.5) / max(0.5 * CFG.elEff * V * max(S.press, 0.3), 0.5)), 0.4, 2.5)
  L.rf = L.rf + ((iy * (L.lm or 0) < 0 and 0 or iy) * pf - L.rf) * min(dt / 0.25, 1);      -- (a key against a protection is not counted)
  if iy ~= 0 then L.tk = S.clk elseif abs(L.rf) < 0.02 then L.rf = 0 end
  L.r1 = L.r1 + (L.rf - L.r1) * min(dt / tau, 1); L.fx = clamp(L.fx + L.r1 * dt, S.fpa - 2.5, S.fpa + 2.5); L.f = L.fx + L.r1 * tau
  -- up to 33 degrees of bank the height is held by itself; steeper, the wings carry no more than there, and he pulls himself
  if abs(S.roll) > 34 then local d = deg(S.grav / V) * (1 - cos(rad(min(abs(S.roll), 85))) / 0.839) * dt; L.fx = L.fx - d; L.f = L.f - d end
  -- the flare: from 15 m on the nose slowly wants down, he pulls against it
  if ldg and S.ra < 15 and S.vs < 0 and L.al > -800 then L.fx = L.fx - 0.25 * dt; L.f = L.f - 0.25 * dt end
  local f, a = L.f, S.alphaFor and S.alphaFor(0) or 4
  -- protections
  if FR.mp("nose") then f = clamp(f, -15 - a, 30 - a) else f = clamp(f, -60, 60) end
  local why
  if FR.mp("slow") then
    local vs = max(FR.vSlow(S.roll), FR.vLO and min(0.85 * FR.vLO, FR.vMin()) or 0); L.vs = vs
    local vp = S.V - clamp(S.grav * sin(rad(S.fpa)), 0, 4)      -- (climbing it will be slower in a second)
    if vp < 1.08 * vs and not (ldg and S.ra < 20) then local t = clamp((vp - 1.02 * vs) / (0.06 * vs), -2, 1) * 4; if f > t then f = t; why = "SLOW" end end
    if S.V < (L.why == "GROUND" and 1.2 or 1.04) * vs and M.athr == "OFF" and not (ldg and S.ra < 25 and iy >= 0 and S.fpa < 0) then L.ft = S.clk; if not L.fl then L.fl = true; if (M.thrMan or 0) < 0.95 then L.fm = true; msg("TOO SLOW: FULL THRUST") end end end
    if L.fl and (M.athr ~= "OFF" or S.V > 1.1 * vs and S.clk - L.ft > 1.5) then L.fl = nil; if L.fm then L.fm = nil; if M.athr == "OFF" then msg("YOUR THRUST AGAIN") end end end
    if S.ra > 20 or not ldg then local al = S.alphaFor(0); if al > CFG.alphaProt then f = min(f, S.fpa - (al - CFG.alphaProt) * 0.5); why = "SLOW" end end
  else L.vs = nil; L.fl = nil end
  if FR.mp("fast") then local v = S.V - max(CFG.Vmo, FR.vMin() + 8) + clamp(-S.grav * sin(rad(S.fpa + 3)) * 3, 0, 15); local t = -3 + v * 0.8 / max(FR.sv, 0.3); if v > 0 and f < t and t > S.fpa - 4 then      -- (a dive goes on getting faster while the nose comes up)
      f = max(f, min(t, 8)); why = "FAST" end end
  if FR.mp("nose") or S.y < CFG.ceiling then      -- thin air: the last 40 m are approached gently
    local dz = CFG.ceiling - S.y; local t = deg(asin(clamp((G.Kh * min(dz, 40) * (dz < 0 and 2 or 1) + max(dz - 40, 0) * 0.12) / V, -0.3, 0.5))); if f > t then f = t; if not M.ceilMsg then M.ceilMsg = true; msg("ALT CEILING " .. CFG.ceiling) end elseif f < t - 1 then M.ceilMsg = false end end
  if FR.prop and FR.mp("slow") and f > 0 then f = min(f, max(FR.propUp(max(S.V, 5), max(S.press, 0.3)) + max(S.V - (L.vs or 0) * 1.1, 0) * 0.5, 0)) end
  if FR.mp("gnd") and not ldg then
    -- sinking no faster than it can still be stopped with half a normal pull, 25 m above the ground; and no lower than 15 m
    local h = S.ra - 25 + min(S.vs, 0) * (0.7 + tau); local acc = 0.5 * V * rad(min(pf, 2.5)) * cos(rad(min(abs(S.roll), 60))); local t = h > 0 and -deg(asin(clamp(min(sqrt(2 * acc * h), 0.2 * h) / V, 0, 0.5))) or min(deg(-h * 0.2 / V), 6)
    if f < t then f = t; why = "GROUND"; if S.ra < 40 and S.clk - (L.gs or -99) > 15 then L.gs = S.clk; msg("GROUND PROTECTION: PULLING UP") end end
    if FR.gd and S.t - FR.gd.t < 2.5 then local v = FR.gd.v or 0; local up = deg(atan2(v, max(S.V, 20))); if up > 1 and S.ra < 60 + 5 * v then f = max(f, min(up + max(50 - S.ra, 0) * 0.15, 25)); why = "GROUND"
      if up > 4 and S.fpa < up - 1 and S.ra < 20 + 3.5 * (v - S.vs) then FR.mtn = S.clk; FR.mtnUp = up + 3 end end end      -- (steep: pull now, not gently)
    if S.fpa < t - 0.5 and S.vs < -2 and S.ra < 200 then f = max(f, t); why = "GROUND" end      -- (sinking faster than that already, whatever he asks for)
    if why == "GROUND" and abs(S.roll) > 25 then local m = (S.ra < 60 or S.ra < -9 * S.vs) and 20 or 40; L.b = clamp(L.b, -m, m); L.gb, L.gm = S.clk, m end      -- (wings towards level first: in a steep bank they cannot pull it up)
    if S.vs < -2 and S.ra < 150 and S.ra / -S.vs < 5 then f = max(f, 4) end
  else FR.gd1 = nil end
  FR.mlWarn(ldg and (lh or L.al > -800))
  -- over the runway: sinking no faster than the wheels like, so a late pull is no crash (SOFT LANDING)
  L.soft = nil; L.ff = L.rf
  if (FR.mp("soft") and ldg and (S.ra < 30 and L.al > -800 or lh)) or FR.mp("gnd") and ldg and S.ra < 30 and L.al <= -800 then
    local sk = FR.mlK[4] + FR.mlK[3] * max(min(S.ra, 30) - (lh and lh.src ~= "radar" and 2 or 0) - tau * max(-S.vs, 0) * (S.ra < 30 and 1 or 0), 0)
    if S.ra >= 30 then sk = sk + sqrt(V * rad(min(pf, 2.5)) * max(S.ra - 30 + min(S.vs, 0) * (0.7 + tau), 0)) end      -- (LAND HERE, coming down steeply: only as fast as it can still be stopped)
    local t = -deg(asin(clamp(sk / V, 0, 0.5)))
    if f < t then f = t; L.soft = true; L.ff = max(L.rf, clamp(deg(FR.mlK[3] * max(-S.vs, 0) / V), 0, 2)) end end
  L.why = why
  if why and why ~= "GROUND" or why and iy < 0 then L.ff = 0 end
  local fd = f - L.f; L.lm = abs(fd) > 0.05 and fd or nil; f = L.fx + fd; if fd ~= 0 then local k = clamp(L.f, L.f + fd - 1, L.f + fd + 1) - L.f; L.fx = L.fx + k; L.f = L.f + k end      -- (what a protection took is not stored up: no second dive when it lets go)
  M.bankT, M.fpaT, M.fpaS = L.b, L.f, f; T.bank, T.fpa = L.b, f
  -- the speed on the way in comes by itself, and goes in the flare
  if M.athr == "SPD" and ldg and L.al > -5000 * FR.sv and not M.spdSelMode then M.spdSel = round(min(M.spdSel, max(CFG.Vapp * FR.vk() + FR.gustV(), FR.vMin()))) end
  if lh and lh.src ~= "radar" and S.ra < 1.5 and M.athr == "SPD" and ldg then M.spdSel = min(M.spdSel, round(1.18 * (L.vs or FR.vSlow()))) end      -- (the ground may be lower than he set it: slower, so that it settles, but still flying)
  if not M.flapOvr and ldg and L.al > -3000 * FR.sv then setFlap(CFG.flapApp) end
  L.sq = L.sq or {}; local q = L.sq; q[#q + 1] = S.vs; if #q > 6 then table.remove(q, 1) end; FR.mlSink = max(-min(table.unpack(q)), 0)      -- (the wheels stop the sinking before they report the ground)
  L.ret = ldg and (not lh or lh.src == "radar") and S.ra < 1.5 and M.athr == "SPD" and L.al > -250 and iy >= 0 and f < 0.5 or false
  L.k = why == "GROUND" and clamp(FR.mlK[1] + 0.13 * (abs(f - S.fpa) - 1), FR.mlK[1], 0.5) or (why or L.soft) and clamp(0.13 + 0.1 * (abs(f - S.fpa) - 0.5), 0.13, 0.25) or nil
  FR.mlP = { FR.mp("nose") and -15 or -60, FR.mp("nose") and 30 or 60, hard }
  rollLaw(L.b); return f
end
-- takeoff with MANUAL on: rolling with 70 % thrust or more, or faster than one taxis. He steers and pulls himself; the computer keeps the tail off the ground
function FR.mlRoll(ix, iy, kB, dt)
  local R = FR.mlR
  if not R then
    if not FR.mn or not S.onGround or kB or not ((M.thrMan or 0) >= 0.7 and S.V > 0.3 * CFG.taxiVmax or (M.thrMan or 0) >= 0.3 and S.V > CFG.taxiVmax) then if (M.thrMan or 0) < 0.3 then FR.mlNo = nil end; return false end
    if FR.mlNo then return false end
    local id, rw, rem = FR.rwyUnder(20, 15); 
    if not FUEL.hydOk then FR.mlNo = true; msg("NO CONTROL POWER - takeoff refused"); return false end
    R = { id = id, rw = rw, h = S.hdg, th = 0, t = S.clk }; FR.mlR = R; FR.mlNo = nil; FR.ml = nil; I.q.i, I.p.i, I.gam.i = 0, 0, 0
    local w = rem and rem < 1.15 * toNeedMin() and ("RUNWAY SHORT: %d M"):format(rem) or not rw and "OPEN GROUND: IS IT FREE AHEAD?" or FR.stWarn(); FR.lh = nil; msg((w and w:gsub("%?$", "") .. (w:find("%?$") and "? " or ". ") or "") .. (FR.first and "TAKEOFF BY HAND: PULL GENTLY AND WAIT" or ("TAKEOFF BY HAND: PULL AT %d"):format(round(CFG.Vr * FR.vk()))))
  end
  if S.onGround and kB then M.thrMan = 0 end
  if S.onGround and (M.thrMan or 0) < 0.3 then FR.mlR = nil; if S.V <= CFG.taxiVmax then return false end; M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; setThrust(0); msg("TAKEOFF STOPPED"); return true end
  setBrake(0); setFlap(CFG.flapTO); setThrust(M.thrMan)
  local vr = CFG.Vr * FR.vk(); if S.ra < 0.3 then R.vg = S.V end
  if S.onGround then
    -- A and D turn the nose, let go it stays where it points
    R.h = R.h + ix * clamp(90 / max(S.V, 6), 1.3, 6) * dt; R.h = S.hdg + clamp(wrap180(R.h - S.hdg), -6, 6)
    steerToLine({ x = S.x, z = S.z, crs = R.h }, nil, 0)
  else setSteer(0); yawLaw(0) end
  if S.V > 0.5 * vr then rollLaw(S.onGround and 0 or ix * 8) else setSurface("roll", 0) end
  if not R.said and S.V > vr and not FR.first then R.said = true; msg("ROTATE"); FR.play("info") end
  if S.onGround and iy <= 0 and not R.up then setSurface("pitch", 0); I.q.i = 0
  elseif S.V > 0.8 * vr or not S.onGround then
    if not R.up then R.up = S.clk; R.th = max(S.pitch, 0) end
    R.th = clamp(R.th + (iy ~= 0 and iy * 2.2 or 0) * dt, 0, min(max(S.pitch, 0) + 3, FR.tw and CFG.parkPitch + 6 or 9))
    if iy > 0 and S.onGround and S.pitch < 1 and S.q < 0.5 then I.q.i = min(I.q.i + dt * 0.35, 0.8) end
    pitchLaw(R.th)
  else setSurface("pitch", 0) end
  if S.ra > 3 then
    if CFG.profile and R.vg and not LEARN.vlo then LEARN.vlo = R.vg / FR.vk(); saveT("/fms_learn.txt", LEARN) end      -- (so that the autopilot knows how fast it has to be, too)
    M.phase = "AIR"; M.lat, M.vert, M.ap, M.auto = "MAN", "MAN", false, false; M.gaGndT = nil; FR.mlR = nil; FR.ml = nil; FR.keyT = now(); M.bankT = S.roll; M.fpaT = max(S.fpa, 2); M.fpaS = M.fpaT
    I.gam.i = 0; setSteer(0); msg("LIFTOFF"); FR.mlUp = S.clk; if FR.first then FR.first = nil; FR.vLO = S.V end      -- (never flown: it flies at this speed, so no slower until the wings are measured)
  end
  return true
end
-- THE MANUAL SWITCH (FR.mn): on the ground his thrust is the thrust, in the air it is simply that he flies. It goes off when the autopilot takes over
function FR.mnTick(up)
  local ph = M.phase
  if ph == "AIR" then FR.mn = FR.mlOn() or nil
  elseif FR.mn and (M.ap or M.auto or ph == "TAKEOFF" or ph == "APPROACH" or ph == "FLARE") then FR.mn = nil end
  if not FR.mn or ph == "AIR" then FR.mnT = nil; return end; if (M.thrMan or 0) < 0.034 and not up then M.thrMan = 0 end      -- (less than half a step of the engines is nothing)
  if ph == "PARKED" and (M.lvUp or 0) > 0 then M.phase = "MANUAL"; M.thrMan = M.lvUp
  elseif ph == "MANUAL" and not FR.mlR and S.onGround and S.V < 0.3 and (M.thrMan or 0) == 0 then FR.mnT = FR.mnT or S.clk; if S.clk - FR.mnT > 3 then M.phase = "PARKED"; FR.mnT = nil; msg("PARKED") end      -- (stands, no thrust: the brakes hold it. Thrust up and it rolls again)
  else FR.mnT = nil end; M.lvUp = nil
end
function FR.mnUp(up, dt)      -- thrust up: out of PARKED it rolls; while it brakes after a landing he takes it again
  if not FR.mn then FR.tgT = nil; return end
  if M.phase == "PARKED" then if up then M.phase = "MANUAL"; M.thrMan = 0; FR.keyT = now() end; return end
  if M.phase ~= "ROLLOUT" then FR.lvR = nil end; if not FR.lvR and not (up and M.phase == "ROLLOUT") then FR.tgT = nil; return end
  FR.tgT = (FR.tgT or 0) + dt; if FR.tgT < 0.6 then return end
  FR.tgT = nil; local t = FR.lvR or 0; FR.lvR = nil; if S.V <= CFG.taxiVmax then FR.roEnd(true); M.thrMan = t; return end
  M.phase = "MANUAL"; M.lat, M.vert = "MAN", "MAN"; M.athr = "OFF"; M.thrMan = max(thrCmd or 0, t, 0.3); M.hand = nil; FR.mlNo = nil; msg(S.V > 0.4 * CFG.Vr and "TOUCH AND GO" or "MANUAL")
end
function FR.manual(on)      -- the switch itself
  if on then
    if not FR.hands() then return "NO TYPEWRITER OR JOYSTICK: NOBODY COULD STEER" end
    if not S.onGround then FR.mlTake(); return end
    if FR.mn then return "MANUAL ON" end
    if M.phase ~= "PARKED" and M.phase ~= "TAXI" and M.phase ~= "MANUAL" and M.phase ~= "ROLLOUT" then return "NOT NOW" end
    if FR.first and M.phase ~= "ROLLOUT" and not (FR.thF and S.clk - FR.thF < 20) then FR.thF = S.clk; return "NEVER FLOWN: AUTOPILOT FIRST IS SAFER. AGAIN = GO" end
    M.ap, M.auto, M.apprArmed = false, false, false; FR.drv = nil; FR.mlNo = nil; if FR.lg and FR.lg.left then FR.legWait("YOU FLY") end
    if M.phase ~= "ROLLOUT" then M.lat, M.vert = "MAN", "MAN"; if M.athr ~= "OFF" then M.thrMan = 0 end; M.athr = "OFF"; if M.phase == "TAXI" then M.phase = "MANUAL" end end
    M.lvTaxi = nil; FR.mn = true; FR.keyT = now(); return "MANUAL ON"
  end
  if not S.onGround then return "MANUAL OFF: AP ON" end
  FR.mn = nil; FR.mlR = nil; M.thrMan = 0; M.athr = "OFF"; setThrust(0)
  if M.phase == "MANUAL" then if S.V > CFG.taxiVmax then M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil else M.phase = "PARKED" end end
  return "MANUAL OFF"
end
function FR.mlDown()      -- on the wheels after flying by hand: it brakes by itself, or rolls on if he has the thrust up
  local id, rw = FR.rwyUnder(); local sink = FR.mlSink or max(-S.vs, 0)
  if M.athr == "OFF" and (M.thrMan or 0) >= 0.7 then M.phase = "MANUAL"; FR.mlNo = nil; msg("TOUCH AND GO"); return end
  M.thrMan = 0; FR.lh = not id and { y = floor(S.y - CFG.gearOffset + 0.5), src = "you" } or nil      -- (the ground is here: it may bounce)
  M.phase = "ROLLOUT"; M.vert = "ROLLOUT"; M.lat = "RWY"; M.tdT = now(); M.td = nil; M.roRw = rw; M.hand = id or "THE GROUND"; FR.flyOn = nil; FR.roX = nil
  NAV.xtk = FR.ml and FR.ml.off or 0; msg(("TOUCHDOWN %.1f m/s"):format(sink)); FR.tripTouch(sink); if FR.trip and id then FR.trip.dest = id end
end
function FR.inp(w, s, a, d)      -- keys and stick together: right +, pull +
  local x, y = FR.stick(); FR.jx = x ~= 0 and x or nil
  return clamp((d and 1 or 0) - (a and 1 or 0) + x, -1, 1), clamp((s and 1 or 0) - (w and 1 or 0) + y, -1, 1)
end
-- a joystick (or any four levers) that sends redstone 0..15, one signal for each direction: at a side of this computer or of a redstone relay
FR.JD = { { "l", "LEFT" }, { "r", "RIGHT" }, { "u", "BACK" }, { "d", "FORWARD" } }      -- (back = nose up)
FR.JS = { "left", "right", "top", "bottom", "front", "back" }
function FR.jyIn(src)      -- "c:left" the computer itself, "relay_3:left" a relay. nil: it is gone
  local n, s = src:match("^(.*):(%a+)$"); local ok, v
  if n == "c" then ok, v = pcall(redstone.getAnalogInput, s) else ok, v = pcall(peripheral.call, n, "getAnalogInput", s) end
  return ok and tonumber(v) or nil
end
function FR.jyAll()      -- every input there is
  local t = {}; if redstone and redstone.getAnalogInput then for _, s in ipairs(FR.JS) do t["c:" .. s] = FR.jyIn("c:" .. s) end end
  for _, n in ipairs(peripheral.getNames and peripheral.getNames() or {}) do if n:find("redstone_relay", 1, true) or peripheral.getType(n) == "redstone_relay" then for _, s in ipairs(FR.JS) do local k = n .. ":" .. s; t[k] = FR.jyIn(k) end end end
  return t
end
function FR.stick()      -- right +, back +: -1..1
  local J = FR.set.jy; FR.jy = J and true or nil; if not J or FR.jyL then return 0, 0 end
  local v, gone = {}, nil; for _, d in ipairs(FR.JD) do local n = FR.jyIn(J[d[1]]); if n then v[d[1]] = clamp((n - 2) / 13, 0, 1) else gone = true end end      -- (1 and 2: the middle is never quite 0)
  if gone then FR.jy = nil; if not FR.jyG then FR.jyG = true; msg("JOYSTICK LOST" .. (FR.mlOn() and ": IT FLIES ON AS IT IS" or "")) end; return 0, 0 elseif FR.jyG then FR.jyG = nil; FR.jyC = true; msg("JOYSTICK BACK") end
  local x, y = v.r - v.l, v.u - v.d; local far = max(abs(x), abs(y))
  local ap = M.ap and true or false; if FR.jyA ~= ap then if FR.jyA == nil or ap then FR.jyC = true end; FR.jyA = ap end      -- just started, or just given back: it counts once it was in the middle
  if FR.jyC then if far > 0 then return 0, 0 end; FR.jyC = nil end
  if ap and far < 0.2 then return 0, 0 end      -- (a touch does not take the plane from the autopilot)
  if far > 0 then FR.keyT = now() end
  return x, y
end
function FR.jyLearn(on)      -- asks for the four directions one after the other and sees which input answers
  if not on then FR.jyL = nil; return "NOT CHANGED" end
  if not S.onGround then return "ONLY ON THE GROUND" end
  local b = FR.jyAll(); if not next(b) then return "NO REDSTONE INPUT FOUND" end
  FR.jyL = { i = 1, base = b, got = {}, t = now() }; return "TILT IT " .. FR.JD[1][2] .. " AND HOLD"
end
function FR.jyTick()
  local L = FR.jyL; if not L then return end
  if not S.onGround or now() - L.t > 60 then FR.jyL = nil; msg("JOYSTICK: NOTHING CHANGED"); return end
  local best, hi = nil, 0; for k, v in pairs(FR.jyAll()) do local d = v - (L.base[k] or 0); if d > hi or d == hi and d > 0 and k < best then best, hi = k, d end end
  if L.wait then if hi <= 2 then L.wait = nil; L.n = nil end; return end
  if hi < 8 then L.n = nil; return end; if best ~= L.k then L.k, L.n = best, 0 end; L.n = (L.n or 0) + 1; if L.n < 5 then return end      -- (held for a moment: tilting past a corner does not count)
  for d, k in pairs(L.got) do if k == best then L.wait = true; for _, v in ipairs(FR.JD) do if v[1] == d then msg("THAT IS " .. v[2] .. " ALREADY") end end; return end end
  L.got[FR.JD[L.i][1]] = best; L.i = L.i + 1; L.wait = true; L.t = now()
  if L.i > 4 then FR.jyL = nil; FR.set.jy = L.got; FR.jyC = true; FR.jyG = nil; saveT("/apset.txt", FR.set); msg("JOYSTICK READY") else msg("GOOD. LET GO, THEN " .. FR.JD[L.i][2]) end
end
function FR.jyOff() FR.jyL = nil; FR.set.jy = nil; FR.jy = nil; saveT("/apset.txt", FR.set); return "JOYSTICK FORGOTTEN" end
function FR.hands() return (TW or FR.jy) and true or false end      -- is there anything to steer with?
local function control()
  if not FR.ctSaid and S.onGround and S.clk > 3 then FR.ctSaid = true      -- turned round by itself earlier (an older version, or auto-fix), not by the player
    if not FR.file.own and FR.ctAny() then msg("SOME CONTROLS ARE NOT AS IN SETUP: SEE CONTROLS") end end
  if FR.ctBoot and now() > FR.ctBoot then FR.ctBoot = nil; if os.reboot then os.reboot() end end
  FR.check(); FR.groundTick(); FR.idTick(); FR.resumeTick(); FR.callouts()
  if FR.refit and M.phase == "AIR" and (not M.liftT or FR.nAir) then       -- the wings turned out different: speeds follow
    FR.refit = nil; local old = CFG.Vcrz; FR.fit()
    if abs(CFG.Vcrz - old) >= 1 and M.athr == "SPD" and M.spdSel == old then M.spdSel = CFG.Vcrz end
  end
  FR.autoTune(); if FR.lfT then FR.lfRun() elseif FR.lfWant then FR.lfTest() end
  if FR.tune then local b, e = FR.tuneTick(); if FR.tune then FR.tune.b, FR.tune.e = b, e end end
  local k = FR.keysNow(); FR.jyTick()
  local dt = S.dt
  local kW, kS, kA, kD = k[keys.w], k[keys.s], k[keys.a], k[keys.d]
  local kYL = k[keys.q] or k[keys.z] or k[keys.left]
  local kYR = k[keys.e] or k[keys.x] or k[keys.right]
  local kUp, kDn = k[keys.up] or k[keys.r], k[keys.down] or k[keys.f]
  local kBrake = k[keys.space]
  local ix, iy = FR.inp(kW, kS, kA, kD); local anyStick = ix ~= 0 or iy ~= 0

  -- throttle handling (manual or speed bug)
  if kUp or kDn then
    local d = (kUp and 1 or -1) * dt
    if M.athr == "SPD" then M.spdSel = clamp(M.spdSel + d * 8, S.onGround and 10 or min(FR.spdLo(), M.spdSel), CFG.Vmo or 130)
    elseif M.athr == "OFF" then M.thrMan = clamp(M.thrMan + d * 0.4, 0, 1) end
  end

  FR.mnTick(kUp); FR.mnUp(kUp, dt)
  if M.phase == "TAXI" and M.lvTaxi then
    if M.thrMan > 0 or S.V > 0.5 then M.lvTaxi = now()
    elseif now() - M.lvTaxi > 2 then M.phase = "PARKED"; M.lvTaxi = nil; msg("PARKED") end
  elseif M.lvTaxi and M.phase ~= "TAXI" then M.lvTaxi = nil end
  if M.phase == "AIR" and M.athr == "OFF" and M.ap and S.ra > 5 and S.V < max(CFG.V2 + 1, (S.ra > 40) and FR.vTurn(S.roll) or 0) then      -- (V2 is for low down and level: in a turn at Y 200 it had stalled long before)
    M.athr = "SPD"; msg("SPEED LOW - AUTOTHRUST BACK ON")
  end
  local phase = M.phase; if FR.mst ~= 0 and phase ~= "TAXI" then FR.mainSteer(0) end
  -- ============================== GROUND (manual taxi / parked) =========
  if phase == "MANUAL" or phase == "PARKED" or phase == "TAXI" then
    if phase == "MANUAL" and FR.mlRoll(ix, iy, kBrake, dt) then return end; FR.mlR = nil
    if S.onGround then
      local st = 0
      if FR.jx then st = FR.jx elseif kA then st = -1 elseif kD then st = 1 else st = FR.driveTick() end
      setSteer(st); FR.mainSteer(FR.mainTurn(st))
      setSurface("yaw", st * 0.6)
      setSurface("roll", 0)
      setSurface("pitch", kW and -1 or (kS and 1 or 0))
      if FR.ct then FR.ctTick(phase, anyStick) end
      if kBrake then setBrake(1, true) else setBrake(phase == "PARKED" and 1 or 0) end
      setFlap(0)
      if phase == "PARKED" then
        -- parked means parked: no thrust whatever was set before (a leftover 20% once crept the plane 3 km)
        M.thrMan = 0; M.athr = "OFF"; setThrust(0)
      elseif M.athr == "SPD" then speedLaw(min(M.spdSel, CFG.Vtaxi), 0)
      else setThrust(M.thrMan * (FR.mn and not FR.mlNo and 1 or clamp((CFG.taxiVmax - S.V) / 4, 0, 1))) end     -- taxi by lever: thrust fades out towards 16 m/s
      M.bankT, M.fpaT = 0, 0
      I.q.i, I.p.i, I.gam.i = 0, 0, 0
      return
    elseif S.ra > 3 then
      M.phase = "AIR"; M.lat = "MAN"; M.vert = "MAN"
      M.bankT = S.roll; M.fpaT = S.fpa
      phase = "AIR"
    else
      return
    end
  end

  if phase == "CHECK" then FR.chkTick(S.dt or 0.05); return end

  -- ============================== TAKEOFF ================================
  if phase == "TAKEOFF" then
    local tox = M.toX or 1
    if FR.tw and S.V < 3 and FR.twB0 and S.pitch < FR.twB0 - 0.3 then      -- (stopped a moment ago: first the tail comes down again. If it does not, the plane stands otherwise now)
      if now() - M.toT < 12 then setThrust(0); setBrake(1); return end
      FR.twB0 = S.pitch
    end
    -- Other aircraft: the springs of the wheels let the plane come up by 0.6 m while a part of its weight is still on them. At 102 m/s, a little too
    -- slow to fly, that read as "in the air": nothing watched the takeoff any more, and it rolled off the end of 3700 m at full thrust.
    if CFG.profile and S.ra < 1.5 and abs(S.vs) < 0.3 then S.onGround = true end
    -- a takeoff that has used far more ground than it ever needed is not going to work: stop it
    if M.toPos and S.onGround and sqrt((S.x - M.toPos.x) ^ 2 + (S.z - M.toPos.z) ^ 2) > max(2.5 * pmax(LPERF.to), 1500) and not (FR.first and rwyDep.len) then
      M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; FR.flyOn = now(); msg("RTO: NOT LIFTING OFF"); return
    end
    -- (not while the nose or the plane is coming up: at 103 m/s it was called off in the very moment it left the ground)
    FR.stuckT = (S.ra < 0.3 and S.vs < 0.3 and S.q < 0.3) and (FR.stuckT or 0) + (S.dt or 0.05) or 0
    if FR.stuckT > 0.5 and S.V > (FR.first and 160 or max(((tox > 1) and 102 or 88) * FR.sv, CFG.profile and 1.3 * (LEARN.vlo or 0) or 0) * FR.vk())
      and S.clk - (M.rotT or 0) > 4 then      -- a light plane is that fast before it had the time to raise its nose
      M.phase = "ROLLOUT"; M.tdT = now(); M.td = nil; FR.flyOn = now(); msg("RTO: no liftoff"); return end
    if M.flex and S.onGround then local w = FR.fxTick(rwyDep.len and FR.rwyRem()); if w then msg(w); tox = M.toX end
    elseif CFG.profile and S.onGround then FR.accTick() end
    -- (a takeoff the pilot insisted on is only stopped when the plane gets no faster any more)
    if rwyDep.len and S.onGround and (CFG.profile and (not M.toForce or (LEARN.vlo or FR.first) and FR.ac.a and FR.ac.a < 0.3 and now() - M.toT > 8) or not (M.toForce or M.rotate)) then
      local dx, dz = rwyDir(rwyDep)
      local rem = rwyDep.len - ((S.x - rwyDep.x) * dx + (S.z - rwyDep.z) * dz)
      NAV.rwyRem = rem
      -- soon too late to stop: from here on all the thrust there is, until it flies. Eased back, it got no faster just below the lift-off speed
      if CFG.profile and rem < stopD(S.V) + 3 * S.V + NOSE + 20 then M.full = true end
      -- (a plane whose wheels are leaving the ground is not called off: it fell back from 5 m)
      -- (its springs come up first, at 0.2 m/s: a brand-new setup was called off with its springs out and 300 m to go, real flight 2026-12-26. While it keeps rising it may go on
      -- for as long as it can really still stop: stopD has some in hand: from 59 m/s it took 250 m, 4.2 V)
      local U = FR.sprU; if not U or U.id ~= M.toT or S.clk - U.t > 1 then U = { id = M.toT, t = S.clk, ra = S.ra, up = U and U.id == M.toT and S.ra - U.ra > 0.1 }; FR.sprU = U end
      if rem < stopD(S.V) * ((U.up or S.ra - U.ra > 0.1) and S.ra > 0.5 and S.vs > 0 and 0.9 or 1) + NOSE + 20 and not (M.rotate and FR.liftD() < rem) and not FR.goOn(rem) and not (CFG.profile and S.ra > 0.5 and S.vs > 0.5) then
        if CFG.profile then FR.flyOn = now() end
        M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; setThrust(0); msg(FR.first and FR.noFly(M.vT and S.clk - M.vT > 2) or "RTO: RUNWAY END" .. FR.thinS()); return
      end
    end
    setBrake(0); setFlap(CFG.flapTO)
    local xtk, herr = steerToLine(rwyDep)
    setSurface("roll", 0)
    rollLaw(0)
    -- takeoff thrust: the chosen level up to 64 m/s, then eased back to the tuned thrust by 76 m/s, so the plane
    -- leaves the ground in the regime it was flown in (at full thrust it would be far too fast seconds later)
    -- eased from the lift-off speed on. Other aircraft: the speed they really lifted off at (LEARN.vlo) counts, the estimate
    -- can be far too low (a tail close to the ground); and one that gets no faster on its wheels has been eased too early
    if S.onGround then FR.vGnd = S.V; if CFG.profile and M.vT and S.clk - M.vT > 1.5 and M.rotate then if M.flex then M.fxH = true else M.full = true end end end
    local xNow = (FR.first or (M.full and S.onGround)) and tox or FR.easeX(tox)
    -- line up first: standing askew on the runway, roll forward slowly and straighten out before takeoff thrust
    if M.lineUp == nil then M.lineUp = (abs(wrap180(rwyDep.crs - S.hdg)) > 2 and S.V < 10) and now() or false end
    if M.lineUp then
      if (abs(herr) < 2 and abs(S.r) < 1.5) or now() - M.lineUp > 15 or S.V > 14 then M.lineUp = false; M.toPos = { x = S.x, z = S.z }
      else xNow = clamp((7 - S.V) * 0.12, 0, 0.6) end
    end
    if not S.onGround or S.V < 1 then FR.acc = nil end
    -- (first flight on a tail wheel: once the engines are known gain only 7 m/s each second, so that a tail that comes up is seen in time)
    -- (a nose wheel: 14. With 30 m/s each second it flew two seconds after its elevator could first be judged)
    local tf = FR.twOn(); if tf and S.onGround then M.full = true end
    -- (the first time not all at once: 15 m/s each second until the tail has got light and shown how strongly it comes up, while it is still slow enough to stop)
    if tf and not LEARN.twF and S.onGround and S.V > 12 and FR.thrKnown and not (FR.twR and FR.twR.id == M.toT and FR.twR.on) then
      local R = FR.twR or {}; R.v = R.v or { S.V, S.clk }; setThrust(clamp(0.5 + 0.15 * (R.v[1] + 15 * (S.clk - R.v[2]) - S.V), 0, 1))
    elseif not tf and FR.first and FR.thrKnown and S.onGround and S.V > (FR.tw and 15 or 30) and (FR.tw or FR.twV0 or not FR.elOk() and not (rwyDep.len and FR.rwyRem() < 1500)) then
      FR.twV0 = FR.twV0 or { S.V, S.clk }
      setThrust(clamp(0.5 + 0.15 * (FR.twV0[1] + (FR.tw and 7 or 14) * (S.clk - FR.twV0[2]) - S.V), 0, 1))
    else FR.twV0 = nil; setThrust((CFG.profile and (FR.first or not FR.thrKnown or M.full and S.onGround) and not M.lineUp) and 1 or min(1, xNow * CFG.thrK)) end     -- engines never measured yet: full power, which also measures them
    -- full thrust and no longer getting faster: it will never fly like this
    if CFG.profile and not FR.thrKnown and S.onGround and not M.lineUp and thrCmd > 0.99 then
      -- thrust = weight x (acceleration + rolling drag, which takes 0.29 of the speed away each second)
      local A = FR.acc
      if S.V > 2 and (not A or S.V < A.v) then FR.acc = { v = S.V, t = S.clk, x = 0 }
      elseif A then
        A.x = A.x + S.V * dt
        if S.clk - A.t > (FR.tw and 0.4 or 1) and (S.V > A.v + 6 or S.clk - A.t > 4) then
          local sc = S.mass * ((S.V - A.v) + 0.29 * A.x) / (S.clk - A.t) / (21600 * max(#ENG, 1)); FR.accSc = sc
          if not (ENG[1] and ENG[1].getDisplayedThrustKN) and sc > 0.01 then
            FR.thrKnown = true; thrApply(sc); saveT("/thrust.txt", { scale = CFG.thrScale, known = true })
            msg(("ENGINES WEIGHED: THRUST x%.2f"):format(CFG.thrScale))
          end
        end
      end
    end
    -- weak engines (default thrusters, 2026-12-25): on its wheels this aircraft gets no faster than 50 to 57 m/s and never reaches the speed to rotate. As on a soft field the
    -- elevator then comes early: with the nose up the wings carry, the wheels drag less, and it flies off at about 60
    -- (weak engines known from before: the elevator goes up while it is still slow. Begun at 43 m/s the nose came up 100 m later; real flight 2026-12-25)
    -- (any other aircraft on a nose wheel: the same, in shares of its own takeoff speed, and early once it has flown off like that with this thrust)
    if S.onGround and not M.lineUp and not M.soft and FR.softNow() then M.rotate, M.soft, M.noseUp, M.softP = true, true, true, S.pitch end
    if (not CFG.profile or not FR.tw and not FR.prop) and S.onGround and not M.lineUp and not M.soft and S.V > (CFG.profile and 0.55 * CFG.V2 * FR.vk() or 38) then
      local A = FR.sft
      if not A or A.id ~= M.toT then FR.sft = { id = M.toT, v = S.V, t = S.clk }
      elseif S.clk - A.t >= 1 then
        local a = (S.V - A.v) / (S.clk - A.t); A.v, A.t = S.V, S.clk
        if a < 4.5 and S.V + 4 * a < 0.95 * CFG.V2 * FR.vk() then M.rotate, M.soft, M.noseUp, M.softP = true, true, true, S.pitch end
      end
    end
    if S.onGround and not M.lineUp and thrCmd > 0.7 * (FR.first and 1 or min(1, xNow * CFG.thrK)) then
      if M.soft and S.pitch > M.softP + 0.25 then M.softP = S.pitch; M.vT = S.clk; M.vV = S.V end      -- (the nose is still coming up: that is progress too)
      if not M.vT or S.V > M.vV + 0.8 then M.vT = S.clk; M.vV = S.V end
      if (FR.first or M.rotate) and S.clk - M.vT > 4 and not M.noseUp then M.noseUp = true; M.vT = S.clk; M.vV = S.V end      -- more nose, more lift: try that first
      if S.clk - M.vT > 6 and (FR.first or S.V < 0.98 * CFG.Vr * 1.4) then
        M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; M.vT = nil
        -- the nose never came up although the elevator was at its stop: it is not (only) the thrust
        msg(FR.noFly(true)); return
      end
    else M.vT = nil end
    if tf and FR.twFast(dt) or FR.tw and not tf and FR.twTick(dt) then return end
    if S.V < (FR.first and 8 or CFG.Vr * FR.vk()) and not M.rotate then
      if tf then setSurface("pitch", 1) elseif FR.tw and S.V > 5 then pitchLaw(CFG.parkPitch + 4) else setSurface("pitch", 0) end; I.q.i = 0
    else
      M.rotate = true
      if not M.rotT then M.rotT = S.clk; FR.rotP = { S.pitch, S.pitch }; FR.upF = 0 end
      if S.pitch > FR.rotP[2] then FR.rotP[2] = S.pitch end
      local th = min(9, (S.clk - M.rotT) * ((tox > 1) and 3.0 or 2.0))     -- more thrust = less time: rotate faster
      -- the nose wheel leaves the ground late (the weight sits ahead of the main wheels) and then comes up fast:
      -- never ask for more than 3 degrees above where the nose is now
      th = min(th, max(S.pitch, 0) + 3)
      if FR.first then th = min(th, M.noseUp and 10 or CFG.liftA >= 0.44 and 4 or clamp(deg(asin(clamp((0.527 - CFG.liftA) / CFG.liftB, 0, 0.17))), 4, 9)) end                -- unknown wings: hold the nose a little up and let it lift off by itself
      if FR.tw then th = max(th, CFG.parkPitch + 4) end                      -- on a tail wheel the nose is up already: it flies off from there
      -- A short runway: the elevator is wound up only slowly, the nose comes up 5 to 6 s after it is asked for, and by then there was no room left to
      -- stop: every takeoff with less than 930 m ahead was called off a second before it would have worked. There the elevator goes up at once.
      if M.quick == nil then
        M.quick = not CFG.profile and not (M.flex or M.toMix) and rwyDep.len and FR.isShortTO(rwyDep) or false
      end
      -- (propellers pull less the faster it rolls: waiting for the speed at which it comes up by itself may be waiting for ever)
      if (M.quick or FR.prop and not FR.tw and S.clk - M.rotT > 1) and S.onGround and S.pitch < FR.rotP[1] + 0.5 and S.q < 0.5 then I.q.i = min(I.q.i + dt * (FR.prop and 0.3 or 0.4), FR.prop and 0.95 or 0.6) end
      if M.soft and S.onGround and S.pitch < min(th - 1, 4.5) and S.q < 0.6 and I.q.i < 0.95 then I.q.i = min(I.q.i + dt * (S.pitch < FR.rotP[1] + 0.3 and 0.8 or 0.12), 0.95) end      -- (it holds the nose at 2 to 3 degrees with 0.78 of the elevator otherwise)
      M.hard = CFG.liftA < 0.44 and S.V > 0.6 * CFG.V2 * FR.vk() or FR.first and M.noseUp      -- (never flown, gets no faster and is still down: it may be such a wing)
      if M.hard and not FR.tw and S.onGround and S.pitch < FR.rotP[1] + 0.5 and S.q < 0.5 then I.q.i = min(I.q.i + dt * 0.25, 0.95) end
      if tf and S.onGround and S.pitch < (FR.twB or CFG.parkPitch) + 1 then setSurface("pitch", 1) else pitchLaw(th) end
      -- (propellers: near flying speed the elevator goes to its stop at once, wound up it comes too late)
      if FR.prop and not FR.tw and S.onGround and S.V > 0.55 * CFG.V2 * FR.vk() and S.pitch < 2 and S.q < 3 and S.clk - M.rotT < 6 then setSurface("pitch", 0.95); I.q.i = max(I.q.i, 0.3) end
      -- the nose must answer the elevator: if it is still down six seconds into the rotation the elevators are
      -- not working (or the plane cannot rotate at this speed), and rolling on only gets faster and further
      -- (not before the elevator had a second at its stop, or while the nose is coming up: on the first aircraft it takes 5 to 5.5 s with 0.85
      -- of the elevator, and with 2 % more weight every takeoff was called off. Longer than 6 s only while there is runway to stop on)
      local age = S.clk - M.rotT; FR.upT = (surfCmd.pitch * (CFG.sign.pitch or 1) > 0.95 and S.q < 0.15) and (FR.upT or 0) + dt or 0
      if not FR.first and not FR.tw and age > (M.soft and 12 or 6) and S.onGround and S.ra < 0.3 and S.pitch < 1.0 and not (M.soft and S.q > 0.08 and age < 20)
        and not (CFG.profile and LEARN.vlo and S.V < 1.1 * LEARN.vlo * FR.vk() and M.vT and S.clk - M.vT < 4)      -- (still gaining towards the speed it came up at before)
        and (FR.upT > 1 or age > (rwyDep.len and 12 or 9) or rwyDep.len and not FR.canStop()) then
        if M.flex and rwyDep.len and not FR.canStop() then msg(FR.toga("NOSE STAYS DOWN")); M.rotT = S.clk; return end      -- too late to stop: everything there is
        M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; FR.noRot = true; FR.flyOn = now(); msg("RTO: NOSE NOT COMING UP")
        if M.quick and LPERF.toQ then LPERF.toQ = nil; saveT("/lperf.txt", LPERF) end      -- so short a takeoff does not work any more: it would have tried it again and again
        return
      end
      -- elevator sign verification during rotation
      if (S.clk - M.rotT) > 1.5 and (S.clk - M.rotT) < 4 and S.onGround and not M.sgOk and not M.try1 and not FR.elOk() and not FR.tw
         and FR.rotP[2] < FR.rotP[1] + 0.7 and S.pitch < 1.5 then      -- reversed, it presses the nose wheel down; a nose that came up proves it right
        -- (not while it is still being wound up: under full power the nose sinks into its wheel meanwhile. The first real propeller plane had a good
        -- elevator turned round that way at 30 m/s and tumbled. And not when setup has watched it move)
        FR.upF = (surfCmd.pitch * (CFG.sign.pitch or 1) > 0.9) and (FR.upF or 0) + dt or 0
        if S.q < -0.8 and FR.upF > 0.5 and FR.first and FR.set.fix and not CFG.checked then M.askN = M.askN or S.clk      -- (a gust does that too: it is tried out first, below)
        elseif S.q < -0.8 and FR.upF > 0.5 and not CFG.checked and not FR.set.fix then
          if FR.canStop() then M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; FR.sgSay("pitch", "RTO: "); return end
          FR.sgSay("pitch")
        elseif S.q < -0.8 and FR.upF > 0.5 and not CFG.checked then
          CFG.sign.pitch = -(CFG.sign.pitch or 1); saveT("/fms_cfg.txt", { sign = CFG.sign })
          msg("ELEV SIGN FLIPPED"); M.rotT = S.clk
        end
      end
    end
    -- first flight, faster than a nose needs to come up, the elevator full up and the nose still pressed down: the elevator is
    -- connected the wrong way round. Try the other way for 2.5 s, once; if that is no better, it was not that: back again.
    if FR.first then      -- the last 0.4 s: time, climb rate, air x speed x (lift at this angle)
      local h = FR.upH or {}; FR.upH = h; h[#h + 1] = { S.t, S.vs, max(S.press, 0.3) * max(S.V, 5) * (CFG.liftA + CFG.liftB * sin(rad(S.alpha))) }
      while #h > 1 and h[#h][1] - h[1][1] > 0.4 do table.remove(h, 1) end
      -- (standing firmly on its wheels at this speed, the wings carry less than the weight: a bump that throws it up says nothing about them)
      if S.onGround and S.ra < 0.3 and abs(S.vs) < 0.3 and S.V > 8 then FR.nTop = min(FR.nTop or 1e9, 1.05 * S.mass * S.grav / max(h[#h][3], 1)) end
    end
    if FR.first and not M.sgOk and FR.rotP and not FR.tw then      -- (on a tail wheel the nose is high from the start)
      local up = surfCmd.pitch * (CFG.sign.pitch or 1)
      local h = FR.nwH or {}; FR.nwH = h; h[#h + 1] = { S.clk, S.q }; while #h > 1 and S.clk - h[1][1] > 0.32 do table.remove(h, 1) end
      if not M.try1 then
        -- (a heavy nose stays down as long as there is weight on the main wheels, with the elevator the right way round too: only when it gets no faster)
        M.noNose = (S.onGround and S.V > 1.1 * CFG.Vr * FR.vk() and S.pitch < FR.rotP[1] + 0.3 and S.q < 0.1 and up > (FR.prop and 0.9 or 0.35) and M.vT and S.clk - M.vT > 1.5
          or not M.try0 and not FR.elOk() and S.q - h[1][2] < 0.1 and S.ra > 0.3 and S.ra < 1.5 and S.V > 15 and S.pitch < FR.rotP[1] + 0.3 and S.q < 0.1 and up > 0.7 and S.clk - M.rotT > 1) and (M.noNose or 0) + S.dt or 0
        if FR.nwR then FR.nwAft() end
        if M.askN and (S.pitch > FR.rotP[1] + 0.3 or not S.onGround or M.try0 or FR.elOk()) then M.askN = nil end
        if FR.set.fix and M.noNose > 0.4 or M.askN and S.clk - M.askN > 0.5 then M.askN = nil; M.try1 = S.clk; FR.nwP, FR.nwQ, FR.nwD, FR.nwB, FR.nwI, FR.nw1, FR.nw2 = S.pitch, S.q, nil, nil, I.q.i, S.q, 0; M.try0 = M.try0 and 2 or (M.vT and S.clk - M.vT > 1.5) and 2 or 1; local h = FR.nwH; FR.nwA = min(S.clk > h[1][1] and (S.q - h[1][2]) / (S.clk - h[1][1]) or 0, 0); CFG.sign.pitch = -(CFG.sign.pitch or 1); I.q.i = 0; msg("TRYING THE ELEVATOR THE OTHER WAY") end      -- (said to be corrected only when that was it: a nose too heavy read "the controls worked the wrong way")
      elseif M.try1 > 0 and FR.nwAsk() then
        if S.q < 0.3 then I.q.i = min(I.q.i + (S.dt or 0.05), 0.6) end      -- (all of it, soon: wound up slowly a good one had not raised the nose yet when the time was up)
      elseif M.try1 > 0 and (S.clk - M.try1 > 2.5 or FR.nwD or S.ra > 1.5 and S.clk - M.try1 > 1.2) then      -- (lifted off meanwhile: the check in the air decides)
        if FR.nwD and abs(FR.nwD) > 0.1 then FR.elK = true end
        FR.nwR = FR.nwD == -0.01 and { t = S.clk } or nil
        if (FR.nwD or FR.elOk() and -1 or S.pitch - FR.rotP[1] - 0.3) < 0 then CFG.sign.pitch = -(CFG.sign.pitch or 1); I.q.i = FR.nwD and FR.nwI or 0 else saveT("/fms_cfg.txt", { sign = CFG.sign }); msg("ELEV SIGN FLIPPED") end
        M.try1 = M.try0 ~= 1 and -1 or nil; M.noNose = nil      -- (tried early: once more when it is stuck near the flying speed. Then a nose let down and pulled up again has also freed good ones)
      end
    end
    -- (weak engines: it hops off at 58 m/s, in the wake of the ground. The climb let the nose down there from 5.7 to 1.6 degrees and it sank back to the runway;
    -- real flight 2026-12-25. The nose stays where it is until there is speed to climb with)
    if M.soft and CFG.profile and S.ra > 0.5 and (type(LPERF.soft) ~= "number" or abs(LPERF.soft / CFG.thrScale - 1) > 0.02) then LPERF.soft = CFG.thrScale; saveT("/lperf.txt", LPERF) end
    if M.soft and S.V < CFG.V2 * FR.vk() and S.ra < 6 then return end
    if S.ra > 3 or (S.ra > 1.5 and S.vs > 0.4) then
      if FR.first then
        FR.first = nil; FR.vLO = S.V
        -- (what the wings carry = the weight plus what lifts it faster and faster: measured over the last 0.4 s, with the mean of speed x angle in that time)
        local h = FR.upH or {}; local q = 0; for i = 1, #h do q = q + h[i][3] / #h end
        local up = #h > 3 and h[#h][1] - h[1][1] > 0.15 and clamp((h[#h][2] - h[1][2]) / (h[#h][1] - h[1][1]), -0.3 * S.grav, 2 * S.grav) or nil
        if up and q > 0.5 then      -- (an engine that points up carries its part of it: 0.75 of its thrust over these 0.4 s, it is still building up. 58 planes: the first Vapp is 0.99-1.09 of the final one, it was 0.92-1.31)
          local w = S.mass * (S.grav + up); FR.setLift(max(w - 0.75 * thrCmd * CFG.thrustMax * sin(rad(clamp(S.pitch, 0, 30))), 0.4 * w) / q)
        else FR.setLift(S.mass * (S.grav + max(S.vs, 0) * 0.3) / (max(S.press, 0.3) * max(S.V, 5) * (CFG.liftA + CFG.liftB * sin(rad(S.alpha))))) end
        msg(string.format("FLYING SPEED FOUND: %d M/S", round(S.V)))
      end
      M.phase = "AIR"; M.lat = "RWY"; M.vert = "FPA"; M.fpaSel = CFG.climbFpa
      if CFG.profile then I.v.i = 0.6 * CFG.thrTOGA end
      M.athr = "TOGA"; M.spdSel = CFG.V2 + 4; M.liftT = now()
      if M.depHill then
        -- a hill ahead: climb as steeply as it takes (up to 12 degrees) and keep straight until over it
        local H = M.depHill
        local togo = H.d - sqrt((S.x - H.x0) ^ 2 + (S.z - H.z0) ^ 2)
        local need = deg(atan2(H.h - S.y, max(togo - 300 - 3 * S.V, 100))) + 1
        if need > CFG.climbFpa then M.fpaSel = min(need, CFG.hillFpa or 12); msg(string.format("HILL AHEAD: CLIMB %d DEG", round(M.fpaSel))) end
      end
      I.gam.i = 0; setSteer(0)
      if M.toPos then
        local d = sqrt((S.x - M.toPos.x) ^ 2 + (S.z - M.toPos.z) ^ 2); M.toPos = nil
        if d > 80 * min(FR.sv ^ 2, 1) and d < 2000 and not M.toMix then learn(M.quick and "toQ" or M.flex and FR.fxKey(tox) or FR.toKey(tox), d / FR.farK(groundY, 0.8)) end
      end
      if CFG.profile and FR.vGnd and (FR.lrn() or not LEARN.vlo) then local v = FR.vGnd / FR.vk(); LEARN.vlo = LEARN.vlo and (LEARN.vlo + v) / 2 or v
        if not (M.flex or M.toMix or FR.prop) and FR.ac and FR.ac.a0 and FR.ac.id == M.toT then LEARN.toA = LEARN.toA and (LEARN.toA + FR.ac.a0) / 2 or FR.ac.a0 end; saveT("/fms_learn.txt", LEARN) end
      if M.try1 and M.try1 > 0 then if FR.elOk() or S.q < FR.nwQ + 0.5 then FR.tryOff() else saveT("/fms_cfg.txt", { sign = CFG.sign }) end end      -- (kept only if the nose came up faster with it; the check in the air has the last word)
      M.try1 = nil
      if tf and not LEARN.twF then LEARN.twF = true; saveT("/fms_learn.txt", LEARN) end
      FR.noRot, FR.twB0 = nil, nil; msg("LIFTOFF")
    end
    return
  end

  -- ============================== AIRBORNE ===============================
  if phase == "AIR" or phase == "APPROACH" or phase == "FLARE" then
    -- hands off in hand-flying mode and sinking towards the ground (as fighters' automatic ground avoidance): after 8 s
    -- without any key the autopilot takes over, wings level and up to 80 m. Not with the thrust at idle (landing by hand)
    -- and not above a saved runway or its last 1.5 km.
    if phase == "AIR" and M.vert == "MAN" and FR.mp("gnd") and not (FR.ml and (FR.ml.ldg or FR.ml.tx and S.clk - FR.ml.tx < 8)) and S.vs < -0.2 and not FR.lh and S.ra < 70 and (S.ra - 28) / -S.vs < 4
       and now() - (FR.keyT or -99) > 8 and (M.athr ~= "OFF" or (M.thrMan or 0) > 0.07) then
      local over
      for _, r in pairs(AIRPORTS) do
        local rx, rz = rwyDir(r); local al, la = (S.x - r.x) * rx + (S.z - r.z) * rz, (S.x - r.x) * (-rz) + (S.z - r.z) * rx
        if al > -1500 and al < (r.len or 1500) and abs(la) < 80 then over = true end
      end
      if not over then
        M.ap = true; M.lat = "HDG"; M.hdgSel = round(S.hdg) % 360; M.vert = "ALT"; M.altArm = nil
        M.altSel = max(round(S.y), round(groundY + CFG.gearOffset + 80)); M.athr = "SPD"; M.spdSel = clamp(round(S.V), CFG.V2 + 5, CFG.Vcrz)
        msg("GROUND! AUTOPILOT TOOK OVER")
      end
    end
    -- control-sign safety net: correcting command saturated but attitude still diverging
    local function flip(axis)
      if not FR.set.fix then return FR.sgSay(axis) end
      CFG.sign[axis] = -(CFG.sign[axis] or 1); saveT("/fms_cfg.txt", { sign = CFG.sign })
      I.q.i, I.p.i = 0, 0; msg(axis:upper() .. " SIGN FLIPPED")
      if axis == "pitch" then FR.rev = nil; FR.sgT = S.clk end      -- (what was seen before belongs to the old sign: it swapped the right one back a second later)
    end
    local uR, uP = surfCmd.roll * (CFG.sign.roll or 1), surfCmd.pitch * (CFG.sign.pitch or 1)
    local sr = S.roll >= 0 and 1 or -1
    -- an axis that has answered the right way since liftoff (clearly more often than the wrong way) is not reversed,
    -- whatever a gust, a stall or too much lift does to the attitude
    if M.liftT ~= M.prfT and M.liftT then M.prfT = M.liftT; M.prf = nil end
    local pr = M.prf or { r = 0, rx = 0, p = 0, px = 0 }; M.prf = pr
    if abs(uR) > 0.3 and abs(S.p) > 1.5 then if uR * S.p > 0 then pr.r = pr.r + dt else pr.rx = pr.rx + dt end end
    if abs(uP) > 0.3 and abs(S.q) > 1 then if uP * S.q > 0 then pr.p = pr.p + dt else pr.px = pr.px + dt end end
    local okR, okP = pr.r > 0.4 and pr.r > 2 * pr.rx, pr.p > 0.4 and pr.p > 2 * pr.px
    -- setup has watched every surface move; but an elevator may have been rebuilt the other way round since (same blocks, same weight:
    -- the self-test cannot see it), so for 15 s after a takeoff the elevator is still judged by its answers
    -- (reversed ones showed within 12 s)
    local fresh = M.rotT and S.clk - M.rotT < 15
    if CFG.profile and CFG.profileSure ~= false and LEARN.flown then okR = true; okP = okP or not fresh end
    -- swinging the wrong way is no proof of a reversed control: after a hard pull the nose still swings up while the
    -- elevator already pushes down (simulated mountain climb: the elevator was swapped in mid-air). The proof is the
    -- acceleration: what is left of it after the known tail and damping effects must point against the surface.
    local revR, revP = FR.reversed(uR, uP, dt)
    if not revR then okR = true end; if not revP then okP = true end
    -- (ailerons that have turned the plane the right way for ten seconds are not wired the wrong way: a big aircraft with weak ones slid on into its
    -- bank at 132 m/s against full aileron, and they were swapped eight times on the way down)
    if CFG.profile and (FR.rightR or 0) > 10 then okR = true end
    if abs(S.roll) > 28 and uR * sr < -0.5 and S.p * sr > 1.5 then M.divR = (M.divR or 0) + dt else M.divR = 0 end
    -- an engine out, or a big slip, rolls and pitches the plane whatever the surfaces do: that says nothing about their wiring
    if FR.deadN > 0 or abs(S.beta) > 8 then FR.slipT = S.clk end
    if FR.slipT and S.clk - FR.slipT < 20 then M.divR = 0; okP = true end
    if M.divR > 0.7 and FUEL.hydOk and not okR then flip("roll"); M.divR = 0; M.prf = nil end
    local sp = S.pitch >= 0 and 1 or -1
    if (S.pitch > CFG.maxPitch + 6 or S.pitch < CFG.minPitch - 6 and not FR.syOn) and uP * sp < -0.5 and S.q * sp > 1 then M.divP = (M.divP or 0) + dt else M.divP = 0 end
    -- just taken off, or an aircraft that never flew: do not wait for that much pitch when the acceleration says it plainly (it is 20 degrees up by then).
    -- Not above the top height: in air that thin the sums do not hold, and a weak elevator was swapped by mistake
    if (fresh or not M.sgOk and not LEARN.flown) and S.y < CFG.ceiling and revP and not okP and abs(uP) > 0.5 and uP * S.q < 0 and abs(S.q) > 1 then M.divP1 = (M.divP1 or 0) + dt else M.divP1 = 0 end
    -- a nose that swings back into the wind does that by itself, against a small elevator too: only one that swings away from it counts (after a
    -- takeoff far too fast the push down made 3 degrees below the wind, the nose came back up, and a good elevator was swapped, then swapped back)
    if CFG.profile and S.alpha * S.q < 1.5 * abs(S.q) or FR.sgT and S.clk - FR.sgT < 1.5 then M.divP1 = 0 end
    FR.divSeen = max(FR.divSeen or 0, M.divP1)      -- (the first aircraft has no profile: there it is only noted)
    -- first flight, the strengths are only guessed, the sums can miss it: the elevator has never yet moved the nose its way, and for
    -- 1.5 s of nearly full travel the nose swings fast the other way (7 degrees a second; with the right wiring and a tenth of the strength it was 5.5 at most)
    local never = CFG.profile and not M.sgOk and not LEARN.flown and pr.p < 0.1 and pr.px > 1.5 and abs(uP) > 0.9 and uP * S.q < 0 and abs(S.q) > 7
      and abs(S.pitch) > 8 and not (FR.slipT and S.clk - FR.slipT < 20)
    if (M.divP > 0.7 or (M.divP1 > 0.6 and CFG.profile)) and FUEL.hydOk and not okP or never and FUEL.hydOk then flip("pitch"); M.divP, M.divP1 = 0, 0; M.prf = nil end
  end
  FR.wreck = (abs(S.roll) > 75 and S.ra < 12) and (FR.wreck or 0) + dt or 0
  if FR.wreck > 1.5 and phase ~= "PARKED" then      -- on its side or its back at the ground: no engine may push it on
    M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; M.ap = false; M.athr = "OFF"; M.thrMan = 0; setThrust(0); msg("CRASHED: ENGINES OFF"); return
  end
  -- (a plane that settles back on the ground softly after a takeoff rolled on for ever: only the first 12 seconds after the lift-off do not count)
  -- (by hand, away from a runway and without a wheel sensor: flying level at the height where the ground was before is no touchdown)
  local air = phase == "AIR" and not S.wowOk and FR.mlOn() and FR.ml and not FR.ml.ldg and (S.V > 1.35 * FR.vSlow() or abs(S.vs) > 0.4 or abs(S.pitch - (CFG.parkPitch or 0)) > 2.5)
  if (phase == "AIR" or phase == "APPROACH") and S.onGround and not air and not (M.liftT and now() - M.liftT < 12) and not (FR.mlUp and S.clk - FR.mlUp < 4) and not (M.gaGndT and now() - M.gaGndT < 12) then
    M.gndT = (M.gndT or 0) + dt
    if M.gndT > 0.2 and FR.mlOn() then FR.mlDown(); return end
    if M.gndT > 1.5 then M.phase = "ROLLOUT"; M.tdT = now(); msg("GROUND CONTACT - ROLLOUT"); return end
  else M.gndT = 0 end
  FR.holdTick()
  -- an engine out and the plane flies on: the way there gets the longer final
  if FR.capOn and not FR.em and FR.yf.n > 2 and phase == "AIR" and M.lat == "LNAV" and FR.wideD ~= PLAN.dest and not M.hold then
    local A, B = ROUTE[legIdx - 1], ROUTE[legIdx]
    if B and B.kind == "wp" and B.pi then buildRoute(A.x, A.z, B.pi); FR.wideD = PLAN.dest end
  elseif not FR.capOn then FR.wideD = nil end
  if FR.em and (phase == "AIR" or phase == "APPROACH" or phase == "FLARE") and not (M.vert == "MAN" and now() - (FR.keyT or -99) < 3) then FR.emTick(phase); return end
  if (phase == "AIR" or phase == "APPROACH") and not FR.mlOn() then      -- the autopilot flies: a key held for half a second takes it over, a short tap does nothing
    if ix ~= 0 or iy ~= 0 then FR.mlH = (FR.mlH or 0) + dt; if FR.mlH > 0.5 then FR.mlH = nil; FR.mlTake(); phase = M.phase end elseif FR.mlH then FR.mlH = nil; msg("HOLD THE KEY TO FLY BY HAND") end
  end
  if phase == "AIR" or phase == "APPROACH" then
    local bankLim = (phase == "APPROACH") and CFG.maxBankApp or CFG.maxBank
    if FR.clb and not CFG.profile then bankLim = max(bankLim, clamp(22 + (S.ra - 60) / 6, 22, 35)) end      -- the climb over the airport: a tight circle (with 28 degrees it drifted 5 km away in thin air), gentler near the ground
    if FR.back and phase == "AIR" then bankLim = max(bankLim, 35) end      -- away from a mountain
    if phase == "AIR" and (M.gaT and (FR.upF or CFG.profile) and S.ra < 40 or M.liftT and S.ra < 25) then bankLim = min(bankLim, clamp(max((S.ra - 10) * 0.5, CFG.profile and not M.gaT and M.liftT and now() - M.liftT > 40 and deg(asin(clamp(0.6 * S.ra / max(CFG.halfSpan or 30, 3), 0, 0.25))) or 0), 3, 15)) end      -- a landing broken off low down, or another way chosen just after the lift-off (it banked 19 degrees at 8 m): up first
    if FR.capOn then bankLim = min(bankLim, max(FR.bankOut() - abs(FR.bkO or 0), 8)) end      -- what is left for turning, to both sides alike
    -- engines back during the climb-out: the takeoff goes on (without this it kept straight on and climbing for ever)
    -- (only from 40 m: below that the ground floor, which a takeoff switches off, is still needed to stop the sinking)
    if FR.emLift and (phase ~= "AIR" or S.ra > 41) then if phase == "AIR" then M.liftT = M.liftT or now() end; FR.emLift = nil end
    -- auto sequencing after takeoff
    local H = M.liftT and M.depHill
    if H and (S.y >= H.h or sqrt((S.x - H.x0) ^ 2 + (S.z - H.z0) ^ 2) > H.d + 200) then M.depHill = nil; H = nil; M.fpaSel = CFG.climbFpa end
    if FR.toJ then if M.auto and M.lat == "RWY" and phase == "AIR" then if not H then FR.toGo() end else FR.toJ = nil end end
    if M.liftT and M.auto then
      if H then -- straight ahead and climbing until over the hill
      elseif S.ra > 25 and M.lat == "RWY" and not FR.toJ then FR.toGo() end
      if not H and S.ra > 40 and M.vert == "FPA" then M.vert = "VNAV"; M.athr = "SPD"; I.v.i = 0.45 * CFG.thrK; msg("VNAV"); M.liftT = nil end
    elseif M.liftT and not M.auto and S.ra > 40 and not H then      -- (without a trip too: first over the hill ahead, then level off)
      M.lat = "HDG"; M.hdgSel = round(S.hdg); M.altSel = max(M.altSel, min(S.y + 40, (AIR.ceil or CFG.ceiling or 230) - 5), M.vert ~= "ALT" and FR.terrFloor() or -1e9); M.vert = "ALT"; M.athr = "SPD"; I.v.i = 0.45 * CFG.thrK; M.liftT = nil
    end
    FR.clbTick()
    -- the takeoff is over at 40 m whoever chose the climb: a height or a waypoint picked right after liftoff left this flag set, and
    -- with it the lowest speed, the ground floor and more stayed switched off for the whole flight
    if M.liftT and S.ra > 40 and not M.depHill then
      M.liftT = nil; if M.athr == "TOGA" then M.athr = "SPD"; I.v.i = 0.45 * CFG.thrK end
    end

    -- flap schedule
    if FR.flapEz and (phase ~= "AIR" or M.gaT) then M.flapOvr, FR.flapEz = nil, nil; msg("FLAP AUTO") end
    if M.flapOvr then setFlap(CFG.surfaces.flap and 0 or M.flapOvr)
    elseif phase == "APPROACH" then setFlap(CFG.flapApp)
    elseif S.ra > 40 and S.V > (CFG.V2 + 3) * FR.vk() then setFlap(0)
    elseif S.ra < 25 and M.liftT then setFlap(CFG.flapTO) end

    local fpaT
    if FR.mlOn() then fpaT = FR.mlTick(ix, iy, dt); yawLaw((kYR and 0.5 or 0) - (kYL and 0.5 or 0)); fpaLaw(fpaT)      -- by hand: normal law
    else
    -- lateral
    if M.lat == "MAN" then
      if abs(M.bankT) < 4 then M.bankT = M.bankT * 0.9 end; M.bankT = clamp(M.bankT, -30, 30)
      T.bank = M.bankT
    elseif M.lat == "RWY" then
      local hd = rwyDep and rwyDep.crs or S.hdg
      T.bank = clamp(wrap180(hd - S.trk) * G.Ktrk, -10, 10)
    elseif M.lat == "HDG" then
      T.bank = clamp(FR.ktrk(bankLim) * wrap180(M.hdgSel - S.hdg), -bankLim, bankLim)
    elseif M.lat == "LNAV" or M.lat == "LOC" then
      local b = lnav(bankLim)
      if not b and not PLAN.dest and M.phase == "AIR" and M.ap then FR.cmd("hold here force"); if ROUTE[legIdx] and ROUTE[legIdx].kind == "hold" then msg("NO PLACE LEFT: HOLDING. WHERE TO?"); b = lnav(bankLim) end end
      if b then T.bank = b else M.lat = "HDG"; M.hdgSel = round(S.hdg); msg("END OF ROUTE") end
      if M.lat == "LOC" then local l = max(CFG.maxBankApp, (FR.bendB or 0) + 5); T.bank = clamp(T.bank, -l, l) end      -- (in a bend: room left to correct)
    end
    if FR.capOn and M.lat ~= "MAN" then T.bank = T.bank + (FR.bkO or 0) end
    rollLaw(T.bank)
    yawLaw((kYR and 0.5 or 0) - (kYL and 0.5 or 0))

    -- vertical
    if M.vert ~= "ALT" then M.rate, M.rateA = nil, nil end      -- the rate belongs to one height set by hand
    if M.vert == "MAN" then
      M.fpaT = clamp(M.fpaT, -8, 10)
      fpaT = M.fpaT
    elseif M.vert == "FPA" then fpaT = M.fpaSel
      if M.liftT then
        -- initial climb: start the level-off early enough (capture law takes over smoothly)
        local hT = M.altSel
        if M.auto then hT = vnavTarget(); NAV.hTgt = hT end
        -- (a hill ahead: no levelling off below its top, that took the climb down to 2 degrees 30 m under it; and as steep as it still takes)
        local H = M.depHill
        if H then
          hT = max(hT, H.h + 40)
          M.fpaSel = clamp(deg(atan2(H.h - S.y, max(H.d - 300 - sqrt((S.x - H.x0) ^ 2 + (S.z - H.z0) ^ 2), 100))) + 1, max(M.fpaSel, CFG.climbFpa), max(CFG.hillFpa or 12, CFG.climbFpa)); fpaT = M.fpaSel
        end
        fpaT = min(fpaT, max(H and deg(asin(clamp(FR.hmVs(hT - S.y) / max(S.V, 15), 0, 0.5))) or fpaToAlt(hT, 0), 2))
        -- level-off started: hand TOGA over to speed control at climb speed
        if M.athr == "TOGA" and not H and S.V > max(CFG.Vclb, FR.vMin()) - 2 and S.ra > 15 then M.athr = "SPD"; M.spdSel = round(max(CFG.Vclb, FR.vMin() + 3)); I.v.i = thrCmd - 0.1 * CFG.thrK end
      end
    elseif M.vert == "VS" then local vm = FR.ov("vs") and 0.5 or 0.4; fpaT = deg(asin(clamp(M.vsSel / max(S.V, 15), -vm, vm)))
      -- a height was selected with it: level off there (lead = 2 s of the present climb or sink)
      local sv = FR.ov("vs") and abs(M.vsSel) > select(2, FR.vsTop(M.vsSel >= 0)) + 0.1; local ld = S.vs * (sv and 3 + abs(S.vs) / 1.4 or 2)      -- (OVERRIDE, steeper than is safe: much earlier, and along the same round-out as with a selected altitude)
      if M.altArm and ((M.vsSel >= 0 and S.y + ld >= M.altArm) or (M.vsSel < 0 and S.y + ld <= M.altArm)) then
        M.vert = "ALT"; M.altSel = M.altArm; M.altArm = nil; M.rate, M.rateA = sv and abs(M.vsSel) or nil, nil; msg("HEIGHT CAPTURED") end
    elseif M.vert == "ALT" then fpaT = fpaToAlt(M.altSel, 0)
      local rt = M.rateA and max(S.V, 15) * sin(rad(M.rateA)) or M.rate
      if rt then      -- the player asked for this rate: keep it until the last metres, then level off with 0.3 m/s2 (within the usual steepest climb and descent)
        local d = M.altSel - S.y; local g = FR.ov("vs") and deg(asin(clamp(rt / max(S.V, 15), 0, 0.5))) or 0; local st = g > FR.vsTop(d >= 0) + 0.1      -- (OVERRIDE: steeper than is safe. It levels off with 0.7 m/s2 and begins early: the nose needs its time)
        local v = min(rt, st and max(min(G.Kh * abs(d), 2), sqrt(1.4 * max(abs(d) - 5 - 2.5 * abs(S.vs), 0))) or max(G.Kh * abs(d), sqrt(0.6 * max(abs(d) - 5, 0))))
        fpaT = clamp(deg(asin(clamp(v / max(S.V, 15), 0, 0.5))) * ((d < 0) and -1 or 1), -max(CFG.descFpa + 3, st and g or 0), max(CFG.climbFpa, st and g or 0))
      end
    elseif M.vert == "VNAV" or M.vert == "GS" then
      local h, slope = vnavTarget()
      NAV.hTgt = h
      local gsA = (PLAN.dest and AIRPORTS[PLAN.dest]) and APP(AIRPORTS[PLAN.dest]).gs or 2.5
      fpaT = fpaToAlt(h, slope, (M.vert == "GS") and -gsA - 1.5 or -CFG.descFpa - 3)
      if M.vert == "GS" then NAV.gsDev = S.y - h end
      -- the steep part: the angle wanted a moment ahead (the plane needs that long to follow), and the height error on top
      FR.syOn = nil; FR.syA = nil; FR.syLv = nil
      if M.vert == "GS" then local A = APP(AIRPORTS[PLAN.dest]); local L, Y, W = A.stp, FR.syT, FR.syW
        if W and W.L ~= L then FR.syW = nil; W = nil end
        if L and NAV.dtg < L.X + S.V * Y.sl and (NAV.dtg > L.xi * 0.45 or S.fpa < -5 and S.ra > 12) then
          -- Flown as a pilot does it: the hop and the push-over by the clock, the pull-up from the right HEIGHT. A few metres early or late along the
          -- way mean nothing (at 40 degrees 20 m of it look like 17 m of height); the long flat part takes them up.
          local hh = S.y - A.elevC
          if not W then
            if NAV.dtg < L.X + S.V * Y.go and NAV.dtg > L.X - 400 then W = { L = L, st = "B", s = 0 }; FR.syW = W
            else      -- slowing down first, gently: braking in 6 seconds made the nose swing, and the push-over began sinking and 12 m too low (measured in a real flight)
              FR.syOn, FR.syT0, FR.syR, FR.syG, FR.syLv = L[#L].v + clamp((NAV.dtg - L.X) / max(S.V, 20) - Y.sv, 0, 20) * Y.sr, -1, 0, 0, true; fpaT = clamp(fpaToAlt(h, 0), -3, 3) end
          end
          if W then
            local dx = 0
            if W.st == "B" then W.s = W.s + dt; if W.s >= L.sB + 0.3 then W.st = "D" end
              -- the nose does not do what the plan counts on (a weak elevator, more weight): still high here, so it is called off now, not in the pull-up.
              -- The next try counts on a slower nose and comes out flatter
              local e = 99; for q = 0, 6 do local _, gN = FR.syS(L, W.s - Y.lt * q / 6); e = min(e, abs(-S.fpa - gN)) end      -- (a second late is fine: the straight part and the pull-up go by height)
              W.er = (e > Y.er) and (W.er or 0) + dt or 0
              if W.er > 0.8 and not W.ga then FR.sy.ne = max(FR.sy.ne * 0.75, 0.02); FR.syMax = max(L.g - 4, 12); FR.sySlow = true end end
            FR.syH1 = 0
            if W.st == "D" then local sx, x = FR.syH(L, hh); W.s = min(max(sx, W.s), W.s + 3 * dt); dx = NAV.dtg - x      -- (dx > 0: early, short of the path)
              if hh < L.hP then W.st = "U" end end
            if W.st == "U" then local sx, hp = FR.syU(L, -S.fpa); W.s = max(L[L.nP].s, sx); FR.syH1 = clamp((hp - hh) * 0.15, -3, 4)      -- lower than planned at this angle: pull harder
              if -S.fpa < A.gs + 1.5 then W.st = "E" end end
            NAV.gsDev = (W.st == "D") and -dx * 0.1 or (W.st == "B" or W.st == "U") and 0 or NAV.gsDev; W.dx = dx
            if W.st == "P" then W.s = W.s + dt; if S.fpa > -7 then W.st = "G" end end
            if W.st ~= "E" then
              local s0 = W.s; local _, g, v = FR.syS(L, s0); local _, g1 = FR.syS(L, s0 + Y.t1 - Y.w); local _, g2 = FR.syS(L, s0 + Y.t1 + Y.w); local _, gp = FR.syS(L, s0 + Y.tp); local _, _, _, u = FR.syS(L, s0 + Y.tt)
              FR.syOn, FR.syT0, FR.syR, FR.syG = v, u, (g1 - g2) / (2 * Y.w), gp - g
              local _, _, _, _, _, a = FR.syS(L, s0 + Y.ta); FR.syA = a
              fpaT = -g + ((W.st == "D" and hh > L.hP + S.V) and clamp(dx * Y.kx, -4, 4) or 0)
            else local _, _, v = FR.syAt(L, NAV.dtg); FR.syOn, FR.syT0, FR.syR, FR.syG, FR.syLv = v, -1, 0, 0, true; fpaT = fpaToAlt(h, slope, -A.gs - 3); if NAV.dtg < L.xi * 0.45 then FR.syOn = nil end end
          end
        end end
    end
    -- smooth mode/target changes: path angle command moves at most 1 deg/s (manual has its own rate)
    M.fpaS = M.fpaS or S.fpa
    if M.vert ~= "GS" then FR.syOn = nil; FR.syW = nil; FR.syA = nil end
    if FR.divX and S.fpa > -4 and S.q > -1 then FR.divX = nil end      -- an engine stopped in the dive: every second costs 30 m, so pull at once
    if FR.divX then M.fpaS = max(fpaT, 0)
    elseif FR.syOn or M.fpaS < -11 and fpaT > M.fpaS and M.vert ~= "MAN" then M.fpaS = fpaT
    elseif M.vert ~= "MAN" then
      local rate = M.depHill and 3.0 or 1.0       -- a hill ahead after takeoff: no time for a gentle pull-up
      M.fpaS = M.fpaS + clamp(fpaT - M.fpaS, -rate * dt, rate * dt)
    else
      -- manual: shape the pilot command (lag 1 s, max 1.5 deg/s) so steps don't overshoot
      M.fpaS = M.fpaS + clamp((fpaT - M.fpaS) * min(dt / 1.0, 1), -1.5 * dt, 1.5 * dt)
    end
    fpaT = M.fpaS
    local fpaShaped = fpaT
    -- envelope protection (all modes): altitude ceiling (thin air) and angle of attack
    do
      -- far below the top height the climb is free; only the last 40 m are approached gently (a high airport
      -- leaves little room under the top height, and a hill there still has to be out-climbed)
      local dzc = (FR.ov("alt") and M.vert == "ALT" and M.altSel > CFG.ceiling - 10 and M.altSel + 10 or CFG.ceiling) - S.y      -- (OVERRIDE: as high as the wings carry it)
      local vsMax = G.Kh * min(dzc, 40) + max(dzc - 40, 0) * 0.12; if M.liftT and M.depHill or FR.stpT then vsMax = max(vsMax, FR.hmVs(dzc - 10)) end
      local fMax = deg(asin(clamp(vsMax / max(S.V, 15), -0.3, 0.5)))
      if fpaT > fMax then fpaT = fMax; if M.vert == "MAN" then M.fpaT = min(M.fpaT, fMax) end; if not M.ceilMsg and not (FR.prop and S.clk - (FR.ceilT or -999) < 300) then msg("ALT CEILING " .. CFG.ceiling); FR.ceilT = S.clk end; M.ceilMsg = true else M.ceilMsg = false end
      if not S.onGround then
        local aLvl = S.alphaFor(0)
        if aLvl > CFG.alphaProt then
          fpaT = min(fpaT, S.fpa - (aLvl - CFG.alphaProt) * 0.5)
          if M.vert == "MAN" then M.fpaT = min(M.fpaT, fpaT) end
          if not M.aProt and not FR.syOn then msg("ALPHA PROT") end; M.aProt = true      -- (a steep approach is flown that slowly on purpose)
        else M.aProt = false end
      end
    end
    -- speed protection: give up climb when thrust-limited and slow
    do
      local Vt = M.spdSel or CFG.Vclb
      if FR.prop and fpaT > 0 then fpaT = min(fpaT, max(FR.propUp(max(min(S.V, max(Vt, FR.vMin())), 5), max(S.press, 0.3)) * (S.V < Vt - 1 and 0.6 or 1), 0)) end      -- (no steeper than the propellers can pull it at this speed. Faster than wanted: as at the wanted speed, it climbs on what it has too much; a gust to 23 m/s made it dive back to the ground)
      if S.V < Vt - 4 and fpaT > 0 then fpaT = max(min(fpaT, 1), fpaT - 0.6 * (Vt - 4 - S.V)) end
      if S.V < (CFG.V2 - 3) * FR.vk() and phase == "AIR" then fpaT = min(fpaT, -1) end
    end
    if FR.capOn and FR.yf.n <= 0.35 then fpaT = min(fpaT, 0) end      -- engine just lost: no climb before it is known what the rest can carry
    if M.gaT then
      -- (an engine just lost in a go-around: no climb either. It pulled on with 5 degrees and had lost 10 m/s when the landing ahead began)
      -- (after two minutes it is as high as it gets: a weak aircraft stayed at 43 m, the go-around never ended, and it flew past the runway for ever)
      if S.ra >= 60 or S.clk - (FR.gaAt or S.clk) > 120 then M.gaT = nil elseif not (FR.capOn and FR.yf.n <= 0.35) then fpaT = max(fpaT, FR.prop and clamp(FR.propUp(max(S.V, 5), max(S.press, 0.3)), 0, 5) or 5) end
    end
    -- ground proximity floor (outside approach)
    if phase == "AIR" and M.vert ~= "MAN" and S.ra < 40 and not M.liftT then fpaT = max(fpaT, min((40 - S.ra) * 0.15, 6)) end
    if phase == "AIR" and S.ra < 15 then fpaT = max(fpaT, 1.5) end
    -- ground rising under the aircraft (radar): climb with the slope and keep 50 m
    if phase == "AIR" and M.vert ~= "MAN" and FR.gd and S.t - FR.gd.t < 2.5 and not M.liftT then
      local v = FR.gd.v or 0; local up = deg(atan2(v, max(S.V, 20)))
      if up > 1 and S.ra < 60 + 5 * v then
        fpaT = max(fpaT, min(up + max(50 - S.ra, 0) * 0.15, 25))
        if up > 4 and S.fpa < up - 1 and S.ra < 20 + 3.5 * (v - S.vs) then FR.mtn = S.clk; FR.mtnUp = up + 3 end      -- steep: pull now, not gently
      end
    end
    fpaT = FR.ahead(fpaT)
    -- terrain: less than 10 s to impact outside the approach -> pull up
    if phase == "AIR" and S.vs < -2 and S.ra < 150 and S.ra / -S.vs < 6 then
      fpaT = max(fpaT, 4); if not M.pullUp then msg("PULL UP") end; M.pullUp = true
    else M.pullUp = false end
    -- a floor protection overriding the pilot also moves the held manual command (no dive again when it releases)
    if M.vert == "MAN" and fpaT > fpaShaped + 0.05 then M.fpaT = max(M.fpaT, min(fpaT, 1)) end
    T.fpa = fpaT
    fpaLaw(fpaT)
    end

    -- speed
    if FR.ml and FR.ml.ret and FR.mlOn() then setThrust(max(thrCmd - 0.4 * dt, 0))      -- (landing by hand: the thrust goes just above the runway)
    elseif M.athr == "SPD" then
      local Vt = M.spdSel
      if M.vert == "VNAV" or M.vert == "GS" then
        if phase == "APPROACH" then Vt = FR.syOn or FR.cvSlow() and FR.vMin() or CFG.Vapp * FR.vk() + FR.gustV()
        else
          local w = ROUTE[legIdx]
          local dh = (NAV.hTgt or S.y) - S.y
          if dh > 30 then M.vph = "CLB" elseif dh < -30 then M.vph = "DES"
          elseif dh < 8 and (T.fpa or 0) < -1 then M.vph = "DES"      -- on the way down the wanted height goes down with the plane: it is never 30 m off
          elseif abs(dh) < 8 and (M.vph ~= "DES" or (T.fpa or 0) > -0.4) then M.vph = "CRZ" end
          if M.spdSelMode then Vt = M.spdSel
          elseif w and w.spd then Vt = (M.vph == "CLB") and min(w.spd, max(CFG.Vclb, FR.vMin() + 3)) or w.spd      -- (faster it would hardly climb)
          elseif M.vph == "CLB" then Vt = FR.spdOf("vClb") or CFG.Vclb
          elseif M.vph == "DES" then Vt = min(FR.spdOf("vDes") or FR.spdOf("vCrz") or 1e3, max(CFG.Vdes, FR.crzSpeed(bankLim)))
          else Vt = min(FR.spdOf("vCrz") or 1e3, FR.crzSpeed(bankLim)) end
          local ar = PLAN.dest and AIRPORTS[PLAN.dest]      -- the speed limit of that airport, from 15 km out
          if ar and ar.app and ar.app.vT and not M.spdSelMode then
            local vL = max(ar.app.vT, (CFG.Vapp + 8) * FR.vk())
            if NAV.dtg < 15000 + max(0, S.V * S.V - vL * vL) / 2 then Vt = min(Vt, vL) end end      -- (slowed down in time, 1 m/s per second)
          -- (also on the way round after NO ROOM: at approach speed the turns are half as wide)
          if PLAN.dest and AIRPORTS[PLAN.dest] and (FR.short == AIRPORTS[PLAN.dest] or FR.near == AIRPORTS[PLAN.dest] and w and w.kind ~= "wp" and w.kind ~= "avd" or ((FR.ifN or 0) > 0 and FR.ifD == PLAN.dest and NAV.dtg < 45000) or NAV.dtg < max(4000, (APP(AIRPORTS[PLAN.dest]).ifDist or 0) + 1500)) then Vt = min(Vt, (CFG.Vapp + 8) * FR.vk()) end
          -- a final shortened by the pilot: slowed down before the turn onto it (0.7 m/s per second), else that turn is too wide
          if PLAN.dest and AIRPORTS[PLAN.dest] and not M.spdSelMode then local q = FR.ifC; if q and q.id == PLAN.dest and q.T > 0 then
            local v = (CFG.Vapp + 8) * FR.vk(); if NAV.dtg < q.D + q.T + 1500 * FR.dk + max(0, S.V * S.V - v * v) / 1.4 then Vt = min(Vt, v) end end end
          if FR.cvSlow() then Vt = min(Vt, FR.vMin()) end
          if FR.capOn then Vt = min(Vt, FR.vOut()) end
          if FR.lfT or FR.lfSl and S.clk - FR.lfSl < 8 then Vt = min(Vt, FR.lfVt()) end      -- the landing flaps are tried near the speed they are for
        end
        M.spdSel = round(Vt)
      end
      -- (other aircraft: never slower than they fly, a hill ahead or not, and low above the ground as well. Climbing away from 25 m at 58 m/s with
      -- wings that need 75, a big one sank back to the ground)
      if ((phase == "AIR" and S.ra > (CFG.profile and 5 or 40)) or (phase == "APPROACH" and (S.ra > 70 or CFG.profile))) and (not M.liftT or CFG.profile) and not FR.syOn then local own = M.spdSelMode and M.spdSel or FR.ov("dV") and phase == "APPROACH" and (FR.vapNow or 0) < (FR.vapLim()) and Vt or phase == "AIR" and M.vert == "VNAV" and FR.spdOf(M.vph == "CLB" and "vClb" or M.vph == "DES" and FR.set.vDes and "vDes" or "vCrz") or nil
        if FR.set.Vmo and phase == "AIR" and not own and CFG.Vmo < Vt then own = CFG.Vmo; Vt = own end      -- (a top speed below the usual cruise speed counts)
        FR.rkLow = FR.ov(phase == "APPROACH" and "dV" or "spd") and own and own < FR.spdLo() or false      -- (OVERRIDE: he wants it slower than it safely flies)
        local lo = max(FR.vMin(), FR.vTurn(S.roll)); if FR.rkLow then lo = own elseif own and own < lo and not FR.first then FR.slX = clamp((FR.slX or 0) + (S.alphaFor(0) - FR.aSlow() - 0.7) * 0.6 * dt, 0, max(lo - own, 0)); lo = min(max(own, FR.vSlow(S.roll)) + FR.slX, lo) else FR.slX = nil end      -- (less thrust, on the way down: faster before the nose gets too high)
        Vt = max(Vt, lo); if M.vert == "VNAV" then M.spdSel = round(Vt) end end
      if CFG.profile then FR.elTick(dt); if not FR.rkLow then Vt = FR.elV(Vt) end end
      if FR.vLO and phase == "AIR" then      -- first flight: at this speed it lifted off, so it flies. No slower before the wings were measured for five seconds
        -- (let go little by little: all at once the thrust went to nothing and a small plane fell through its slowest speed)
        if (FR.nAir or 0) > 120 then FR.vLO = FR.vLO * (1 - 0.03 * dt) end
        -- (a propeller has nothing left to climb with near its top speed: at 22 of 23 m/s the smallest plane sank back to the ground)
        if FR.prop then FR.vLO = min(FR.vLO, 0.8 * (FR.propV() or 99)) end
        if FR.vLO > Vt then Vt = FR.vLO elseif (FR.nAir or 0) > 120 then FR.vLO = nil end
      end
      if FR.prop then Vt = min(Vt, max(0.96 * (FR.propV() or 0), FR.vMin())) end      -- faster it cannot fly
      if FR.mlOn() and FR.ml and FR.ml.why == "GROUND" then Vt = max(Vt, 1.3 * FR.vSlow(S.roll)) end      -- (pulled away from the ground: that costs speed)
      if FR.mlOn() and FR.mp("fast") then Vt = min(Vt, max((CFG.Vmo or 130) - 3, FR.vMin())) end
      -- the target moves like a real autothrottle's: up 2 m/s per second, down 4. A jump would wind the thrust up,
      -- overshoot the speed and lift the plane off its height.
      if FR.handThr then if S.V > Vt + 5 then M.vtS = S.V end; FR.handThr = nil; FR.fastSaid = nil; if tostring(M.msg):find("THRUST") then msg("SPEED AUTO") end end      -- given back from the lever: slow down gradually
      if FR.syOn then M.vtS = nil elseif Vt > CFG.Vcrz + 3 or (M.vtS and M.vtS > CFG.Vcrz + 3) then
        M.vtS = clamp(Vt, (M.vtS or S.V) - 4 * dt, max((M.vtS or S.V), CFG.Vcrz) + 2 * dt)
        Vt = M.vtS
      else M.vtS = nil end
      speedLaw(Vt, fpaT)
    elseif M.athr == "TOGA" and CFG.profile and S.V < max(M.spdSel, FR.vMin()) + 1 then     -- a draggy aircraft: one unit of thrust does not hold its speed
      speedLaw(max(M.spdSel, FR.vMin()) + 2, T.fpa); if thrCmd < CFG.thrTOGA then setThrust(CFG.thrTOGA) end
    elseif M.athr == "TOGA" then setThrust(CFG.thrTOGA); if CFG.profile then I.v.i = max(I.v.i, 0.6 * CFG.thrTOGA) end
    elseif M.athr == "IDLE" then setThrust(0)
    else
      -- thrust by hand: fades out above the top speed, so a forgotten lever cannot run the plane away
      local lim = max(CFG.Vmo, FR.vMin()); FR.handThr = phase == "AIR" or nil
      if phase == "AIR" and S.V > lim + 2 and not FR.fastSaid then FR.fastSaid = true; msg("TOO FAST - THRUST HELD BACK") elseif S.V < lim - 5 then FR.fastSaid = nil end
      setThrust((FR.mlOn() and FR.ml and FR.ml.fl and 1 or M.thrMan) * ((phase == "AIR" and (FR.mp("fast") or not FR.mlOn())) and clamp((lim + (FR.mlOn() and 1 or 8) - S.V) / 8, 0, 1) or 1))
    end
    -- a go-around with the wheels on the ground, or nearly: the thrust of a takeoff until it has the speed to leave it (at the speed set for the
    -- climb it rolled on at 75 m/s over the end of a high runway)
    if M.athr == "SPD" and M.gaGndT and now() - M.gaGndT < 25 and S.ra < 15 and phase == "AIR" then
      local L = FR.toLevels(); setThrust(max(thrCmd, min(1, FR.easeX(L[#L]) * CFG.thrK)))
    end

    -- approach capture (auto or armed)
    local rw = PLAN.dest and AIRPORTS[PLAN.dest]
    local B = ROUTE[legIdx]
    if rw and phase == "AIR" and B and B.kind == "rwy" and M.lat == "LNAV" and not (M.auto or M.apprArmed) and not M.gaT then
      if FR.passSaid ~= B then FR.passSaid = B; msg("NOT LANDING: HEIGHT SET BY HAND") end
    end
    if rw and (M.auto or M.apprArmed) and phase == "AIR" and B and not M.gaT and (B.kind == "rwy" or B.kind == "faf") then
      local distThr, offC, dTrk, bend = FR.fin(rw, FR.cvNow(rw))          -- offC: metres beside the runway centreline itself
      local Q = APP(rw); local early = Q.stp and distThr + Q.aim - Q.stp.X or 0      -- metres left before the steep part begins
      local aligned = early > 0 and abs(offC) < 60 + early * 0.08 and abs(offC) < 300 and abs(dTrk) < 4 + abs(offC) / 15 and abs(S.roll) < 12 and abs(S.y - Q.fafAlt) < 40 or abs(NAV.xtk) < 60 and abs(offC) < 60 and abs(dTrk) < 4 + abs(offC) / 15 and abs(S.roll - bend) < 10
      if Q.stp and early < 0 then      -- too late for it: go round, high above everything, never dive after it
        FR.nearNo, FR.near = rw, nil; FR.missN = (FR.missN or 0) + 1; goAround("NOT LINED UP FOR THE STEEP WAY IN")
      elseif aligned and (B.kind == "rwy" or NAV.wpDist < (Q.stp and 7000 or 4000)) then
        FR.syUse = nil; local A0 = APP(rw); if A0.stp then FR.syUse = { rw = rw, L = A0.stp, sd = A0.sdU, sh = A0.shU, aim = A0.aim } end
        M.phase = "APPROACH"; M.lat = "LOC"; M.vert = "GS"; M.athr = "SPD"
        local A = APP(rw)
        msg(A.tooShort and "APPR: RWY TOO SHORT!" or (A.short and "APPR: SHORT FIELD LDG" or "APPR: LOC GS")); if FR.tsGo(rw, A) then goAround("RWY TOO SHORT"); return end
        -- from here on heights count from the runway: a belly radar over a hill 40 m below made the check for "unstable" look 8 km too early
        if rw.elev then groundY = FR.rwElev(rw, S.x, S.z); S.ra = S.y - CFG.gearOffset - groundY end
      elseif B.kind == "rwy" and distThr < (FR.ifC and FR.ifC.id == PLAN.dest and FR.ifC.g or 1200) then
        if FR.near == rw then FR.nearNo, FR.near = rw, nil end; FR.missN = (FR.missN or 0) + 1; goAround(APP(rw).ifN and not FR.set.ifG and FR.missN - (FR.miss0 or 0) > 1 and "not established. FINAL TOO SHORT?" or "not established")
      end
    end
    -- a key on the approach: that is the pilot flying. No automatic flare any more (it came wherever the plane was 20 m high),
    -- and the direction the pilot did not touch is held
    if phase == "APPROACH" and (M.lat == "HDG" or M.lat == "LNAV") and M.lat ~= "MAN" and M.vert ~= "MAN" then      -- heading or route chosen on the final: a new approach later on
      M.phase = "AIR"; phase = "AIR"; M.apprArmed = false; setFlap(CFG.flapTO)
      if M.vert == "GS" then if M.lat == "LNAV" then M.vert = "VNAV" else M.vert = "ALT"; M.altSel = round(S.y) end end
    end
    if phase == "APPROACH" and (M.lat == "MAN" or M.vert == "MAN") then
      M.phase = "AIR"; M.auto = false; M.apprArmed = false; phase = "AIR"
      if M.vert ~= "MAN" then M.vert = "ALT"; M.altSel = round(S.y) elseif M.lat ~= "MAN" then M.lat = "LNAV" end
      setFlap(CFG.flapTO); msg("APPROACH LEFT - YOU ARE FLYING")
    end
    if phase == "APPROACH" then
      local distThr = FR.cvAt(rw, FR.cvNow(rw), S.x, S.z)
      NAV.distThr = distThr
      -- stabilised check
      -- (a propeller plane that cannot climb any higher waits for the glideslope at 45 m, below it: that is not unstable)
      if not rw.tmp and S.ra < 45 and S.ra > max(CFG.flareH, 38) and not ((FR.prop or FR.deadN > 0) and max(NAV.dtg or 0, 0) * APP(rw).tan > 48) and (abs(NAV.xtk) > 25 * max(1, FR.sv ^ 2) or abs(NAV.gsDev or 0) > 15 * max(1, FR.sv ^ 2)) then goAround("unstable"); return end
      if FR.syW and FR.syW.st == "G" then local why = FR.syW.ga; FR.syW = nil; goAround(why); return end
      if distThr < -1500 then goAround("long"); return end
      -- down the steep part only on the path: off it, break off while there is height
      local P = APP(rw).stp
      -- an engine stopped before the dive has begun: never start down there with less than full thrust for the pull-up
      if P and FR.deadN > 0 and S.ra > 60 and (S.fpa > -6 and not FR.syW and NAV.dtg > P.X - 400 or FR.syW and (FR.syW.st == "B" or FR.syW.st == "D" or FR.syW.st == "U")) then FR.syW = nil; FR.divX = S.fpa < -3 or S.q < -2; FR.divT = S.clk; goAround("AN ENGINE STOPPED"); return end
      if FR.sySlow then FR.sySlow = nil; goAround("THE NOSE FOLLOWS TOO SLOWLY"); return end
      if P and distThr + APP(rw).aim < P.X + 100 and S.ra > 60 and ((FR.syW and not FR.syW.ga and FR.syW.st ~= "E" and (S.fpa < -FR.syW.L.g - 9 or abs(FR.syW.dx or 0) > 350 or FR.syW.st == "D" and (FR.syW.dx or 0) > (APP(rw).obsD and 120 or 260)) or not (FR.syW and FR.syW.st ~= "E") and NAV.dtg < P.X - 50 and abs(NAV.gsDev or 0) > 45) or abs(NAV.xtk or 0) > 60) then FR.nearNo, FR.near = rw, nil; FR.missN = (FR.missN or 0) + 1; goAround("OFF THE STEEP PATH"); return end
      -- the flare starts where its first sink rate equals the sink on the glideslope: higher on a steep approach
      local gF = not APP(rw).stp and not APP(rw).hot and min(APP(rw).gs, deg(math.atan(-S.vs / max(S.gs, 10))) + 1) or 0; local _, hF = FR.flCurve(-S.vs, FR.flV0(APP(rw)), gF); gF = FR.flF(gF)      -- (gF: how firm)
      -- (a very slow one with lift to spare: its nose floor held it level at 3 m, no sink = no flare, and it flew over the whole runway, again and again)
      if CFG.profile and distThr < 0 and S.ra < 6 and S.vs > -0.3 and not FR.syOn or S.ra <= (hF * (CFG.profile and 1.3 or 1.1) + (distThr < 700 and not APP(rw).stp and clamp(-S.vs - 6, 0, 6) * 5 or 0)) * (1 - gF) + (hF - S.vs * FR.flL()) * gF and not (FR.syOn and S.ra > 40) then
        -- a big one that came over the hill late: far above the glideslope it dives at the runway and cannot catch the sink any more (seen: 40 m above, others 18)
        if CFG.profile and not rw.tmp and not FR.prop and not FR.em and FR.deadN == 0 and not APP(rw).stp and S.ra > 40 and S.ra - CFG.gearOffset - (distThr + APP(rw).aim) * APP(rw).tan > (APP(rw).obsBad and 30 - CFG.gearOffset or 30) then FR.hotNo = S.V > 1.2 * APP(rw).vapp and PLAN.dest or nil; goAround("TOO HIGH"); return end
        -- the round-out would begin high up because it comes down fast, and it is still far too fast: the sink grows while it pushes over to the slope, that is no flare any more
        if CFG.profile and not rw.tmp and not FR.prop and not FR.em and FR.deadN == 0 and not APP(rw).stp and S.ra > 60 and S.V > 1.38 * APP(rw).vapp and S.vs < -8 then FR.hotNo = PLAN.dest; goAround("TOO FAST"); return end
        -- this low and the runway still far ahead (an engine that failed and came back, a wrong height): climb away, do not land here
        if FR.deadN == 0 and not rw.tmp and distThr + min(APP(rw).aim, 0) > 800 * max(1, FR.sv ^ 2) * ((CFG.profile and S.ra > 60 and abs(NAV.gsDev or 99) < 25) and 1.6 or 1) then local A = APP(rw); FR.hotNo = S.V > 1.2 * A.vapp and S.ra > 40 and FR.hotIn(rw, A, A.fafAgl) and PLAN.dest or nil; goAround(S.V > 1.2 * A.vapp and S.ra > 40 and "TOO FAST" or "TOO LOW"); return end
        FR.syOn = nil; M.phase = "FLARE"; M.vert = "FLARE"; M.flF = gF; M.athr = "SPD"; FR.landRw = rw; FR.floatT, FR.floatV, FR.floatW, FR.floatA = nil, nil, nil, nil; M.flareT = S.clk; M.flareV = S.vs
        M.flareThr = thrCmd; I.gam.i = 0
        msg("FLARE")
      end
    end
    return
  end

  -- ============================== FLARE ==================================
  if phase == "FLARE" then
    setFlap(CFG.flapApp)
    local rw = FR.landRw or AIRPORTS[PLAN.dest]
    local tF = S.clk - (M.flareT or S.clk)
    -- risen again instead of touching down (a weak elevator at its stop): no landing any more, and it ended in a stall 50 m up
    if CFG.profile and S.ra > max(CFG.flareH, -(M.flareV or 0) * 6) + 12 and S.vs > 0.5 then goAround("ROSE AGAIN"); return end
    -- a field: how high the ground is was only a guess (that of the nearest airport). With the wheels still hanging free it is lower: sink on at
    -- 2.4 m/s until they touch. (It took the engines away at the height it had guessed, and fell 70 m.)
    local free = PLAN.dest == "FIELD" and FR.wow.raw == false
    if free and (rw.low or S.ra < -0.5) then      -- (little by little: all at once it pushed the nose down, just above the ground)
      rw.low = min((rw.low or 0) + 3 * dt, 10); rw.elev = S.y - CFG.gearOffset - rw.low
    elseif rw.low then rw.elev = S.y - CFG.gearOffset end
    -- exponential flare to a firm ~0.6 m/s sink; never level off (no float)
    local A = APP(rw)
    local v0 = FR.flV0(A)
    local vsT = -(v0 + max(S.ra, 0) * 0.15)
    vsT = min(vsT, -v0 - 0.05 * min(tF, 12))
    -- along the curve to the touchdown point: from this height and this far before it, the slope that arrives there with v0 left. Always worked out again,
    -- so a gust or a late start corrects itself. The last metre and a half go by the height alone, and so does everything beyond the point.
    local dx, dz = rwyDir(rw); local rate = 0; local vg = max(S.gs or S.V, 15)
    local dT = A.aim + FR.flX(A) + ((rw.x - S.x) * dx + (rw.z - S.z) * dz); local h = max(S.ra, 0); M.flD = dT
    local C = M.flC; if not C or C.t ~= M.flareT then local ld = FR.fl.lead * (1 - (M.flF or 0)) + FR.flL() * (M.flF or 0); C = { t = M.flareT, d = max(dT - ld * vg, 1), h = h + S.vs * ld, s = -S.vs / vg }; M.flC = C end      -- the curve begins where it will be when it answers
    local kd = FR.flC and clamp(vg / 60, 0.3, 1) or 1      -- (metres that are seconds)
    if h > max(1.5 * kd ^ 0.5, -S.vs * 1.1) and dT > 40 * kd and C.d > 100 * kd and not free then
      local L, m0 = FR.fl, v0 / vg; local c = max((C.h - m0 * C.d) / C.d ^ 2, 0); local over = dT > C.d; local hr = over and C.h + C.s * (dT - C.d) or m0 * dT + c * dT ^ 2
      local fF = M.flF or 0; local cm = min(L.m + (FR.flS.m - L.m) * fF, 0.4 + (L.q + 0.2 * fF) * h); vsT = -clamp((m0 + 2 * c * max(min(dT, C.d) - FR.flS.la * fF * vg, 0)) * vg + clamp((L.h + (FR.flS.h - L.h) * fF) * (h - hr), -cm, cm), v0 * 0.8, v0 + (0.3 + (FR.flS.c - 0.3) * fF) * h); rate = clamp(deg(2 * c * vg) * (1 + 0.05 * clamp(A.gs - 2.5, 0, 1.5)), 0, 1.2 + 2 * fF)
      if fF > 0 and -vsT >= v0 + FR.flS.c * h - 0.01 then rate = max(rate, fF * FR.flS.cr * deg(FR.flS.c * -vsT / vg)) end      -- (close to the ground the height alone says how fast it may sink: the nose has to come up as fast as that asks)
     
    elseif dT <= 40 * kd and h > max(1.5 * kd ^ 0.5, -S.vs * 1.1) then vsT = -(v0 + 0.2 * h); rate = deg(0.2 * -vsT / vg) end
    -- the firm one: it raises the nose at least as fast as it takes to end the sink at the ground, also when the curve is over
    if (M.flF or 0) > 0 and -S.vs > v0 and h > 0.3 and h < max(FR.flS.hn, -S.vs * 1.1) then rate = max(rate, FR.flS.k * M.flF * clamp(deg((S.vs ^ 2 - v0 ^ 2) / (2 * h) / vg), 0, 3)) end
    local w = FR.fl.r > 0 and clamp(tF / (A.stp and 1 or (FR.fl.r + clamp(-(M.flareV or 0) - 6, 0, 6) * 0.5) * (1 - FR.flS.r * (M.flF or 0))), 0, 1) or 1; if w < 1 and h > 3 then vsT = (M.flareV or S.vs) * (1 - w) + vsT * w; rate = rate * w end      -- eased in: all at once the nose swings up and down (real landing, 2026-12-23)
    -- a very slow plane sinks less on the glideslope than the flare asks for: it put the nose down 4 degrees and hit nose wheel first
    if FR.prop and (M.flareV or -9) > -1.2 then vsT = max(vsT, min(M.flareV, -0.5) - 0.02 * max(tF - 5, 0)); rate = max(rate, 0) end
    -- a runway that climbs or falls: the sink that counts is the one towards the ground
    if rw.len and rw.elev2 then vsT = vsT + S.gs * (rw.elev2 - rw.elev) / rw.len end
    local fpaT = deg(asin(clamp(vsT / max(S.V, 15), -0.3, 0.0)))
    T.fpa = fpaT
    FR.flPast = -(NAV.distThr or 0) - APP(rw).aim
    fpaLaw(fpaT, FR.fl.k + (FR.flS.kg - FR.fl.k) * (M.flF or 0), rate)
    -- lateral: hold the centreline with small bank, keep the rudder coordinated
    local xtk = (S.x - rw.x) * (-dz) + (S.z - rw.z) * dx
    NAV.xtk = xtk
    NAV.distThr = (rw.x - S.x) * dx + (rw.z - S.z) * dz
    -- (the last look was at 38 m, and a fast aircraft with weak ailerons was let through 50 m beside: it landed next to the runway. Round a bend it
    -- comes off the line late; the next try goes straight in)
    if CFG.profile and FR.deadN == 0 and PLAN.dest ~= "FIELD" and S.ra > 14 and S.ra < 28 and abs(xtk) > 20 then
      if FR.cvNow(rw).vr and FR.cvNo ~= rw then FR.cvNo = rw end; FR.missN = (FR.missN or 0) + 1; goAround("BESIDE THE RUNWAY"); return
    end
    local eL = FR.rwStop and min(FR.rwStop, rw.len or 1e9) or rw.len
    if eL and not S.onGround and not FR.rkOn(rw) and eL + NAV.distThr < pmax(LPERF.rollS) * 1.1 * FR.farK(rw.elev) + NOSE then
      local fl = -NAV.distThr - APP(rw).aim
      if CFG.profile then fl = fl + max(S.ra, 0) / max(-S.vs, 0.5) * S.gs end      -- (it is still in the air: it would have touched further on)
      if fl > 0 and fl < 900 and eL == rw.len then learn(APP(rw).short and "floatS" or "float", fl / FR.farK(groundY)) end
      goAround(eL == rw.len and "FLOATED - RWY TOO SHORT" or "FLOATED - RWY NOT CLEAR"); return
    end
    -- same steering as on the final. (It used to aim back at the line within 95 m of flight, which threw the plane
    -- from 7 m on one side to 7 m on the other: real landing 2026-12-22.)
    FR.xNow = abs(xtk)
    local want = rw.crs - clamp(deg(atan2(xtk, FR.xtkD(700, 5))), -6, 6)
    local bk = clamp(wrap180(want - S.trk) * FR.ktrk(5), -5, 5); FR.xNow = nil
    if FR.capOn then bk = bk + clamp(FR.bkO or 0, -5, 5) end
    rollLaw(bk)
    yawLaw(0); setSteer(0)
    -- this airframe is very draggy and its lift is linear in speed: idle in the flare = sink.
    -- hold approach speed (minus a little) until the wheels touch
    -- (other aircraft: the approach may have been faster than the estimate, because the wings need it: vMin)
    -- another aircraft that floats: just above the ground the nose may not go lower (nose wheel first), and fast as it is that angle still carries it. A jet with 142 m/s
    -- hung 12 seconds at 4 m and touched down 1.6 km too far. The thrust goes until it sinks as it should, but never below what the wings need (from the touchdown point on; a fast one needs longer to slow down)
    if CFG.profile and tF > 2 and S.ra < 3 + 0.04 * vg and dT < vg * (0.4 + 2.6 * clamp((vg - 90) / 40, 0, 1)) and S.vs > vsT + 0.6 and not free then FR.floatT = (FR.floatT or 0) + dt end
    if (FR.floatT or 0) > 0.3 then      -- (in proportion to the sink that is missing, looking a little ahead: all or nothing, it fell the last metre with 2.7 m/s)
      local fv = FR.floatW or S.vs; FR.floatW = S.vs; FR.floatA = (FR.floatA or 0) * 0.7 + 0.3 * (S.vs - fv) / max(dt, 0.02)
      FR.floatV = max(FR.vMin() * (1.05 - clamp(((FR.flPast or 0) / max(S.V, 10) - (FR.flC and 8 or 3)) * 0.015, 0, 0.3)), S.V - 5 * FR.sv * clamp(S.vs + 0.6 * FR.floatA - vsT, 0, 1))
    end
    if CFG.profile then
      local H = FR.flH; if not H or H.t ~= M.flareT or S.clk - H.at > 2 then H = { t = M.flareT, s = 0 }; FR.flH = H end; H.at = S.clk
      if S.ra > 6 and S.vs < -2.5 and surfCmd.pitch * (CFG.sign.pitch or 1) > 0.9 then H.s = H.s + dt; H.v = min((H.v or 0) + 0.02 * CFG.Vapp * dt, 0.1 * CFG.Vapp) else H.v = max((H.v or 0) - 0.05 * CFG.Vapp * dt, 0) end; tF = tF - H.s
    end
    if FR.floatV then speedLaw(FR.floatV, S.fpa); else speedLaw(((CFG.profile and max(CFG.Vapp, FR.vMin() / FR.vk()) or CFG.Vapp - FR.flDv * clamp((15 - S.ra) / 15, 0, 1)) - (CFG.profile and (1.5 * min(FR.sv, 1) + (FR.sv < 0.6 and FR.flC and max(0, tF - 4) * 0.45 or max(0, tF - 6) * 0.8 * FR.sv)) or 4) - FR.flS.v * FR.sv * (M.flF or 0) * clamp(tF / 2, 0, 1) * clamp(1 - FR.flS.g * FR.gustV() / 3, 0, 1)) * FR.vk() + (FR.flH and CFG.profile and FR.flH.v or 0) + 0.6 * FR.gustV() * (CFG.profile and 1 or clamp(S.ra / 15, 0, 1)), fpaT) end
    -- without a wheel signal: the plane is told to sink all the way down, so a second without sinking is the ground
    if (CFG.profile and not S.wowOk and S.ra < 3 or free and S.ra < 0.5) and S.vs > -0.15 then FR.noSink = (FR.noSink or 0) + dt else FR.noSink = 0 end
    -- the wheels stop the sinking before they report the ground: the hardest of the last moments is the touchdown
    local q = FR.vsQ or {}; FR.vsQ = q; q[#q + 1] = S.vs; if #q > 5 then table.remove(q, 1) end
    if not free and (S.onGround or (not S.wowOk and S.ra < 0.3)) or FR.noSink > (free and 3 or 1) then
      M.phase = "ROLLOUT"; M.vert = "ROLLOUT"; M.lat = "RWY"; M.tdT = now()
      local sink = -min(S.vs, table.unpack(q)) + ((rw.len and rw.elev2) and S.gs * (rw.elev2 - rw.elev) / rw.len or 0)
      msg("TOUCHDOWN " .. string.format("%.1f m/s", sink)); FR.roX = nil; FR.tripTouch(sink); FR.vsQ = nil
      M.td = { x = S.x, z = S.z, past = -NAV.distThr - A.aim, err = -NAV.distThr - A.aim - FR.flX(A), short = A.short, gs = A.gs, st = A.stp ~= nil, boot = FR.bootLow == rw }; FR.bootLow = nil
      if not rw.tmp and FR.terr.kind and FR.terr.kind ~= "flat" and rw.clr ~= true and rw.clr ~= A.gs and not (A.gsT and rw.clr) and AIRPORTS[PLAN.dest] == rw then rw.clr = A.gs; FR.saveApts() end      -- nothing stood in the way at that angle
    end
    return
  end

  -- ============================== ROLLOUT ================================
  if phase == "ROLLOUT" and M.hand and S.ra > 0.6 and not S.onGround and now() - (M.tdT or 0) < 6 then      -- it bounced: he still has it, and the soft landing guard with him
    M.phase, M.lat, M.vert, M.ap, M.auto = "AIR", "MAN", "MAN", false, false; M.hand = nil; M.roRw = nil; M.bankT, M.fpaT, M.fpaS = 0, -0.6, -0.6; FR.ml = { rb = 0, rf = 0, r1 = 0, b = 0, f = -0.6, fx = -0.6 }; I.gam.i = 0; phase = "AIR"; msg("BOUNCED")
  end
  if phase == "ROLLOUT" then
    if M.try1 then FR.tryOff() end
    if not M.roRw then
      local rwD = PLAN.dest and AIRPORTS[PLAN.dest]
      if M.td then M.roRw = FR.landRw or rwD or rwyDep          -- a normal landing: the destination runway
      else
        -- rejected takeoff or unplanned ground contact: whichever known runway the plane is really on
        local _, ru = FR.rwyUnder()
        local bl
        if not ru then
          for _, r in ipairs({ rwyDep or false, rwD or false }) do
            if r then
              local ddx, ddz = rwyDir(r)
              local l = abs((S.x - r.x) * (-ddz) + (S.z - r.z) * ddx)
              if abs(wrap180(S.hdg - r.crs)) < 30 and l < 200 and (not bl or l < bl) then ru, bl = r, l end
            end
          end
        end
        M.roRw = ru or { x = S.x, z = S.z, crs = S.hdg }   -- nothing known here: keep rolling straight ahead
      end
    end
    local rw = M.roRw
    -- called off because it would not lift off, and now it does: a plane that flies with good engines flies on
    -- (at idle it once rose to 25 m and fell on the runway from there)
    if not M.td and FR.flyOn and now() - FR.flyOn < 8 and S.ra > 1 and S.vs > 0.5 and (S.V > 70 * FR.sv * FR.vk() or CFG.profile and S.ra > 2 and S.vs > 2) then
      FR.flyOn = nil; M.roRw = nil; M.phase = "TAKEOFF"; M.toForce = true; M.auto = true; msg("LIFTED OFF AFTER ALL: FLYING ON")
      M.ap = true; return      -- (after a restart on the roll the autopilot counted as off for the whole flight: nothing was written down for the next restart, and that one lost the trip)
    end
    setThrust(0)
    local t = now() - (M.tdT or now())
    -- coasting to a stop: below 20 m/s stop chasing the last metre of centreline and straighten out along the
    -- runway instead (first landing on the built runway stopped 0.3 m off the line but 6 degrees askew)
    local off = steerToLine(rw, nil, clamp(S.V / 20, 0, 1)); FR.roX = max(M.td and FR.roX or 0, abs(off or 0))      -- how far it ever was from the middle
    if M.roNeutral then
      -- stopping after a controls check: the surfaces may answer the wrong way round, so they stay centred
      setSurface("pitch", 0); setSurface("roll", 0); setSurface("yaw", 0)
    else
      rollLaw(0)
      -- off the ground after an aborted takeoff: come down softly, nose up; else de-rotate gently
      -- (after a landing on one engine the plane is often fast enough to leave the ground once more: flare again)
      if FR.emTd and FR.emTd == M.tdT and not S.wow and S.ra > 0.2 and S.V > 25 then pitchLaw(FR.emLaw(2.5, 0.5))
      elseif not M.td and not S.wow and S.ra > 0.7 and S.V > 25 then pitchLaw(clamp(3 - 2 * S.vs, 0, 9))
      elseif FR.tw then      -- the tail comes down as the speed goes (not at once: it would lift off again), and is held there
        if FR.twTd ~= M.tdT then FR.twTd, FR.twV, FR.twP = M.tdT, max(S.V, 1), clamp(S.pitch, 0, max(CFG.parkPitch, 0)) end
        if S.onGround and S.q < 0.5 and (FR.twUp == M.tdT and S.pitch < (FR.twB or 0) - 0.3 or LEARN.twF and M.td and S.pitch < CFG.parkPitch + 0.3) then setSurface("pitch", 1) elseif not FR.twAsk() then pitchLaw((M.td and FR.twP + (CFG.parkPitch + 2 - FR.twP) * clamp((FR.twV - S.V) / (0.2 * FR.twV), 0, 1)) or CFG.parkPitch + 2) end
      -- (a hop after the touchdown: the nose stays up until the wheels are down again. It was lowered in the air, and with a computer that restarted there it hit the runway first)
      else pitchLaw(max((S.ra > 0.7 and not S.wow and S.V > 50 * FR.sv) and 2.5 or 0, S.pitch - t * 2)) end
    end
    local dx, dz = rwyDir(rw)
    local rem = rw.len and (rw.len - ((S.x - rw.x) * dx + (S.z - rw.z) * dz)) or nil
    NAV.rwyRem = rem
    local hard = (M.td and M.td.short) or (rem and rem < stopD(S.V) + NOSE + 40)
    if hard and M.td and not M.td.hardT then M.td.hardT = t end
    -- full brakes as soon as the nose wheel is down when the runway is short; else the gentle ramp
    if hard and (S.pitch < 1.0 or t > 1.0) then setBrake(1)
    elseif t > 1.5 then setBrake(clamp(0.3 + t * 0.2, 0, 1)) end
    if S.V < 1 then FR.roEnd() end
    return
  end
end

-- The end of a rollout: what was learned, the logbook, the next landing of a route. tx = the pilot goes on taxiing before it stands (how far it rolls is not learned then)
function FR.roEnd(tx)
  if M.td then
    local d = sqrt((S.x - M.td.x) ^ 2 + (S.z - M.td.z) ^ 2)
    if M.td.past > -300 and M.td.past < 1200 and PLAN.dest ~= "FIELD" and not M.td.short and not M.td.boot then FR.tdLearn(M.td.err, { stp = M.td.st, gs = M.td.gs }) end
    if M.td.past > 0 and M.td.past < 900 and PLAN.dest ~= "FIELD" and not M.td.boot then learn(M.td.short and "floatS" or "float", max(0, M.td.past / FR.farK(groundY) - FR.floatX(M.td.gs))) end
    if not tx and d > 20 * min(FR.sv, 1) and d < 1500 then
      if not CFG.wheelBrakes or not M.td.hardT then learn("roll", d / FR.farK(groundY))
      elseif M.td.hardT < 2 then learn("rollS", d / FR.farK(groundY)) end   -- brakes went to full part-way: fits neither, not learned
    end
    M.td = nil; M.arr = true
    if CFG.profile and not LEARN.flown then LEARN.flown = true; saveT("/fms_learn.txt", LEARN) end
  end
  M.phase = "PARKED"; M.ap = false; M.auto = false; M.lat = "MAN"; M.vert = "MAN"; M.athr = "OFF"; M.thrMan = 0
  M.roRw = nil
  setBrake(tx and 0 or 1); setSteer(0)
  -- "ARRIVED" only after a landing; a rejected takeoff or a controls check keeps its own last message
  local fld = PLAN.dest == "FIELD"      -- no place to stay at: the destination of before counts again, the further landings do not
  if M.roMsg then msg(M.roMsg) elseif M.hand then msg("LANDED BY HAND ON " .. M.hand); pcall(FR.tripEnd) elseif M.arr then msg(fld and (FR.fdL and "LANDED IN THE FIELD: CHECK THE ENGINES" or "LANDED IN THE FIELD: FILL THE TANKS") or "ARRIVED " .. (PLAN.dest or "")); pcall(FR.tripEnd)
    if FR.deadN == 0 then FR.stKeep() end      -- it flew and landed with every engine: this is how the plane is when it is right
  end
  if fld then PLAN.dest = FR.fldDest; AIRPORTS.FIELD = nil; FR.lgRun, FR.lgNo, FR.lgAuto = nil, nil, nil else pcall(FR.legArr, M.arr and not M.roMsg) end
  M.roMsg, M.arr, M.roNeutral, M.hand = nil, nil, nil, nil
  if tx then FR.twAu = nil elseif FR.twAu then FR.twMore() end
  if not tx then return end
  if FR.lg and FR.lg.left then FR.legWait("YOU TAXI") end
  if FR.hands() then M.phase = "MANUAL"; FR.keyT = now(); msg("MANUAL") else M.phase = "TAXI"; FR.drive("go") end
end
function FR.roTaxi() return M.phase == "ROLLOUT" and S.onGround and not M.roNeutral and S.V <= CFG.taxiVmax end      -- slow enough to go on by hand?

-- ===== thrust lever in the cockpit =====
-- The computer moves the lever to show the thrust it commands (a moving autothrottle), and the pilot can grab it:
--   in the air                    -> autothrust off, the lever is the thrust (SPEED AUTO gives it back)
--   takeoff roll, pulled back     -> rejected takeoff
--   on approach, pushed forward   -> go-around
--   parked, pushed                -> taxi; back at zero and stopped -> parked again
-- A lever move only counts once the lever has proven that it follows the computer (a written value read back);
-- a lever that cannot be written is used the old way: read only, and only while thrust is manual.
local LV = { set = nil, ok = false, last = nil, dev = 0, wT = 0, nw = 0, ro = false }
function FR.stopTO(how) M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; setThrust(0); msg("TAKEOFF REJECTED (" .. how .. ")") end
function FR.leverInput(st, legacy)
  local ph = M.phase
  if legacy then if M.athr == "OFF" and ph ~= "PARKED" then M.thrMan = st / 15 end; return end
  if ph == "PARKED" then
    if FR.mn then M.lvUp = st / 15
    elseif st > 0 then M.phase = "TAXI"; M.athr = "OFF"; M.thrMan = st / 15; M.lvTaxi = now(); msg("TAXI - LEVER TO ZERO TO PARK") end
  elseif ph == "TAXI" or ph == "MANUAL" then M.athr = "OFF"; M.thrMan = st / 15
  elseif ph == "ROLLOUT" then FR.lvR = FR.mn and st > 0 and st / 15 or nil
  elseif ph == "TAKEOFF" then
    if S.onGround and not M.rotate and st < max(thrCmd, CFG.thrTOGA) * 15 * 0.4 then FR.stopTO("LEVER") end
  elseif ph == "CHECK" then FR.chkEnd("CONTROL CHECK STOPPED (LEVER)")
  elseif ph == "APPROACH" or ph == "FLARE" then
    if st >= 14 and not S.onGround then goAround("LEVER") end
  elseif ph == "AIR" then
    M.athr = "OFF"; M.thrMan = st / 15; msg("MANUAL THRUST - SPEED AUTO GIVES IT BACK")
  end
end
-- what the engines really give: read while they run (shown thrust / power), compared with the tuned thrust
FR.tp = { n = 0 }
FR.thrKnown = THRS.known or (not CFG.profile) or FR.prop or nil      -- (propellers: known from their size, and weighed on the takeoff roll: FR.propWatch)
function FR.thrProbe()
  local e = ENG[1]
  if FR.deadN > 0 or not e or not e.getDisplayedThrustKN or (thrOut[1] or 0) <= 0 then FR.tp.n = 0; return end
  -- the two engines share the thrust in half steps: on an odd count they swap a step every tick, and the power
  -- read and the thrust shown then belong to different steps (read as x2.65 or x3.35 for x3). Only even counts.
  for i = 2, #ENG do if thrOut[i] ~= thrOut[1] then FR.tp.n = 0; return end end
  -- at part power the shown thrust is not in proportion to the power step (x3 engines read x2.65 to x3.35 there,
  -- flight of 2026-12-21): only full power, as in every takeoff roll, tells what the engines really give
  -- (part power tells only roughly, 0.8 to 1.15 of the truth. That is enough to see that another fuel is in the tanks, which nobody tells the program: with one three times as
  -- strong it floated 1000 m past its aim point. Only a change of more than 40 %, in seven readings one after the other in the air, whatever the power (near idle the two engines
  -- swap their steps all the time, five at the same power never came); the exact number follows at the next full power)
  local part = thrOut[1] < 15; if part and (M.phase ~= "AIR" or thrOut[1] < 2) then FR.tp.n = 0; return end
  local ok, kn = pcall(e.getDisplayedThrustKN); local ok2, pw = pcall(e.getPower)
  if not ok or not ok2 or type(kn) ~= "number" or type(pw) ~= "number" or pw < 0.05 or kn <= 0 then FR.tp.n = 0; return end
  local sc = kn / pw / CFG.thrRef
  if part then
    local h = FR.tp.h or {}; FR.tp.h = h; h[#h + 1] = math.log(sc / CFG.thrScale); if #h > 7 then table.remove(h, 1) end
    if #h < 7 then return end; local q = { table.unpack(h) }; table.sort(q); if q[1] < 0.34 and q[7] > -0.34 then return end
    sc = CFG.thrScale * math.exp(q[4]); FR.tp.h = nil; FR.tp.pw, FR.tp.sc, FR.tp.n = pw, sc, 2
  end
  -- the shown thrust lags the power setting: count only readings taken at an unchanged power that agree with
  -- each other three times in a row (one a second), and never rescale in the middle of a takeoff or landing
  if FR.tp.pw ~= pw or not FR.tp.sc or abs(sc - FR.tp.sc) > 0.03 * sc then FR.tp.pw = pw; FR.tp.sc = sc; FR.tp.n = 1; return end
  FR.tp.n = FR.tp.n + 1
  if FR.tp.n < 3 or M.phase == "FLARE" or M.phase == "APPROACH" or M.phase == "ROLLOUT" then return end
  if not CFG.profile or sc > 1 then sc = round(sc * 20) / 20 end      -- (the engines of a light aircraft give 0.02 of the first one's: rounded to nothing)
  if not FR.thrKnown then FR.thrKnown = true; if CFG.profile then saveT("/thrust.txt", { scale = CFG.thrScale, known = true }) end end
  -- during the takeoff roll (read four times a second there) only a gross difference counts: engines that were
  -- changed since the last run. Small differences wait for steady flight.
  if sc >= (CFG.profile and 0.002 or 0.3) and sc <= (CFG.profile and 100 or 10) and abs(sc - CFG.thrScale) > ((M.phase == "TAKEOFF" or FR.mlR) and 0.25 or 0.08) * CFG.thrScale then
    FR.tp.h = nil; local was = CFG.thrScale; thrApply(sc); saveT("/thrust.txt", { scale = CFG.thrScale, known = true })
    -- weaker than it thought when it said the runway is long enough: look again while it is still slow
    if M.phase == "TAKEOFF" and sc < 0.75 * was and S.onGround and rwyDep and rwyDep.len and not M.toForce and not FR.first and FR.canStop() then
      local need, rem = toNeedMin(), FR.rwyRem() + (M.toPos and sqrt((S.x - M.toPos.x) ^ 2 + (S.z - M.toPos.z) ^ 2) or 0)
      if rem < need then M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; setThrust(0); msg(("RTO: ENGINES WEAKER, RUNWAY %d<%d"):format(rem, need)); return end
    end
    msg(("ENGINE THRUST IS x%.2f - ADJUSTED"):format(CFG.thrScale))
  end
end
-- ===== is every engine pushing? =====
FR.dead, FR.deadN, FR.eng = {}, 0, {}
-- engine lost on the takeoff roll: stop if the runway is long enough for it, otherwise fly (V1 on an airliner)
-- weak engines known from an earlier takeoff: raise the nose early this time?
function FR.softNow()
  if not CFG.profile then return S.V > 28 and FR.thrKnown and CFG.thrScale < 1.6 end
  return not FR.tw and not FR.prop and not FR.first and type(LPERF.soft) == "number" and abs(LPERF.soft / CFG.thrScale - 1) < 0.1 and S.V > 0.45 * CFG.V2 * FR.vk()
end
function FR.canStop()
  if FR.capOn then return true end      -- off-centre thrust the rudder cannot hold once the wheels are off the ground: never fly away with it
  if rwyDep and rwyDep.len then
    local c = rad(rwyDep.crs)
    return rwyDep.len - ((S.x - rwyDep.x) * sin(c) - (S.z - rwyDep.z) * cos(c)) > stopD(S.V) + CFG.geom.nose + 40
  end
  return not M.rotate
end
-- The pilot may switch the watch over the engines off (SYSTEMS, or /engcheck off): then nothing is ever taken for a stopped or fading engine, no takeoff is stopped and no
-- landing begun for one. Switched off in flight it also forgets what it believed until now, and flies on.
function FR.engForget()
  if FR.drill then FR.drill.over = true end; FR.fd = nil
  for _, o in ipairs(FR.prOut or {}) do o.dead, o.bad, o.good = nil, nil, nil end
  if FR.deadN == 0 and not FR.em then return end
  for _, e in ipairs(ENG) do e.lv = nil end
  FR.dead, FR.deadN, FR.eng, FR.prSaw, FR.prNo, FR.lgNo = {}, 0, {}, nil, nil, nil; thrApply(CFG.thrScale); FR.capStart()
  if FR.em then FR.em, FR.emT, FR.emB, FR.emOk, M.fpaS, I.gam.i = nil, nil, 0, 0, S.fpa, 0 end
end
-- AUTO-FIX for reversed controls (page CONTROLS, or /autofix on): off, the autopilot turns no control round by itself. It says which one seems reversed, stops the takeoff
-- if it still can, and leaves the rest to the player. On: it swaps it and flies on, as every version up to 3.5.15 did.
FR.sgN = { pitch = "ELEVATOR", roll = "AILERONS", yaw = "RUDDER" }
function FR.setFix(on)
  FR.set.fix = on or nil; saveT("/apset.txt", FR.set); if on then FR.sgS = nil end
  return on and "AUTO-FIX ON: REVERSED CONTROLS ARE SWAPPED" or "AUTO-FIX OFF: REVERSED CONTROLS ARE ONLY REPORTED"
end
function FR.sgSay(ax, pre)      -- seems reversed, and nobody turns it round: said again every 15 s as long as it goes on
  FR.sgS = FR.sgS or {}; local t = FR.sgS[ax]; if t and S.clk - t >= 0 and S.clk - t < 15 and not pre then return end
  FR.sgS[ax] = S.clk; msg((pre or "") .. FR.sgN[ax] .. " SEEM" .. (ax == "roll" and "" or "S") .. " REVERSED: SEE CONTROLS")
end
function FR.setEng(on)
  FR.set.noEng = not on or nil; saveT("/apset.txt", FR.set); if not on then FR.engForget() end
  return on and "ENGINE CHECK ON" or "ENGINE CHECK OFF: A STOPPED ENGINE IS NOT NOTICED"
end
function FR.engTick()
  if FR.drill and (S.clk > FR.drill.till or M.phase == "PARKED") then FR.drill.over = true end
  if M.phase == "PARKED" then
    if FR.deadN > 0 then FR.dead, FR.deadN = {}, 0; thrApply(CFG.thrScale) end      -- judged again on the next run
    FR.try, FR.emNo2 = nil, nil
    -- nothing of this flight may reach the next one: not the thrust limit of a dead engine, not what the engines showed
    FR.eng, FR.em, FR.emLift, FR.capOn, FR.thrCap, FR.capQ, FR.arm, FR.bkO, FR.bA, FR.wideD = {}, nil, nil, nil, nil, nil, nil, nil, nil, nil
    return
  end
  if FR.set.noEng then return end
  for i, e in ipairs(ENG) do
    local E = FR.eng[i] or { t = 0, bad = 0, good = 0 }; FR.eng[i] = E
    local lv = thrOut[i] or 0
    if lv < 1 then E.t = S.clk; E.bad, E.good = 0, 0
    elseif lv < 2 then      -- too little to judge by, but the engine is not starting from nothing afterwards
    elseif S.clk - E.t > 1.2 then      -- the thrust shown follows the power setting with a delay
      local kn; if e.getDisplayedThrustKN then local ok, v = pcall(e.getDisplayedThrustKN); if ok and type(v) == "number" then kn = abs(v) end end
      local low
      if kn then
        -- the thrust shown may still belong to any setting of the last 0.5 s: learn from the highest of them, judge by the lowest
        local lo, hi = lv, lv
        for _, q in ipairs(FR.lvH and FR.lvH[i] or {}) do if S.clk - q.t < 0.5 then lo, hi = min(lo, q.l), max(hi, q.l) end end
        if lo >= 1 then low = kn <= 0.1 * (E.best or 0) * lo / 15 end
        if kn / (hi / 15) > (E.best or 0) then E.best = kn / (hi / 15) end
      elseif FR.set.tank and FUEL.e[i] and e.getFuelAmountMb then low = FUEL.e[i] <= 0 end
      if low then E.bad = E.bad + 1; E.good = 0 elseif low == false then E.good = E.good + 1; E.bad = 0 end
      local is = FR.dead[i] == true
      if (not is and E.bad >= 2) or (is and E.good >= 4) then
        if not is then FR.lgNo = "AN ENGINE STOPPED IN FLIGHT" end
        FR.dead[i] = (not is) or nil; FR.deadN = FR.deadN + (is and -1 or 1); thrApply(CFG.thrScale); FR.capStart()
        if is then msg("ENGINE " .. i .. " RUNNING AGAIN")
          -- back during the last metres of the approach, the nose still off to the side: climb away and come again
          if FR.deadN == 0 and FR.em and S.ra > 3 and (M.phase == "APPROACH" or M.phase == "FLARE") then FR.em = nil; goAround("ENGINE BACK") end
        elseif FR.deadN >= #ENG then msg("ENGINES OUT: NO THRUST")
        elseif M.phase == "TAKEOFF" and S.onGround and FR.canStop() then
          M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; setThrust(0); msg("RTO: ENGINE " .. i .. " GIVES NO THRUST")
        else msg("ENGINE " .. i .. " OUT - LAND SOON") end
      end
    end
  end
end
-- ===== propellers that can be read (prop.out) =====
-- A propeller shows the push it would have standing still at the speed it turns with right now, whatever the airspeed is (getThrust: sails ^ 1.5 x rpm x 0.2, read
-- in the mod's code and in the game 2026-12-23). So gusts and speed do not touch it, and it follows the command with a lag that is known. It also shows the speed
-- of its shaft (getSpeed: 0 at once when the shaft stops or is overstressed). The sign of both depends on how it was built: only the size counts.
function FR.propRead()      -- asks all of them (many: twelve at a time)
  local L = FR.prOut; FR.prAt = FR.prAt or 0
  local Q = {}; for _ = 1, min(#L, 12) do FR.prAt = FR.prAt % #L + 1; Q[#Q + 1] = L[FR.prAt] end
  if #L > 12 then for _, o in ipairs(L) do if o.bad and not o.dead and #Q < 24 then Q[#Q + 1] = o end end end      -- (what looks wrong every time)
  for _, o in ipairs(Q) do local w = o.w
    if w then
      queue(function() local ok, t = pcall(w.getThrust); if ok and type(t) == "number" then o.T, o.tT, o.new = abs(t), S.clk, true else o.w, o.sp = nil, nil end end)
      if w.getSpeed then queue(function() local ok, v = pcall(w.getSpeed); o.sp = ok and type(v) == "number" and abs(v) or nil end) end
      if o.bad then      -- why?
        if w.isOverstressed then queue(function() local ok, v = pcall(w.isOverstressed); o.over = ok and v == true end) end
        if w.isAssembled then queue(function() local ok, v = pcall(w.isAssembled); o.loose = ok and v == false end) end
      end
    elseif S.clk >= (o.try or 0) then o.try = S.clk + (S.clk - (o.tT or -99) < 3 and 0.1 or 3)
      queue(function() local ok, x = pcall(PR.wrap, o[1], o[2], o[3]); o.w = ok and type(x) == "table" and x.getThrust and x or nil
        if o.w then o.gone = nil elseif o.tT then local ok2, ty = pcall(PR.getType, o[1], o[2], o[3]); o.gone = ok2 and ty == nil and (o.gone or S.clk) or nil end end)
    end
  end
end
function FR.propSense()      -- every tick: is each of them doing what its control asks for?
  if FR.set.noEng then return end
  local clk, dt, fresh = S.clk, clamp(S.dt or 0.05, 0.01, 0.5), 0
  for _, o in ipairs(FR.prOut) do if clk - (o.tT or -99) < 0.6 then fresh = fresh + 1 end end
  local known, change = 0, false
  for _, o in ipairs(FR.prOut) do
    if o.dead and not FR.dead[o.i] then o.dead, o.bad, o.good = nil, nil, nil end      -- (judged anew: parked, or the thrust was felt again)
    local u, k = ENG[o.i].u or 0, min(1, dt / (2.5 * o.tau))      -- lo, hi: between these the real speed lies, also when the game runs slowly
    o.lo = min(u, o.lo + (u - o.lo) * k); o.hi = max(u, o.hi + (u - o.hi) * k); if u < 0.02 then o.off = clk end
    local gone = o.gone and clk - o.gone > 0.2 and fresh > 0      -- its place is empty, the others can still be read
    if clk - (o.tT or -99) < 0.6 or gone then known = known + 1 end
    if gone then o.new, o.T = true, 0 end
    if o.new then o.new = nil
      if o.sp and o.sp > 1 then o.spOk = true end
      if o.hi > 0.1 then o.b = max(o.b, o.T / o.hi) end      -- what it shows at full speed
      if u < 0.02 or clk - o.off < 0.35 then o.bad, o.good = nil, nil
      else
        local low = gone or o.spOk and o.sp and o.sp < 0.5 or o.lo > 0.05 and (o.T < 0.7 * o.b * o.lo or o.T <= 0.01 * o.F * o.lo)
        if low then o.good, o.bad, o.nb = nil, o.bad or clk, (o.nb or 0) + 1 else o.bad, o.nb, o.over, o.loose, o.good = nil, 0, nil, nil, o.good or clk end
        if low and not o.dead and o.nb >= 3 and clk - o.bad > 0.15 then o.dead = gone and "IS GONE" or o.over and "OVERSTRESSED" or o.loose and "NOT ASSEMBLED" or "STOPPED"; change = o
        elseif o.dead and o.good and clk - o.good > 0.5 then o.dead, change = nil, o end
      end
    end
  end
  FR.prSen = known == #FR.prOut
  if change then FR.propTold(change) end
end
function FR.propName(o) return ("PROPELLER %d%s"):format(o.no, o.r and abs(o.r) > 0.75 and (o.r > 0 and " (RIGHT)" or " (LEFT)") or "") end
function FR.propTold(o)      -- a propeller has stopped or runs again: what is left, and what to do
  local all, n, was = FR.deadN >= #ENG, 0, FR.deadN; FR.dead, FR.prSaw = {}, true; local N, L = 0, nil
  for i, e in ipairs(ENG) do local a, b = 0, 0; for _, q in ipairs(FR.prOut) do if q.i == i then b = b + 1; if q.dead then L = q; N = N + 1 else a = a + 1 end end end
    e.lv = a / b; if a < b then FR.dead[i] = true; n = n + 1 - e.lv end end
  FR.deadN = (n > #ENG - 0.01) and #ENG or n; FR.prC = nil
  FR.prNo = N > 1 and N .. " PROPELLERS" or L and FR.propName(L) or nil
  if o.dead then FR.lgNo = "AN ENGINE STOPPED IN FLIGHT" end
  thrApply(CFG.thrScale); FR.capStart()
  if not o.dead then
    if all then msg("THRUST IS BACK - FLYING ON"); FR.em, FR.emT, FR.emB, M.fpaS, I.gam.i = nil, nil, 0, S.fpa, 0
    else msg(FR.propName(o) .. " RUNS AGAIN"); if FR.deadN == 0 and FR.em and S.ra > 3 and (M.phase == "APPROACH" or M.phase == "FLARE") then FR.em = nil; goAround("ENGINE BACK") end end
  elseif M.phase == "TAKEOFF" and S.onGround and FR.canStop() then M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; setThrust(0); msg("RTO: " .. FR.propName(o) .. " " .. o.dead)
  elseif FR.deadN >= #ENG then msg("ENGINES OUT: NO THRUST")
  else msg(FR.propName(o) .. " " .. o.dead .. " - LAND SOON") end
end
function FR.propPos()      -- where the push of each engine sits, for the engines as they run now; nil: not known, not needed or not the same strength
  local P, r, w = {}, {}, {}; if not FR.prSaw then return end
  for i, e in ipairs(ENG) do if e.lv and e.lv > 0 and e.lv < 1 or abs(e.F / ENG[1].F - 1) > 0.05 then return end; r[i], w[i] = 0, 0 end
  for _, o in ipairs(FR.prOut) do if not o.r then return end; r[o.i] = r[o.i] + o.r; w[o.i] = w[o.i] + 1 end
  for i in ipairs(ENG) do P[i] = { r[i] / w[i] } end
  return P
end
function FR.propAsym()      -- as FR.asym, with the propellers themselves
  if FR.deadN <= 0 or FR.deadN >= #ENG then return 0 end
  local F, a, f, l, mn, mx = 0, 0, 0, 0, 1e9, -1e9
  for _, o in ipairs(FR.prOut) do if not o.r then return #FR.prOut > 1 and FR.deadN / #ENG or 0 end
    F = F + o.F; a = a + o.F * o.r; mn, mx = min(mn, o.r), max(mx, o.r); if not o.dead then f = f + o.F; l = l + o.F * o.r end end
  if mx - mn <= 1.5 or f <= 0 then return 0 end
  return f / F * abs(l / f - a / F) / ((mx - mn) / 2), (l / f > a / F) and -1 or 1      -- (-1: more of them run on the right, the nose goes left)
end
-- The rest is for propellers that cannot be read. An engine that stopped is then noticed by what the plane does: is it slower than thrust, drag and slope say? W.f = share of the
-- thrust that is missing, W.f0 = the share that is always "missing" because the profile is not exact. All of it gone: all have stopped. The share of one gone and
-- the nose swings to one side: one of several has stopped (or its propellers are off). Nothing is said about less than that, nor at low power.
function FR.propDead(i, back)
  local all = FR.deadN >= #ENG; FR.prSaw = nil; for _, e in ipairs(ENG) do e.lv = nil end
  if back then FR.dead, FR.deadN = {}, 0 elseif i then FR.dead[i], FR.deadN = true, 1 else for k = 1, #ENG do FR.dead[k] = true end; FR.deadN = #ENG end
  if not back then FR.lgNo = "AN ENGINE STOPPED IN FLIGHT" end
  thrApply(CFG.thrScale); FR.capStart(); FR.prNo = #ENG > 1 and not FR.prSide or nil
  if back then msg(all and "THRUST IS BACK - FLYING ON" or "THE PROPELLER RUNS AGAIN"); FR.em = nil; if all then FR.emT, FR.emB, M.fpaS, I.gam.i = nil, 0, S.fpa, 0 end
  elseif M.phase == "TAKEOFF" and S.onGround and FR.canStop() then M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; setThrust(0); msg("RTO: A PROPELLER GIVES NO THRUST")
  elseif FR.deadN >= #ENG then msg("ENGINES OUT: NO THRUST")
  else msg((FR.prNo and "A PROPELLER STOPPED" or "ENGINE " .. i .. " OUT") .. " - LAND SOON") end
end
function FR.propWatch()
  local V, p, dt, m = max(S.V, 0.1), clamp(S.press or 1, 0.2, 1.5), clamp(S.dt or 0.05, 0.01, 0.5), S.mass or 0
  local W = FR.prW or { t = S.clk, f0 = 0, n = 0, g = 0, k = 0 }; FR.prW = W
  local T, small = 0, 1e9
  for _, e in ipairs(ENG) do e.r = (e.r or 0) + ((e.u or 0) - (e.r or 0)) * min(1, dt / e.tau); local q = e.F * CFG.thrScale * p * max(e.r - V / e.a0, 0); T = T + q; small = min(small, q) end
  local gnd = S.onGround; local on = (gnd and M.phase == "TAKEOFF" and V > 1 or not gnd and (M.phase == "AIR" or M.phase == "APPROACH" or M.phase == "FLARE" or M.phase == "TAKEOFF") and S.ra > 1.5) and m > 0 and T > 1.5 * m
  -- by energy (speed and height), not by the acceleration of the moment, which every gust shakes: what the engines put in, what the drag takes, what is there
  local E, k = V * V / 2 + S.grav * (gnd and 0 or S.y), min(1, dt / (gnd and 0.6 or 1))
  if not on or W.gnd ~= gnd or not W.E then W.gnd, W.t, W.E, W.P, W.Q, W.n, W.g, W.k = gnd, S.clk, E, 0, 0, 0, 0, 0; if gnd and M.phase ~= "TAKEOFF" then W.f0, W.i, W.d = 0, 0, 0 end; return end
  local D = gnd and 0.25 * V or FR.need(V, p) / m
  W.E = W.E + (E - W.E) * k; W.P = W.P + (T / m * V - W.P) * k; W.Q = W.Q + (D * V - W.Q) * k
  local f = clamp((W.P - W.Q - (E - W.E) / (gnd and 0.6 or 1)) / max(W.P, 0.1), -1, 2); W.f = f
  -- weighed on the takeoff roll: the number of sails was typed wrong, the motor does not reach the speed, a gear between ...
  if gnd and FR.deadN == 0 then
    -- (the server stood still for 0.2 s and then made up for it in four quick steps: 65 % of the thrust was measured and kept for good, real propeller
    -- plane 2026-12-23. Such a moment and the half second after it do not count. Not weighed for longer: a propeller that
    -- stops on the roll would be taken for a weak profile)
    if S.dt > 0.12 then W.hole = S.clk + 0.5 end
    if S.clk - W.t > 0.5 and S.clk > (W.hole or -1) then W.i = (W.i or 0) + T * dt; W.d = (W.d or 0) + ((V - (W.v or V)) + 0.25 * V * dt) * m end; W.v = V
    if not W.said and (W.i or 0) > 0.28 * CFG.V2 * m and thrCmd > 0.6 then W.said = true; local q = W.d / W.i
      -- several controls and about one of them missing: more likely a propeller that stands still than a wrong profile, and with that one side pulls the plane round
      if #ENG > 1 and q < min(1 - 0.75 / #ENG, 0.72) and FR.set.noEng then      -- (nobody checks: this may be a propeller that stands still, so nothing is learned from it)
      elseif #ENG > 1 and q < min(1 - 0.75 / #ENG, 0.72) and not FR.prSen and FR.canStop() then
        M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; setThrust(0); msg(("RTO: ONLY %d%% OF THE THRUST"):format(round(q * 100)))
      elseif q < 0.7 or q > 1.45 or abs(CFG.thrScale - 1) > 0.15 and abs(q * CFG.thrScale - 1) < 0.12 then q = clamp(q, 0.2, 5); if abs(q * CFG.thrScale - 1) < 0.12 then q = 1 / CFG.thrScale end      -- (the profile was right after all: what an earlier takeoff had weighed was wrong)
        thrApply(CFG.thrScale * q); saveT("/thrust.txt", { scale = CFG.thrScale, known = true, prop = true }); FR.prC = nil; W.f0, W.E = 0, nil; msg(("PROPELLERS WEIGHED: THRUST x%.2f"):format(CFG.thrScale)) end end
  else W.said, W.i, W.d = nil, 0, 0 end
  if S.clk - W.t < (gnd and 1 or 2) then return elseif S.clk - W.t < (gnd and 1.6 or 3.5) then W.f0 = W.f0 + (clamp(W.f, -0.3, 0.3) - W.f0) * min(1, dt / 0.4); return end
  local x = W.f - W.f0; if FR.deadN == 0 then W.hi = max(W.hi or 0, x); if #ENG > 1 then W.hs = max(W.hs or 0, x / max(small / max(T, 1), 0.05)) end end
  W.b = (W.b or 0) + (S.beta - (W.b or 0)) * min(1, dt)
  if FR.prSen or FR.set.noEng then if FR.deadN == 0 and abs(x) < 0.25 then W.f0 = clamp(W.f0 + x * min(1, dt / 6), -0.4, 0.4) end; W.n, W.g, W.k = 0, 0, 0; return end      -- (all of them can be read: FR.propSense knows better)
  if FR.deadN == 0 then
    if abs(x) < 0.25 then W.f0 = clamp(W.f0 + x * min(1, dt / 6), -0.4, 0.4) end
    W.n = (x > 0.55 and W.f > 0.6) and W.n + dt or 0
    local one = #ENG > 1 and x > 0.6 * small / max(T, 1) and x > 0.12 and (gnd or abs(W.b) > 1.6)      -- (a gust swings the nose too, but not that far for that long while the plane gets slower)
    W.g = one and W.g + dt or max(W.g - dt, 0)
    if W.n > 0.3 then W.n, W.g = 0, 0; FR.propDead()
    elseif W.g > (gnd and 0.6 or 0.25) then
      -- which one: the nose swings towards it (slip to the right = the left one). Only a profile that says where the propellers sit (prop.r) can tell
      local i, b = nil, 0.5; for k, o in ipairs(CFG.engines) do local w = o.prop and tonumber(o.prop.r); if w and -w * W.b > b and not gnd then i, b = k, -w * W.b end end
      W.n, W.g, W.at = 0, 0, S.clk; FR.prSide = i ~= nil; FR.prYaw = true; FR.propDead(i or 1) end
  else      -- (more than half of what was gone is back)
    local lost = FR.deadN >= #ENG and 1 or FR.deadN / #ENG
    W.k = (x < 0.45 * lost) and W.k + dt or 0; W.sure = x > 0.6 * lost
    if W.k > (lost == 1 and 0.4 or 2) then W.k = 0; FR.propDead(nil, true) end
    if lost < 1 then W.n = (x > 0.8 and W.f > 0.8) and W.n + dt or 0; if W.n > 0.6 then W.n = 0; FR.propDead() end end
  end
end
function FR.leverTick()
  local okR, st = pcall(LEVER.getState)
  if not okR or type(st) ~= "number" then return end
  local t = now(); if st ~= LV.last then FR.wake() end
  if not LEVER.setSignal then LV.ro = true end
  local changed = LV.last ~= nil and st ~= LV.last
  LV.last = st; LV.state = st
  local moved = false
  if LV.ro then moved = changed
  elseif LV.set then
    if st == LV.set then
      if LV.pre ~= st then LV.ok = true end        -- proof only when the write really moved the lever
      LV.dev = 0; LV.nw = 0; LV.chg = false
    else
      if changed then LV.chg = true end            -- it moved, and not to where it was sent: a hand
      if t - LV.wT > 0.6 then
        if LV.chg then moved = true
        else                                       -- it never moved at all: it does not follow, so it is not a hand either
          LV.dev = LV.dev + 1
          if LV.dev >= 4 then LV.ro = true; LV.ok = false; msg("THRUST LEVER DOES NOT FOLLOW") end
        end
      end
    end
  end
  if moved then
    LV.dev = 0; LV.set = st; LV.pre = st; LV.wT = t; LV.chg = false; LV.handT = t
    FR.leverInput(st)
    return
  end
  local want = clamp(round(thrCmd * 15), 0, 15)
  -- never write over a lever that is not where it was sent (it may be in the pilot's hand), nor within 3 s of a hand move
  if not LV.ro and (LV.set == nil or st == LV.set) and want ~= (LV.set or -1) and t - LV.wT > 0.4 and t - (LV.handT or 0) > 3 then
    if pcall(LEVER.setSignal, want) then LV.pre = st; LV.set = want; LV.wT = t; LV.dev = 0; LV.nw = LV.nw + 1 end
  end
end

-- ---------------------------------------------------------- fuel loop ---
local function steamLoop()
  local st = CFG.steam
  if not st then                                  -- no steam plant of ours: only watch whether the control bearings turn
    local pb = {}
    for _, m in ipairs(CFG.mixer or {}) do local ok, w = pcall(PR.wrap, m[1] - (CFG.rrOff or { 0, 0, 2 })[1], m[2] - (CFG.rrOff or { 0, 0, 2 })[2], m[3] - (CFG.rrOff or { 0, 0, 2 })[3]); if ok and w and w.getSpeed then pb[#pb + 1] = w end end
    local bad = 0
    while true do
      local okAll = true
      for _, w in ipairs(pb) do local ok, sp = pcall(w.getSpeed); FUEL.hyd = (ok and sp) or 0; if FUEL.hyd == 0 then okAll = false; break end end
      bad = okAll and 0 or bad + 1
      if okAll and not FUEL.hydOk then FUEL.hydOk = true; if FUEL.probed then msg("CONTROL POWER RESTORED") end
      elseif bad >= 2 and (FUEL.hydOk or not FUEL.probed) then FUEL.hydOk = false; msg("CONTROL POWER LOST") end
      FUEL.probed = true; sleep(1)
    end
  end
  local lavaT, waterT, boiler, probe = W(st.burnerTank), W(st.waterTank), W(st.boiler), W(st.probe)
  local burners = {}
  for x = st.burners.x0, st.burners.x1 do for z = st.burners.z0, st.burners.z1 do burners[#burners + 1] = W({ x, st.burners.y, z }) end end
  local lostT = nil
  while true do
    -- keep every burner supplied with lava
    local minB = 1e9
    for _, b in ipairs(burners) do
      local ok, t = pcall(b.tanks)
      local amt = (ok and t and t[1] and t[1].amount) or 0
      if amt < 600 then pcall(lavaT.pushFluid, b, 1000 - amt) end
      minB = min(minB, amt)
    end
    FUEL.burner = minB
    -- refill the burner supply tank from the main lava tanks
    local okL, tl = pcall(lavaT.tanks)
    local lavaAmt = (okL and tl and tl[1] and tl[1].amount) or 0
    if lavaAmt < 16000 and FUEL.tanks then
      for _, t in ipairs(FUEL.tanks) do
        local okp, n = pcall(function() return W(t).pushFluid(lavaT, 32000 - lavaAmt) end)
        if okp and n and n > 0 then break end
      end
    end
    -- hydraulic (rotational) power check
    local okS, sp = pcall(probe.getSpeed)
    FUEL.hyd = (okS and sp) or 0
    if FUEL.hyd == 0 then
      lostT = lostT or now()
      if not FUEL.probed then FUEL.probed = true; FUEL.hydOk = true end   -- first probe: arm the loss detector
      pcall(waterT.pushFluid, boiler)            -- prime the boiler so the pump can restart
      if now() - lostT > 1.5 and FUEL.hydOk then FUEL.hydOk = false; msg("CONTROL POWER LOST") end
    else
      if not FUEL.hydOk and FUEL.probed then msg("CONTROL POWER RESTORED") end
      FUEL.probed = true
      lostT = nil; FUEL.hydOk = true
    end
    sleep(1)
  end
end
local function fuelLoop()
  sleep(2)
  local fb = CFG.fuelBox or { x0 = 1, x1 = 0, y = 0, z0 = 1, z1 = 0 }
  local list = CFG.fuelTanks or {}
  for x = fb.x0, fb.x1 do for z = fb.z0, fb.z1 do
    local ok, ty = pcall(PR.getType, x, fb.y, z)
    if ok and ty == "functionalstorage:fluid_1" then list[#list + 1] = { x, fb.y, z } end
  end end
  FUEL.tanks = list
  local idx = 1; pcall(FR.monLook)
  local amts, scan = {}, 1
  while true do
    -- fuel gauge: read a few storage tanks per cycle and keep a running total (mB of lava)
    for _ = 1, min(8, #list) do
      local ok, t = pcall(function() return W(list[scan]).tanks() end)
      if ok and type(t) == "table" then amts[scan] = t[1] and t[1].amount or 0 end      -- a read that fails proves nothing: the last amount counts
      scan = scan % #list + 1
    end
    local tot = 0
    for _, a in pairs(amts) do tot = tot + a end
    FUEL.fuelN = (FUEL.fuelN or 0) + 1; FUEL.total = tot; FUEL.scanned = (FUEL.scanned or 0) + min(8, #list)
    for i, e in ipairs(ENG) do
      local ok, amt = pcall(e.getFuelAmountMb)
      if ok then
        FUEL.e[i] = amt
        if amt < 22000 and #list > 0 then
          for tries = 1, #list do
            local t = list[idx]
            local ok2, n = pcall(function() return W(t).pushFluid(e, 27000 - amt) end)
            if ok2 and n and n > 0 then break end
            idx = idx % #list + 1
          end
        end
      end
    end
    sleep(10); pcall(FR.monLook)
  end
end

-- ----------------------------------------------------------- commands ---
FR.CMDHELP = {
  "auto | to | ga | man | park | taxi",
  "ap hdg N | ap alt N | ap vs N | ap fpa N",
  "lnav | vnav | appr | spd N | athr on/off",
  "wp add NAME X Z [ALT [@/A/B]] [SPD]",
  "wp del N | wp clr | wp here NAME [ALT]",
  "rwy set NAME [elev] | dest NAME | crz N",
  "rwy ends APT X1 Z1 X2 Z2 [elev] | rwy start APT / rwy end | rwy len APT/NN M",
  "thr N(0-1) | set KEY VAL | save",
}
-- Driving on the ground by taps, for a plane without a thrust lever or keys: walking pace, and it stops by itself after 30 s
function FR.drive(what)
  local D = FR.drv
  if what == "go" then
    if not S.onGround or (M.phase ~= "PARKED" and M.phase ~= "TAXI") then msg("DRIVE: ONLY WHEN PARKED"); return end
    FR.mn = nil; M.phase = "TAXI"; M.athr = "SPD"; M.spdSel = CFG.Vtaxi or 6; M.thrMan = 0; M.lvTaxi = nil
    FR.drv = { till = max(S.clk + 30, D and (D.turn or D.line) and D.till or 0), turn = D and D.turn, line = D and D.line, st = D and D.st or 0, hdg = D and D.hdg or S.hdg }; msg("DRIVE")
  elseif what == "stop" then
    if M.phase == "TAXI" then M.athr = "OFF"; M.thrMan = 0; M.lvTaxi = now(); msg("DRIVE: STOP") end
    FR.drv = nil
  elseif D and what == "turn" then      -- round to the opposite direction and stop: to the side it is turning to already, else to the right
    D.turn = (S.hdg + 180) % 360; D.st = D.st ~= 0 and D.st or 1; D.till = S.clk + 90; D.hdg = nil; msg("DRIVE: TURNING ROUND")
    -- on a runway: back onto its middle line afterwards (the turn ends as far beside it as the circle is wide)
    local _, rw = rwyUnder(20, 40); D.line = nil
    if rw then
      local o = abs(wrap180(D.turn - rw.crs)) < 90 and rw.crs or (rw.crs + 180) % 360
      if abs(wrap180(o - D.turn)) < 40 then D.turn = o; D.line = { x = rw.x, z = rw.z, crs = o }; D.till = S.clk + 210 end
    end
  elseif D and tonumber(what) then
    if D.turn or D.line then D.turn, D.line = nil, nil; D.till = min(D.till, S.clk + 30) end
    D.st = clamp(tonumber(what), -1, 1); D.hdg = D.st == 0 and S.hdg or nil
  end
end
-- In a tight turn at walking pace the main wheels steer the other way (real plane, 6 m/s: radius 66 m instead of 97, no roll). Never in a takeoff or a landing.
-- Only on a long plane: a short one turns tightly enough with the nose wheel alone, and this would tip it over.
FR.mst = 0
function FR.mainSteer(v, force)
  if v == FR.mst and not force then return end
  FR.mst = v
  for _, w in ipairs(MAINS) do if w.setSteering then queue(function() if v == 0 then w.clearSteering() else w.setSteering(v) end end) end end
end
function FR.mainTurn(st)      -- st = what the steered wheel is asked for
  local n = CFG.noseWheel; if not n or #MAINS == 0 or #MAINS ~= #CFG.mainWheels then return 0 end
  if not FR.wBase then local L = 0; for _, k in ipairs({ 1, 3 }) do local m = 0; for _, o in ipairs(CFG.mainWheels) do m = m + o[k] / #CFG.mainWheels end; L = max(L, abs(n[k] - m)) end; FR.wBase = L end
  if M.phase ~= "TAXI" or not S.onGround or S.V ^ 2 > 0.12 * S.grav * 0.87 * FR.wBase then return 0 end
  if abs(st) < (FR.mst ~= 0 and 0.7 or 0.99) then return 0 end
  return (st > 0 and -1 or 1) * (CFG.steerSign or 1)
end
function FR.driveTick()      -- gives back the steering
  local D = FR.drv; if not D then return 0 end
  if M.phase ~= "TAXI" or M.athr ~= "SPD" then FR.drv = nil; return 0 end      -- the lever or a takeoff took over
  if S.clk > D.till then FR.drive("stop"); return 0 end
  if D.turn and abs(wrap180(D.turn - S.hdg)) < 6 then D.hdg, D.turn, D.st = D.turn, nil, 0; if not D.line then D.till = S.clk + 3 end end
  if D.line and not D.turn then
    local c = rad(D.line.crs); local off = (S.x - D.line.x) * cos(c) + (S.z - D.line.z) * sin(c)      -- metres to the right of the line
    local e = wrap180(D.line.crs - clamp(off * 1.2, -45, 45) - S.hdg)
    if abs(off) < 3 and abs(wrap180(D.line.crs - S.hdg)) < 4 then D.hdg = D.line.crs; D.line = nil; D.till = S.clk + 2; msg("DRIVE: ON THE RUNWAY AGAIN") end
    return clamp(e * 0.08, -1, 1)
  end
  if D.st == 0 and D.hdg then return clamp(wrap180(D.hdg - S.hdg) * 0.08, -0.5, 0.5) end      -- straight on: it crept 5 degrees to the side in 250 m
  return D.st
end
-- Following the route both ways (LNAV + VNAV) towards a runway includes the landing. Hand flying had switched that off, and the
-- plane flew a perfect approach over the runway and on into the distance (real flight 2026-12-22).
function FR.armLanding()
  if PLAN.dest and M.lat == "LNAV" and M.vert == "VNAV" and not S.onGround then M.auto = true end
end
-- ===== several landings in one trip =====
-- PLAN.legs = the airports to go on to after the destination, by name; .at = the destination they belong to: with another destination
-- they are void. After a landing that was normal in every way the plane goes on by itself: FR.lg.left = seconds until the takeoff.
-- That number is only in memory and only a landing that was flown from its takeoff on sets it: nothing saved can start the plane.
-- FR.lg.why = it waits for the player, and why. The automatic start never uses "the same command again = go anyway".
function FR.aptOf(id) return id and (AIRPORTS[id] and AIRPORTS[id].apt or id:match("^[^/]+")) or nil end
function FR.legs() local L = PLAN.legs; return type(L) == "table" and L.at and L.at == FR.aptOf(PLAN.dest) and L or {} end
function FR.legKeep(id, why)      -- a landing somewhere else on the way: the further landings stay, but it asks first
  local L = FR.legs(); if #L == 0 then return end
  FR.lgNo = FR.lgNo or why; L.at = FR.aptOf(id)
  while L[1] == L.at do table.remove(L, 1) end      -- it is going there now
end
function FR.autoCrz(d, r, own)      -- cruise 47 m above the higher of the two ends, up to 60 m more on a long trip, clear of the highest ground entered
  local g = max(S.y - CFG.gearOffset - (S.ra or 0), r and r.elev or CFG.groundY or 63)
  if FR.set.crzY and not own then return round(min(max(FR.set.crzY, g + 47, FR.terrFloor() or -1e9), (AIR.ceil or CFG.ceiling or 230) - 5)) end      -- (own = what it would take without the player's wish)
  return round(min(max(g + 47 + clamp((d - 6000) / 250, 0, 60), FR.terrFloor() or -1e9), (AIR.ceil or CFG.ceiling or 230) - 5))
end
-- The cruise altitude at which it flies fastest. Thin air carries the plane level only at a higher speed, so higher = faster, up to its top speed
-- (Vmo); above that nothing is gained, so the lowest one that reaches it. On a short trip only as high as climb and descent leave room for.
-- Simulated, 80 km: Y 150 807 s, Y 340 687 s, Y 550 679 s. Gives { y, v = speed there, v0 = speed at the present cruise altitude, dt = seconds saved }
function FR.fastCrz(d, r)
  if not ((S.mass or 0) > 0 and (S.grav or 0) > 0) then return end
  if not r then r = PLAN.dest and AIRPORTS[PLAN.dest] end
  if not d and r then d = sqrt((r.x - S.x) ^ 2 + (r.z - S.z) ^ 2); if S.onGround and d < 4000 then r, d = nil, nil end end      -- (parked at the destination: no trip yet)
  local g = S.y - CFG.gearOffset - (S.ra or 0); local y0 = FR.autoCrz(0, r, true); local top = (AIR.ceil or CFG.ceiling or 230) - 20
  local room = d and max(d - 9000 * (FR.sv or 1) ^ 2, 0); local vc = max(CFG.Vclb, 10)
  local function vel(y)      -- nil = so thin that hardly anything is left between the lowest speed and the top speed
    local p = pressAt(y); local lo = FR.vAt(FR.aLim(), p); local v = max(min(FR.vAt(CFG.alphaCrz or -2, p) / 1.03, CFG.Vmo), CFG.Vcrz); if FR.prop then v = min(v, 0.96 * (FR.propV(p) or 0)) end; return v >= lo * 1.06 and v or nil end
  local function up(y) return max(0, y - (S.onGround and g or S.y)) / math.tan(rad(CFG.climbFpa * 0.8)) end
  local function time(y, v) return up(y) * (1 / vc - 1 / v) + (room or 0) / v end
  local by, bv = y0, vel(y0); if not bv then return end
  for y = math.ceil(y0 / 5) * 5, top, 5 do
    local v = vel(y); if not v or room and up(y) + max(0, y - (r and r.elev or g)) / math.tan(rad(CFG.descFpa)) > 0.7 * room then break end
    if v > bv + 0.4 then by, bv = y, v end
  end
  local v1 = vel(y0); if room and time(y0, v1) - time(by, bv) < 5 then by, bv = y0, v1 end      -- (not worth the climb)
  local yc = PLAN.crz or CFG.crzAlt or 140; local v0 = FR.spdOf("vCrz") or FR.set.fast and vel(yc) or max(CFG.Vcrz, FR.vAt(FR.aLim(), pressAt(yc)))
  return { y = by, v = bv, v0 = v0, dt = room and max(0, time(yc, v0) - time(by, bv)) or nil, vmo = bv >= CFG.Vmo - 0.5 }
end
function FR.fastSay(q) local s = q.dt and FR.rt(q.dt); return ("CRUISE Y %d: %d m/s%s%s"):format(q.y, round(q.v), q.dt and q.dt >= 5 and (", %d:%02d FASTER"):format(floor(s / 60), floor(s % 60)) or "", q.vmo and "" or q.dt and ". SHORT TRIP" or "") end
function FR.bestRwy(apt, only)      -- the direction in which the plane is on the ground soonest, and never one it must not or cannot use
  local l, best, bid = {}, 1e10, nil
  for id, r in pairs(AIRPORTS) do if r.apt == apt and (not only or id == only[1] or id == only[2]) then l[#l + 1] = id end end
  table.sort(l)
  for _, id in ipairs(l) do
    local r = AIRPORTS[id]; local sc = (S.onGround and sqrt((r.x - S.x) ^ 2 + (r.z - S.z) ^ 2) < 4000) and (r.ex and r.len and round(abs((S.x - r.x) * (r.ez - r.z) - (S.z - r.z) * (r.ex - r.x)) / max(r.len, 1) / 10) / 1000 or 0) or FR.wayTo(id)      -- (standing there: the runway it is nearest to)
    if FR.noUse(id) then sc = sc + 1e8 elseif FR.unkR(r) then sc = sc + 4000 end      -- rather the side it knows
    if sc < best then best, bid = sc, id end
  end
  return bid or l[1]
end
function FR.terrSet()      -- the terrain line was set: saved, the way is made again, and what it means
  saveT("/terrain.txt", FR.terr); FR.aptT = nil; if M.phase == "AIR" and PLAN.dest and not S.onGround then FR.destNew = true end
  return FR.terrSay()
end
function FR.terrSay()
  local top = tonumber(FR.terr.top); if not top then return "FLAT LAND: NO MSA" end
  local m, thin = FR.msa(); local hi, id = top, nil
  for k, r in pairs(AIRPORTS) do if not r.tmp and (r.elev or 0) > hi then hi, id = r.elev, k end end      -- (a runway stands on ground that is higher than that)
  if id then return "TERRAIN LINE " .. top .. " IS BELOW RUNWAY " .. id .. " AT Y " .. round(hi) end
  if thin then return "MSA " .. m .. ": TOO HIGH FOR THIS AIR. AVOID THE PEAKS" end
  return "TERRAIN LINE " .. top .. ": MSA " .. m .. ", FLIES AT " .. round(FR.terrFloor()) .. " OR HIGHER"
end
function FR.legNext()      -- the next landing becomes the destination; gives back what is wrong
  local L = FR.legs(); local here = FR.aptOf(PLAN.dest)
  while L[1] == here and here do table.remove(L, 1) end
  if not L[1] then PLAN.legs = nil; savePlan(); return "NO FURTHER LANDING" end
  local id = FR.bestRwy(L[1]); if not id then return "NO RUNWAY AT " .. L[1] end
  local r = AIRPORTS[id]
  PLAN.dest, PLAN.wps, PLAN.crz = id, {}, FR.autoCrz(sqrt((r.x - S.x) ^ 2 + (r.z - S.z) ^ 2), r)
  L.at = table.remove(L, 1); if #L == 0 then PLAN.legs = nil end
  savePlan()
end
function FR.legWait(why)
  local L = FR.lg or {}; FR.lg = { why = why, apt = FR.aptOf(PLAN.dest), from = L.from, sink = L.sink }; msg("NOT FLYING ON: " .. why)
end
-- the plane stands after a landing (arr) or a stopped takeoff
function FR.legArr(arr)
  local run, no, auto = FR.lgRun, FR.lgNo, FR.lgAuto; FR.lgRun, FR.lgNo, FR.lgAuto = nil, nil, nil
  if not arr and not FR.trip then if auto then FR.legWait("THE TAKEOFF WAS STOPPED") end; return end
  if #FR.legs() == 0 then return end
  local T, U = FR.last or {}, FR.fuel; local from = FR.aptOf(PLAN.dest)
  if arr then if T.dest and T.dest ~= PLAN.dest then return end      -- another trip was chosen while it was rolling out
  else
    no = no or "THE LANDING WAS NOT NORMAL"
    local id = rwyUnder(40, 40); if FR.aptOf(id) ~= from then FR.legWait(no); return end      -- not where it wanted to go: the trip stays as it is
  end
  if not run then no = "THE COMPUTER RESTARTED"
  elseif FR.deadN > 0 then no = "AN ENGINE STOPPED IN FLIGHT"
  elseif no then
  elseif U.low or U.said then no = "FUEL IS LOW: FILL UP FIRST"
  elseif not T.sink then no = "THE LANDING WAS NOT MEASURED"
  elseif T.sink >= 3 then no = "HARD LANDING: CHECK THE PLANE"
  elseif max(T.side or 99, FR.roX or 0) > 12 then no = "LANDED FAR FROM THE MIDDLE" end
  local rec = FR.st.rec
  local e = FR.legNext(); if e then if #FR.legs() > 0 then msg("NOT FLYING ON: " .. e) end; return end
  FR.lg = { left = 30, new = true, apt = FR.aptOf(PLAN.dest), from = from, sink = T.sink, kg = rec and rec.kg }      -- kg: the weight before this landing; much less now = something broke off
  if no then FR.legWait(no) end
end
-- everything that speaks against going on now: what the TAKE OFF button checks, what its page warns of, and what only an eye would see.
-- Second value: it may be over in a moment
function FR.legWhy()
  local id = PLAN.dest; local rw, apt = id and AIRPORTS[id], FR.aptOf(id)
  if not rw then return "NO RUNWAY THERE" end
  if M.phase ~= "PARKED" or not S.onGround or S.V > 0.5 or FR.wasAir then return "THE PLANE WAS MOVED" end
  if FR.noUse(id) then return "CANNOT LAND AT " .. apt end
  if not (FR.terr and FR.terr.kind) then return "SAY HOW HIGH THE LAND IS" end
  local rid, _, rem = rwyUnder(15, 15)      -- on a runway of known length, and along it
  if FR.vt and FR.vt.wants() then      -- (straight up: no runway needed)
  elseif not rid then return "RUNWAY AHEAD IS NOT KNOWN"
  elseif not FR.toPick(rem) then return "RUNWAY AHEAD TOO SHORT" end
  local tot, burn = FR.fuelAll(), FR.fuelB()
  if tot and burn and burn > 0 then
    local d, x, z = 0, S.x, S.z
    for _, w in ipairs(PLAN.wps) do d = d + sqrt((w.x - x) ^ 2 + (w.z - z) ^ 2); x, z = w.x, w.z end
    d = (#PLAN.wps == 0) and FR.wayTo(id) or d + sqrt((rw.x - x) ^ 2 + (rw.z - z) ^ 2) + 2 * APP(rw).ifDist
    if tot / burn * (CFG.Vcrz or 85) * 0.9 < 1.3 * d then return "FUEL MAY NOT REACH " .. apt end
  end
  local w = FR.toDry()
  if w then
    if w:find("^STILL WAITING: ") then return w:sub(16, 46), "TRAFFIC" end      -- (an add-on: another aircraft is on the runway or about to land)
    if w:find("^STILL") then return "STILL CHECKING THE PLANE", true end
    return (w:find("^NO CONTROL") and "THE CONTROLS HAVE NO POWER") or (w:find("^T/O") and "RUNWAY AHEAD TOO SHORT") or (w:find("^HILL") and "THE HILL AHEAD IS TOO HIGH")
      or (w:find("^NO TAKEOFF") and "NO TAKEOFF ALLOWED THIS WAY") or (w:find("^AIR TOO") and "AIR TOO THIN AT " .. apt) or w:gsub("[:.].*", ""):sub(1, 31)
  end
  if FR.st.s == "CHECKING" then return "STILL CHECKING THE PLANE", true end
  local a, b = FR.lg and FR.lg.kg, FR.st.rec and FR.st.rec.kg
  if a and b and abs(b / a - 1) > 0.03 then return "PLANE WAS CHANGED" end
  if FR.st.s ~= "OK" then return "SOMETHING IS WRONG: SEE FLY" end
  if FR.unk(PLAN.dest) and FR.unkOk ~= PLAN.dest then return "HILLS BEFORE " .. PLAN.dest .. "?" end
  if LEVER and (LV.state or 0) > 0 then return "THRUST LEVER IS NOT AT ZERO", true end
end
function FR.legGo()      -- the takeoff itself: at zero, or by GO NOW
  local L = FR.lg; if not (L and L.left) then return end
  if L.new then return "WAIT UNTIL IT STANDS STILL" end
  local why, soon = FR.legWhy()
  if why then if not soon then FR.legWait(why) end; return why end
  FR.startAuto()
  if M.phase == "TAKEOFF" or FR.vt and FR.vt.on then FR.lgAuto = true else FR.legWait(tostring(M.msg):gsub("[:.].*", ""):sub(1, 31)) end
end
function FR.legTick()
  if PLAN.legs and #FR.legs() == 0 then PLAN.legs = nil; savePlan() end
  local L = FR.lg; if not L then return end
  if M.phase == "TAKEOFF" or not S.onGround or FR.aptOf(PLAN.dest) ~= L.apt then FR.lg = nil; return end      -- gone, or another destination was picked
  if not L.left then return end
  local dt = clamp(S.clk - (L.t or S.clk), 0, 2); L.t = S.clk
  if L.new and S.V > 0.5 and M.phase == "PARKED" then return end
  local why, soon = FR.legWhy()
  if why and not soon then FR.legWait(why); return end
  if next(keysNow()) then FR.legWait("YOU TOUCHED THE CONTROLS"); return end
  if L.new then L.new = nil; msg("NEXT LANDING: " .. L.apt) end
  L.soon = why
  if S.clk - (FR.lgSeen or -99) > 3 then return end      -- it only counts while the screen shows it
  local was = L.left; L.left = max(why and min(was, 10) or 0, was - dt)      -- the last ten seconds only when everything is known to be good
  if why and L.left <= 10 then L.held = (L.held or 0) + dt; if L.held > (soon == "TRAFFIC" and 900 or 90) then FR.legWait(why) end; return end
  if was > 10 and L.left <= 10 or L.held then L.held = nil; msg("TAKING OFF IN 10 S: " .. L.apt) end
  if L.left <= 0 then FR.legGo() end
end
function FR.legRename(old, new)      -- an airport got another name, or was deleted (new = nil)
  FR.aoAll("rename", old, new)
  local L = PLAN.legs; if type(L) ~= "table" then return end
  if L.at == old then L.at = new end
  for i = #L, 1, -1 do if L[i] == old then if new then L[i] = new else table.remove(L, i) end end end
  savePlan()
end
function FR.leg(what, v)      -- gives back words when it cannot
  local L, G = FR.legs(), FR.lg
  if what == "add" then
    if not PLAN.dest then return "LEG: NO DESTINATION" end
    if not FR.bestRwy(v) then return "LEG: NO RUNWAY AT " .. tostring(v) end
    if (L[#L] or FR.aptOf(PLAN.dest)) == v then return "LEG: IT LANDS THERE ANYWAY" end
    if #L >= 5 then return "LEG: FIVE ARE THE MOST" end
    L[#L + 1] = v; L.at = FR.aptOf(PLAN.dest); PLAN.legs = L; savePlan()
  elseif what == "del" and L[tonumber(v) or 0] then
    table.remove(L, tonumber(v)); if #L == 0 then PLAN.legs = nil end
    for i = #L, 1, -1 do if L[i] == (L[i - 1] or L.at) then table.remove(L, i) end end      -- the same place twice in a row
    if #L == 0 then PLAN.legs = nil end; savePlan()
  elseif what == "clr" then PLAN.legs = nil; savePlan()
  elseif what == "next" then if M.phase ~= "PARKED" then return "LEG: ONLY WHEN PARKED" end; return FR.legNext()
  elseif what == "go" then return FR.legGo()
  elseif what == "wait" and G and G.left then G.left = min(G.left + 60, 600)
  elseif what == "stop" and G and G.left then FR.lg = { why = "YOU STOPPED IT", apt = G.apt, from = G.from, sink = G.sink } end
end
local function cmd(line)
  FR.wake(); FR.appC = nil
  local a = {}
  for w in line:gmatch("%S+") do a[#a + 1] = w end
  local c = (a[1] or ""):lower()
  local n2, n3 = tonumber(a[2]), tonumber(a[3])
  -- coming down with too little thrust there is no other place to go to: a new route turned the last hundred metres into a bank
  if FR.em and not S.onGround and FR.emNo[c] and (c ~= "ga" or not FR.emOk or FR.emOk == 0) then msg("NOT NOW: LANDING STRAIGHT AHEAD"); return end
  if FR.ao and #FR.ao.list > 0 and FR.aoAll("cmd", c, a, line) then return end
  if FR.vt and FR.vt.cmd(c, a) then return end
  if c == "auto" then FR.startAuto(a[2] == "force")
  elseif c == "to" or c == "takeoff" then
    if S.onGround then M.auto = false end      -- (in flight it only answers "not on ground": it must not call off the landing)
    startTakeoff(a[2] == "force")
    if a[2] == "free" and M.phase == "TAKEOFF" then M.altSel = max(FR.autoCrz(8000), M.depHill and min(M.depHill.h + 40, (AIR.ceil or CFG.ceiling or 230) - 5) or 0) end      -- no trip: straight ahead up to this height, then it waits for orders
  elseif c == "rto" then      -- the button STOP TAKEOFF: like the lever, and only while there is runway left to stop on
    if M.phase ~= "TAKEOFF" or not S.onGround then msg("NOT ON THE TAKEOFF ROLL")
    elseif M.rotate and not FR.first or not FR.canStop() then msg("TOO LATE TO STOP: IT TAKES OFF") else FR.stopTO("BUTTON") end
  elseif c == "ctlchk" then FR.chkStart()
  elseif c == "controls" then msg(FR.ctCmd(a))
  elseif c == "autofix" then      -- autofix on | off
    msg((a[2] == "on" or a[2] == "off") and FR.setFix(a[2] == "on") or "AUTO-FIX FOR REVERSED CONTROLS: " .. (FR.set.fix and "ON" or "OFF"))
  elseif c == "parts" then      -- parts ok: the plane was changed on purpose, take it as it is now
    if a[2] == "ok" and M.phase == "PARKED" then FR.stKeep(true); FR.notes = {}; msg("NOTED: THIS IS HOW THE PLANE IS NOW") else msg("PARTS OK: ONLY WHEN PARKED") end
  elseif c == "tune" then msg(FR.tuneStart())
  elseif c == "ga" then goAround()
  elseif c == "kick" then
    if M.phase ~= "AIR" or not M.ap or S.ra < 60 or abs(S.roll) > 5 then msg("RUDDER TEST: LEVEL FLIGHT ABOVE 60 M ONLY")
    else FR.kick = { t = S.clk, a = clamp(n2 or 0.5, 0.1, 1) }; msg("RUDDER TEST") end
  elseif c == "drill" then      -- drill ENGINE [SECONDS]
    local i = tonumber(a[2])
    if a[2] == "off" then if FR.drill then FR.drill.over = true end
    elseif FR.set.noEng then msg("NO DRILL: THE ENGINE CHECK IS OFF")
    elseif FR.prop then msg("NO DRILL: PROPELLERS ARE NOT STOPPED IN FLIGHT")      -- (they show no thrust: it could not be told from a real failure)
    elseif not i or not ENG[i] or #ENG < 2 then msg("DRILL: ENGINE 1-" .. #ENG)
    elseif M.phase ~= "AIR" or S.ra - FR.hillOver() < 60 then msg("DRILL: ONLY 60 M ABOVE THE HIGHEST GROUND")
    elseif (FR.deadN or 0) > 0 then msg("DRILL: NOT NOW, AN ENGINE IS OUT")
    elseif M.liftT or M.gaT then msg("DRILL: NOT WHILE CLIMBING OUT")
    else FR.drill = { i = i, till = S.clk + clamp(tonumber(a[3]) or 15, 3, 600) }; thrOut[i] = -1; msg("DRILL: ENGINE " .. i .. " OFF") end
  elseif c == "man" then      -- man: on in the air, on the ground on and off | man on | man off
    local off = a[2] == "off" or a[2] ~= "on" and S.onGround and FR.mn
    if off and not S.onGround then if M.ap then msg("AUTOPILOT IS ON") else FR.cmd("ap hdg"); FR.cmd("ap alt " .. round(S.y)); if PLAN.dest and AIRPORTS[PLAN.dest] then FR.cmd("auto") end end
    else local e = FR.manual(not off); if e then msg(e) end end
  elseif c == "landhere" then msg(FR.lhSet(a[2], tonumber(a[3])))      -- landhere | y 70 | by 5 | off
  elseif c == "park" or c == "taxi" then
    if not S.onGround then msg(c:upper() .. ": ON GROUND ONLY")
    elseif c == "taxi" and M.phase == "ROLLOUT" then if FR.roTaxi() then FR.roEnd(true) else msg(("TAXI: ONLY BELOW %d M/S"):format(CFG.taxiVmax)) end
    elseif c == "park" then M.phase = "PARKED"; M.athr = "OFF"; M.thrMan = 0
    else FR.mn = nil; M.phase = "TAXI" end
  elseif c == "leg" then local e = FR.leg(a[2], a[3]); if e then msg(e) end      -- leg add APT | del N | clr | next | go | wait | stop
  elseif c == "drive" then FR.drive(a[2])      -- drive go | -1 | 0 | 1 | stop
  elseif c == "rate" then      -- rate 3 : climb and sink at 3 m/s at most to the height set by hand; rate auto
    M.rate = n2 and M.vert == "ALT" and clamp(n2, 0.5, FR.ov("vs") and max(20, S.V / 2) or 20) or nil; M.rateA = nil
    if a[2] == "fpa" and M.vert == "ALT" then M.rateA = n3 and clamp(n3, 0.5, FR.ov("vs") and 30 or 10) end      -- the same as an angle: rate fpa 3
    msg("CLIMB RATE " .. (M.rate or M.rateA and M.rateA .. " DEG" or "AUTO"))
  elseif c == "ap" then
    local m = (a[2] or ""):lower(); local v = n3
    M.ap = true
    local arm = tonumber(a[4])        -- ap vs 5 180 : climb at 5 m/s and level off at 180
    do local e = (m == "alt" and FR.lowSay(v or S.y)) or ((m == "vs" or m == "fpa") and FR.lowSay(arm)); if e and not S.onGround then msg(e) end end
    if m == "hdg" and M.phase == "FLARE" then msg("TOO LATE: IT LANDS"); return end
    if m == "hdg" and M.phase == "APPROACH" then
      M.phase = "AIR"; M.auto = false; M.apprArmed = false; FR.syW, FR.syOn = nil, nil; setFlap(CFG.flapTO); if S.ra < 60 then M.gaGndT = now(); M.gaT = now(); FR.gaAt = S.clk; FR.upF = true end
      M.vert = "ALT"; M.altSel = round(max(S.y, groundY + CFG.gearOffset + 80, FR.terrFloor() or -1e9)); M.altArm = nil; msg("APPROACH LEFT: HEADING AND HEIGHT HELD")
    end
    if m == "hdg" then M.lat = "HDG"; M.hdgSel = (v or round(S.hdg)) % 360
    elseif m == "alt" then M.vert = "ALT"; M.altSel = v or round(S.y); M.altArm = nil
    elseif m == "vs" then M.vert = "VS"; M.vsSel = clamp(v or 0, FR.ov("vs") and -max(15, S.V / 2) or -15, FR.ov("vs") and max(20, S.V / 2) or 20); M.altArm = arm
    elseif m == "fpa" then M.vert = "FPA"; M.fpaSel = clamp(v or 0, FR.ov("vs") and -30 or -8, FR.ov("vs") and 30 or 12); M.altArm = arm
    elseif m == "on" then
      if S.onGround then M.ap = false; msg("AUTOPILOT: NOT ON THE GROUND")
      else M.lat = "HDG"; M.hdgSel = round(S.hdg) % 360; M.vert = "ALT"; M.altSel = round(S.y); M.altArm = nil; msg("AUTOPILOT ON: HOLDING HEADING AND HEIGHT") end
    elseif m == "off" then if S.onGround then M.ap = false; M.auto = false; M.lat = "MAN"; M.vert = "MAN"; M.hold = nil; msg("AUTOPILOT OFF") elseif FR.hands() then FR.mlTake() else M.ap = true; msg("NO TYPEWRITER: NOBODY COULD STEER") end
    elseif m == "vnav" then M.vert = "VNAV"; FR.armLanding() end
    if M.athr == "OFF" and not S.onGround then M.athr = "SPD"; M.spdSel = round(S.V) end
  elseif c == "lnav" then if M.lat ~= "LNAV" then resumeRoute() end; M.lat = "LNAV"; M.ap = true
    -- after hand flying nothing holds the height: take the height of the route as well
    if M.vert == "MAN" and not S.onGround then M.vert = "VNAV"; M.athr = "SPD"; M.spdSelMode = false end
    FR.armLanding()
  elseif c == "vnav" then if M.lat ~= "LNAV" then resumeRoute(); M.lat = "LNAV" end; M.vert = "VNAV"; M.athr = "SPD"; M.spdSelMode = false; M.ap = true
    FR.armLanding()
  elseif c == "sound" then FR.set.sound = (a[2] ~= "off"); saveT("/apset.txt", FR.set); FR.spk = nil; FR.play("info")
    msg(FR.set.sound and (FR.spk and "SOUND ON" or "SOUND ON - NO SPEAKER FOUND") or "SOUND OFF")
  elseif c == "flap" and a[2] == "test" then
    if not CFG.surfaces.flap then msg("NO LANDING FLAPS") else LEARN.fl, FR.lfK, FR.lfBad, FR.lfN, FR.set.flL = nil, nil, nil, nil, nil; saveT("/fms_learn.txt", LEARN); saveT("/apset.txt", FR.set); FR.appC = nil; msg("FLAPS WILL BE TRIED IN THE NEXT LEVEL FLIGHT") end
  elseif c == "flap" and a[2] == "ldg" then      -- how far they go down for landing: 0 = up, 1 = half, else as measured
    FR.set.flL = (a[3] == "0" or a[3] == "1") and tonumber(a[3]) or nil; saveT("/apset.txt", FR.set); FR.appC = nil; if M.phase == "AIR" and PLAN.dest and not S.onGround then FR.destNew = true end
    msg("LANDING FLAPS " .. (FR.set.flL == 0 and "UP" or FR.set.flL == 1 and "HALF" or "FULL"))
  elseif c == "flap" then
    M.flapOvr = tonumber(a[2]); FR.flapEz = a[3] == "ez" or nil; msg("FLAP " .. (M.flapOvr or "AUTO"))
  elseif c == "dir" then
    local idx = tonumber(a[2])
    if not idx then for i, w in ipairs(PLAN.wps) do if w.name == a[2] then idx = i end end end
    if S.onGround then msg("DIR: NOT IN FLIGHT"); return end
    M.hold = nil; M.desCap = nil; if idx and PLAN.wps[idx] and PLAN.wps[idx].hold and PLAN.wps[idx].hold.area and FR.arM then local k = FR.arKey(PLAN.wps[idx]); if FR.arM[k] and FR.arM[k].done then FR.arM[k] = nil end end
    if a[2] == "FAF" or (a[2] and a[2] == PLAN.dest) then resumeRoute("faf")
    elseif idx and PLAN.wps[idx] then FR.hmSl = true; buildRoute(S.x, S.z, idx); FR.hmSl = nil
    else msg("DIR: NOT IN F-PLN"); return end
    M.lat = "LNAV"; M.vert = "VNAV"; M.athr = "SPD"; M.ap = true; M.auto = true
    if M.phase ~= "APPROACH" then M.phase = "AIR" end
    msg("DIR " .. tostring(a[2]))
  elseif c == "appr" then M.apprArmed = true; msg("APPR ARMED")
  elseif c == "reroute" then
    -- fly the (new) plan from waypoint N (default 1), starting at the present position
    if S.onGround then msg("REROUTE: NOT IN FLIGHT"); return end
    M.hold = nil; M.desCap = nil; local lo = FR.mlOn() and S.ra < 60
    FR.hmSl = true; buildRoute(S.x, S.z, tonumber(a[2]) or 1); FR.hmSl = nil
    M.lat = "LNAV"; M.ap = true
    if M.phase == "APPROACH" or M.phase == "FLARE" or lo then M.phase = "AIR"; M.gaGndT = now(); setFlap(CFG.flapTO); if S.ra < 60 then M.gaT = now(); FR.gaAt = S.clk; FR.upF = true end end   -- leaving the approach (from low down as a go-around: it banked 35 degrees 10 m above the ground)
    if M.vert == "GS" or M.vert == "FLARE" then M.vert = "VNAV" end
    M.apprArmed = false
  elseif c == "hold" then
    if a[2] == "here" then
      -- circle at the present position (not a plan waypoint): fix 800 m ahead, inbound = present track,
      -- present altitude. Afterwards guidance carries on with the leg that was active - never back to an earlier point
      local cur = ROUTE[legIdx]
      if S.onGround or M.phase == "APPROACH" or M.phase == "FLARE" then msg("HOLD: NOT NOW")
      elseif (S.ra or 0) < 15 then msg("TOO LOW TO HOLD")
      elseif M.hold or (cur and cur.kind == "hold" and M.lat == "LNAV") then msg("ALREADY HOLDING")
      else
        FR.hmAsk = (a[3] == nil or a[3] == "ask") and M.lat == "LNAV"; if M.lat ~= "LNAV" then resumeRoute(); M.lat = "LNAV" end
        local t = rad(S.trk)
        local hx, hz, hc = S.x + sin(t) * 800, S.z - cos(t) * 800, round(S.trk) % 360
        local nx, rw, lt = ROUTE[legIdx], PLAN.dest and AIRPORTS[PLAN.dest], 12      -- 12 s straights: nearly a circle
        local ch = max(S.y, groundY + 80, FR.terrFloor() or -1e9)                       -- from lower down it climbs first
        if rw and nx and (nx.kind == "faf" or nx.kind == "rwy") then
          -- already heading down the final: circle ON the final (fix on the centreline, inbound = runway course, at
          -- least 2.5 km before the FAF), so that leaving the circle means being lined up with the runway
          local dx, dz = rwyDir(rw)
          local sAl = min((hx - rw.x) * dx + (hz - rw.z) * dz, -(APP(rw).fafDist + 2500))
          hx, hz, hc = rw.x + dx * sAl, rw.z + dz * sAl, round(rw.crs) % 360; lt = 60
        end
        local h = { x = hx, z = hz, name = "CIRCLE", kind = "hold",
          hold = { crs = hc, turn = (a[3] == "L") and "L" or "R", legT = lt, alt = round(ch) } }
        if FR.hmId then local ok, B, q, same = pcall(FR.hmPlace, h.hold.turn == "L" and -1 or 1, ch, hx, hz, hc, lt); if ok and FR.hmAsk and (not B or q < 12) and (FR.hmSee or 0) >= 25 then msg("NO ROOM TO CIRCLE HERE: GOING ON"); return end      -- (between known peaks: where the whole circle is clear)
          if ok and B and not same then h.x, h.z = B[1], B[2]; h.hold.crs = round(B[3]) % 360; h.hold.turn = B[4] < 0 and "L" or "R"; h.hold.legT = 12 elseif not ok then FR.hmErr = B; FR.hmQuick = nil end end
        if #ROUTE < 2 or legIdx > #ROUTE then ROUTE = { { x = S.x, z = S.z, name = "PPOS", kind = "ppos" } }; legIdx = 2 end
        table.insert(ROUTE, legIdx, h)
        table.insert(ROUTE, legIdx, { x = S.x, z = S.z, name = "PPOS", kind = "ppos" })
        legIdx = legIdx + 1
        M.ap = true
        if M.vert == "GS" or M.vert == "FLARE" or M.vert == "MAN" or FR.rsAt and M.vert == "ALT" then M.vert = "VNAV" end      -- (just restarted: nobody chose that height, and with it it never landed)
        if FR.rsAt then M.auto = true end
        if M.athr == "OFF" then M.athr = "SPD"; M.spdSel = round(S.V) end
        msg("HOLD HERE")
      end
    elseif a[2] == "exit" then
      local cur = ROUTE[legIdx]
      if FR.holdLast() and M.hold then msg("NOTHING COMES AFTER THIS: TAP DIVERT")
      elseif M.hold then M.holdExit = true; msg("HOLD: EXIT AT FIX")
      elseif cur and FR.arRec(FR.arCur()) then local r = FR.arCur(); FR.arRec(r).done = true; FR.hmSl = true; buildRoute(S.x, S.z, r.pi); FR.hmSl = nil; msg("AREA STOPPED")
      elseif cur and cur.kind == "hold" and ROUTE[legIdx + 1] then table.remove(ROUTE, legIdx); msg("HOLD CANCELLED")
      elseif cur and cur.kind == "hold" then
        table.remove(ROUTE, legIdx); M.lat = "HDG"; M.hdgSel = round(S.trk) % 360; msg("HOLD CANCELLED")
      end
    elseif a[2] == "resume" then M.holdExit = false; msg("HOLD RESUMED")
    elseif a[2] == "turn" or a[2] == "leg" or a[2] == "laps" or a[2] == "alt" or a[2] == "orb" then      -- the circle that is being flown: hold turn L | leg 60 | laps 3 | alt 150
      local cur = ROUTE[legIdx]; local h = cur and cur.hold
      if not M.hold or not h then msg("HOLD: NOT NOW"); return end
      if a[2] == "turn" then h.turn = (a[3] == "L") and "L" or "R"
      elseif a[2] == "leg" then h.legT = clamp(n3 or 12, 5, 300); h.legD = nil
      elseif a[2] == "orb" and n3 and not h.orb and select(2, FR.orbTop(cur, max(n3, S.gs * S.gs / (11 * math.tan(rad(max(CFG.maxBank - 3, 5))))))) then msg("THAT CIRCLE IS BLOCKED: STAYS ON THE OLD ONE"); return
      elseif a[2] == "orb" then h.orb = n3 and clamp(round(n3), 50, 30000) or nil
      elseif a[2] == "laps" then h.laps = n3 and M.hold.lap + max(1, round(n3)) or nil
      else h.alt = n3 and round(n3) or nil end
      -- in the plan the rounds count from the start again (after three rounds "2 more" was kept as 5)
      for _, w in ipairs(PLAN.wps) do if cur.id and w.id == cur.id and not (w.hold and w.hold.area) then
        w.hold = { orb = h.orb, crs = h.crs, turn = h.turn, legT = h.legT, legD = h.legD, alt = h.alt, laps = h.laps and max(1, h.laps - M.hold.lap) }; if h.laps then h.laps = w.hold.laps; M.hold.lap = 0; M.hold.said = nil end; savePlan() end end
      msg(a[2] == "alt" and h.alt and FR.lowSay(h.alt) and "HOLD NOT BELOW MSA: AT " .. round(FR.terrFloor()) or "HOLD CHANGED") end
  elseif c == "spd" then
    if a[2] == "man" or a[2] == "managed" then M.spdSelMode = false else local e = FR.ov("spd") and n2 and FR.over("spd", n2); if e then msg(e); return end; M.spdSel = FR.rkClamp("spd", n2 or M.spdSel); M.spdSelMode = true end
    M.athr = "SPD"
  elseif c == "athr" then M.athr = (a[2] == "off") and "OFF" or "SPD"; if M.athr == "OFF" then M.thrMan = S.onGround and 0 or thrCmd else M.spdSel = round(S.V) end
  elseif c == "thr" then M.athr = "OFF"; M.thrMan = clamp(n2 or 0, 0, 1); if FR.mn and M.phase == "PARKED" and M.thrMan > 0 then M.lvUp = M.thrMan end
  elseif c == "crz" and a[2] == "fast" then      -- the altitude of the highest speed, and that speed
    local q = FR.fastCrz(); if not q then msg("WEIGHT NOT KNOWN YET") else
      local t = FR.fastSay(q); PLAN.crz = q.y; savePlan(); FR.set.fast, FR.set.vCrz = true, nil; saveT("/apset.txt", FR.set); msg(t) end
  elseif c == "crz" then PLAN.crz = n2 or PLAN.crz; savePlan()
    if n2 and FR.lowSay(n2) then local m, thin = FR.msa(); msg(thin and FR.terrSay() or "CRUISE " .. round(n2) .. " IS BELOW MSA " .. m .. ": FLIES AT " .. round(FR.terrFloor())) end
  elseif c == "dest" then
    local r = AIRPORTS[a[2]]
    if r and FR.ov("land") and a[3] ~= "force" and not FR.rkOn(r) then local w = FR.noUse(a[2]); if w then local e = FR.ask("land" .. a[2], w); if e then msg(e); return end; FR.rkAdd(a[2]); a[3] = "force" end end
    if not r then msg("unknown rwy")
    elseif M.phase == "FLARE" or (M.phase == "ROLLOUT" and M.td) then msg("LANDING - DEST LOCKED")
    elseif r.app and r.app.noLdg and a[3] ~= "force" then msg("NO LANDING ON " .. a[2] .. (r.app.note and (": " .. r.app.note) or ""))
    elseif not S.onGround and FR.hmWall(a[2]) then return      -- (the old destination stays)
    else
      -- in flight the route has to follow: without this the plane flew on to the old runway while the approach used the new one
      local nw = PLAN.dest ~= a[2] and not S.onGround; if nw then FR.destNew = true end
      PLAN.dest = a[2]; savePlan()
      if nw and FR.askH and ROUTE[legIdx] == FR.askH then M.hold, M.holdExit, FR.hmHeld, FR.hmSt, FR.askH = nil, false, nil, nil, nil end
      local A = APP(r); FR.tsK = A.tooShort and a[2] or nil
      msg(A.nfBad and ("DEST " .. a[2] .. ": NO-FLY ZONE " .. r.app.nfN .. " BEFORE IT") or A.obsBad and not FR.hmPass(r, A) and ("DEST " .. a[2] .. ": HILL NOT CLEARED!") or ("DEST " .. a[2] .. (nw and M.hold and not M.holdExit and ": EXIT HOLD TO GO THERE" or r.app and r.app.note and (" - " .. r.app.note) or "")))
    end
  elseif c == "land" and (a[2] == "flat" or a[2] == "hills" or a[2] == "mountains") then      -- the one question about the world
    local sea = FR.world and FR.world.sea or 63
    FR.terr.kind = a[2]; FR.terr.top = (a[2] == "hills" and sea + 100) or (a[2] == "mountains" and min((FR.world and FR.world.top or 320) > 320 and sea + 290 or sea + 256, (FR.world and FR.world.top or 320) - 1)) or nil      -- (peaks of biome mods reach the top of the world: 319 were met in flight)
    FR.terr.auto = FR.terr.top and true or nil; msg(FR.terrSet())
  elseif c == "hill" then      -- hill APT/NN X Y Z (a top, as F3 shows it) | hill APT/NN no
    local id = (a[2] or ""):upper(); local r = AIRPORTS[id]
    if r and a[3] == "no" then msg(FR.hillNone(id)) else msg((FR.hillTop(id, n3, tonumber(a[4]), tonumber(a[5])))) end
  elseif c == "zone" then msg(FR.nfCmd(a))
  elseif c == "terrain" then      -- the terrain line: terrain 350 (or: terrain line 350) = no ground on this server is higher than Y 350; terrain off
    local w = a[2] == "line" and a[3] or a[2]; local v = tonumber(w)
    if not v and w ~= "off" and w ~= "flat" then msg(FR.terr.top and "TERRAIN LINE " .. FR.terr.top .. ", MSA " .. FR.msa() or "TERRAIN LINE: NOT SET. TYPE terrain 350"); return end
    v = v and clamp(round(v), -64, 2000)
    FR.terr.auto = nil; FR.terr.top = v; FR.terr.kind = not v and "flat" or v - (FR.world and FR.world.sea or 63) > 110 and "mountains" or "hills"
    msg(FR.terrSet()); if FR.hmT and v then FR.hmLn = nil; pcall(FR.hmLine); if FR.terr.top ~= v then msg("THE MAP SHOWS GROUND UP TO " .. FR.terr.top .. ": LINE RAISED, MSA " .. FR.msa()) end end
  elseif c == "radar" then
    if M.phase ~= "PARKED" then msg("RADAR SEARCH: ONLY PARKED") else msg("LOOKING FOR RADARS"); FR.radarWant = true end
  elseif c == "ground" and a[2] == "clear" then FR.map, FR.mapN, FR.mapDirty = {}, 0, nil; FR.mapDel(); msg("GROUND HEIGHTS FORGOTTEN")
  elseif c == "ground" and (a[2] == "on" or a[2] == "off") then msg(FR.setGround(a[2] == "on"))
  elseif c == "flightlog" then      -- flightlog on | off | delete
    msg(a[2] == "delete" and FR.logClear() or (a[2] == "on" or a[2] == "off") and FR.setLog(a[2] == "on") or ("FLIGHT LOG %s, %d KB"):format(FR.set.log and "ON" or "OFF", math.ceil(FR.logSize() / 1000)))
  elseif c == "learning" then      -- learning on | off
    msg((a[2] == "on" or a[2] == "off") and FR.setLrn(a[2] == "on") or "LEARNING IS " .. (FR.set.noLrn and "OFF" or "ON"))
  elseif c == "final" then      -- final longer | same
    msg((a[2] == "longer" or a[2] == "same") and FR.setGrow(a[2] == "longer") or "AFTER A MISS: " .. (FR.set.ifG and "A LONGER FINAL" or "THE SAME FINAL AGAIN"))
  elseif c == "times" then      -- times real | game
    msg((a[2] == "real" or a[2] == "game") and FR.setTimes(a[2] == "real") or "TIMES ARE " .. (FR.set.gt and "GAME" or "REAL") .. " TIME")
  elseif c == "engcheck" then      -- engcheck on | off
    if a[2] ~= "on" and a[2] ~= "off" then msg("ENGINE CHECK: " .. (FR.set.noEng and "OFF" or "ON")) else msg(FR.setEng(a[2] == "on")) end
  elseif c == "screen" then      -- screen NAME left | right | top | bottom BLOCKS: so much of the monitor is covered at that edge; screen NAME all: nothing is
    local nm, e, r = (a[2] or ""):lower(), (a[3] or ""):lower(), nil; for _, q in ipairs(FR.monList()) do if q.nm == nm then r = q end end
    if not r then local L = {}; for i, q in ipairs(FR.monList()) do L[i] = q.nm end; msg("MONITORS: " .. (#L > 0 and table.concat(L, ", ") or "NONE"))
    elseif e == "all" then msg((FR.setMon(nm)))
    elseif ({ left = 1, right = 1, top = 1, bottom = 1 })[e] and tonumber(a[4]) then msg((FR.setMon(nm, e:sub(1, 1), tonumber(a[4])))) else msg("TYPE: screen " .. nm .. " left 1") end
  elseif c == "fuel" then      -- fuel | fuel own on | off
    local w = (a[3] or ""):lower(); if a[2] == "own" and (w == "on" or w == "off") then msg(FR.setTank(w == "on")) else msg(FR.fuelSay()) end
  elseif c == "override" then      -- override on | off | bank off (one topic; all | none)
    local w = (a[3] or ""):lower(); if a[2] == "all" or a[2] == "none" then msg(FR.setOv(nil, a[2] == "all")) elseif FR.OVN[a[2] or ""] and (w == "on" or w == "off") then msg(FR.setOv(a[2], w == "on"))
    elseif a[2] == "on" or a[2] == "off" then msg(FR.setRisk(a[2] == "on")) else msg(FR.ovSay()) end
  elseif c == "stick" then      -- stick learn | stick off | stick: the joystick
    if a[2] == "learn" then msg(FR.jyLearn(true)) elseif a[2] == "off" then msg(FR.jyOff()) else msg(FR.set.jy and "JOYSTICK SET UP" or "NO JOYSTICK: STICK LEARN") end
  elseif c == "protect" then      -- protect | protect bank off | protect all on: what looks after a pilot who flies by hand
    local w = (a[3] or ""):lower(); if (FR.MLN[a[2] or ""] or a[2] == "all") and (w == "on" or w == "off") then msg(FR.setMp(a[2] ~= "all" and a[2] or nil, w == "on")) else msg(FR.mlSay()) end
  elseif c == "limits" then msg(FR.setExt(a[2] == "ext" or a[2] == "extended"))
  elseif c == "bank" then
    if n2 then if FR.ov("maxBank") then local e = FR.over("maxBank", round(n2)); if e then msg(e); return end end; CFG.maxBank = FR.rkClamp("maxBank", round(n2));      -- (12 degrees: the turns get so wide that it misses the final)
      if CFG.profile then CFG.maxBank0 = max(FR.nrm.bank, CFG.maxBank) end      -- (30 came back as 22 at the next fit, and as 30 after a restart)
      FR.set.maxBank = CFG.maxBank; saveT("/apset.txt", FR.set)
    elseif a[2] == "auto" then FR.set.maxBank = nil; CFG.maxBank = FR.nrm.bank; saveT("/apset.txt", FR.set); if CFG.profile then CFG.maxBank0 = FR.nrm.bank; FR.fit() end end
    msg("BANK LIMIT " .. CFG.maxBank)
  elseif c == "vmo" then
    if n2 then if FR.ov("vmo") then local e = FR.over("vmo", round(n2)); if e then msg(e); return end end; CFG.Vmo = FR.rkClamp("vmo", round(n2)); FR.set.Vmo = CFG.Vmo; saveT("/apset.txt", FR.set)
    elseif a[2] == "auto" then FR.set.Vmo = nil; CFG.Vmo = FR.nrm.Vmo; saveT("/apset.txt", FR.set); if CFG.profile then FR.fit() end end
    msg("VMO " .. CFG.Vmo)
  elseif c == "flex" then msg(FR.setFly("toThr", a[2] ~= "off" or nil))
  elseif c == "toga" then msg(FR.toga() or "TOGA: ONLY DURING A FLEX TAKEOFF")
  elseif c == "fastcrz" then
    FR.set.fast = not (a[2] == "off"); saveT("/apset.txt", FR.set); msg(FR.set.fast and "CRUISE: FULL THRUST" or "CRUISE: NORMAL SPEED")
  elseif FR.setKey[c] then msg(FR.setFly(FR.setKey[c], n2))      -- N or auto
  elseif c == "gs" or c == "dvapp" or c == "vlim" then      -- N or auto, and the runway (default: the destination)
    msg((FR.appSet(a[3] or PLAN.dest, (c == "dvapp") and "dV" or (c == "vlim") and "vT" or "gs", n2)))
  elseif c == "level" then
    if S.onGround then msg("LEVEL: NOT IN FLIGHT") else M.ap = true; M.vert = "ALT"; M.altSel = round(S.y + S.vs * 2); M.altArm = nil
      if M.athr == "OFF" then M.athr = "SPD"; M.spdSel = round(S.V) end; msg(FR.lowSay(M.altSel) or "LEVEL OFF AT " .. M.altSel) end
  elseif c == "divert" then       -- land at the nearest runway this plane can use
    local best = a[2] and AIRPORTS[a[2]] and a[2] or FR.pick()
    if not best then msg("DIVERT: NO USABLE RUNWAY")
    else
      FR.legKeep(best, "LANDED AT ANOTHER PLACE")
      PLAN.dest = best; PLAN.wps = {}; savePlan(); M.hold = nil; M.desCap = nil
      if S.onGround or S.ra >= 60 or M.phase == "AIR" and not M.gaT then M.gaT = nil else M.gaT = now(); FR.gaAt = S.clk; FR.upF = true end      -- (low down: up first)
      if S.onGround then msg("NEAREST: " .. best)
      else buildRoute(S.x, S.z)
        local e = FR.fuel.endur      -- not even enough for the usual final: the short one
        if e and e < FR.timeTo(routeDistFrom(2, S.x, S.z)) * 1.15 + 60 then FR.short = AIRPORTS[best]; buildRoute(S.x, S.z) end
        M.auto = true; M.ap = true; M.lat = "LNAV"; M.vert = "VNAV"; M.athr = "SPD"; M.spdSelMode = false
        if M.phase == "APPROACH" or M.phase == "FLARE" then M.gaGndT = now(); setFlap(CFG.flapTO) end; M.phase = "AIR"; msg("DIVERT TO " .. best) end
    end
  elseif c == "air" then
    if a[2] == "use" then msg(airUse(a[3]))
    elseif a[2] == "world" or a[2] == "server" then msg(airUse("SERVER"))
    elseif a[2] == "del" then msg(FR.airDelete(a[3]))
    elseif a[2] == "import" then          -- air import <file on this computer> [name]
      local path = a[3] or ""
      if not fs.exists(path) or fs.isDir(path) then msg("NO FILE " .. path)
      else
        local f = fs.open(path, "r"); local txt = f.readAll(); f.close()
        local n, e = airImport(a[4] or path, txt)
        msg(n and airUse(n) or tostring(e))
      end
    else msg(airLoad()) end
  elseif c == "lperf" and a[2] == "reset" then
    for k in pairs(LPERF) do if k ~= "nb" and k ~= "soft" then LPERF[k] = nil end end      -- (where it touches down belongs to it; and the estimates are those of this aircraft, not of the first one)
    FR.lperfDefaults(true); if CFG.profile then FR.lperfFit() end; FR.appC = nil
    FR.del("/lperf.txt"); local off = FR.set.noLrn; if off then FR.setLrn(true) end      -- (forgotten to be learned anew)
    msg("LEARNED DISTANCES RESET" .. (off and ", LEARNING IS ON" or ""))
  elseif c == "rwy" and a[2] == "set" and a[3] then   -- rwy set APT[/NN] [elev] : runway threshold at present position/heading
    local crs = round(S.hdg * 10) / 10
    local apt = a[3]:upper():match("^[^/]+"); local id = a[3]:upper():find("/") and a[3]:upper()
    if not id then
      local ux, uz = sin(rad(crs)), -cos(rad(crs))
      for k, r in pairs(AIRPORTS) do if (r.apt or k:match("^[^/]+")) == apt and abs(wrap180(r.crs - crs)) < 20 and FR.sameRwy(r, S.x, S.z, S.x + ux * 300, S.z + uz * 300) then id = k end end
      if not id then id = apt .. "/" .. rwyIdent(crs); while AIRPORTS[id] do id = id .. "~" end end
    end
    AIRPORTS[id] = { x = S.x, z = S.z, crs = crs, elev = tonumber(a[4]) or round(S.y - CFG.gearOffset), apt = apt }
    M.rwyStart = S.onGround and { apt = apt, x = round(S.x), z = round(S.z), elev = AIRPORTS[id].elev, id = id } or nil
    saveApts(); id = FR.rwyNames(apt)[id] or id; msg("RWY " .. id .. " saved")
  elseif c == "rwy" and a[2] == "ends" and a[7] then -- rwy ends APT X1 Z1 X2 Z2 [ELEV] : both directions, with length
    local ok, e, _, o = saveRwyEnds(a[3]:upper(), tonumber(a[4]), tonumber(a[5]), tonumber(a[6]), tonumber(a[7]), tonumber(a[8]))
    msg(ok and ("RWY " .. ok .. " SAVED" .. (o and ". " .. o or "")) or e)
  elseif c == "rwy" and a[2] == "start" and a[3] then -- mark the runway start at the present position
    if not S.onGround then msg("ON GROUND ONLY") else
      M.rwyStart = { apt = a[3]:upper():match("^[^/]+"), x = round(S.x), z = round(S.z), elev = round(S.y - CFG.gearOffset) }
      msg("RWY START MARKED - TAXI TO END") end
  elseif c == "rwy" and a[2] == "end" then
    local st = M.rwyStart
    if not st then msg("MARK RWY START FIRST") elseif not S.onGround then msg("ON GROUND ONLY")
    elseif sqrt((S.x - st.x) ^ 2 + (S.z - st.z) ^ 2) > 6000 then M.rwyStart = nil; msg("START MARK TOO FAR - MARK IT AGAIN") else
      local q = st.id and AIRPORTS[st.id]; q = q and (q.x - st.x) ^ 2 + (q.z - st.z) ^ 2 < 100 and st.id or nil      -- the one-point runway it replaces
      local ok, f, _, o = saveRwyEnds(st.apt, st.x, st.z, round(S.x), round(S.z), st.elev, nil, nil, q)
      if ok then M.rwyStart = nil end
      msg(ok and ("RWY " .. ok .. " SAVED" .. (o and ". " .. o or "")) or f) end
  elseif c == "rwy" and a[2] == "len" and a[3] and AIRPORTS[a[3]:upper()] then -- rwy len APT/NN M (0 = unknown)
    local id = a[3]:upper(); local rw = AIRPORTS[id]; local L = tonumber(a[4] or "")
    if L and L >= 100 then
      local dx, dz = rwyDir(rw)
      local _, n = saveRwyEnds(rw.apt or id:match("^[^/]+"), rw.x, rw.z, rw.x + dx * L, rw.z + dz * L, rw.elev, id); id = AIRPORTS[n or ""] and n or id
    else rw.len, rw.ex, rw.ez = nil, nil, nil; saveApts() end
    msg("RWY " .. id .. " LEN " .. (AIRPORTS[id].len or "---"))
  elseif c == "rwy" and a[2] == "add" then -- rwy add APT/NN X Z CRS ELEV
    if not (a[3] and tonumber(a[4]) and tonumber(a[5]) and tonumber(a[6])) then msg("TYPE: rwy add NAME/04 X Z COURSE HEIGHT"); return end      -- (saved without a place, it stopped the control loop, and again after every restart)
    local id = a[3]:upper()
    AIRPORTS[id] = { x = tonumber(a[4]), z = tonumber(a[5]), crs = tonumber(a[6]), elev = tonumber(a[7]) or CFG.groundY, apt = id:match("^[^/]+") }
    saveApts(); msg("RWY " .. id .. " saved")
  elseif c == "wp" then
    local s = (a[2] or ""):lower()
    if s == "add" then
      if not (a[3] and tonumber(a[4]) and tonumber(a[5])) then msg("TYPE: wp add NAME X Z"); return end
      local alt = tonumber(a[6]); local ty = a[7] and a[7]:upper() or "@"
      local spd = tonumber(a[8])
      PLAN.wps[#PLAN.wps + 1] = { name = a[3], x = tonumber(a[4]), z = tonumber(a[5]), alt = alt, altType = ty, spd = spd, id = PLAN.nid }
      PLAN.nid = PLAN.nid + 1
    elseif s == "here" then PLAN.wps[#PLAN.wps + 1] = { name = a[3] or ("WP" .. #PLAN.wps + 1), x = round(S.x), z = round(S.z), alt = tonumber(a[4]), id = PLAN.nid }; PLAN.nid = PLAN.nid + 1
    elseif s == "del" then table.remove(PLAN.wps, tonumber(a[3]) or #PLAN.wps)
    elseif s == "clr" then PLAN.wps = {} end
    savePlan()
  elseif c == "set" and a[2] then
    local v = tonumber(a[3])
    if G[a[2]] ~= nil then G[a[2]] = v elseif CFG[a[2]] ~= nil then CFG[a[2]] = v end
  elseif c == "save" then saveT("/fms_cfg.txt", CFG); msg("cfg saved")
  else msg("? " .. c) end
end

_G.FMS = { S = S, M = M, T = T, NAV = NAV, CFG = CFG, PLAN = PLAN, AIRPORTS = AIRPORTS, WPDB = WPDB, ROUTES = ROUTES, cmd = cmd,
  surf = surfCmd, thr = function() return thrCmd end, FUEL = FUEL, ROUTE = function() return ROUTE, legIdx end,
  api = { now = now, buildRoute = buildRoute, replan = FR.replan, apprActive = apprActive, savePlan = savePlan, saveApts = saveApts, saveWpdb = saveWpdb,
    saveRoutes = FR.saveRoutes, APP = APP, APPDEF = APPDEF, APPLIM = APPLIM, rwyDir = rwyDir, rwyIdent = rwyIdent, msg = msg,
    toNeedMin = toNeedMin, toLevels = FR.toLevels, FR = FR, LEARN = LEARN, thrApply = thrApply, PROT = PROT, LV = LV, TAIL = TAIL, AIR = AIR, pressAt = pressAt, airLoad = airLoad, airCurve = airCurve, airList = FR.airList, airUse = airUse, airImport = airImport, airDelete = FR.airDelete, LPERF = LPERF, ldgNeed = ldgNeed, toNeed = toNeed, rwyUnder = rwyUnder, saveRwyEnds = saveRwyEnds, stopD = stopD,
    savePerf = function() local t = {}; for _, k in ipairs(PERFKEYS) do t[k] = CFG[k] end
      -- (what is typed in PRO is the new normal value; the changes of the Easy screen stay changes)
      local b = FR.nrm.Vapp; FR.vapSync(); t.Vapp = FR.nrm.Vapp; t.maxBank = FR.nrm.bank; local chg = FR.nrm.Vapp ~= b and FR.set.dVapp
      if chg then FR.set.dVapp = nil end
      for _, k in ipairs({ "climbFpa", "descFpa", "Vr", "V2" }) do if CFG[k] == FR.set[k] then t[k] = FR.nrm[k] else FR.nrm[k] = CFG[k]; if FR.set[k] then FR.set[k] = nil; chg = true end end end
      if chg then saveT("/apset.txt", FR.set) end
      saveT("/fms_perf.txt", t) end,
    flap = function() return CFG.surfaces.flap and FR.lfLv or flapLvl end, TWok = function() return FR.hands() end, VERSION = VERSION } }

-- ------------------------------------------------------------------ UI ---
-- Monitors. An advanced one that is big enough (3x2 blocks) is a touch display: the page of the computer's own window, taps count like clicks.
-- Smaller and grey ones show the instruments. No monitor call waits for the game (looked up in CC:Tweaked 1.122: none is a main thread
-- function, through a wired modem neither): they cost computing time only. So a page is drawn once, and only the lines that changed are sent.
FR.mons, FR.monT = {}, -1e9
function FR.monArea(W, H, s, g)      -- the characters of W x H blocks at text size s that nothing covers: first column and row (less one), how many. g = blocks covered at the edges { l, r, t, b }
  local a, b = s * 0.09375, s * 0.140625; local w, h = round((W - 0.3125) / a), round((H - 0.3125) / b); if not g then return 0, 0, w, h end
  local function cut(v, c) return v and v > 0 and max(math.ceil((v - 0.15625) / c - 0.02), 0) or 0 end      -- (the frame is 5/32 of a block)
  local x, y = cut(g.l, a), cut(g.t, b); return x, y, max(w - x - cut(g.r, a), 0), max(h - y - cut(g.b, b), 0)
end
function FR.monScale(W, H, w, h, g)      -- the biggest text at which w x h characters fit on W x H blocks (the sizes are those of CC:Tweaked)
  for s = 5, 0.5, -0.5 do local _, _, a, b = FR.monArea(W, H, s, g); if a >= w and b >= h then return s end end
end
-- Blocks in front of a monitor hide a part of it (owner, 2026-12-26). How much, is said for each edge, in blocks; the page then stands in what is left. It belongs to a monitor of this size: rebuilt larger, it is void
-- (a file of its own: an update deletes /apset.txt, and the monitor is covered as before)
function FR.monEdge(nm, W, H) if not FR.mg then local t = loadT("/screens.txt", {}); FR.mg = type(t) == "table" and t or {} end; local g = FR.mg[nm]; return type(g) == "table" and g.W == W and g.H == H and g or nil end
function FR.monList() local L = {}; for i, q in ipairs(FR.mons) do L[i] = q end; if FR.monHud then L[#L + 1] = FR.monHud end; return L end      -- (the head-up display has one of its own)
function FR.setMon(nm, e, v)      -- e = l r t b, v = blocks; e = nil: all of it is free. -> what to say, true when only the instruments fit now
  local r; for _, q in ipairs(FR.monList()) do if q.nm == nm then r = q end end; if not r then return "NO MONITOR " .. tostring(nm):upper() end
  local o = FR.monEdge(nm, r.W, r.H) or {}; local g = { l = o.l or 0, r = o.r or 0, t = o.t or 0, b = o.b or 0, W = r.W, H = r.H }; local was = FR.monScale(r.W, r.H, 51, 19, o)
  if e then g[e] = clamp(round((v or 0) * 4) / 4, 0, 20) else g.l, g.r, g.t, g.b = 0, 0, 0, 0 end
  local _, _, w, h = FR.monArea(r.W, r.H, 0.5, g); if w < 15 or h < 9 then return "NOT ENOUGH OF THE MONITOR LEFT" end
  FR.mg[nm] = g.l + g.r + g.t + g.b > 0 and g or nil; if next(FR.mg) then saveT("/screens.txt", FR.mg) else FR.del("/screens.txt") end; FR.monNew = true; FR.monT = -1e9; FR.monGen = (FR.monGen or 0) + 1
  local is = FR.monScale(r.W, r.H, 51, 19, g); return e and "THE PAGE KEEPS OUT OF THE COVERED PART" or "THE WHOLE MONITOR IS USED", was and not is and r.touch or false
end
function FR.monSame(a, b)      -- one monitor with two names (it touches the computer and has a modem): every touch would come twice, and count as TAP AGAIN
  for i = 7, 8 do a.setCursorPos(i, 3); local x, y = b.getCursorPos(); if x ~= i or y ~= 3 then return false end end
  return true
end
function FR.monAdd(L, nm, wired, far)      -- far = reached through the peripheral router: that one passes no touches on (read in its code: it never signs the computer up at the monitor)
  if not far then local ty = peripheral.getType(nm); if ty ~= "monitor" then return end end      -- a router, a speaker or a lever may sit there just as well
  local m = far or peripheral.wrap(nm); if far then for _, q in ipairs(L) do if FR.monSame(q.m, m) then return end end end; local w, h = m.getSize(); local s0, col = m.getTextScale(), m.isColour()
  local W, H = round(w * s0 * 0.09375 + 0.3125), round(h * s0 * 0.140625 + 0.3125)      -- in blocks
  local g = FR.monEdge(nm, W, H); local big = FR.monScale(W, H, 51, 19, g); local r = { nm = nm, m = m, x = 1, y = 1, W = W, H = H }
  if big and col and L.n < 2 and not far then
    if wired then for _, q in ipairs(L) do if FR.monSame(q.m, m) then return end end end
    L.n = L.n + 1; r.touch = true; r.s, r.w, r.h = big, 51, 19
  elseif wired then return
  elseif nm == "left" or nm == "right" then r.s = 0.5; r.what = nm
  else      -- both halves of the instruments, side by side or one above the other
    local a, b = FR.monScale(W, H, 31, 9, g) or 0, FR.monScale(W, H, 15, 19, g) or 0
    if a + b == 0 then r.s = 0.5; r.what = "left" elseif a >= b then r.s = a; r.what = "wide" else r.s = b; r.what = "tall" end
    r.hint = big and (not col and "ADVANCED monitor = touch screen" or far and "Touch: join it by wired modem") or nil
  end
  if r.s ~= s0 then m.setTextScale(r.s); w, h = m.getSize() end
  local x0, y0 = 0, 0; if g then x0, y0, w, h = FR.monArea(W, H, r.s, g) end
  if r.touch then r.x, r.y = x0 + floor((w - 51) / 2) + 1, y0 + floor((h - 19) / 2) + 1 else r.x, r.y, r.w, r.h = x0 + 1, y0 + 1, w, h end
  L[#L + 1] = r
end
function FR.monScan()      -- which monitors are there now; everything is drawn anew after it
  local L = { n = 0 }; FR.monT = now(); FR.monNew = nil
  -- (left and right come last: they keep the instruments when other places have big ones)
  for _, sd in ipairs({ "top", "front", "back", "bottom", "left", "right" }) do pcall(FR.monAdd, L, sd) end
  -- by cable only where setup was told so: it may hang in the cabin, where passengers would steer, or show another computer's program
  if CFG.cableScreens and L.n < 2 then
    local ok, N = pcall(peripheral.getNames); N = ok and N or {}; table.sort(N)
    for _, nm in ipairs(N) do if nm:find("^monitor_%d") then pcall(FR.monAdd, L, nm, true) end end
  end
  for i, m in pairs(FR.monFar or {}) do pcall(FR.monAdd, L, "router " .. i, false, m) end
  FR.mons = L
end
function FR.monLook()      -- the monitors of the profile that only the peripheral router reaches. Asking it waits for the game, so not while drawing (a touch would be lost)
  for i, p in ipairs(type(CFG.monitors) == "table" and CFG.monitors or {}) do if i > 4 then break end
    local ok, t = pcall(PR.getType, p[1], p[2], p[3]); local o2, m = false, nil; if ok and t == "monitor" then o2, m = pcall(PR.wrap, p[1], p[2], p[3]) end
    FR.monFar = FR.monFar or {}; local was = FR.monFar[i]; FR.monFar[i] = o2 and type(m) == "table" and m.blit and m or nil
    if (was == nil) ~= (FR.monFar[i] == nil) then FR.monNew = true end
  end
end
function FR.monEvent(nm)      -- put there, taken away or resized: looked at with the next drawing, no touch counts until then
  FR.monNew = true; for _, r in ipairs(FR.mons) do if r.nm == nm then r.off = true end end
end
function FR.monPut(r, win, pal)      -- win = the finished page
  if not r.L then
    r.L = {}; r.pal = nil; r.m.setBackgroundColor(colors.black); r.m.setCursorBlink(false); r.m.clear()
  end
  if r.pal ~= pal then r.pal = pal; for i = 0, 15 do r.m.setPaletteColour(2 ^ i, (pal and win.getPaletteColour or term.nativePaletteColour)(2 ^ i)) end end
  for y = 1, r.h do
    local a, b, c = win.getLine(y); local k = a .. b .. c
    if r.L[y] ~= k then r.m.setCursorPos(r.x, r.y + y - 1); r.m.blit(a, b, c); r.L[y] = k end
  end
end
function FR.monTouch(mc, nm, x, y)
  for _, r in ipairs(FR.mons) do if r.nm == nm and r.touch and r.L and not r.off then
    x, y = x - r.x + 1, y - r.y + 1
    if mc.touch and x >= 1 and x <= 51 and y >= 1 and y <= 19 then mc.touch(x, y) end; return
  end end
end
local inputLine = ""
local page = "MAIN"

local function wr(t, x, y, s, fg, bg)
  t.setCursorPos(x, y); if fg then t.setTextColor(fg) end; if bg then t.setBackgroundColor(bg) end; t.write(s)
end

function FR.inst(m, what)      -- the instruments: what = left, right (one half), wide or tall (both)
  m.setBackgroundColor(colors.black); m.clear()
  if what ~= "right" then
    wr(m, 1, 1, string.format("SPD %3d", round(S.V)), colors.lime)
    wr(m, 1, 2, string.format(" sel %3d", round(M.spdSel)), colors.cyan)
    wr(m, 1, 3, string.format("ALT %4d", round(S.y)), colors.lime)
    wr(m, 1, 4, string.format("RA  %4d", round(S.ra)), colors.yellow)
    wr(m, 1, 5, string.format("VS %+5.1f", S.vs), colors.lime)
    wr(m, 1, 6, string.format("P%+5.1f R%+5.1f", S.pitch, S.roll), colors.white)
    wr(m, 1, 7, string.format("HDG %03d", round(S.hdg) % 360), colors.lime)
    wr(m, 1, 8, string.format("THR%3d%% F%d", round(thrCmd * 100), CFG.surfaces.flap and FR.lfLv or flapLvl), colors.orange)
    wr(m, 1, 9, M.phase, colors.magenta)
  end
  if what ~= "left" then
    local x, y = what == "wide" and 17 or 1, what == "tall" and 10 or 0
    wr(m, x, y + 1, (M.ap and "AP " or "   ") .. (M.athr ~= "OFF" and M.athr or ""), colors.lime)
    wr(m, x, y + 2, "L " .. M.lat, colors.green)
    wr(m, x, y + 3, "V " .. M.vert, colors.green)
    wr(m, x, y + 4, string.sub(NAV.wpName or "", 1, 8), colors.magenta)
    wr(m, x, y + 5, string.format("%5dm", round(NAV.wpDist or 0)), colors.white)
    wr(m, x, y + 6, string.format("XTK%+4d", round(NAV.xtk or 0)), colors.white)
    if NAV.hTgt then wr(m, x, y + 7, string.format("TGT%4d", round(NAV.hTgt)), colors.cyan) end
    wr(m, x, y + 9, string.sub(M.msg, 1, 15), colors.yellow)
  end
end
function FR.drawMon()
  local t = now()
  -- (every 10 s in any case: a screen action that waits for something swallows the events of that time)
  if t - FR.monT > 10 or t < FR.monT or FR.monNew and t - FR.monT >= 1 then FR.monScan() end
  local mc = FMS.mcdu
  for _, r in ipairs(FR.mons) do
    local ok = pcall(function()
      if r.touch and mc and mc.screen then FR.monPut(r, mc.screen()); return end
      r.win = r.win or window.create(r.m, 1, 1, r.w, r.h, false)      -- never visible: a buffer
      FR.inst(r.win, r.what or "wide")
      if r.hint and r.h >= 11 then wr(r.win, 1, r.h, r.hint, colors.lightGray) end
      FR.monPut(r, r.win, false)
    end)
    if not ok then FR.monNew = true end
  end
end

function FR.drawTerm()
  local w, h = term.getSize()
  term.setBackgroundColor(colors.black); term.clear()
  wr(term, 1, 1, string.rep(" ", w), colors.black, colors.blue)
  wr(term, 2, 1, "Protopilot " .. VERSION .. "  " .. M.phase .. (M.auto and "  [AUTO]" or ""), colors.white, colors.blue)
  term.setBackgroundColor(colors.black)
  -- FMA
  local fma = string.format("%-6s %-6s %-7s %s", M.athr, M.lat, M.vert, M.ap and "AP1" or "")
  wr(term, 1, 2, fma, colors.lime)
  wr(term, 1, 3, string.format("SPD %5.1f/%3d  ALT %5.1f  VS %+5.1f  RA %5.1f", S.V, round(M.spdSel), S.y, S.vs, S.ra), colors.white)
  wr(term, 1, 4, string.format("HDG %03d TRK %03d PIT %+5.1f ROL %+5.1f  THR %3d%%", round(S.hdg) % 360, round(S.trk) % 360, S.pitch, S.roll, round(thrCmd * 100)), colors.white)
  wr(term, 1, 5, string.format("POS %d %d  FUEL %d/%d  HYD %s", round(S.x), round(S.z), FUEL.e[1] or 0, FUEL.e[2] or 0, FUEL.hydOk and "OK" or "FAIL"), colors.lightGray)
  wr(term, 1, 6, string.format("SEL hdg %03d alt %d vs %d fpa %.1f crz %d", M.hdgSel, M.altSel, M.vsSel, M.fpaSel, PLAN.crz or 0), colors.cyan)
  -- plan
  wr(term, 1, 8, "FLIGHT PLAN  dest: " .. (PLAN.dest or "-") .. "   next: " .. (NAV.wpName or "") .. string.format(" %dm xtk %+d", round(NAV.wpDist or 0), round(NAV.xtk or 0)), colors.yellow)
  for i, wpt in ipairs(PLAN.wps) do
    if 8 + i > h - 4 then break end
    wr(term, 1, 8 + i, string.format("%2d %-8s %7d %7d %5s%s %s", i, wpt.name or "", wpt.x, wpt.z, wpt.alt and tostring(wpt.alt) or "-", wpt.altType or "", wpt.spd and tostring(wpt.spd) or ""), colors.white)
  end
  local ny = h - 3
  local ap = {}
  for k2 in pairs(AIRPORTS) do ap[#ap + 1] = k2 end
  wr(term, 1, ny, "RWYS: " .. table.concat(ap, " "), colors.lightGray)
  wr(term, 1, h - 2, string.sub(M.msg or "", 1, w), colors.orange)
  if page == "HELP" then for i, l in ipairs(FR.CMDHELP) do wr(term, 1, 8 + i, string.rep(" ", w), colors.white); wr(term, 1, 8 + i, l, colors.white) end end
  wr(term, 1, h - 1, "type 'help' | keys at typewriter: WASD QE R/F space", colors.gray)
  wr(term, 1, h, "> " .. inputLine, colors.white)
end

function FR.oldUiLoop()
  local tmr = os.startTimer(0.3)
  while true do
    local ev = { os.pullEvent() }
    if ev[1] == "timer" and ev[2] == tmr then
      pcall(FR.drawTerm); pcall(FR.drawMon)
      tmr = os.startTimer(0.3)
    elseif ev[1] == "char" then inputLine = inputLine .. ev[2]
    elseif ev[1] == "key" then
      if ev[2] == keys.backspace then inputLine = inputLine:sub(1, -2)
      elseif ev[2] == keys.enter then
        local l = inputLine; inputLine = ""
        if l == "help" then page = (page == "HELP") and "MAIN" or "HELP"
        elseif l ~= "" then page = "MAIN"; local ok, e = pcall(cmd, l); if not ok then msg("ERR " .. tostring(e)) end end
      end
    elseif ev[1] == "paste" then inputLine = inputLine .. ev[2]
    end
  end
end

-- MCDU (separate file, so a UI error can never stop the flight software)
FR.uiEv = { monitor_touch = true, mouse_click = true, mouse_scroll = true, mouse_drag = true, mouse_up = true, key = true, char = true, paste = true, file_transfer = true, monitor_resize = true, peripheral = true, term_resize = true }
local function uiLoop()
  local mc, err
  local fn, lerr = loadfile("/mcdu.lua", nil, _ENV)
  if fn then
    local ok, mod = pcall(fn)
    if ok and type(mod) == "table" then
      local ok2, e2 = pcall(mod.init, FMS, term.current())
      if ok2 then mc = mod else err = e2 end
    else err = mod end
  else err = lerr end
  if not mc then msg("MCDU ERR " .. tostring(err)); print("MCDU", err); return FR.oldUiLoop() end
  FMS.mcdu = mc
  local tmr = os.startTimer(0.25)
  local tmrT = now()
  while true do
    local ev = { os.pullEvent() }
    -- a long screen action (measuring the air takes over a second) swallows the redraw timer: start it again
    if now() - tmrT > 1.5 then tmr = os.startTimer(0.25); tmrT = now() end
    if FR.uiEv[ev[1]] then if FR.uiDt() > 0.25 then tmr = os.startTimer(0.05); tmrT = now() end; FR.wake() end      -- somebody is there: the answer comes at once
    if FMS.reloadUI then FMS.reloadUI = false; FMS.mcdu = nil; error("reload", 0) end
    if ev[1] == "file_transfer" then
      pcall(function()
        for _, fl in ipairs(ev[2].getFiles()) do
          local txt = fl.readAll(); fl.close()
          if (txt or ""):sub(1, 5) == "PPH1 " then      -- the terrain map, dragged onto the screen
            FR.hmFile(txt)
            return end
          local n, e = airImport(fl.getName and fl.getName() or "CUSTOM", txt)
          msg(n and airUse(n) or tostring(e))
        end
      end)
    elseif ev[1] == "monitor_touch" then
      local ok, e = pcall(FR.monTouch, mc, ev[2], ev[3], ev[4]); if not ok then msg("MCDU " .. tostring(e)) end
    elseif ev[1] == "peripheral" or ev[1] == "peripheral_detach" or ev[1] == "monitor_resize" then FR.monEvent(ev[2])
    elseif ev[1] == "timer" and ev[2] == tmr then
      FR.appC = {}; local ok, e = pcall(mc.draw); if not ok then msg("MCDU DRAW " .. tostring(e)) end
      pcall(FR.drawMon); FR.appC = nil
      tmr = os.startTimer(FR.uiDt()); tmrT = now()
    else
      local ok, e = pcall(mc.event, ev); if not ok then msg("MCDU " .. tostring(e)) end
    end
  end
end

-- ---------------------------------------------------------- main loop ---
-- The computer was switched off or restarted in the air: go on with the trip it was flying. (Owner switched it off by
-- accident on 2026-12-21.) What it was doing is written down on every change and every 20 s, and forgotten when parked.
-- A new terrain map. First look whether it fits: the old one was deleted before, and when the new one had no room the plane had none at all. Old flight logs make room for it.
function FR.hmFile(txt)
  local p = "/heights.dat"; local function room() return (fs.getFreeSpace and tonumber(fs.getFreeSpace("/")) or 1e9) + (fs.exists(p) and fs.getSize(p) or 0) - #txt > 15000 end
  if not room() then pcall(fs.delete, "/log.old") end
  if not room() then msg("NO ROOM ON THE DISK FOR THE TERRAIN MAP"); return end
  local o = #FR.hm > 0 and fs.open(p, "rb"); local was = o and o.readAll(); if o then o.close() end
  FR.del(p); local f = fs.open(p, "wb"); if f then f.write(txt); f.close(); FR.hmLoad(); FR.hmC = nil end
  if f and #FR.hm == 0 then      -- (damaged: the one before stays)
    FR.del(p); if was then f = fs.open(p, "wb"); f.write(was); f.close(); FR.hmLoad() end
    msg("TERRAIN MAP DAMAGED: " .. (was and "KEEPING THE OLD ONE" or "MAKE IT AGAIN")); return end
  msg(f and "TERRAIN MAP LOADED: " .. (FR.hm[1] and FR.hm[1].name or "?"):sub(1, 20) or "NO ROOM ON THE DISK FOR THE TERRAIN MAP")
end
function FR.stor() return LOST.full and "save" or FR.lw and FR.lw.low and "log" or nil end      -- storage full: "save" = settings cannot be saved, "log" = no room for flight logs
function FR.wall() return os.epoch("utc") / 1000 end
-- How many real seconds a second of the game takes just now: 1 at 20 ticks a second, 2 at 10. Only for times that a person reads (FR.rt): the autopilot itself counts in game time.
-- The mean of the last minute or so, for the ticks of a server change all the time. Gaps of more than 10 s are a paused game, not a slow one.
function FR.paceTick(t)
  local P, r = FR.pc, FR.wall(); if not P then FR.pc = { r = r, t = t, R = 0, G = 0, A = 0 }; return end
  local dr, dg = r - P.r, t - P.t; if dg <= 0 and dr >= 0 and dr <= 10 then return end
  P.r, P.t = r, t; if dr < 0 or dr > 10 or dg <= 0 then return end
  local k = math.exp(-dr / 60); P.R, P.G, P.A = P.R * k + dr, P.G * k + dg, P.A + dr      -- A: real seconds, without the pauses
  if P.G >= 3 then local f = P.R / P.G; FR.pcF = abs(f - 1) < 0.04 and 1 or clamp(f, 0.05, 50) end
end
function FR.rt(s) return FR.set.gt and s or s * (FR.pcF or 1) end      -- seconds of the game -> as they are shown
function FR.setGrow(on)      -- a final shortened by the pilot: after a missed try longer by itself, or (off, as delivered) the same again
  FR.set.ifG = on or nil; FR.appC = nil; saveT("/apset.txt", FR.set); if M.phase == "AIR" and PLAN.dest and not FR.late() then FR.destNew = true end
  return on and "AFTER A MISS: A LONGER FINAL" or "AFTER A MISS: THE SAME FINAL AGAIN" end
function FR.setTimes(real) FR.set.gt = not real or nil; saveT("/apset.txt", FR.set); return real and "TIMES ARE REAL TIME" or "TIMES ARE GAME TIME" end
function FR.resumeTick()
  local t = now()
  -- (owner, 2026-12-25: a full storage is said on the log pages only, never on the main screens)
  local st = FR.stor(); if st ~= FR.storS then FR.storS = st
    if st then FR.histAdd(st == "save" and "STORAGE FULL: OLDER FLIGHT LOGS WERE OVERWRITTEN, NEW SETTINGS ARE NOT SAVED" or "STORAGE FULL: OLDER FLIGHT LOGS WERE OVERWRITTEN, NEW FLIGHTS ARE NOT LOGGED", 2) end end
  if FR.rsAt then
    if M.phase ~= "AIR" or M.lat ~= "HDG" or not M.ap or M.hdgSel ~= (FR.rsHdg or M.hdgSel) then FR.rsAt = nil; return end      -- the pilot took over
    if t - FR.rsAt < 4 then return end
    FR.rsAt = nil
    local r = loadT("/resume.txt", nil)
    if r and r.on and LOST["/fplan.txt"] and AIRPORTS[r.dest] and r.dest ~= PLAN.dest then PLAN.dest, PLAN.wps, PLAN.legs = r.dest, {}, nil; savePlan() end      -- the plan was damaged: at least the destination is known
    -- another destination tapped in the very second it went off, or just after: that one it is (it flew straight on for ever)
    if r and r.on and r.dest and PLAN.dest and r.dest ~= PLAN.dest and AIRPORTS[PLAN.dest] then r = { on = true, t = r.t, dest = PLAN.dest } end
    if not (r and r.on and r.dest == PLAN.dest and FR.wall() - (r.t or 0) < 1800) or not PLAN.dest and #PLAN.wps < (r.pi or 1) then
      -- (it kept straight on for ever, and after 15 s the screen said nothing about it)
      if r and r.circ then FR.cmd("hold here " .. r.circ); msg("RESTARTED: HOLDING ON") else msg("RESTARTED: NO TRIP") end; return
    end
    if r.short then FR.short = AIRPORTS[PLAN.dest] end
    FR.arM = type(r.ar) == "table" and not r.ar.key and r.ar or nil; FR.hmSl = true; buildRoute(S.x, S.z, r.kind == "avd" and (r.pi or #PLAN.wps + 1) or (r.kind == "wp" or r.kind == "ppos" or r.kind == "dep") and (r.pi or 1) or (#PLAN.wps + 1)); FR.hmSl = nil
    if #ROUTE < 2 then return end
    legIdx = 2; M.lat = "LNAV"; M.vert = "VNAV"; M.athr = "SPD"; M.auto = true; M.spdSelMode = false; M.desCap = nil
    if r.circ then FR.cmd("hold here " .. r.circ); if r.seek then FR.hmHeld = { r = ROUTE, t = S.t, k = 0, dest = PLAN.dest }; FR.askH = ROUTE[legIdx] end; msg("RESTARTED: HOLDING ON"); return end
    msg("RESTARTED IN FLIGHT: GOING ON TO " .. tostring(ROUTE[2].kind ~= "wp" and PLAN.dest and PLAN.dest:match("^[^/]+") or ROUTE[2].name)); return
  end
  local on, cur = false, nil
  if FR.wasAir then return end
  if M.phase == "APPROACH" or M.phase == "PARKED" then FR.ifN = 0; if M.phase == "PARKED" then FR.ifX = nil end end
  if M.phase == "PARKED" or S.onGround and not (FR.vt and FR.vt.on) or M.phase == "ROLLOUT" then
    -- a takeoff roll, a controls check and the countdown between two landings are written down too (to, chk, lg: see FR.rollStart)
    local w = M.phase == "TAKEOFF" and "to" or M.phase == "CHECK" and "chk" or (M.phase == "ROLLOUT" or M.phase == "FLARE") and "ro" or M.phase == "PARKED" and FR.lg and FR.lg.left and "lg" or nil
    if w and w == FR.rsKey and t - (FR.rsT or 0) < 20 then return end
    if w then FR.rsKey = w; FR.rsT = t; saveT("/resume.txt", { t = FR.wall(), on = w == "to" and M.auto, kind = "dep", pi = 1, dest = PLAN.dest, gnd = w, gy = groundY })
    elseif FR.rsKey ~= "" then FR.rsKey = ""; FR.del("/resume.txt") end
    return
  end
  if M.ap and (M.lat == "LNAV" or M.lat == "LOC" or M.lat == "RWY" or FR.esc) then on = true; cur = curLeg() elseif FR.vt and FR.vt.on then on = M.auto and true or false end
  local h = on and M.lat == "LNAV" and ROUTE[legIdx]; h = h and h.kind == "hold" and h.hold and not h.clb and not h.link and ((h.hold.turn == "L") and "L" or "R") or nil
  local fld = PLAN.dest == "FIELD" and AIRPORTS.FIELD or nil
  local key = tostring(on) .. "/" .. tostring(cur and cur.kind) .. "/" .. tostring(cur and (cur.pi or cur.name)) .. "/" .. tostring(PLAN.dest) .. "/" .. tostring(h) .. tostring(FR.short ~= nil) .. tostring(FR.hmHeld ~= nil) .. (FR.arAt and FR.arAt.k + (FR.arAt.nd or 0) .. tostring(FR.arAt.done) or "")
  if key == FR.rsKey and t - (FR.rsT or 0) < 20 then return end
  FR.rsKey = key; FR.rsT = t
  saveT("/resume.txt", { t = FR.wall(), on = on, kind = cur and cur.kind or "wp", pi = cur and cur.pi, dest = PLAN.dest, circ = h, seek = FR.hmHeld and true or nil, short = FR.short and FR.short == AIRPORTS[PLAN.dest] or nil, fld = fld, ar = FR.arM })
end
function FR.del(p) if LOST.full then LOST.full[p] = nil; if next(LOST.full) == nil then LOST.full = nil end end; for _, x in ipairs({ "", ".tmp", ".bak" }) do pcall(function() if fs.exists(p .. x) then fs.delete(p .. x) end end) end end      -- (an older copy must not come back)
-- The computer was switched on while the plane rolls fast: stop it like after a landing, straight along the runway. It used to count as
-- parked: no steering, no elevator, and a plane still fast enough left the ground again with the engines off (simulated: crash).
function FR.rollStart(r)
  rwyDep = { x = S.x, z = S.z, crs = S.hdg, elev = groundY }; M.toT = now(); M.sgOk = LEARN.flown
  M.phase = "ROLLOUT"; M.tdT = now() - 2; M.td = nil; M.auto = false; M.roRw = nil; M.roNeutral = r and r.gnd == "chk" or nil
  if r and r.gnd == "to" then FR.flyOn = now(); msg("RTO: RESTART")
  else msg(M.roNeutral and "CONTROL CHECK STOPPED: THE COMPUTER RESTARTED" or "GROUND RESTART") end
  M.roMsg = M.msg
end
-- The computer restarted on the final, in the flare or in a hop after the touchdown, and the plane is still where it should be: land. (It always
-- climbed away for a whole new round; one that was already rolling at 80 m/s with a wheel in the air was pulled up and fell back.)
function FR.bootLand(r)
  local hop = r and r.gnd == "ro"      -- it had touched the runway and is a metre up again: there is nothing left to choose
  local rw = r and (hop or r.on and (r.kind == "rwy" or r.kind == "faf")) and FR.wall() - (r.t or 0) < 60 and r.dest == PLAN.dest and AIRPORTS[r.dest]
  if not rw then return end
  local dx, dz = rwyDir(rw); local al, off = (S.x - rw.x) * dx + (S.z - rw.z) * dz, (S.x - rw.x) * (-dz) + (S.z - rw.z) * dx
  local A, h = APP(rw), S.y - CFG.gearOffset - FR.rwElev(rw, S.x, S.z)
  if not hop and A.tooShort or al < -6000 or abs(off) > ((h < 20) and 10 or 25) or abs(wrap180(S.trk - rw.crs)) > 4 or abs(S.roll) > 8 then return end
  local low = h <= max(CFG.flareH, (-S.vs - 0.9) / 0.15)
  if low and not hop and (al < -800 * max(1, FR.sv ^ 2) or rw.len and rw.len - al < (h * 25 + pmax(LPERF.roll)) * FR.farK(rw.elev) + NOSE) then return end      -- too far from it, or too little of it left
  if not low and abs(A.elevC - CFG.gearOffset - FR.rwElev(rw, S.x, S.z) + max(A.aim - al, 0) * A.tan - h) > 10 + h * 0.1 then return end      -- not on the way down
  groundY = S.y - CFG.gearOffset - h; S.ra = h; FR.gnd.t = now()
  buildRoute(S.x, S.z); ROUTE = { ROUTE[1], ROUTE[#ROUTE] }; legIdx = 2; FR.rsAt = nil; FR.keepY = nil
  M.lat = "LOC"; M.auto = true; M.fpaS = S.fpa
  if low then M.phase = "FLARE"; M.vert = "FLARE"; FR.landRw = rw; FR.floatT, FR.floatV, FR.floatW, FR.floatA = nil, nil, nil, nil; M.flareT = S.clk; M.flareV = S.vs; M.flareThr = thrCmd else M.phase = "APPROACH"; M.vert = "GS" end
  FR.bootLow = h < 60 and rw or nil      -- (where it touches now says nothing about the next landing: that one came down up to 226 m too early)
  msg("RESTARTED: STILL LANDING"); return true
end
function FR.airStart()
  M.phase = "AIR"; M.ap = true; M.lat = "HDG"; M.hdgSel = round(S.hdg) % 360
  M.vert = "ALT"; M.altSel = round(max(S.y, groundY + 60, FR.terrFloor() or -1e9)); M.athr = "SPD"; M.spdSel = clamp(round(S.V), round(CFG.Vclb * 0.7), round(CFG.Vclb * 1.06))
  I.v.i = 0.58 * CFG.thrK; I.q.i = 0.15; msg("AIR RESTART: HDG/ALT hold")
  FR.rsAt = now(); FR.rsHdg = M.hdgSel; FR.keepY = S.y
  if FR.pw0 and FR.prop then local x = min(S.V / ENG[1].a0, 0.95); FR.pw0 = clamp((FR.pw0 - x) / (1 - x), 0, 1) end
  if FR.pw0 then setThrust(FR.pw0); I.v.i = FR.pw0; FR.pw0 = nil end      -- the engines run on as they were set: go on from there (it began at nothing, and climbed back to the speed for 5 s)
  -- it was landing in a field because the fuel ends: go on with that at once, there is none to climb back for
  local r = loadT("/resume.txt", nil)
  if r and r.fld and FR.wall() - (r.t or 0) < 120 then
    AIRPORTS.FIELD = r.fld; FR.fldDest = PLAN.dest; PLAN.dest = "FIELD"; buildRoute(S.x, S.z); ROUTE = { ROUTE[1], ROUTE[#ROUTE] }; legIdx = 2; FR.rsAt = nil
    M.phase = "APPROACH"; M.lat = "LOC"; M.vert = "GS"; M.auto = true; msg("NO FUEL FOR A RUNWAY: LANDING IN THE FIELD AHEAD")
  else FR.bootLand(r) end
end
-- The computer started while the world stood still (loading, physics paused): it looked parked, but the wheels hang free
-- and it had been flying. As soon as the plane moves fast again, take over as after any restart in the air.
function FR.frozenTick()
  local B = FR.bootR      -- the same on the ground: it stood still while the world was loading, and rolls on now
  if B then
    if M.phase ~= "PARKED" or S.clk - B.t > 60 then FR.bootR = nil
    elseif S.onGround and S.V > max(12 * min(FR.sv, 1), 8) then B.n = B.n + 1; if B.n > 2 then FR.bootR = nil; FR.rollStart(B.r); return end
    else B.n = 0 end
  end
  if not FR.wasAir then return end
  if FR.wow.raw == true or M.phase ~= "PARKED" then FR.wasAir = nil; return end
  FR.frN = (S.V > 45 * min(FR.sv, 1)) and (FR.frN or 0) + 1 or 0
  if FR.frN < 3 then return end
  FR.wasAir = nil; FR.gnd.here = nil; FR.gnd.off = nil; FR.gnd.t = 0; FR.gnd.n = 0
  groundY = min(CFG.groundY, S.y - CFG.gearOffset - 30); FR.wow.bad = nil; FR.wow.seenAir = nil
  updateState(); updateState(); FR.airStart()
end
FR.cmd = cmd
-- ===== aircraft that can also take off and land straight up =====  (pp_vert.lua and hover.lua; without them FR.vt is nil and none of this is ever called)
function FR.vtLoad()
  if not (CFG.profile and fs.exists("/craft.txt") and fs.exists("/pp_vert.lua") and fs.exists("/hover.lua")) then return end
  -- (what pp_vert.lua needs of here and cannot reach otherwise; set changes: g = height of the ground, t = thrust, d = where it took off)
  local U = { rs = outRS, thr = thrOut, I = I, zero = resetI, brk = setBrake, surf = setSurface, push = setThrust, save = saveT, load = loadT, THRS = THRS, ENG = ENG,
    set = function(k, v) if k == "g" then groundY = v elseif k == "t" then thrCmd = v elseif k == "d" then rwyDep = v end; return groundY end }
  local ok, e = pcall(function() assert(loadfile("/pp_vert.lua", nil, _ENV))(FR, _G.FMS, U).start(assert(loadfile("/hover.lua", nil, _ENV))()) end)
  if not ok then FR.vt = nil; msg("NO VERTICAL TAKEOFF: " .. tostring(e)) end
end
-- ===== how far the fuel goes =====
-- Other programs may tell how much there is (owner, 2026-12-26: "something like an api"). Whoever is told nothing assumes that there is enough: no warning, no refusal, no way to another runway.
-- A report is a table: amount (in any unit), capacity (the same unit: for the percentage), burn (the same unit per second), minutes (how long it lasts). One of amount and minutes is needed.
-- It comes from  1. /pp_fuel.lua on this computer: it gives back a function that is asked every 2 s, or is a program with a loop of its own;  2. os.queueEvent("pp_fuel", report) from any program here;
-- 3. another computer on a WIRED modem: modem.transmit(7710, 7710, { pp_fuel = report, to = this computer's number or nil }). Nothing by radio: anybody could say that the tanks are empty.
-- It counts for 30 s. The own reading of tanks and engines counts only when it is switched on (EXTRAS > FUEL, or /fuel own on).
FR.fuel, FR.FCH = {}, 7710
function FR.fuelTell(r)      -- -> true, or false and what is wrong with it
  if r == nil or r == false then FR.ft = nil; return true end
  if type(r) ~= "table" then return false, "NOT A TABLE" end
  local function num(k) local v = r[k]; if v == nil then return nil end; if type(v) ~= "number" or v ~= v or v < 0 or v == math.huge then return nil, k:upper() .. " IS NO NUMBER" end; return v end
  local v, bad = {}, nil; for _, k in ipairs({ "amount", "capacity", "burn", "minutes" }) do local x, e = num(k); v[k] = x; bad = bad or e end
  if bad and r.minutes == math.huge and v.amount then bad = nil end      -- (amount through a burn of 0: it lasts for ever)
  if bad then return false, bad end
  if not v.amount and not v.minutes then return false, "NO AMOUNT, NO MINUTES" end
  local q = { t = now(), k = v.amount and "a" or "s", a = v.amount or v.minutes * 60, cap = v.amount and v.capacity and v.capacity > 0 and v.capacity or nil, sure = v.minutes ~= nil }
  q.b = v.minutes and (v.minutes > 0 and max(q.a, 1e-9) / (v.minutes * 60) or nil) or v.burn and v.burn > 0 and v.burn or nil
  if v.minutes == 0 then q.a = 0 end
  FR.ft = q; return true
end
function FR.fuelTold() local q = FR.ft; if q and (now() - q.t > 30 or now() < q.t - 5) then FR.ft = nil; q = nil end; return q end
function FR.fuelKey() local q = FR.fuelTold(); return q and q.k or FR.set.tank and "own" or nil end      -- where the figures come from: a = told, s = told in seconds only, own; nil = nobody says anything
function FR.fuelB()      -- what it burns per second, for planning: what the last flight burnt by the same source, or what is told
  local q, k = FR.fuelTold(), FR.fuelKey(); local l = k and (LEARN.bk or "own") == k and LEARN.burn or nil
  return q and q.b and max(q.b, l or 0) or l
end
function FR.fuelSay()      -- one line: who tells the fuel, and how much it is
  local q, k = FR.fuelTold(), FR.fuelKey(); if not k then return "NO FUEL REPORT: ASSUMING ENOUGH" end
  local t = FR.fuelAll(); if not t then return "FUEL: THE TANKS CANNOT TELL" end
  local b = FR.fuel.burn or FR.fuelB(); local s = q and q.cap and round(100 * min(q.a / q.cap, 1)) .. "%" or k ~= "s" and tostring(round(t)) or nil
  return "FUEL: " .. (s or "") .. (b and (s and ", " or "") .. min(floor(FR.rt(t / b) / 60), 9999) .. " MIN" or "")
end
function FR.setTank(on) FR.set.tank = on or nil; saveT("/apset.txt", FR.set); return on and "IT READS THE TANKS ITSELF" or "TANKS ARE NOT READ: IT ASSUMES THERE IS ENOUGH" end
-- the listeners, each in a thread of its own: a broken program of somebody else must never stop the flying
function FR.fuelGet(r, who) local ok, e = FR.fuelTell(r); if not ok and FR.fuelE ~= e then FR.fuelE = e; msg("FUEL REPORT NOT UNDERSTOOD: " .. e) elseif ok then FR.fuelE = nil; FR.fuelW = r and who or nil end end
function FR.fuelPrg()      -- /pp_fuel.lua: read here and not at the start, for it may be a whole program that never gives back
  local n = 0
  while true do
    if n < 5 and fs.exists("/pp_fuel.lua") then
      local env = setmetatable({ print = function() end, write = function() end }, { __index = _G })      -- (what it prints would stand across the pages)
      local ok, m = pcall(function() local f = assert(loadfile("/pp_fuel.lua", nil, env)); return f() end)
      if ok and type(m) == "table" then m = m.fuel end
      while ok and type(m) == "function" do
        local o2, r = pcall(m); if not o2 then ok, m = false, r; break end
        FR.fuelGet(r, "FILE"); n = 0; sleep(2)
      end
      if not ok then
        if tostring(m):find("Terminated", 1, true) then error(m, 0) end
        n = n + 1; print("pp_fuel.lua: " .. tostring(m)); if n == 1 or n == 5 then msg(n == 5 and "FUEL PROGRAM SWITCHED OFF: IT FAILED" or "FUEL PROGRAM FAILED: " .. tostring(m):gsub("^.-:(%d+): ", "LINE %1: "):sub(1, 60)) end
      else n = 5 end      -- (it has ended by itself)
    end
    sleep(10)
  end
end
function FR.fuelEv() while true do local _, r = os.pullEvent("pp_fuel"); FR.fuelGet(r, "EVENT") end end
function FR.fuelNet()
  while true do local _, side, ch, _, m = os.pullEvent("modem_message")
    if ch == FR.FCH and type(m) == "table" and m.pp_fuel ~= nil and (m.to == nil or m.to == os.getComputerID()) then
      local ok, w = pcall(peripheral.call, side, "isWireless"); if ok and w == false then FR.fuelGet(m.pp_fuel, "WIRE") end end end
end
function FR.fuelOpen()      -- the wired modems of this computer listen
  while true do
    for _, s in ipairs({ "top", "bottom", "left", "right", "front", "back" }) do
      if peripheral.getType(s) == "modem" then pcall(function() if peripheral.call(s, "isWireless") == false and not peripheral.call(s, "isOpen", FR.FCH) then peripheral.call(s, "open", FR.FCH) end end) end end
    sleep(20)
  end
end
FR.ears = { FR.fuelPrg, FR.fuelEv, FR.fuelNet, FR.fuelOpen }
-- all fuel on board against time gives what is burnt per second; the last flight's figure is kept for planning
function FR.fuelAll()
  local q = FR.fuelTold(); if q then return q.a end
  if not FR.set.tank then return nil end
  if not FUEL.fuelN or FR.prop and not (FUEL.tanks and #FUEL.tanks > 0) then return nil end
  if FUEL.tanks and #FUEL.tanks > 0 and (FUEL.scanned or 0) < #FUEL.tanks then return nil end
  local s, any = (FUEL.tanks and #FUEL.tanks > 0) and FUEL.total or 0, FUEL.tanks and #FUEL.tanks > 0; for i = 1, #ENG do s = s + (FUEL.e[i] or 0); any = any or FUEL.e[i] end
  return any and s or nil      -- (ion, creative and solid fuel thrusters cannot tell: that is not "empty")
end
-- Engines that get their fuel from outside (a pump, a hose, a tank nobody told the computer of) or tanks that fill up in flight: a level that dips and comes back is no fuel that runs out.
-- hi = the level it came down from; fall = the deepest dip that was filled up again; fed = something flows in. -> true: nothing speaks for a shortage now
function FR.fuelFed(U, tot)
  local w = U.w; if not w then w = { hi = tot, lo = tot, t = S.clk }; U.w = w end
  local own = FR.fuelKey() == "own" and FUEL.tanks and #FUEL.tanks > 0; local fed = (LEARN.bk or "own") == FR.fuelKey() and LEARN.fed      -- (the computer pumps itself there, and reads tank after tank: the sum jumps. Only the long view counts)
  if thrCmd < 0.1 then U.idle = S.clk end      -- (engines idle: a level that stays says nothing)
  if not own then
    local r = tot - w.lo
    if r > max(0.002 * w.hi, 1) then U.fed = true end
    if tot >= w.hi - 0.1 * (w.hi - w.lo) then if U.fed then U.fall = max(U.fall or 0, w.hi - w.lo) end; if tot >= w.hi or r > 0 then w.hi, w.lo, w.t = tot, tot, S.clk end
    else w.lo = min(w.lo, tot) end
  end
  local o; for _, q in ipairs(U.s or {}) do if q[1] >= (U.idle or 0) then o = q; break end end
  if o and S.clk - o[1] >= (own and 150 or 60) and (o[2] - tot) / (S.clk - o[1]) <= 0.001 then U.fed = true; return true end      -- it pushes, and the level stays
  if own or not (U.fed or fed) then return false end
  return tot - w.lo > max(0.002 * w.hi, 1) or w.hi - tot <= min(1.5 * max(U.fall or 0, fed or 0, 0.1 * w.hi), 0.6 * w.hi)      -- it is coming back, or no deeper than it was filled up before (LEARN.fed: on earlier flights)
end
-- the trip as it is flown: distance, time, fuel; after the landing it becomes the card on the screen and a line in the logbook
function FR.tripTick()
  local ph = M.phase
  if ph == "PARKED" then
    if FR.trip and not FR.trip.sink then FR.trip = nil end
    local b, bd; for id, r in pairs(AIRPORTS) do local d = (r.x - S.x) ^ 2 + (r.z - S.z) ^ 2; if d < 1.6e7 and (not bd or d < bd) then b, bd = r.apt or id:match("^[^/]+"), d end end
    FR.from = b; return
  end
  if ph == "TAKEOFF" then FR.last = nil; FR.trip = nil; return end
  if ph ~= "AIR" and ph ~= "APPROACH" and ph ~= "FLARE" then return end
  local T = FR.trip
  if not T or T.sink then FR.trip = { t0 = S.clk, a0 = FR.pc and FR.pc.A, d = 0, x = S.x, z = S.z, from = FR.from, fuel = FR.fuelAll() }; FR.last = nil; return end
  T.d = T.d + sqrt((S.x - T.x) ^ 2 + (S.z - T.z) ^ 2); T.x, T.z = S.x, S.z
end
function FR.tripTouch(sink)
  local T = FR.trip; if not T then return end
  T.sink = max(sink, T.sink or 0); T.side = abs(NAV.xtk or 0); T.t1 = T.t1 or S.clk; T.a1 = T.a1 or FR.pc and FR.pc.A; T.dest = PLAN.dest
end
function FR.tripEnd()
  local T = FR.trip; FR.trip = nil
  if not T or not T.sink or not T.dest or not T.t1 then return end
  local dt = T.t1 - T.t0; local f1 = FR.fuelAll()
  FR.last = { from = T.from, dest = T.dest, sink = T.sink, side = T.side, d = T.d, t = dt, rt = T.a0 and T.a1 and floor(T.a1 - T.a0 + 0.5) or nil, fuel = T.fuel and f1 and FR.fuelKey() == "own" and not (FR.fuel.fed or LEARN.fed) and max(0, T.fuel - f1) or nil }      -- (buckets: only the own reading knows them)
  if T.d > 8000 and dt > 30 and (FR.lrn() or not LEARN.vavg) then LEARN.vavg = round((LEARN.vavg and (0.6 * LEARN.vavg + 0.4 * T.d / dt) or T.d / dt) * 10) / 10; saveT("/fms_learn.txt", LEARN) end
  local L = loadT("/logbook.txt", {}); L[#L + 1] = FR.last; while #L > 30 do table.remove(L, 1) end; saveT("/logbook.txt", L)
end
-- seconds to add to the time for the bare way from place i of list L on: planned circles, and turning round at the start of it.
-- second value: one of the circles has no end (until CONTINUE is tapped)
function FR.circT(L, i)
  local s, e, v = 0, false, max(CFG.Vcrz or 85, S.onGround and 0 or FR.vMin(), 5)
  local g = math.tan(rad(max(CFG.maxBank - 3, 5)))
  local w, R = L[i or 1], (S.V or 0) ^ 2 / (11 * g)
  -- turning round first: right after a takeoff in the other direction that is a minute or more
  if L == ROUTE and w and not S.onGround and S.V > 5 and not M.hold then local o = rad(abs(wrap180(deg(atan2(w.x - S.x, -(w.z - S.z))) - S.trk))); s = R * (o - sin(o)) / S.V end
  for k = i or 1, #L do local w = L[k]; local h = w.hold
    if h and h.area then local o = FR.arRoute(w, k, (L[k - 1] or S).x, (L[k - 1] or S).z); for q = 2, #o do s = s + sqrt((o[q].x - o[q - 1].x) ^ 2 + (o[q].z - o[q - 1].z) ^ 2) / v end
    elseif h and h.orb and not w.holdDone then local r, H = FR.orbR(w), M.hold and M.hold.id == (w.id or w.name) and M.hold; s = s + 6.28 * r / v * max((h.laps or 1) - (H and H.lap + (H.ang or 0) / 360 or 0), 0); e = e or not h.laps
    elseif h and not w.holdDone then
      local H = M.hold and M.hold.id == (w.id or w.name) and M.hold; local u = H and max(S.gs, 5) or v
      local T, G = math.pi * u / (11 * g), h.legD and h.legD / u or h.legT or 60      -- half a turn, a straight side
      local lap = 2 * (T + G)
      if H then
        -- in the circle: what is left of this lap (the way straight back to the fix is counted already)
        local c = h.crs or H.crs or 0; local o = abs(wrap180(S.trk - c)) / 180; local st, d = H.st, sqrt((S.x - w.x) ^ 2 + (S.z - w.z) ^ 2) / u
        local q = max(G - (H.tA and now() - H.tA or 0), 0)
        local z = (st == "TURN1" and (1 - o) * T + 2 * G + T) or (st == "OUT" or st == "TEAR") and q + T + G or st == "TURN2" and o * T + G
          or st == "PAR" and q + 1.3 * T + G + lap or st == "PART" and o * T + G + ((sqrt((w.x - H.cx) ^ 2 + (w.z - H.cz) ^ 2) < 0.95 * H.R) and 0 or lap) or st == "DIRF" and lap + d or d
        s = s + max(z - d, 0) + max((h.laps or 1) - H.lap - 1, 0) * lap
      else
        -- flying in from the wrong side takes a leg more before the first lap begins
        local a = (L == ROUTE and k == (i or 1) and not S.onGround) and S or L[k - 1]; local x = 0
        if a and h.crs then local t = wrap180(deg(atan2(w.x - a.x, -(w.z - a.z))) - h.crs) * ((h.turn == "L") and -1 or 1); x = (t < -70 and 2 * G + 1.3 * T) or (t > 110 and -0.7 * T) or 0 end
        s = s + x + (h.laps or 1) * lap
      end
      e = e or not h.laps
    end
  end
  return s, e
end
-- seconds for d metres of way: the final at landing speed, the rest at the present speed (on the ground: the average of earlier trips)
function FR.timeTo(d)
  if S.onGround then return d / (LEARN.vavg or (CFG.profile and max((CFG.Vcrz or 80) * 0.9, 5)) or 100) end
  -- the final and the 1.5 km before it: as slow as the wings allow at that height, seldom as slow as Vapp
  local r = PLAN.dest and AIRPORTS[PLAN.dest]; local A = r and APP(r); local L, F, t = 0, 0, 3
  if r then
    L, F = min(d, A.ifDist + 1500), min(d, A.fafDist)
    local function v(h, x) local p = pressAt(h); return max((CFG.Vapp + x) * FR.vk(), min(FR.vAt(FR.aLim(), p), 160 * FR.sv), 5) end
    t = t + F / v(r.elev + CFG.gearOffset + A.fafAgl / 2, 0) + (L - F) / v(A.fafAlt, 8)
  end
  return t + (d - L) / max(S.gs or 0, CFG.Vcrz or 0, 5)
end
-- The fuel ends before any runway is reached: land straight ahead while the engines still run. Without thrust this plane hits the
-- ground at 17 m/s, wherever that is. Only over flat land, with a measured consumption, and when it is certain.
function FR.fieldTick(U)
  local rw = PLAN.dest and AIRPORTS[PLAN.dest]; local k = FR.terr.kind
  local h = S.ra; local t = h / (max(S.V, 15) * 0.052) + 28      -- down on 3 degrees, the flare, and those 10 s
  -- without a radar nobody knows how low the ground is here: allow for the lowest it can be (the plain, the lowest airport), sinking there at 2.4 m/s
  if not (FR.gd and S.t - FR.gd.t < 2.5) then local lo = min(groundY, CFG.groundY); for _, r in pairs(AIRPORTS) do if not r.tmp and (r.x - S.x) ^ 2 + (r.z - S.z) ^ 2 < 1e9 then lo = min(lo, r.elev or lo) end end; t = t + (groundY - lo) / 2 end
  if not rw or not U.burn or U.tot <= 0 or U.endur > t or h < 25 or (k and k ~= "flat") or FR.em or FR.deadN > 0 or M.lat ~= "LNAV" or not M.auto
     or FR.timeTo(NAV.dtg or 0) < U.endur then U.fld = nil; return end      -- (10 s short were let pass as doubt: it fell on the ground 700 m before the runway. A field landing breaks nothing)
  U.fld = (U.fld or 0) + 1; if U.fld < 2 then return end
  local c = rad(S.trk); local D = h / 0.0524 + 3 * S.V
  AIRPORTS.FIELD = { x = S.x + sin(c) * D, z = S.z - cos(c) * D, crs = S.trk, elev = groundY, apt = "FIELD", app = { gs = 3, aim = 0 }, tmp = true }
  FR.fldDest = PLAN.dest; PLAN.dest = "FIELD"; M.hold = nil; buildRoute(S.x, S.z); ROUTE = { ROUTE[1], ROUTE[#ROUTE] }; legIdx = 2
  M.phase = "APPROACH"; M.lat = "LOC"; M.vert = "GS"; M.athr = "SPD"; msg((U.why or "NO FUEL FOR A RUNWAY") .. ": LANDING IN THE FIELD AHEAD")
  return true
end
-- The supply all engines share gets weaker and weaker (each second): what they show for their setting falls steadily, faster than any gust and for longer than a step or a dip. Then
-- the runway that is reached soonest, and if none is reached in time, the field ahead while there is still thrust for a landing. A lasting drop alone is no reason: it flies on with that
function FR.fadeTick()
  if FR.set.noEng then FR.fd = nil; return end
  if M.phase ~= "AIR" and M.phase ~= "TAKEOFF" or FR.deadN > 0 or FR.prop then if M.phase == "PARKED" or FR.deadN > 0 then FR.fd = nil end; return end
  if M.phase == "TAKEOFF" then FR.fdL = nil end; local k, w = 0, 0; for i, e in ipairs(ENG) do local lv = thrOut[i] or 0; if not e.getDisplayedThrustKN or lv < 4 then return end
    local ok, v = pcall(e.getDisplayedThrustKN); if not ok or type(v) ~= "number" then return end; k, w = k + abs(v), w + lv / 15 end
  if w == 0 then return end; k = k / w; local f = FR.fd or { L = {}, top = 0, U = { burn = 1, tot = 1, why = "POWER IS FADING" } }; FR.fd = f; local full = w > 0.93 * #ENG
  f.P = f.P and f.P + (k - f.P) * (full and 0.6 or 0.25) or k; if full or f.top == 0 then f.top = max(f.top, f.P) end      -- (at part power the engines show up to an eighth more or less than their setting)
  local L = f.L; if S.vs > 3 and not f.on or M.phase == "TAKEOFF" then f.L = {}; return end; local n = #L; if n > 0 and S.clk - L[n][1] > 2.5 then L = {}; f.L = L elseif n > 0 and S.clk - L[n][1] < 0.45 then return end      -- (not in a climb: the air changes. A gap: at little thrust nothing can be told)
  L[#L + 1] = { S.clk, f.P }; while S.clk - L[1][1] > 13 do table.remove(L, 1) end
  local a = L[1]; local T1 = S.clk - a[1]; if T1 < 10 then return end; local b, c = a, a; for _, q in ipairs(L) do if q[1] - a[1] <= T1 / 3 then b = q end; if q[1] - a[1] <= 2 * T1 / 3 then c = q end end
  local r = (a[2] - f.P) / T1; local lo = min((a[2] - b[2]) / max(b[1] - a[1], 0.1), (b[2] - c[2]) / max(c[1] - b[1], 0.1), (c[2] - f.P) / max(S.clk - c[1], 0.1))
  if f.P < (full and 0.92 or 0.8) * f.top and r > 0.002 * f.top and lo > 0.5 * r then f.r = r elseif not f.on or lo < 0.15 * r or r < 0.001 * f.top then f.r = nil end
  if not f.r then f.U.fld = nil; return end
  f.U.endur = max(f.P / f.top - 0.97 * FR.need(CFG.Vapp), 0) / (f.r / f.top); if not M.ap or M.gaT then return end      -- (so long there is thrust for an approach)
  if FR.fieldTick(f.U) then FR.fdL = true; return end
  if not f.on then f.on = true; local id, d = FR.pick(); local far = PLAN.dest and M.lat == "LNAV" and (NAV.dtg or 0)
    if M.auto and id and not (id == PLAN.dest and far and far < d + 1500) and (not far or FR.timeTo(far) > 0.5 * f.U.endur) then FR.cmd("divert " .. id); msg("POWER IS FADING: LANDING AT " .. id) else msg("POWER IS FADING: LAND SOON") end end
end
function FR.fuelTick()
  local U = FR.fuel; local tot, Q, k = FR.fuelAll(), FR.fuelTold(), FR.fuelKey()
  if U.k ~= k then      -- somebody else tells it now, or nobody: what was measured and warned of counts no more
    if U.k and U.k ~= "own" and not k and (M.phase == "AIR" or M.phase == "APPROACH") then msg("NO FUEL REPORT ANY MORE: ASSUMING ENOUGH") end
    local fl = U.flew; for n in pairs(U) do U[n] = nil end; U.k, U.flew = k, fl
  end
  if not tot then return end
  U.tot = tot
  if M.phase == "PARKED" then
    if U.flew and U.fed and not U.burn then LEARN.burn, LEARN.fed, LEARN.bk = nil, round(U.fall or 0), k ~= "own" and k or nil; saveT("/fms_learn.txt", LEARN)      -- (what it burns is not known then, and no reason to warn before the next flight)
    elseif U.burn and U.flew then LEARN.burn, LEARN.fed, LEARN.bk = tonumber(("%.4g"):format(U.burn)), nil, k ~= "own" and k or nil; saveT("/fms_learn.txt", LEARN) end
    U.s, U.flew, U.burn, U.said, U.low, U.endur = nil, nil, nil, nil, nil, nil; U.w, U.fed, U.fall, U.idle, U.ok, U.z, U.t0 = nil, nil, nil, nil, nil, nil, nil; U.q, U.qt = nil, nil; FR.short = nil; AIRPORTS.FIELD = nil; return
  end
  if M.phase ~= "AIR" and M.phase ~= "APPROACH" then return end
  U.flew = true; U.s = U.s or {}; U.t0 = U.t0 or S.clk
  if tot <= 0 and not Q then      -- everything reads empty: do the engines still push? Then the fuel goes straight through (a pump that brings just what they burn)
    U.z = U.z or S.clk; if S.clk - U.z < 4 then return end
    for i, e in ipairs(ENG) do if (thrOut[i] or 0) >= 2 and e.getDisplayedThrustKN then local ok, v = pcall(e.getDisplayedThrustKN); if ok and type(v) == "number" and abs(v) > 0.1 * ((FR.eng[i] or {}).best or 0) and abs(v) > 0 then U.fed, U.burn, U.endur = true, nil, nil; return end end end
  else U.z = nil end
  local L = U.s; local n = L[#L]
  if not n or S.clk - n[1] >= 15 then L[#L + 1] = { S.clk, tot }; if #L > 13 then table.remove(L, 1) end end
  local o = L[1]
  local lb = (LEARN.bk or "own") == k and LEARN.burn or nil
  if S.clk - o[1] >= 60 then local b = (o[2] - tot) / (S.clk - o[1]); U.burn = b > (Q and 1e-6 * o[2] or 0.001) and b or nil
    -- ten times what earlier flights burnt (full thrust is five) is no consumption but a wrong reading: never land in a field for that
    if lb and b > 10 * lb and not Q then U.burn = nil; U.s = { { S.clk, tot } } end end
  if not (Q and Q.b) and FR.fuelFed(U, tot) then      -- (a warning that was given goes when it holds for half a minute)
    U.burn, U.endur = nil, nil; U.ok = U.ok or S.clk
    if S.clk - U.ok > 30 and (U.low or U.said) then U.low, U.said = nil, nil; msg("THE TANKS FILL UP AGAIN: FUEL IS FINE") end
    return
  end
  U.ok = nil
  if U.fed and S.clk - U.w.t >= 45 and U.w.hi > tot then U.burn = (U.w.hi - tot) / (S.clk - U.w.t) end      -- the supply has ended: counted from the last time it was full
  if Q and Q.b then      -- told what it burns: minutes are taken as they are, a burn is smoothed (full thrust in the climb is no reason to worry)
    U.q = (Q.sure or not U.q) and Q.b or U.q + (Q.b - U.q) * min((S.clk - (U.qt or S.clk)) / 60, 1); U.qt = S.clk; U.burn = U.q; U.fed = nil
  end
  U.endur = U.burn and tot / U.burn or (lb and not U.fed and tot / lb) or nil
  -- a first climb with small tanks on a pump looks like tanks that run dry in a minute. Nobody knows this aircraft yet: wait until half is gone, 3 minutes at most
  if not (Q and Q.b) and tot > 0.5 * U.w.hi and not lb and not U.fed and S.clk - U.t0 < 180 then U.endur = nil end
  if tot <= 0 then U.endur = 0 end
  if S.clk - U.t0 < 60 and not (Q and Q.sure) then return end      -- (not measured yet on this flight: what earlier flights burnt was warned of before the takeoff)
  if not U.endur or not M.ap or M.phase ~= "AIR" or M.gaT then return end
  if FR.fieldTick(U) then return end
  -- never circle until the tanks are empty: leave while there is still time for a landing, and one more try
  if M.hold or (M.lat == "LNAV" and ROUTE[legIdx] and (ROUTE[legIdx].kind == "hold" or not PLAN.dest or FR.arCur())) then
    local id, w = FR.pick()
    if id and U.endur < FR.timeTo(w) * 1.25 + 210 then U.low = true; FR.cmd("divert " .. id); msg("FUEL LOW: LANDING AT " .. id); return end
  end
  local need = PLAN.dest and M.lat == "LNAV" and (NAV.dtg or 0) / max(S.V * 0.9, 5) or nil
  if U.endur < 300 and not U.low then
    U.low = true
    -- short of fuel: a runway that is clearly closer than the destination is taken at once
    local best, bd = FR.pick()
    if M.auto and need and best and U.endur < need + 90 and bd + 2000 < 0.85 * (NAV.dtg or 0) then FR.cmd("divert"); msg("FUEL LOW: LANDING AT " .. tostring(PLAN.dest))
    else msg(string.format("FUEL LOW: %d MIN LEFT", max(0, floor(FR.rt(U.endur) / 60)))) end
  elseif need and U.endur < 1.15 * need + 60 and not U.said and not U.low then U.said = true; msg("FUEL MAY NOT REACH " .. tostring(PLAN.dest)) end
end
-- ===== self-test while parked =====
-- This plane is rebuilt often, and a signal to a place where nothing stands any more is noticed by nobody. So /parts.txt keeps which
-- block stood at every place the program uses, and the weight, at the last good landing; parked, the places are looked at again: one
-- read per tick, a round every 10 s, never while rolling. A false alarm would be worse than no test at all, therefore:
--   * a part that could not be read (or is no engine / wheel / bearing) at that landing is not in the record and not tested
--   * a read that ends in an error proves nothing. An empty place counts after three rounds and 25 s: a world still loading looks empty too
--   * more than half of the places empty at once is no missing part but another plane: twice the patience, CHANGED instead of MISSING
FR.st = { s = "CHECKING", bad = {}, miss = {}, f0 = {} }
function FR.stParts()
  local L, seen, num = {}, {}, {}
  local function add(nm, kind, x, y, z)
    local k = x .. "," .. y .. "," .. z; if seen[k] then return end      -- (the nose wheel is also one of the steered wheels)
    seen[k] = true; num[nm] = (num[nm] or 0) + 1; L[#L + 1] = { x, y, z, nm = nm, n = num[nm], kind = kind }
  end
  for _, o in ipairs(CFG.engines) do
    local c = o.prop and (o.prop.ctl or {}); local p = c and type(c.per) == "table" and (c.per.router or c.per)
    if p then add("ENGINE", (c.kind or "RotationSpeedController"):match("[^:_]+$"), p[1], p[2], p[3]) elseif not c then add("ENGINE", "thruster", o[1], o[2], o[3]) end      -- (a propeller itself cannot be asked: its control is)
  end
  for _, o in ipairs(FR.whl) do add("WHEEL", "wheel", o[1], o[2], o[3]) end
  -- the surfaces are addressed from the redstone router; the bearing stands rrOff away from that, seen from the peripheral router
  -- (as in steamLoop; {0,0,2} on the first aircraft: its five bearings were found exactly there, rec/layout_body.txt)
  local r = CFG.rrOff or { 0, 0, 2 }
  for _, m in ipairs(CFG.mixer or {}) do
    add(m.yaw and "RUDDER" or m.lf and "LANDING FLAP" or m.roll and "WING FLAP" or "TAIL FLAP", "bearing", m[1] - r[1], m[2] - r[2], m[3] - r[3])
  end
  for _, p in ipairs(L) do p.id = (num[p.nm] > 1 or p.nm == "ENGINE") and p.nm .. " " .. p.n or p.nm end
  return L
end
function FR.stKey()      -- the record belongs to this set of places: after a new setup it is void
  local t = { CFG.profile or "", CFG.profile and CFG.mass or 0 }
  for _, l in ipairs({ CFG.engines, CFG.mixer or {}, { CFG.rrOff or { 0, 0, 2 } } }) do for _, o in ipairs(l) do t[#t + 1] = o[1] .. "," .. o[2] .. "," .. o[3] end end
  return table.concat(t, " ")
end
function FR.stKeep(own) local st = FR.st; st.want, st.new, st.next, st.i, st.own = 1, {}, 0, nil, own end      -- note the plane as it is, as soon as it stands
function FR.stFuel()      -- engines without fuel; second value: one reads empty, but only once so far (it may be filling up just now)
  local L, wait, f0 = {}, false, FR.st.f0; if FR.fuelKey() ~= "own" then return L, false end
  for i = 1, #ENG do
    if FUEL.fuelN and FUEL.e[i] == 0 then
      f0[i] = f0[i] or FUEL.fuelN
      if FUEL.fuelN > f0[i] then L[#L + 1] = i else wait = true end
    else f0[i] = nil end
  end
  return L, wait
end
function FR.stEval()      -- one round is complete: what does it say?
  local st = FR.st; local R, L, got = st.rec, st.L, st.got
  local bad, chg, wait, noSurf, nR, nM = {}, nil, false, false, 0, 0
  local function sure(id, hit, n, secs)      -- seen n rounds in a row, for that long?
    if not hit then st.miss[id] = nil; return false end
    local m = st.miss[id] or { n = 0, t = S.clk }; st.miss[id] = m; m.n = m.n + 1
    if m.n >= n and S.clk - m.t >= secs then return true end
    wait = true; return false
  end
  local function gone(g) return g and g.ok and not g.t end
  for i, p in ipairs(L) do if R.p[p.id] then nR = nR + 1; if gone(got[i]) then nM = nM + 1 end end end
  local lots = nM > 1 and nM > nR / 2
  for i, p in ipairs(L) do
    local r, g = R.p[p.id], got[i]
    if r and not (g and g.ok) then wait = true      -- an error: not known
    elseif r then
      local other = g.t and g.t ~= r[4]
      -- another block of the same kind, or a wheel found next to its old place: not missing, but not the plane that flew
      if sure(p.id .. "*", other and g.t:find(p.kind) or r[1] ~= p[1], 3, 25) then chg = chg or "PARTS" end
      if sure(p.id, gone(g) or (other and not g.t:find(p.kind)), lots and 6 or 3, lots and 50 or 25) then
        if lots then chg = "PARTS"; noSurf = noSurf or p.kind == "bearing" else bad[#bad + 1] = p end
      end
    end
  end
  local kg = got.kg
  if R.kg and not kg then wait = true
  -- lighter counts sooner than heavier: without its fins and ailerons the first aircraft was only 2.2 % lighter, and said nothing (2026-12-22)
  elseif sure("kg", R.kg and (kg / R.kg > 1.03 or kg / R.kg < 0.985), 3, 25) then chg = chg or "WEIGHT" end
  st.bad, st.chg, st.wait, st.noSurf, st.kg = bad, chg, wait, noSurf, { R.kg, kg }
  st.all = nR == #L
  st.s = #bad > 0 and "PROBLEM" or chg and "CHANGED" or wait and "CHECKING" or "OK"
  local say = #bad == 1 and bad[1].id .. " IS MISSING: RUN SETUP" or #bad > 1 and #bad .. " PARTS ARE MISSING: RUN SETUP" or noSurf and "PLANE WAS CHANGED: RUN SETUP BEFORE YOU FLY" or chg and "PLANE WAS CHANGED: DO THE CONTROLS CHECK FIRST" or nil
  if say and say ~= st.said then msg(say) end      -- said when it is found, not every 10 s
  if say or st.s == "OK" then st.said = say end
end
function FR.stNote()      -- a round for the record: up to three, then what is still unknown is left out
  local st = FR.st; local all = st.got.kg ~= nil
  for i, p in ipairs(st.L) do
    local g = st.got[i]
    if g and g.ok and g.t and g.t:find(p.kind) then st.new[p.id] = { p[1], p[2], p[3], g.t }
    elseif not st.new[p.id] then
      all = false      -- broken off in this landing: it stays in the record (unless the player said so or took off without it), or nobody would ever miss it
      if st.want >= 3 and g and g.ok and not g.t and st.rec and not st.own and not (st.went or {})[p.id] then st.new[p.id] = st.rec.p[p.id] end
    end
  end
  if not all and st.want < 3 then st.want = st.want + 1; return end
  st.rec = { key = FR.stKey(), t = now(), kg = st.got.kg, p = st.new }; saveT("/parts.txt", st.rec)
  st.want, st.new, st.miss, st.said, st.next = nil, nil, {}, nil, 0      -- and tested against it at once
end
function FR.stTick()
  local st = FR.st
  if M.phase ~= "PARKED" or S.V > 0.5 or FR.wasAir then
    st.i = nil
    if M.phase == "TAKEOFF" or M.phase == "AIR" then st.s, st.bad, st.miss, st.want, st.wait, st.chg, st.noSurf, st.next = "CHECKING", {}, {}, nil, nil, nil, nil, 0 end
    return
  end
  FR.stFuel()
  if not st.i then
    if S.clk < (st.next or 0) then return end
    if st.rec == nil then local r = loadT("/parts.txt", nil); st.rec = r and type(r.p) == "table" and r.key == FR.stKey() and r or false end
    if not st.rec and not st.want then st.s, st.all, st.next = "OK", nil, S.clk + 10; return end      -- never landed yet: nothing to compare with
    st.L, st.got, st.i = FR.stParts(), {}, 0
  end
  st.i = st.i + 1; local i, got, p = st.i, st.got, st.L[st.i]
  if i <= #st.L + 1 then queue(function()
    if M.phase ~= "PARKED" then return end
    if p then local ok, t = pcall(PR.getType, p[1], p[2], p[3]); got[i] = { ok = ok, t = ok and type(t) == "string" and t or nil }
    else local ok, m = pcall(sublevel.getMass); got.kg = ok and type(m) == "number" and m > 0 and m or nil end end)
  else
    st.i = nil; st.next = S.clk + 10
    if st.want then FR.stNote() else FR.stEval() end
  end
end
function FR.stWarn()      -- what speaks against a takeoff: the words, and true if it must not go
  local st, GO = FR.st, ". TAKE OFF AGAIN = GO ANYWAY"
  for _, p in ipairs(st.bad) do if p.kind == "bearing" then return p.id .. " IS MISSING: CANNOT TAKE OFF", true end end
  if st.noSurf then return "PLANE WAS CHANGED: RUN SETUP BEFORE YOU FLY", true end      -- the signals go where no surface is
  if FR.sgS and next(FR.sgS) then return ((FR.sgS.nose and "NOSE DIRECTION") or FR.sgN[next(FR.sgS)] or "CONTROLS") .. " SEEMED WRONG" .. GO end
  if #st.bad > 0 then return (#st.bad == 1 and st.bad[1].id .. " IS MISSING" or #st.bad .. " PARTS ARE MISSING") .. GO end
  local f, fw = FR.stFuel()
  if #f > 0 then return "ENGINE " .. f[1] .. " HAS NO FUEL" .. GO end
  if st.chg then return "PLANE WAS CHANGED" .. GO end
  if FR.prWeak then return "PROPELLERS LOOK TOO WEAK TO CLIMB" .. GO end
  if st.wait or fw then return "STILL CHECKING THE PLANE: WAIT HALF A MINUTE" end
end
-- the destination was deleted from the list of runways: never leave the control laws with a name that means nothing
function FR.destCheck()
  local d = PLAN.dest
  if not d then FR.dRw = nil; return end
  if AIRPORTS[d] then FR.dRw = AIRPORTS[d]; FR.dId = d; return end
  if FR.dRw and FR.dId == d and (M.phase == "APPROACH" or M.phase == "FLARE" or M.phase == "ROLLOUT") then AIRPORTS[d] = FR.dRw; msg("LANDING THERE NOW"); return end
  PLAN.dest = nil; FR.destNew = nil; savePlan()
  if M.phase == "AIR" then
    M.auto = false; M.hold = nil
    if M.lat == "LNAV" then if #PLAN.wps > 0 then buildRoute(S.x, S.z, 1) else M.lat = "HDG"; M.hdgSel = round(S.hdg) % 360 end end
    if M.vert == "VNAV" then M.vert = "ALT"; M.altSel = round(max(S.y, FR.terrFloor() or -1e9)); M.athr = "SPD" end
  end
  msg("NO RUNWAY " .. d .. ": PICK A DESTINATION")
end
-- A parked aircraft with nobody at the controls: four rounds a second are enough, twenty cost the server seven times as much. A command, a tap, a key,
-- the lever or any movement ends that at once (FR.wakeT).
function FR.wake() FR.wakeT = now(); if FR.idling then FR.idling = false; os.queueEvent("pp_wake") end end
function FR.idle()
  return M.phase == "PARKED" and S.onGround and S.V < 0.05 and now() - max(FR.wakeT or 0, FR.keyT or 0) > 20 and not (FR.tune or FR.chk or FR.lg or FR.st.i or FR.radarBusy or FR.radarWant or FR.wasAir or FR.bootR)
end
function FR.idleRest()
  FR.appC = nil; FR.idling, FR.idN = FR.idle(), (FR.idN or 0) + 1; if not FR.idling then return end
  local id = os.startTimer(0.2); repeat local e, a = os.pullEvent() until e == "pp_wake" or e == "timer" and a == id      -- (one wait of four ticks, not four of one: every wake-up costs)
end
-- how long until the screens are drawn again
function FR.uiDt()
  if now() - (FR.wakeT or 0) < 30 then return 0.25 end
  return M.phase == "PARKED" and 1 or M.phase == "AIR" and M.ap and S.ra > 60 and 0.5 or 0.25
end
function FR.bug(err)
  local B = FR.bugS or { n = 0 }; FR.bugS = B
  if not err then
    B.ok = (B.ok or 0) + 1
    if B.t and (B.st == 0 and B.ok > 3 or S.clk - B.last > 1) then if (B.st or 0) > 0 and M.phase == "AIR" then msg("AUTOPILOT WORKS AGAIN") end; B.t = nil; B.st = 0; B.go = nil end
    return end
  B.ok = 0
  if B.txt ~= err and S.clk - (B.mt or -99) > (B.n < 5 and 2 or 60) then      -- (each fault once: with twenty a second the messages of the flight were gone, and some texts are different each time)
    B.txt = err; B.mt = S.clk; B.n = B.n + 1; local short = err:match(":(%d+: .*)$") or err; msg("CTRL ERR " .. short:sub(1, 59)); print(err)
    -- (a full disk: an error in here would stop the control loop)
    if B.n <= 5 then queue(function() pcall(function() local f = fs.open("/error.txt", (fs.exists("/error.txt") and fs.getSize("/error.txt") > 20000) and "w" or "a"); if f then f.write(("%s %s/%s/%s y %.0f v %.0f: %s\n"):format(tostring(FR.ver or ""), tostring(M.phase), tostring(M.lat), tostring(M.vert), S.y, S.V, err)); f.close() end end) end) end
  end
  if not B.t then B.t = S.clk; B.st = 0; B.go = nil end; B.last = S.clk
  if S.onGround and not B.go and M.phase == "TAKEOFF" and S.V > CFG.Vr and S.clk - B.t > 0.3 then local ok, st = pcall(FR.canStop); B.go = not (ok and st) end      -- (too late to stop: it takes off)
  if S.onGround and not (B.go and S.V > CFG.Vr * 0.7) and not (M.phase == "TAKEOFF" and S.V > CFG.Vr and S.clk - B.t <= 0.3) then      -- on the wheels: engines to idle, roll out
    if M.phase == "TAKEOFF" and S.clk - B.t > 0.3 then M.phase = "ROLLOUT"; M.tdT = now(); M.auto = false; M.toForce = nil; msg("TAKEOFF STOPPED: AUTOPILOT FAULT") end
    if S.clk - B.t > 0.3 then pcall(setThrust, 0) end; return
  end
  if not M.ap and S.clk - B.t < 0.3 then return end      -- (the pilot is flying: one bad step is nothing)
  local okK, k = pcall(FR.keysNow); k = okK and k or {}; local kb = (k[keys.d] and 1 or 0) - (k[keys.a] and 1 or 0); local kf = (k[keys.s] and 1 or 0) - (k[keys.w] and 1 or 0)
  if B.st == 0 and S.clk - B.t > 0.5 then
    B.st = 1; B.alt = max(round(S.y), groundY + CFG.gearOffset + 60, min(FR.terrFloor() or -1e9, CFG.ceiling - 10)); B.hdg = round(S.trk) % 360
    if not M.ap then B.alt = round(S.y) end
    M.hold, M.roRw, FR.hmDir, FR.syW, FR.syOn, M.apprArmed, M.auto = nil, nil, nil, nil, nil, false, false; FR.tune, FR.kick = nil, nil; setSurface("yaw", 0)
    M.phase = "AIR"; M.liftT = M.liftT or now(); if B.go then M.liftT = now() end
    if M.ap then M.lat = "HDG"; M.hdgSel = B.hdg; M.vert = "ALT"; M.altSel = B.alt; M.athr = "SPD"; msg("AUTOPILOT FAULT: HOLDING HEADING AND ALTITUDE") end
  elseif B.st == 1 and S.clk - B.t > 1.2 then B.st = 2; msg("AUTOPILOT FAULT: BASIC CONTROL, STEER WITH THE KEYS") end
  if B.st > 0 then      -- the keys: bank 20 degrees, climb and descend; let go, and it holds what it has
    if kb ~= 0 then B.hdg = round(S.trk) % 360 end; if kf ~= 0 then B.alt = S.y end
    if M.ap then M.hdgSel = B.hdg; M.altSel = round(B.alt) end
  end
  -- from the first failed step on: flaps left standing where they were rolled a slow aircraft over within a second
  FR.tune, FR.kick = nil, nil; setSurface("yaw", 0)
  pcall(rollLaw, B.st == 0 and 0 or kb ~= 0 and 20 * kb or clamp(0.4 * wrap180(B.hdg - S.trk), -8, 8)); pcall(fpaLaw, B.st == 0 and clamp(S.fpa, -2, 4) or kf ~= 0 and (kf > 0 and 5 or -4) or clamp((B.alt - S.y) * 0.05, -3, 4))
  if not pcall(speedLaw, max(CFG.Vclb or 0, (CFG.V2 or 40) * 1.2) * FR.vk()) then pcall(setThrust, 0.7) end
end
local function controlLoop()
  FR.wake()
  pcall(function() S.mass = sublevel.getMass() end)
  -- (looked at in one go: the call takes a tick, and the screen, drawn just then, stumbled over the raw table)
  pcall(function() local g = aerodynamics.getGravity(); if type(g) == "table" then g = abs(g.y or 11) end; if type(g) == "number" and g ~= 0 then S.grav = g end end)
  pcall(function() local pp = sublevel.getLogicalPose().position; S.press = aerodynamics.getAirPressure(pp.x, pp.y, pp.z) or S.press end)
  if type(S.grav) == "table" then S.grav = abs(S.grav.y or 11) end
  if type(S.grav) ~= "number" or S.grav == 0 then S.grav = 11 end
  FR.fit()
  -- boot: detect airborne restart and resume holding the current state
  parallel.waitForAll(readPose, readVel, FR.readWow, function() if ENG[1] and ENG[1].getPower and not M.booted then local ok, p = pcall(ENG[1].getPower); FR.pw0 = ok and tonumber(p) or nil end end); updateState(); updateState()
  local rs = loadT("/resume.txt", nil); if rs and FR.wall() - (rs.t or 0) > 3600 then rs = nil end
  -- rolling on a saved runway, or where the takeoff began: that is the ground, however high it lies (without a wheel signal a takeoff roll at
  -- Y 110 was taken for flying 47 m up)
  if FR.wow.raw ~= true and S.V > 3 and abs(S.vs) < 1.5 then
    local _, rw = rwyUnder(60, 40)
    for _, e in ipairs({ rw and FR.rwElev(rw, S.x, S.z) or false, rs and rs.gnd and rs.gy or false }) do
      if e and abs(S.y - CFG.gearOffset - e) < ((rs and rs.gnd == "ro") and 2.4 or 1) then groundY = e; updateState(); updateState() end
    end
  end
  -- too slow to be flying (or a wheel has grip): the plane stands on the ground, whatever height that is
  if S.V < 25 * min(FR.sv, 1) or (FR.wow.raw == true and abs(S.vs) < 1 and abs(S.pitch - (CFG.parkPitch or 0)) < 5 and abs(S.roll) < 3) then groundY = S.y - CFG.gearOffset; FR.wow.bad = nil; FR.wow.seenAir = nil; updateState(); updateState() end
  FR.wasAir = not M.booted and FR.wow.raw ~= true and rs ~= nil and not rs.gnd
  -- flying below the height taken for the ground: land lower than that (no wheel signal needed to know it)
  if S.ra < -3 and S.V > 45 * min(FR.sv, 1) and FR.wow.raw ~= true then groundY = S.y - CFG.gearOffset - 30; FR.wow.bad = nil; updateState() end
  local bnc = rs and rs.gnd == "ro" and FR.wall() - (rs.t or 0) < 25 and S.ra < 2.5      -- a hop after the touchdown is not flying
  FR.mainSteer(0, true)      -- (stopped in the middle of a taxi turn: they would still be turned)
  if M.booted then FR.lgNo = "THE COMPUTER HAD A PROBLEM"; if FR.lg and FR.lg.left then FR.legWait(FR.lgNo) end; msg("CTRL loop restarted")
  elseif S.ra > 4 or (not bnc and S.V > 45 * min(FR.sv, 1) and (FR.wow.raw == false or (FR.wow.raw == nil and S.ra > 1))) then      -- the last metres above a runway are flying too
    FR.airStart()
  elseif bnc and S.ra > 0.3 and FR.wow.raw ~= true and FR.bootLand(rs) then      -- (as a roll it did not hold the nose, and came down on it)
  else
    if not (FR.vt and FR.vt.on) then RR.clearAll() end
    if S.V > max(12 * min(FR.sv, 1), 8) then FR.rollStart(rs)
    else
      if S.V > 0.5 then msg("GROUND RESTART") end
      if rs and rs.gnd then FR.bootR = { t = S.clk, r = rs, n = 0 } end
      if rs and rs.gnd == "lg" then FR.legWait("THE COMPUTER RESTARTED") end
    end
  end
  if FR.vt then FR.vt.wake() end
  M.booted = true
  local n = 0
  while true do
    -- one batched tick: sensor reads + all queued writes
    local fns = { readPose, readVel, readKeys, FR.readWow }
    if #distFns > 0 and (S.onGround or (S.ra or 0) < 30 or n % 20 == 0) then
      for i = 1, #distFns do fns[#fns + 1] = distFns[i] end
      local tt = now(); for _, r in pairs(rawDist) do r.t = tt end
    end
    for i = 1, #pending do fns[#fns + 1] = pending[i] end
    if FR.vt then FR.vt.reads(fns) end
    pending = {}; FR.appC = nil
    parallel.waitForAll(table.unpack(fns))
    FR.appC = {}
    updateState()
    if FR.prOut then local okS, eS = pcall(FR.propSense); if not okS and FR.prErr ~= eS then FR.prErr = eS; print(eS) end end
    if FR.prop then thrApply(CFG.thrScale); local okW, eW = pcall(FR.propWatch); if not okW and FR.prErr ~= eW then FR.prErr = eW; print(eW) end; if S.clk > (FR.prT or 0) + 5 then FR.prT = S.clk; if (M.phase == "AIR" and not M.liftT) or S.onGround then FR.propTop() end end end      -- the thrust at this speed, in this air
    FR.frozenTick(); pcall(FR.vapSync)
    if FR.destNew and not M.hold then
      FR.destNew = nil
      if not S.onGround and (M.lat == "LNAV" or M.lat == "LOC") and M.phase ~= "FLARE" and M.phase ~= "TAKEOFF" then
        cmd("reroute " .. (apprActive() and (#PLAN.wps + 1) or activeStart()))
      end
    end
    FR.destCheck()
    updateFlap(S.dt)
    local ok, err; if FR.vt then ok, err = pcall(FR.vt.step, control) else ok, err = pcall(control) end
    pcall(FR.bug, not ok and tostring(err) or nil)
    pcall(FR.tailWatch); pcall(FR.stTick)
    n = n + 1
    if n % 2 == 0 then FR.logLine() end
    if n % 600 == 0 then queue(function() saveT("/fms_learn.txt", LEARN) end) end
    if n % 100 == 0 then for k in pairs(outRS) do outRS[k] = nil end end   -- re-assert all redstone outputs every ~5 s
    if n % 10 == 0 then queue(function() local ok3, pr = pcall(aerodynamics.getAirPressure, S.x, S.y, S.z); if ok3 and pr then S.press = pr end end) end
    if (n % 5 == 0 or FR.idling) and LEVER then queue(function() pcall(FR.leverTick) end) end
    if n % 6 == 3 then queue(function() pcall(FR.engTick); pcall(FR.fadeTick) end) end
    if FR.prOut and abs(S.clk - (FR.prR or -9)) > 0.08 then FR.prR = S.clk; FR.propRead() end      -- (by the clock: a turn of this loop takes one or two game ticks)
    if n % 20 == 15 then pcall(FR.legTick) end
    if (FR.hmId or FR.esc) and n % 20 == 11 then queue(function() pcall(FR.hmTick) end) end
    if FR.nfA[1] and n % 10 == 6 then local okN, eN = pcall(FR.nfTick); if not okN then FR.hmErr = eN end end
    if FR.hmLt then pcall(FR.hmLate) end
    if FR.hmCo then local okH, eH = pcall(FR.hmRun); if not okH then FR.hmCo, FR.hmErr = nil, eH end end
    if n % 40 == 9 then pcall(FR.fuelTick); pcall(FR.tryTick); pcall(FR.tripTick); pcall(FR.lrTick) end
    if n % 10 == 4 then queue(function() pcall(FR.radarRead) end) end
    if n % 1200 == 700 then queue(function() pcall(FR.mapSave) end) end
    if n % 20 == 7 or ((M.phase == "TAKEOFF" or FR.mlR) and (n % 5 == 2 or FR.tw and not FR.thrKnown)) then queue(function() pcall(FR.thrProbe) end) end
    FR.idleRest()
  end
end

-- external command file (also used by the dev bridge)
function FR.cmdFileLoop()
  while true do
    if fs.exists("/cmd.txt") then
      local f = fs.open("/cmd.txt", "r"); local s = f.readAll(); f.close(); fs.delete("/cmd.txt")
      for l in s:gmatch("[^\n]+") do pcall(cmd, l) end
    end
    sleep(FR.idling and 1 or 0.5)
  end
end

msg("Protopilot " .. VERSION .. " ready")
for p, how in pairs(LOST) do if p ~= "full" then
  local n = ({ airports = "SAVED RUNWAYS", fplan = "THE TRIP", wpdb = "SAVED SPOTS", routes = "SAVED TRIPS", fms_learn = "LEARNED VALUES", lperf = "LEARNED VALUES", frame = "CONTROLS CHECK" })[p:match("([%w_]+)%.")] or "SETTINGS"
  msg("FILE DAMAGED: " .. (how == "OLD" and "OLDER COPY USED (" .. n .. ")" or n .. " LOST"))
end end
if AIR.err then msg("AIR CURVE " .. AIR.err)
elseif AIR.match == false then msg("AIR CURVE " .. AIR.sel .. " DIFFERS FROM THIS WORLD") end
-- Add-ons: files /pp_NAME.lua next to this one (radio link, timetable, voice, head-up display). Each gives back a table:
--   title, init(FMS), loop() in a thread of its own, cmd(c, a, line) -> true when the command was for it, note(text) for every message,
--   veto(what) -> a reason against "takeoff" or "land", page(t, kit), status() for the screen.
-- An add-on may never stop the flying: every call is caught, and one that fails five times is switched off until the next start.
FR.ao = { mods = {}, list = {}, bad = {} }
function FR.aoCall(n, f, ...)
  local X = FR.ao; local m = X.mods[n]; if not m or type(m[f]) ~= "function" or (X.bad[n] or 0) >= 5 then return end
  local r = table.pack(pcall(m[f], ...))
  if r[1] then return table.unpack(r, 2, r.n) end
  if tostring(r[2]):find("Terminated", 1, true) then error(r[2], 0) end
  X.bad[n] = (X.bad[n] or 0) + 1; X.err = n .. "." .. f .. ": " .. tostring(r[2]); print(X.err)
  if X.bad[n] == 5 then M.msg = "ADD-ON " .. n:upper() .. " SWITCHED OFF: IT FAILED"; M.msgT = now() end
end
function FR.aoAll(f, ...) for _, n in ipairs(FR.ao.list) do local r = FR.aoCall(n, f, ...); if r then return r, n end end end
function FR.aoLoad()
  for _, n in ipairs({ "link", "airline", "voice", "hud" }) do
    if fs.exists("/pp_" .. n .. ".lua") then
      local ok, m = pcall(function() return assert(loadfile("/pp_" .. n .. ".lua", nil, _ENV))() end)
      if ok and type(m) == "table" then FR.ao.mods[n] = m; FR.ao.list[#FR.ao.list + 1] = n; FR.aoCall(n, "init", _G.FMS)
      else FR.ao.err = n .. ": " .. tostring(m); print(FR.ao.err) end
    end
  end
end
function FR.aoLoop()
  local L = {}; for i, f in ipairs(FR.ears) do L[i] = f end
  for _, n in ipairs(FR.ao.list) do if FR.ao.mods[n].loop then L[#L + 1] = function()
    while (FR.ao.bad[n] or 0) < 5 do FR.aoCall(n, "loop"); sleep(1) end
    while true do sleep(60) end
  end end end
  parallel.waitForAll(table.unpack(L))
end
pcall(FR.aoLoad)
FR.vtLoad()
local function supervise(name, fn)
  return function()
    while true do
      local ok, err = pcall(fn)
      -- Ctrl+T while parked ends the program, or there would be no way to type  setup  (it used to start again at once). In the air never.
      if tostring(err):find("Terminated", 1, true) and M.phase == "PARKED" and S.onGround and S.V < 1 then FR.quit = true; return end
      msg(name .. " RESTART: " .. tostring(err)); print(name, err)
      sleep(0.2)
    end
  end
end
FR.worldInfo(); pcall(FR.mapLoad); FR.nfL = loadT("/zones.txt", {}); pcall(FR.hmLoad); do local r = loadT("/radar.txt", nil); if r then pcall(FR.radarSet, r.at); for _, R in ipairs(FR.radars or {}) do local d = (r.dir or {})[R.n]; R.dir = d ~= "?" and d or nil; R.saved = R.dir; R.off = (r.off or {})[R.n] or 0 end end end
parallel.waitForAny(supervise("CTRL", controlLoop), supervise("UI", uiLoop), supervise("FUEL", fuelLoop), supervise("PATH", FR.syLoop), supervise("ADD-ONS", FR.aoLoop),
  supervise("STEAM", steamLoop), supervise("CMD", FR.cmdFileLoop), supervise("RADAR", function()
    -- searched once by itself on every aircraft, and again on the command "radar"; never while flying
    if not fs.exists("/radar.txt") then FR.radarWant = true end
    FR.radarBusy = nil
    while true do
      if FR.radarWant and M.phase == "PARKED" then FR.radarWant = nil; FR.radarBusy = true; local n = FR.radarFind(); FR.radarBusy = nil
        if n > 0 then msg("RADARS FOUND: " .. n) elseif not FR.radarWant then msg("NO RADAR FOUND") end end
      sleep(2)
    end
  end))
if FR.quit then
  setThrust(0); pcall(RR.clearAll); term.setBackgroundColor(colors.black); term.setTextColor(colors.white); term.clear(); term.setCursorPos(1, 1)
  print("Protopilot has stopped."); print("  setup   = teach it this aircraft again"); print("  reboot  = start Protopilot again")
end
