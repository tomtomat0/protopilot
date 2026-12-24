-- Force models of the thrusters, jet engines and gyroscope (the parts database is addons.json).
-- Pure Lua 5.2 / Cobalt. Units: kpg*m/s2; gravity 11. All numbers: from the mod jars + instance config ("mod").
--   M.force(type, state) -> force, info        info.dir = {f, r, u} of the force in the block's own frame (f = forward of the block)
--   state: cmd (0..1) or level (0..15), power already applied; fuel, pressure, v (speed along the force, blocks/s),
--          obstruction (0..1), blocks (1|8|27), config ("instance"|"default"), powered (0..1 FE fraction), superheated,
--          vx, vy (vector -1..1), output (creative vector, kN), casing, nozzle, afterburner, ab (engine has one), reverse, scale
--   M.step(type, level_now, cmd, dt) / M.tween(cur, target, dt): first-order models of the delays
local M = {}
local floor, min, max, sqrt, sin, exp = math.floor, math.min, math.max, math.sqrt, math.sin, math.exp
local function clamp(x, a, b) return x < a and a or (x > b and b or x) end

M.BASE = {  -- full-throttle force of one block: { this instance (x3 config), mod default }
  ["createpropulsion:thruster"] = { 1600, 533.333333 },
  ["createpropulsion:vector_thruster"] = { 2200, 733.333333 },
  ["createpropulsion:liquid_vector_thruster"] = { 2200, 733.333333 },
  ["createpropulsion:ion_thruster"] = { 2400, 800 },
  ["createpropulsion:solid_fuel_thruster"] = { 600, 200 },
  ["createpropulsion:creative_thruster"] = { 666.666667, 666.666667 },
  ["createpropulsion:creative_vector_thruster"] = { 733.333333, 666.666667 },
}
-- { thrust multiplier, burn multiplier }
M.FUEL = {
  ["minecraft:lava"] = { 0.75, 1.0 }, ["createpropulsion:turpentine"] = { 1.0, 1.5 },
  ["createdieselgenerators:gasoline"] = { 1.5, 0.8 }, ["createdieselgenerators:diesel"] = { 1.1, 1.0 },
  ["createdieselgenerators:biodiesel"] = { 0.9, 1.1 }, ["createaddition:bioethanol"] = { 0.75, 1.35 },
  ["createdieselgenerators:ethanol"] = { 0.665, 1.4 }, ["createaddition:seed_oil"] = { 0.55, 1.7 },
  ["createdieselgenerators:plant_oil"] = { 0.495, 1.7 },
}
local LIQUID = { ["createpropulsion:thruster"] = true, ["createpropulsion:liquid_vector_thruster"] = true }
local VECTOR = { ["createpropulsion:vector_thruster"] = true, ["createpropulsion:liquid_vector_thruster"] = true, ["createpropulsion:creative_vector_thruster"] = true }
local MULTI = { [8] = 1.25, [27] = 1.5 }
local MULTI_ION = { [8] = 1.3, [27] = 1.4 }
M.JET = { ["aeroengineering:engine_fan"] = true, ["aeroengineering:large_engine_fan"] = true, ["aeroengineering:engine_propeller"] = true }

-- the 15 steps a redstone / setPower command really gives
function M.quantise(cmd) return floor(clamp(cmd or 0, 0, 1) * 15 + 1e-6) / 15 end
local function level(st) if st.level then return clamp(floor(st.level), 0, 15) end return floor(clamp(st.cmd or 0, 0, 1) * 15 + 1e-6) end

local function vectorDir(st)
  local t = math.tan(math.rad(30))
  local function q(x) x = clamp(x or 0, -1, 1); local s = x < 0 and -1 or 1; return s * floor(math.abs(x) * 15 + 0.5) / 15 end
  local f, r, u = 1, q(st.vx) * t, q(st.vy) * t
  local n = sqrt(f * f + r * r + u * u)
  return { f / n, r / n, u / n }
end

local function thruster(kind, st)
  local base = M.BASE[kind][st.config == "default" and 2 or 1]
  local thr = min(level(st) / 15, st.obstruction or 1) * clamp(st.startup or 1, 0, 1)
  local info = { throttle = thr, dir = VECTOR[kind] and vectorDir(st) or { 1, 0, 0 }, tq = 0 }
  local blocks, mult = st.blocks or 1, 1
  if blocks > 1 then mult = (kind == "createpropulsion:ion_thruster" and MULTI_ION or MULTI)[blocks] or 1 end
  local f = base
  if LIQUID[kind] then
    local fu = M.FUEL[st.fuel or "minecraft:lava"] or { 1, 1 }
    f = f * fu[1]
    info.fuel_mb_s = 20 * fu[2] * thr * blocks * (blocks == 8 and 0.6 or blocks == 27 and 0.4 or 1)
    if st.oxidizer and blocks > 1 then f = f / (blocks == 8 and 0.85 or 0.75) end
  elseif kind == "createpropulsion:ion_thruster" or kind == "createpropulsion:vector_thruster" then
    f = f * clamp(st.powered or 1, 0, 1)
    info.fe_s = 20 * 40 * thr * blocks
  elseif kind == "createpropulsion:solid_fuel_thruster" then
    f = f * (st.itemThrust or 1) * (st.itemEfficiency or 1) * (st.superheated and 2 or 1)
  elseif kind == "createpropulsion:creative_thruster" then
    if st.configStep then f = (st.configStep + 1) * 100 end
  elseif kind == "createpropulsion:creative_vector_thruster" then
    if st.output then f = clamp(st.output, 0, 6666.666667) end
  end
  if st.useAtmosphere then    -- off in this instance and by default
    local p = clamp(st.pressure or 1, 0, 1)
    local a = (kind == "createpropulsion:ion_thruster" or kind == "createpropulsion:vector_thruster") and clamp(1 - 0.8 * p, 0.2, 1) or (1 + (1 - p) * 0.15)
    f = f * clamp(1 + (a - 1) * (st.atmosphereAmount or 1), 0.05, 5)
  end
  return f * thr * blocks * mult, info
end

local function jet(kind, st)
  local n = level(st)
  local rpm = st.rpm or (8.533334 * n)
  local info = { rpm = rpm, dir = { 1, 0, 0 }, tq = 0, fuel_mb_s = 0, airflow = 0 }
  if st.off or n == 0 then return 0, info end
  local s = (st.casing == false) and 0.5 or 1
  if st.casing ~= false and st.nozzle ~= false then s = s * 2 end
  local abOn = st.ab and st.afterburner and n == 15 and st.casing ~= false and st.nozzle ~= false
  if st.ab then s = s * (abOn and 5.0 or 0.8) end
  local scale = st.scale or 1.5
  local am = (st.turbofan == false) and 1 or 0.9          -- turbofan / high-bypass / turboprop: 0.9
  local f = 620 * s * 0.234375 * rpm
  local airflow = 10 * am * 0.234375 * rpm
  if kind == "aeroengineering:large_engine_fan" then
    if st.highBypass ~= false then f = f * scale / 1.5 end
    airflow = airflow * scale / 1.5
  elseif kind == "aeroengineering:engine_propeller" then
    f = f * scale; airflow = airflow * scale / 1.5
  end
  if st.reverse then f = f * 0.3; info.dir = { -1, 0, 0 } end
  local v = (st.v or 0) * (st.reverse and -1 or 1)
  if airflow > 0.001 then f = f * clamp(1 - v / airflow, 0, 1) end
  info.airflow, info.fuel_mb_s = airflow, 0.5 + n * (abOn and 4 or 1)
  return f * (st.pressure or 1), info
end

-- aeroworks gyroscope: angular acceleration (rad/s2) on pitch or roll. tilt = rad away from level about that axis,
-- rate = rad/s, st = { gyros, rpm, inertia (mean of the three), disturbance (angular accel from other torques) }
function M.gyro(tilt, rate, st)
  local scale = min(min((st.rpm or 0) / 256, 1), 5000 * (st.gyros or 1) * min((st.rpm or 0) / 256, 1) / max(st.inertia or 1, 1e-9))
  return scale * (-9 * sin(tilt) - 5.4 * rate - (st.disturbance or 0)), scale
end

function M.force(kind, st)
  st = st or {}
  if M.BASE[kind] then return thruster(kind, st) end
  if M.JET[kind] then return jet(kind, st) end
  if kind == "createpropulsion:reaction_wheel" then return 0, { missing = "no such block in createpropulsion 1.1.5" } end
  if kind == "aeroworks:gyroscope" then local a, s = M.gyro(st.tilt or 0, st.rate or 0, st); return 0, { angAccel = a, scale = s } end
  return nil, "unknown type " .. tostring(kind)
end

-- thruster spool: startup 0..1 moves 1/10 per tick (only leaving or reaching throttle 0 is slow)
function M.spool(startup, cmd, dt) local d = dt * 2; return clamp(startup + (cmd > 0 and d or -d), 0, 1) end
-- vector nozzle: 20 % of the rest per tick; jet rotor: 15 % per tick
function M.tween(cur, target, dt) return target + (cur - target) * exp(-dt / 0.224) end
function M.jetRpm(cur, target, dt) return target + (cur - target) * exp(-dt / 0.308) end

local function selftest()
  local n, bad = 0, 0
  local function eq(name, got, want, tol)
    n = n + 1
    if not got or math.abs(got - want) > (tol or 0.01) then bad = bad + 1; print("FAIL " .. name .. ": " .. tostring(got) .. " want " .. want) end
  end
  local T = "createpropulsion:thruster"
  eq("thruster lava 3x3x3", M.force(T, { cmd = 1, blocks = 27 }), 48600)
  eq("fms reference default x0.9", M.force(T, { cmd = 1, blocks = 27, config = "default", obstruction = 0.9 }), 14580)
  eq("notch 1", M.force(T, { level = 1, blocks = 27 }), 3240)
  eq("steps floor", M.force(T, { cmd = 0.99, fuel = "createpropulsion:turpentine" }), 1600 * 14 / 15)
  eq("diesel", M.force(T, { cmd = 1, fuel = "createdieselgenerators:diesel" }), 1760)
  eq("ion half power", M.force("createpropulsion:ion_thruster", { cmd = 1, powered = 0.5 }), 1200)
  local f, i = M.force("createpropulsion:vector_thruster", { cmd = 1, vx = 1 })
  eq("vector magnitude", f, 2200); eq("vector 30 deg", math.deg(math.atan(i.dir[2] / i.dir[1])), 30)
  eq("creative output", M.force("createpropulsion:creative_vector_thruster", { cmd = 1, output = 1234 }), 1234)
  local J = "aeroengineering:engine_fan"
  eq("jet full", M.force(J, { cmd = 1 }), 37200, 0.1)
  eq("jet at airflow/2", M.force(J, { cmd = 1, v = 135 }), 18600, 0.1)
  eq("jet thin air", M.force(J, { cmd = 1, pressure = 0.5 }), 18600, 0.1)
  eq("jet reheat", M.force(J, { cmd = 1, ab = true, afterburner = true }), 186000, 1)
  eq("jet idle", M.force(J, { cmd = 0 }), 0)
  eq("turboprop", M.force("aeroengineering:engine_propeller", { cmd = 1 }), 55800, 0.2)
  eq("gyro stiffness", (M.gyro(0.1, 0, { gyros = 1, rpm = 256, inertia = 1000 })), -9 * sin(0.1), 1e-6)
  eq("gyro weak", select(2, M.gyro(0, 0, { gyros = 1, rpm = 256, inertia = 10000 })), 0.5, 1e-6)
  eq("no reaction wheel", M.force("createpropulsion:reaction_wheel", {}), 0)
  print(string.format("%d checks, %d failed", n, bad))
  return bad == 0
end

local a1 = ...
if a1 == "test" then
  if not selftest() then os.exit(1) end
end
M.selftest = selftest
return M
