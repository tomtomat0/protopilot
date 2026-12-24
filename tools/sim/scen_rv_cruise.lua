-- in cruise: WHAT=hand: THRUST BY HAND and then nothing more, does it land? WHAT=typed: 18 typed instead of 180. WHAT=flaps: flaps 15 at cruise speed
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
local WHAT = os.getenv("WHAT") or "hand"
return L.new{ dur = 900, step = function(S, F, SIM, P, el)
  local M, q, FR = F.M, S.q, F.api.FR
  if S.st == 0 then S.st = 1; F.cmd("dest FARAWY/36"); F.cmd("auto") end
  if S.st == 1 and M.phase == "AIR" and not M.liftT and F.S.ra > 60 and math.abs(F.S.vs) < 1 then S.st = 2; S.t = el; S.y = SIM.y; T.mc().ezReset(); T.mc().dump()
    if WHAT == "hand" then tap("SPEED"); tap("THRUST BY HAND"); print(T.toast(), M.athr, M.thrMan); T.shot("by hand")
    elseif WHAT == "typed" then tap("ALT"); click(15, 15); T.mc().type("18"); tap("SET"); print(T.toast(), M.altSel, "ground", SIM.y - F.S.ra)
    elseif WHAT == "flaps" then tap("PERF"); tap("SYSTEMS"); for i = 1, 6 do click(24, 6) end; print(T.toast()) end end
  if S.st == 2 then q.lo = math.min(q.lo or 1e9, F.S.ra); q.hi = math.max(q.hi or 0, SIM.y); q.v = math.min(q.v or 999, SIM.V); q.vx = math.max(q.vx or 0, SIM.V); q.ph = M.phase
    if WHAT ~= "hand" and el > S.t + 60 or M.phase == "PARKED" then S.st = 3; S.duration = el; if WHAT == "typed" then chk("a typing slip does not send it down to the ground", q.lo > 60, ("lowest %.0f m above the ground"):format(q.lo)) else chk(WHAT, not SIM.crashed and M.phase == "PARKED" or WHAT == "flaps" and math.abs(SIM.y - S.y) < 8, ("lowest ra %.0f, top Y %.0f (from %.0f), speed %.0f-%.0f %s"):format(q.lo, q.hi, S.y, q.v, q.vx, M.phase)) end end end
  if el > 895 and S.st == 2 then S.st = 3; chk(WHAT, false, ("not down: %s %s ra %.0f V %.0f thr %.2f %s"):format(M.phase, M.athr, F.S.ra, SIM.V, M.thrMan or -1, tostring(M.msg))) end
end }
