-- Two restarts in one trip: the first at 70 m/s in the takeoff roll (it lifts off after all and flies on), the second AT seconds later in the air. It must still go to B.
local S = dofile("tools/sim/scen_reboot.lua"); local ev, rep = S.every, S.report; local b2, seen
S.every = function(F, SIM, P, el) ev(F, SIM, P, el)
  if SIM.boots and not seen then seen = el end
  if seen and not b2 and el > seen + tonumber(os.getenv("AT") or 60) and F.M.phase == "AIR" then b2 = el; SIM.offS = 1.6 end
end
S.report = function(F, SIM) local s = rep(F, SIM); local r = F.AIRPORTS["B/04"]; local ok = b2 and F.M.phase == "PARKED" and not SIM.crashed and math.sqrt((SIM.x - r.x) ^ 2 + (SIM.z - r.z) ^ 2) < r.len
  return ("BOOT2 %s second restart at %s | %s"):format(ok and "PASS" or "FAIL", tostring(b2), s) end
return S
