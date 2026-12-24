-- the takeoff is called off just as the plane leaves the ground. HOW=fly: because it "did not lift off" (must fly on and land); HOW=soft: for another reason (must come down softly)
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); local e0, how, done, top, sink, g0 = S.every, os.getenv("HOW") or "fly", false, 0, 0, true
function S.every(F, SIM, P, el)
  local M = F.M
  if not done and M.phase == "TAKEOFF" and F.S.ra > (tonumber(os.getenv("AT")) or 0.4) and F.S.vs > 0.8 then
    done = true; S.v = F.S.V; M.phase = "ROLLOUT"; M.tdT = SIM.t or el; M.td = nil; M.auto = false
    if how == "fly" then F.api.FR.flyOn = F.api.now and F.api.now() or os.epoch("utc") / 1000 end
  end
  if done and M.phase ~= "AIR" then top = math.max(top, F.S.ra) end
  if done and how == "soft" and SIM.onGround and not g0 then sink = math.max(sink, -(S.vsL or 0)) end
  g0 = SIM.onGround; S.vsL = F.S.vs; e0(F, SIM, P, el)
end
local r0 = S.report; function S.report(F, SIM) return ("RTOFLY %s off at %.0f m/s top=%.1f sink=%.1f crashed=%s "):format(how, S.v or -1, top, sink, tostring(SIM.crashed)) .. r0(F, SIM) end
return S
