-- does it lean where it is told while it spins on the rest? luajit ../../tools/hover_fuzz/lean1.lua CORE CRAFT ENGINE [seed]
local A = arg; arg = { [0] = "./x.lua" }; local Sim = dofile("sim.lua"); Sim.core = A[1]; local W = Sim.new(Sim.loadCraft(A[2]), { seed = tonumber(A[4] or 1), gust = 0, core = A[1], x = 0, z = 0 }); Sim.boot(W); for _ = 1, 40 do Sim.tick(W) end; local H = W.H
H.cmd("takeoff 80"); local DT, t0; local n, sx, sz, wx, wz, ax, az, ph, tl = 0, 0, 0, 0, 0, 0, 0, 0, 0; local vx0, vz0
for k = 1, 20 * 260 do Sim.tick(W); if W.crash then print(W.crash, k / 20) break end
  if H.M.phase == "AIR" and W.y > 120 and not DT then DT = k; W.A[tonumber(A[3])].alive = false end
  if DT and k == DT + 700 then t0 = k; H.goTo(W.x + 2000, W.z, { free = true }, nil, "X"); H.M.leg = "CRUISE"; H.M.cy = W.y; vx0, vz0 = W.v[1], W.v[3] end      -- 35 s later: to the east, please
  if t0 then local X = H._X; if X.T.vx and X.wkT then X.wkT = 0 end
    n = n + 1; sx, sz = sx + W.U[1], sz + W.U[3]; local ax1, ay1 = X.T.vx, X.T.vz; wx, wz = wx + ax1, wz + ay1; ax, az = ax + X.ad[1], az + X.ad[3]; tl = tl + W.tilt
    if n == 160 then print(("%.0f cmd %.1f %.1f | v %.1f %.1f | lean east %.3f south %.3f (tilt %.1f) | ad %.2f %.2f | ph %.2f c %.4f q %.4f om %.2f"):format(k / 20, wx / n, wz / n, W.v[1], W.v[3], sx / n, sz / n, tl / n, ax / n, az / n, X.spin and X.spin.ph or 0, X.spin and X.spin.c or 0, X.spin and X.spin.q or 0, X.om[3])); n, sx, sz, wx, wz, ax, az, tl = 0, 0, 0, 0, 0, 0, 0, 0 end end end
