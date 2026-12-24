-- what pushes sideways while it spins on the rest: luajit ../../tools/hover_fuzz/push1.lua CORE CRAFT ENGINE
local A = arg; arg = { [0] = "./x.lua" }; local Sim = dofile("sim.lua"); Sim.core = A[1]; local W = Sim.new(Sim.loadCraft(A[2]), { seed = 1, gust = 0, core = A[1], x = 0, z = 0 }); Sim.boot(W); for _ = 1, 40 do Sim.tick(W) end; local H = W.H
H.cmd("pad save B 400 60 64"); H.cmd("land B"); local DT
for k = 1, 20 * 120 do Sim.tick(W); if H.M.phase == "AIR" and not DT and W.x > 60 then DT = k; W.A[tonumber(A[3])].alive = false end
  if DT and k > DT + 600 and k < DT + 700 and k % 12 == 0 then local t = {}; for i, o in ipairs(W.A) do local q = H.acts and H.acts[i] or {}; t[#t + 1] = ("%s cmd %.2f f %.2f"):format(tostring(o.id or i), o.cmd or 0, o.f or 0); for j, u in ipairs(o.tilt and { o.tilt, o.tilt2 } or o.tl or {}) do t[#t] = t[#t] .. (" t%d %s"):format(j, tostring(u.a or u.ang or u.sp or u.cur)) end end
    local X = H._X; print(("%.1f v %.1f %.1f om %.2f | want %.2f %.2f got %.2f %.2f | %s"):format(k / 20, W.v[1], W.v[3], W.om and W.om[2] or 0, X.want[4], X.want[5], X.got[4], X.got[5], table.concat(t, "; "))) end end
