-- drop1.lua CORE CRAFT ENGINE HEIGHT [every s]: an engine dies in a calm hover; the way down, line by line
arg[0] = "./x"; local Sim = dofile("./sim.lua"); local save = arg; arg = { [0] = "./x" }; local P = dofile("./mkcraft.lua"); arg = save; Sim.core = arg[1]; Sim.time = os.clock
local n, k, hh, ev = arg[2], tonumber(arg[3]), tonumber(arg[4]), tonumber(arg[5] or 5)
local W = Sim.new(Sim.loadCraft(n), { seed = tonumber(os.getenv("SEED") or 14) }); Sim.boot(W); for _ = 1, 10 do Sim.tick(W) end; W.H.cmd("takeoff " .. hh); local t0
for i = 1, 200 * 20 do Sim.tick(W); if not t0 and W.H.M.phase == "AIR" and W.y - W.gear > 62.5 + hh and math.abs(W.v[2]) < 0.6 then t0 = W.T; W.A[k].alive = false end
  if t0 and (W.T - t0) % (ev * 20) == 0 then local H = W.H; print(("%4.0f s %s x %.0f z %.0f y %.1f v %.1f %.1f %.1f yawrate %.2f | %s"):format((W.T - t0) / 20, H.M.phase, W.x, W.z, W.y - 64, W.v[1], W.v[2], W.v[3], W.w and W.w[2] or 0, tostring(H.M.msg))) end
  if t0 and W.td or W.crash then break end end
print(W.td and ("DOWN %.0f s %.1f m/s tilt %.0f"):format((W.T - t0) / 20, W.td.v, W.td.tilt) or "NOT DOWN " .. tostring(W.crash))
