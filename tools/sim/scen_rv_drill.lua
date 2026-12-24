-- one engine has really stopped, the player taps ENG. DRILL and switches the other one off
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
return L.new{ dur = 400, step = function(S, F, SIM, P, el)
  local M, q, FR = F.M, S.q, F.api.FR
  if S.st == 0 then S.st = 1; F.cmd("dest FARAWY/36"); F.cmd("auto") end
  if S.st == 1 and M.phase == "AIR" and F.S.ra > 70 and math.abs(F.S.vs) < 0.5 then S.st = 2; S.t = el; if not os.getenv("OK") then SIM.engDead[1] = true end end
  if S.st == 2 and el > S.t + 25 then S.st = 3; S.t = el; S.y = SIM.y; print("dead engines known: " .. tostring(FR.deadN), M.msg, FR.em); tap("PERF"); tap("SYSTEMS"); if has("ENG. DRILL") then tap("ENG. DRILL"); T.shot("drill"); tap("ENGINE 2"); print(T.toast()); tap("TAP AGAIN"); print(T.toast(), FR.drill and FR.drill.i) end end
  if S.st == 3 then q.thr = math.min(q.thr or 9, (F.api.thrOutSum and 0) or 9); q.low = math.min(q.low or 1e9, SIM.y); q.em = q.em or FR.em and el - S.t; q.v = math.min(q.v or 999, SIM.V); if FR.drill then q.dr = el - S.t end end
  if S.st == 3 and el > S.t + 60 then S.st = 4; S.duration = el; chk("drill refused with an engine out already", not q.dr, ("both engines off for %.0f s, %.0f m lost, slowest %.0f, emergency landing begun after %s"):format(q.dr or 0, S.y - q.low, q.v, tostring(q.em))) end
end }
