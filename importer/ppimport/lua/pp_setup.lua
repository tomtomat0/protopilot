-- Stands in for setup.lua inside the simulator (tools/sim/harness.lua, SETUP=this file, PLANE=a file written by ppimport/tune_sim.py).
-- setup.lua asks a player; here the answers are already known: the files that would go to the plane's computer are put on the simulated
-- disk, so what flies in the simulator is exactly what is handed out. It also gives the simulated aircraft its own aerodynamics: every flap
-- works by its own size and place (SPEC.pp.B), the engines push where they really sit. The harness itself is not changed.
local pp = SPEC.pp
for p, t in pairs(pp.files) do local h = fs.open(p, "w"); h.write(t); h.close() end
local RR = peripheral.find("redstone_router")
local sig = {}
RR.setRedstone = function(x, y, z, side, l) sig[x .. "," .. y .. "," .. z .. side] = l end
RR.clearAll = function() sig = {} end
-- engines and wheels sit where they are seen from the centre of mass (the router may stand beside it)
for i, e in ipairs(SPEC.engines) do e[3] = pp.engR[i] end
local rgt = SPEC.fwd      -- body axes, see the harness
local F2 = ({ { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } })[rgt + 1]; local R2 = { -F2[2], F2[1] }
for _, q in ipairs(pp.place) do      -- { x, y, z as the program asks for it, f, r, u from the centre of mass }
  local o = peripheral.find("peripheral_router").wrap(q[1], q[2], q[3])
  if o then o.__ccr_bx, o.__ccr_by, o.__ccr_bz = SPEC.com[1] + q[4] * F2[1] + q[5] * R2[1] - 0.5, SPEC.com[2] + q[6] - 0.5, SPEC.com[3] + q[4] * F2[2] + q[5] * R2[2] - 0.5 end
end
SPEC.rr = { 0, 0, -(pp.engYaw or 24) / 24 }      -- the harness turns the nose by 24 deg/s2 with one of two engines out, times this
local B, K0, LS = pp.B, P.K0, P.liftS or 0.75
for _, b in ipairs(B) do b.u = 0 end
local pq = 0
local X, RUD = (P.mass * P.g / K0) / 42.9, tonumber(os.getenv("RUD")) or 5
SPEC.deflect = function()
  local dt = 0.025
  local vp = math.sqrt(SIM.vx ^ 2 + SIM.vy ^ 2 + SIM.vz ^ 2) * (SIM.press or 1)
  local dL, q, r, y = 0, 0, 0, 0; local c = { pitch = 0, roll = 0, yaw = 0 }
  for _, b in ipairs(B) do
    local s, n = 0, 0
    for _, sd in ipairs(b.sides) do local v = ((sig[b.at .. sd[1]] or 0) - (sig[b.at .. sd[2]] or 0)) / 15; if v ~= 0 then s = s + v; n = n + 1 end end
    s = n > 0 and s / n or 0
    c.pitch = c.pitch + s * b.dq; c.roll = c.roll + s * b.dp; c.yaw = c.yaw + s * b.dr
    b.u = b.u + (s - b.u) * 0.1; dL = dL + b.u * b.dL
  end
  -- flaps carry or push down as well: the wings as a whole give that much more or less (P is read again in every step)
  if dL ~= 0 or pq ~= 0 then local k = math.max(K0 + dL / 0.475, 0.02 * K0); P.K0 = k; P.liftS = LS * K0 / k; pq = dL end
  local th = 0; for i = 1, #SPEC.engines do th = th + SIM.engLv(i) / 15 * pp.engT[i] end
  -- (engines below it: with P.gndArm the harness counts them on the wheels itself, together with the drag of the wheels. A model without it (the owner's first plane) was fitted to its recorded takeoffs as a whole, so it is left out there)
  if pp.thrQ ~= 0 and (not SIM.onGround or not P.gndArm and pp.thrQ < 0 and SIM.th > (P.thLo or 0.5)) then SIM.q = SIM.q + pp.thrQ * th * dt end      -- engines above or below the centre of mass turn the nose
  if pp.rollQ ~= 0 and not SIM.onGround then SIM.p = SIM.p + pp.rollQ * vp * dt end
  -- (whoever looks here from outside a simulated flight gets a number, never a division by nothing)
  return { pitch = c.pitch / math.max(P.elEff, 1e-6), roll = c.roll / math.max(P.ailEff, 1e-6), yaw = (c.yaw + (pp.nb and pp.nb - 0.25 / 80 / X or 0) * math.max(-30, math.min(30, SIM.beta or 0))) * 80 * X / RUD }
end
SPEC.angle = function() return 1 end
local f = fs.open("/aircraft.txt", "r"); local t = textutils.unserialize(f.readAll()); f.close()
return t
