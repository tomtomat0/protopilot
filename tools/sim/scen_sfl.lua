-- like scen_circ.lua, but the second landing is on a runway of exactly the length the computer asks for (x NEED)
-- A circuit with any aircraft of the setup program (PLANE=...): take off, land on the same runway; then to a runway 3 km beside it, the other way round.
-- GA=1: one go-around is ordered 60 m above the runway on the first approach. GUST=, SEED=, GV=1 as in scen_prop.lua. FASTER=s: longest time allowed for the first circuit.
local E = os.getenv
local S = { t0 = 1000, duration = tonumber(E("DUR") or 4500), events = {} }
local st = { leg = 1, f = { {}, {} } }
local c = math.rad(36); local dx, dz = math.sin(c), -math.cos(c); local L = tonumber(E("RLEN") or 1500); local px, pz = -dz * 3000, dx * 3000      -- 3 km to the right
function S.init(SIM, P) SIM.psi, SIM.x, SIM.z, SIM.onGround = 36, 0, 0, true end
S.events[1] = { t = 0.2, fn = function(F)
  F.FUEL.hydOk = true; local f = math.floor
  F.cmd(("rwy ends A 0 0 %d %d 63"):format(f(dx * L), f(dz * L))); F.cmd(("rwy ends C %d %d %d %d 63"):format(f(px), f(pz), f(px + dx * L), f(pz + dz * L))); F.cmd("wp clr"); F.cmd("dest A/04") end }
S.events[2] = { t = 3, fn = function(F) F.cmd("auto"); if F.M.phase ~= "TAKEOFF" then F.cmd("auto") end end }
local G = tonumber(E("GUST") or 0); local gx, gz, gy = 0, 0, 0
function S.every(F, SIM, P, el)
  if not F then return end
  if not st.sd then st.sd = true; math.randomseed(tonumber(E("SEED") or 1)) end
  if G > 0 then gx = gx * 0.97 + (math.random() - 0.5) * G * 0.5; gz = gz * 0.97 + (math.random() - 0.5) * G * 0.5; P.windX, P.windZ = gx, gz
    if E("GV") then gy = gy * 0.95 + (math.random() - 0.5) * G * 0.4; P.windY = gy * math.min(1, math.max(0.1, (F.S.ra or 0) / 25)) end end
  local M, R = F.M, st.f[st.leg]; local ox, oz, s = 0, 0, 1
  if st.leg == 2 then ox, oz, s = px + dx * L, pz + dz * L, -1 end      -- C/22: from the far end back
  local along, off = ((SIM.x - ox) * dx + (SIM.z - oz) * dz) * s, math.abs((SIM.x - ox) * -dz + (SIM.z - oz) * dx)
  R.t0 = R.t0 or (M.phase == "TAKEOFF" and el) or nil
  if M.phase == "AIR" then R.air = true; R.far = math.max(R.far or 0, math.sqrt((SIM.x - ox) ^ 2 + (SIM.z - oz) ^ 2)) end
  if M.gaT and M.gaT ~= R.gaT then R.gaT = M.gaT; R.ga = (R.ga or 0) + 1 end
  if E("GA") and not st.ga and st.leg == 1 and M.phase == "APPROACH" and F.S.ra < 60 then st.ga = true; F.cmd("ga") end
  if R.air and not R.td and SIM.onGround and M.phase ~= "TAKEOFF" and M.phase ~= "AIR" then R.td, R.off, R.sink = along, off, SIM.maxVsTd end
  if (M.phase == "PARKED" and el > 40 or SIM.crashed) and not R.stop and SIM.V < 0.3 and (R.air or SIM.crashed or el > (st.t2 or 0) + 60) then
    R.stop, R.t = along, el - (R.t0 or el); R.ok = R.air and not SIM.crashed and R.td and R.stop > 0 and R.stop < (st.leg == 2 and st.L2 + 2 or L) and off < 15 and R.sink < 2.5
    if st.leg == 1 and R.ok then st.leg = 2; SIM.psi, SIM.x, SIM.z = 36, 0, 0; st.go, st.t2 = el + 4, el
      local f = math.floor; local n = F.api.APP(F.AIRPORTS["C/22"]).needS; st.n0 = n; local L2 = math.max(n * tonumber(E("NEED") or 1) + 1, 80); st.L2 = L2
      F.cmd(("rwy ends C %d %d %d %d 63"):format(f(px + dx * (L - L2)), f(pz + dz * (L - L2)), f(px + dx * L), f(pz + dz * L))); F.cmd("dest C/22") else S.duration = el + 2 end end
  if st.go and el > st.go and M.phase == "PARKED" then st.go = nil; F.cmd("auto"); if M.phase ~= "TAKEOFF" then F.cmd("auto") end end
end
function S.report(F, SIM, P)
  local o = {}; for i, R in ipairs(st.f) do o[i] = ("%s %.0fs far %.0f td %.0f off %.1f sink %.1f stop %.0f ga %d"):format(R.ok and "good" or "BAD", R.t or -1, R.far or -1, R.td or -1, R.off or -1, R.sink or -1, R.stop or -1, R.ga or 0) end
  local slow = E("FASTER") and (st.f[1].t or 1e9) > tonumber(E("FASTER"))
  return ("END SFL %s needs %s "):format((st.f[2].ga or 0) == 0 and st.f[2].ok and "FIRST TRY" or "NOT AT ONCE", tostring(st.n0)) .. ("%s sv=%.2f crashed=%s phase=%s | %s | %s"):format(st.f[1].ok and st.f[2].ok and not slow and "GOOD" or slow and "TOO SLOW" or "NOT GOOD", F.api.FR.sv, tostring(SIM.crashed), F.M.phase, o[1], o[2])
end
return S
