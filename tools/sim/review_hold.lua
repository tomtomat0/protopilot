-- review: "hold here" edge cases. MODE=low  : pressed 4 s after liftoff -> how low does it circle?
--                                  MODE=early: "hold exit" sent right after "hold here" (before the fix is reached)
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
S.duration = tonumber(os.getenv("DUR") or 700)
local MODE = os.getenv("MODE") or "low"
local did, log, lastMsg, minRa, laps, holdT = {}, {}, nil, 1e9, 0, 0
local every0 = S.every
function S.every(F, SIM, P, el)
  if F.M.msg ~= lastMsg then lastMsg = F.M.msg; log[#log + 1] = ("t=%.0f %s"):format(el, tostring(lastMsg)) end
  if MODE == "low" and not did.a and F.M.phase == "AIR" and F.M.liftT and F.S.ra > 6 then
    did.a = true; F.cmd("hold here"); log[#log + 1] = ("hold here at ra=%.0f y=%.0f lat=%s vert=%s"):format(F.S.ra, F.S.y, F.M.lat, F.M.vert)
  end
  if MODE == "early" and not did.a and F.M.phase == "AIR" and el > 150 then
    did.a = true; F.cmd("hold here"); F.cmd("hold exit")
    log[#log + 1] = ("hold here + hold exit at t=%.0f: M.hold=%s holdExit=%s msg=%s"):format(el, tostring(F.M.hold), tostring(F.M.holdExit), F.M.msg)
  end
  if did.a and F.M.hold then holdT = holdT + 0.05; minRa = math.min(minRa, F.S.ra); laps = math.max(laps, F.M.hold.lap or 0) end
  every0(F, SIM, P, el)
end
function S.report(F, SIM)
  return table.concat(log, "\n") .. ("\nEND phase=%s lat=%s hold=%s holdExit=%s minRaInHold=%.0f laps=%d secondsInHold=%.0f crashed=%s"):format(
    F.M.phase, F.M.lat, tostring(F.M.hold ~= nil), tostring(F.M.holdExit), minRa, laps, holdT, tostring(SIM.crashed))
end
return S
