-- a missed approach at 30 m, then DIRECT TO FINAL S seconds later (WHAT=final) or nothing (none)
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
local WHAT, D = os.getenv("WHAT") or "none", tonumber(os.getenv("D") or 1)
return L.new{ dur = 2200, step = function(S, F, SIM, P, el)
  local M, q = F.M, S.q; local ra = F.S.ra or 0
  if S.st == 0 then S.st = 1; F.cmd("dest FARAWY/36"); F.cmd("auto") end
  if S.st == 1 and M.phase == "APPROACH" and ra < tonumber(os.getenv("H") or 30) then S.st = 2; S.t = el; F.cmd("ga"); print("ga", ra, SIM.z) end
  if S.st == 2 and el > S.t + D then S.st = 3; S.t = el; if WHAT == "final" then tap("FPLN"); tap("LANDING"); tap("DIRECT TO FINAL"); tap("TAP AGAIN"); print(T.toast(), M.msg, M.lat, M.vert, tostring(M.gaT)) end end
  if S.st >= 2 then q.mn = math.min(q.mn or 1e9, ra); if ra < 25 then q.b = math.max(q.b or 0, math.abs(SIM.ph)) end; q.v = math.min(q.v or 999, SIM.V)
    if not q.up and ra > 60 then q.up = el - S.t end
    if os.getenv("TR") and (el - S.t) < 20 and el % 1 < 0.05 then print(("  t%.0f ra%.1f V%.1f roll%.1f flap%s vert %s lat %s vs%.1f"):format(el - S.t, ra, SIM.V, SIM.ph, tostring(F.api.flap()), M.vert, M.lat, SIM.vy)) end end
  if S.st == 3 and (M.phase == "PARKED" or el > S.t + 60) and not q.d then q.d = 1; S.duration = el; chk(WHAT, not SIM.crashed and (q.b or 0) < 12, ("lowest %.1f bank below 25 m %.1f slowest %.1f 60 m after %s"):format(q.mn, q.b or 0, q.v, tostring(q.up))) end
end }
