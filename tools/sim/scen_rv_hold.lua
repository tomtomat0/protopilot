-- HOLD HERE, then what: WHAT=final (DIRECT TO FINAL out of the hold), page (the hold page), restart is not covered
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
return L.new{ dur = 1500, step = function(S, F, SIM, P, el)
  local M, q, FR = F.M, S.q, F.api.FR
  if S.st == 0 then S.st = 1; F.cmd("dest FARAWY/36"); F.cmd("auto") end
  if S.st == 1 and M.phase == "AIR" and not M.liftT and F.S.ra > 75 then S.st = 2; S.t = el; T.mc().ezReset(); tap("HOLD HERE"); print(T.toast()) end
  if S.st == 2 and M.hold and el > S.t + 60 then S.st = 3; S.t = el; T.mc().ezReset(); T.shot("holding"); print(table.concat(T.mc().easyButtons(), "|"))
    tap("FPLN"); T.shot("fpln"); tap("LANDING"); tap("DIRECT TO FINAL"); print(T.toast()); tap("TAP AGAIN"); print(T.toast(), M.msg, M.hold, M.lat, M.vert) end
  if S.st == 3 and M.phase == "PARKED" then S.st = 4; S.duration = el; chk("lands out of the hold", not SIM.crashed, el - S.t) end
end }
