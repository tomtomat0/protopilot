-- Forces of the Create Aeronautics / Simulated / Sable parts, as read from the mod classes (see suite/reports/parts-a.md).
-- Lua 5.2. Units: kpg*block/s2 (= "force"), blocks, seconds, rpm. Gravity 11. 20 ticks per second.
-- Use:  local P = require "aeronautics";  local F, info = P.force(type, state)
--   propeller state: rpm (signed: + pushes along the part's dir, - against), sails (bearing types only),
--                    v (speed of the hub in blocks/s along dir, + = moving the way dir points), y or pressure
--   balloon state:   capacity (m3 inside), outputs (sum of heater outputs, m3) or amount (gas now, m3), y or pressure
--   Test: lua5.4 aeronautics.lua test        (lua5.4 aeronautics.lua test broken  must FAIL)
local P = {}
local abs, max, min, sqrt, exp = math.abs, math.max, math.min, math.sqrt, math.exp

P.G = 11                                        -- sable DimensionPhysics.DEFAULT_GRAVITY
P.C = {                                         -- aeronautics-server.toml of the instance (all equal to the mod defaults)
  bearingThrust = 0.2, bearingAirflow = 0.05,
  smallThrust = 1.0, smallAirflow = 0.1,        -- wooden, andesite and smart propeller each
  hotAir = 1.5, steam = 1.5,                    -- mass units lifted per m3 of gas at pressure 1
  burnerMax = 500, ventMax = 5000,
  maxRpm = 256,
}
P.K = { sailExp = 1.5 }                         -- PropellerBearingBlockEntity.getThrust

-- Sable's default overworld air (DimensionPhysics.createDefault); a server datapack may replace it: pass your own points.
P.AIR = {
  { altitude = -38.366277027041093, value = 1.5, slope = -0.006 },
  { altitude = 63, value = 1, slope = -0.004 },
  { altitude = 263, value = 0.44932896411722156, slope = -0.0017973158564688863 },
  { altitude = 280, value = 0.41979029080811425, slope = -0.001679161163232457 },
  { altitude = 320, value = 0, slope = -0.020989514540405714 } }

function P.pressure(y, pts)                     -- same rule as BezierResourceFunction.evaluateFunction (and src/fms.lua airCurve)
  pts = pts or P.AIR
  local n = #pts
  if n == 0 then return 1 end
  if n == 1 or y <= pts[1].altitude then return pts[1].value end
  if y >= pts[n].altitude then return pts[n].value end
  for i = 1, n - 1 do
    local a, b = pts[i], pts[i + 1]
    if y < b.altitude then
      local h, D = b.altitude - a.altitude, b.value - a.value
      local t = (y - a.altitude) / h
      local c3 = (a.slope + b.slope) * h - 2 * D
      local c2 = 3 * D - (2 * a.slope + b.slope) * h
      return max(((c3 * t + c2) * t + h * a.slope) * t + a.value, 0)
    end
  end
  return pts[n].value
end

local function air(st) return st.pressure or (st.y and P.pressure(st.y, st.air)) or 1 end

-- Shared by all propellers (BlockEntityPropeller.getScaledThrust / getAirflowScaling)
local function prop(T0, airflow, st)
  local v = st.v or 0
  local eff = 1
  if abs(airflow) > 0.001 then
    local along = (airflow >= 0) and v or -v    -- speed in the direction the thrust points
    eff = max(0, min(1, 1 - along / abs(airflow)))
  end
  local p = air(st)
  return T0 * eff * p, { static = T0, airflow = abs(airflow), eff = eff, pressure = p,
                         vdep = abs(airflow) > 0.001 and abs(T0) * p / abs(airflow) or 0 }
end

local function bearing(st, stressPerRpm)
  local n, rpm = st.sails or 0, st.rpm or 0
  local F, i = prop((n ^ P.K.sailExp) * rpm * P.C.bearingThrust, sqrt(n) * rpm * P.C.bearingAirflow, st)
  i.stress = max(n, 2) * stressPerRpm * abs(rpm)
  i.alpha = n > 0 and min(1, 0.4 / sqrt(n)) or 1               -- per tick, PropellerBearingBlockEntity.updateRotationSpeed
  i.tau = i.alpha < 1 and (0.05 / -math.log(1 - i.alpha)) or 0.05
  return F, i
end

local function small(st)
  local rpm = st.rpm or 0
  local F, i = prop(rpm * P.C.smallThrust, rpm * P.C.smallAirflow, st)
  i.stress = 4 * abs(rpm)
  i.alpha = 0.15                                                -- BasePropellerBlockEntity.updateRotationSpeed
  i.tau = 0.05 / -math.log(1 - 0.15)
  return F, i
end

-- one game tick of the propeller's spin-up
function P.step_rpm(cur, target, sails)
  local a = 0.15
  if sails then a = sails > 0 and min(1, 0.4 / sqrt(sails)) or 1 end
  return cur + (target - cur) * a
end

-- one game tick of the gas in a balloon (ServerBalloon.updateGasAmounts). outputs = sum of all heater outputs in m3.
function P.step_balloon(amount, outputs, capacity)
  if capacity <= 0 then return 0 end
  local d = min(outputs, capacity) - amount
  local x = d / (capacity * 0.05)
  return amount + d / 180 * (1 + 5 / (1 + 3 * x * x))
end

-- force straight up (against gravity); ServerBalloon.applyForces: g * sum(gas*strength) * pressure
local function balloon(st, strength)
  local amount = st.amount or min(st.outputs or 0, st.capacity or math.huge)
  local p = air(st)
  return P.G * amount * (st.strength or strength) * p, { lift_mass = amount * (st.strength or strength) * p, pressure = p, amount = amount }
end

-- heater outputs in m3 (set = the value scrolled on the block, signal 0..15, eff = boiler efficiency 0..1)
function P.burner_output(set, signal) return set * signal / 15 end
function P.vent_output(set, signal, eff) return set * (eff or 1) * signal / 15 end

-- one Create sail block: speeds in the block frame: vn = along the sail's facing (normal), vt = in the sail plane
-- (BlockSubLevelLiftProvider). lift acts along +facing; drag is returned as positive magnitude against vn.
function P.sail(vn, vt, p, symmetric)
  p = p or 1
  local par, lift = symmetric and 1.75 or 0.75, symmetric and 0 or 0.475
  local speed = sqrt(vn * vn + vt * vt)
  -- the mod takes |v - parallel drag impulse|, which is |v| to within a fraction of a percent per substep
  return lift * p * speed, par * p * vn, 0.068882026 * p * speed
end

-- levitite: n blocks, weight of the craft in force units; never pushes harder than cancels gravity (FloatingBlockController)
function P.levitite(n, weight) return min(110 * n, weight or math.huge) end      -- strength 10 x gravity 11 (measured in the game: one block holds up 4.5 mass units easily)

P.types = {
  ["aeronautics:propeller_bearing"] = function(st) return bearing(st, 2) end,
  ["aeronautics:gyroscopic_propeller_bearing"] = function(st) return bearing(st, 2) end,
  ["aeronautics:andesite_propeller"] = small,
  ["aeronautics:wooden_propeller"] = small,
  ["aeronautics:smart_propeller"] = small,
  ["aeronautics:adjustable_burner"] = function(st) return balloon(st, P.C.hotAir) end,
  ["aeronautics:steam_vent"] = function(st) return balloon(st, P.C.steam) end,
}
P.types.propeller_bearing = P.types["aeronautics:propeller_bearing"]
P.types.propeller = small
P.types.balloon = P.types["aeronautics:adjustable_burner"]

function P.force(kind, state)
  local f = P.types[kind]
  if not f then return nil, "unknown part type " .. tostring(kind) end
  return f(state or {})
end

local function test(broken)
  if broken then P.K.sailExp = 1 end            -- deliberately wrong law: the test must catch it
  local fails, n = 0, 0
  local function eq(name, got, want, tol)
    n = n + 1
    if abs(got - want) > (tol or 1e-6) then fails = fails + 1; print("FAIL " .. name .. ": got " .. got .. " want " .. want) end
  end
  local b = "aeronautics:propeller_bearing"
  eq("9 sails 128 rpm", (P.force(b, { sails = 9, rpm = 128 })), 27 * 128 * 0.2)
  eq("25 sails 256 rpm", (P.force(b, { sails = 25, rpm = 256 })), 6400)
  eq("reverse", (P.force(b, { sails = 9, rpm = -128 })), -691.2)
  eq("no thrust at airflow speed", (P.force(b, { sails = 25, rpm = 256, v = 64 })), 0)
  eq("half speed half thrust", (P.force(b, { sails = 25, rpm = 256, v = 32 })), 3200)
  eq("backwards no bonus", (P.force(b, { sails = 25, rpm = 256, v = -20 })), 6400)
  eq("reverse, moving with its thrust", (P.force(b, { sails = 25, rpm = -256, v = -32 })), -3200)
  eq("small 256", (P.force("aeronautics:andesite_propeller", { rpm = 256 })), 256)
  eq("air at 63", P.pressure(63), 1)
  eq("air at 263", P.pressure(263), exp(-0.8))
  eq("air at 163 close to exp", P.pressure(163), exp(-0.4), 0.003)
  eq("air at 320", P.pressure(320), 0)
  eq("balloon 500", (P.force("balloon", { capacity = 500, outputs = 900 })), 11 * 750)
  local a = 0; for _ = 1, 4000 do a = P.step_balloon(a, 500, 1000) end
  eq("gas settles", a, 500, 0.01)
  eq("first gas tick", P.step_balloon(0, 500, 1000), 500 / 180 * (1 + 5 / 301))
  eq("levitite capped", P.levitite(100, 550), 550)
  eq("sail lift linear", (P.sail(0, 20, 0.5)), 4.75)
  local r = 0; for _ = 1, 7 do r = P.step_rpm(r, 100, 9) end
  eq("spin-up 7 ticks of 9 sails", r, 100 * (1 - (1 - 0.4 / 3) ^ 7))
  print((fails == 0 and "OK " or "FAILED ") .. (n - fails) .. "/" .. n .. (broken and " (broken law)" or ""))
  os.exit(fails == 0 and 0 or 1)
end

if arg and arg[0] and arg[0]:match("aeronautics%.lua$") and arg[1] == "test" then test(arg[2] == "broken") end
return P
