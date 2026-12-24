-- NEW TRIPS: ALWAYS 220 set, flying at 110: DIVERT / LAND NEAREST to a runway D m away. How high does it climb for it, how long does it take? (CRZY=0: without)
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
local CY = tonumber(os.getenv("CRZY") or 220); local WHAT = os.getenv("WHAT") or "near"
return L.new{ dur = 2500, step = function(S, F, SIM, P, el)
  local M, q, FR = F.M, S.q, F.api.FR
  if S.st == 0 then S.st = 1; F.cmd("dest FARAWY/36"); F.cmd("crz " .. (CY > 0 and CY or 110)); if CY > 0 then tap("PERF"); tap("VERTICAL"); tap("NEW TRIPS"); print(T.toast()) end; F.cmd("crz 110")
    if WHAT == "circuit" then T.mc().ezReset(); F.cmd("dest FARAWY/36"); T.mc().dump(); print(table.concat(T.mc().easyButtons(), "|")); print(T.mc().easyTap("CHANGE")); T.mc().dump(); print(table.concat(T.mc().easyButtons(), "|")); S.duration = el; return end
    F.cmd("auto") end
  if S.st == 1 and M.phase == "AIR" and -SIM.z > 9000 and math.abs(F.S.vs) < 1 then S.st = 2; S.t = el; S.y = SIM.y; T.mc().ezReset(); T.shot("fly")
    print(table.concat(T.mc().easyButtons(), "|")); tap(os.getenv("BTN") or "LAND NEAREST"); print(T.toast()); T.mc().dump(); if has("TAP AGAIN") then tap("TAP AGAIN") end; print(T.toast(), "crz now", F.PLAN.crz, F.PLAN.dest) end
  if S.st == 2 then q.top = math.max(q.top or 0, SIM.y) ; if M.phase == "PARKED" then S.st = 3; S.duration = el; chk("stays at a sensible height", q.top < S.y + 25, ("was at Y %.0f, climbed to Y %.0f, down after %.0f s"):format(S.y, q.top, el - S.t)) end end
end }
