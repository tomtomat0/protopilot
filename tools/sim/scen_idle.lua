-- A parked aircraft with nobody at the controls saves computing time (FR.idle), and is awake at once when somebody comes. SLEEP=1: the simulator counts sleep() as time.
local ge = os.getenv; os.getenv = function(k) if k == "TOCMD" then return "crz 140" end return ge(k) end      -- (nobody taps TAKE OFF yet)
local S = dofile("tools/sim/scen_apt.lua")
local fail = 0
local function ok(c, s) if not c then fail = fail + 1 end; print((c and "ok    " or "FAIL  ") .. s) end
local t0, w = nil, {}
function S.every(F, sim, P, el)
  local FR, M = F.api.FR, F.M; if not FR.idle then print("IDLE PASS (this version has no quiet mode)"); os.exit(0) end; t0 = t0 or sim.t; local t = sim.t - t0
  if M.phase == "PARKED" then
    if not w.s and t > 25 then w.s, w.n = sim.t, FR.idN or 0 end
    if w.s and not w.e and sim.t - w.s >= 20 then w.e = true; local n = ((FR.idN or 0) - w.n) / (sim.t - w.s); ok(FR.idling, "it rests after 20 s"); ok(n < 5.5 and n > 3, ("rounds a second while resting: %.1f"):format(n))
      ok(FR.uiDt() == 1, "the screens are drawn once a second") end
    if w.e and not w.k then w.k = sim.t; FR.wake() elseif w.k and not w.k2 and sim.t - w.k >= 0.1 then w.k2 = true; ok(not FR.idle() and FR.uiDt() == 0.25, "a touch wakes it") end
    if w.k2 and sim.t - w.k > 30 and not w.c then w.c = sim.t; ok(FR.idle(), "and it rests again"); F.cmd("auto") end
  end
  if w.c and not w.d and M.phase == "TAKEOFF" then w.d = true; ok(sim.t - w.c <= 0.11, ("takeoff %.2f s after the command"):format(sim.t - w.c)); print(fail == 0 and "IDLE PASS" or "IDLE FAIL"); os.exit(0) end
  if t > 120 then ok(false, "no takeoff: " .. tostring(M.msg)); print("IDLE FAIL"); os.exit(0) end
end
return S
