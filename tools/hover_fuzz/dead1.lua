-- one engine dies at 20 s over flat land, then a landing: (in suite/hover) luajit ../../tools/hover_fuzz/dead1.lua CORE CRAFT ENGINE GUST SEED [every n s a line]
local A = arg; arg = { [0] = "./x.lua" }; local Sim = dofile("sim.lua"); Sim.core = A[1]
local sqrt = math.sqrt; local W = Sim.new(Sim.loadCraft(A[2]), { seed = tonumber(A[5]) or 3, gust = tonumber(A[4]) or 0, core = A[1], x = 0, z = 0 }); Sim.boot(W); for _ = 1, 40 do Sim.tick(W) end; local H = W.H
H.cmd("pad save B 400 60 64"); H.cmd("land B"); local E = tonumber(A[6]); local vm, tm, n, low = 0, 0, 0, nil
for k = 1, 20 * 300 do Sim.tick(W); if H.M.phase == "AIR" and not DT and W.x > 60 then DT = k; W.A[tonumber(A[3])].alive = false end
  local v = sqrt(W.v[1] ^ 2 + W.v[3] ^ 2); if DT and H.M.phase == "AIR" and H.M.leg == "DESCEND" then vm = vm + v * v; n = n + 1; if v > tm then tm = v end end
  if E and DT and k % (E * 20) == 0 then local X = H.X or {}; print(("%5.1f %s/%s x %.0f h %.1f z %.0f v %.1f %.1f %.1f tilt %.0f | %s"):format(k / 20, H.M.phase, tostring(H.M.leg), W.x, W.y - W.gear - Sim.ground(W, W.x, W.z), W.z, W.v[1], W.v[2], W.v[3], H.S and H.S.tilt or -1, tostring(H.M.msg))) end
  if W.crash or H.M.phase == "PARKED" and DT then low = k / 20; break end end
print(("%s e%s g%s s%s: %s t %.0f | descent: speed over ground mean %.1f max %.1f | down %.0f m from the pad"):format(A[2], A[3], A[4], A[5], W.crash or H.M.phase, low or 300, n > 0 and sqrt(vm / n) or 0, tm, sqrt((W.x - 400) ^ 2 + (W.z - 60) ^ 2)))
