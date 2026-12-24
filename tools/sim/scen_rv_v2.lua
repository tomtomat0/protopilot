-- does V2 change the speed of the first climb? VS=up|down: V2 at its limit
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
return L.new{ dur = 40, step = function(S, F, SIM, P, el)
  local M, q, C = F.M, S.q, F.CFG
  if S.st == 0 then S.st = 1; F.cmd("dest FARAWY/36"); tap("PERF"); tap("TAKEOFF"); for i = 1, 20 do if os.getenv("VS") then click(os.getenv("VS") == "up" and 24 or 15, 7) end end; print("V2", C.V2); if os.getenv("FREE") then tap("JUST TAKE OFF"); tap("TAP AGAIN") else F.cmd("auto") end end
  if M.phase == "AIR" then for _, h in ipairs({ 5, 15, 30, 45, 60, 80 }) do if not q[h] and F.S.ra >= h then q[h] = SIM.V end end end
  if el > 39 and not q.d then q.d = 1; local s = ""; for _, h in ipairs({ 5, 15, 30, 45, 60, 80 }) do s = s .. (" %dm:%.1f"):format(h, q[h] or 0) end; print("speed at height" .. s) end
end }
