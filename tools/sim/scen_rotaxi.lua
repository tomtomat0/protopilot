-- TAXI on the landing page: off the runway without stopping first. Own plane: by hand (typewriter); PLANE= one without: by taps. LEGS=1: a route with a further landing waits;
-- RTO=1: after a rejected takeoff; PRO=1: the typed command, too early and then in time
local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot, has = T.tap, T.chk, T.shot, T.has
local S = { t0 = 1000, duration = 1500, events = {} }; local LEGS, RTO, PRO, OWN = os.getenv("LEGS"), os.getenv("RTO"), os.getenv("PRO"), not os.getenv("PLANE")
function S.init(SIM, P) SIM.psi, SIM.onGround, SIM.x, SIM.z = 0, true, 0, 0; if OWN then SIM.y, SIM.th = 68.86, 0.5 else SIM.y = P.gearY end end
local st, t1, h0, vm, roll = 0, 0, 0, 0, nil
S.events[1] = { t = 0.5, fn = function(F, SIM) S.z0 = SIM.z; F.cmd("land flat"); F.cmd(("rwy ends HOME %d %d %d %d 63"):format(SIM.x, SIM.z + 60, SIM.x, SIM.z - 3000)); F.cmd(("rwy ends FAR %d %d %d %d 63"):format(SIM.x, SIM.z - 16000, SIM.x, SIM.z - 19000))
  F.cmd(("rwy ends LAST %d %d %d %d 63"):format(SIM.x, SIM.z - 40000, SIM.x, SIM.z - 43000)); F.cmd("dest FAR/36"); if LEGS then F.cmd("leg add LAST") end; F.cmd("crz 170"); T.mc().setEasy(true) end }
local function turned(F) return math.abs((F.S.hdg - h0 + 180) % 360 - 180) end
function S.every(F, SIM, P, el)
  local M, V = F.M, F.S.V; F.FUEL.hydOk = true; roll = F.api.FR
  if st == 0 and M.phase == "PARKED" and el > 14 and el > (S.go or 0) then S.go = el + 4; F.cmd("auto") end
  if st == 0 and M.phase == "TAKEOFF" and RTO and V > 25 then F.cmd("rto"); st = 1 end
  if st == 0 and M.phase == "AIR" then st = 1; S.lp = nil end
  if st == 1 and M.phase == "ROLLOUT" and not S.fast and V > 17 then S.fast = true; tap("FLY"); chk("no button while it is fast", not table.concat(T.mc().easyButtons(), "|"):find("TAXI"), math.floor(V)); shot("fast")
    F.cmd("taxi"); chk("the command waits, too", M.phase == "ROLLOUT", M.msg) end
  if st == 1 and M.phase == "ROLLOUT" and V < 13 then st = 2; t1 = el; h0 = F.S.hdg; shot("slow"); S.last = F.api.FR.last
    if PRO then F.cmd("taxi") else tap("TAXI") end
    chk("goes on without stopping", M.phase == (OWN and "MANUAL" or "TAXI"), M.phase .. ", " .. tostring(M.msg) .. ", " .. tostring(T.toast())); if not PRO then chk("page", has(OWN and "TAXI BY HAND" or "ROLL ON")); shot("taxi") end
    chk("in the logbook", RTO or F.api.FR.last ~= nil and F.api.FR.last.dest == "FAR/36", F.api.FR.last and F.api.FR.last.dest) end
  if st == 2 then vm = math.max(vm, V)
    if el > t1 + 1 and not S.key then S.key = true; if OWN then SIM.keys[65] = true; if PRO then F.cmd("thr 0.3") else T.mc().dump(); for _ = 1, 5 do T.click(24, 9) end; chk("thrust by taps", M.thrMan > 0.2, M.thrMan) end else tap("\17 LEFT") end end
    if el > t1 + 1 and V < 1 and not S.still then S.still = el - t1 end
    if turned(F) > 60 or el > t1 + 40 then st = 3; SIM.keys = {}; chk("turns off the runway", turned(F) > 60, ("%.0f degrees after %.0f s"):format(turned(F), el - t1)); chk("did not stand first", not S.still, S.still); chk("not faster than before", vm < 16.5, vm)
      if OWN then F.cmd("thr 0"); if not PRO then tap("STOP + PARK") else F.cmd("park") end else tap("STOP") end; t1 = el end end
  if st == 3 and M.phase == "PARKED" and V < 0.5 and el > t1 + 45 then st = 4; chk("stands", true); tap("FLY"); shot("card"); chk("did not take off again by itself", M.phase == "PARKED")
    if LEGS then local lg = F.api.FR.lg; chk("the next landing is set and waits", F.PLAN.dest and F.PLAN.dest:find("LAST") and lg and not lg.left and lg.why ~= nil, tostring(F.PLAN.dest) .. ", " .. tostring(lg and lg.why)) end; S.duration = el end
end
function S.report(F, SIM) chk("finished", st == 4, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); return T.report(F, SIM) end
return S
