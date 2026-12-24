-- prints a line every TR seconds for the first TMAX seconds of the standard mission
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
local TR, TMAX = tonumber(os.getenv("TR") or 2), tonumber(os.getenv("TMAX") or 70)
local last, lastMsg = -99, nil
local ev0 = S.every
function S.every(F, SIM, P, el)
  if F.M.msg ~= lastMsg then lastMsg = F.M.msg; print(("t=%.1f MSG %s"):format(el, tostring(lastMsg))) end
  if el - last >= TR and el < TMAX then last = el
    local c = math.rad(36)
    print(("t=%5.1f %-8s gnd=%s V=%5.1f ra=%5.1f th=%4.1f thr=%.2f athr=%s along=%5.0f scale=%.2f toga=%.2f vs=%.1f"):format(el, F.M.phase, tostring(SIM.onGround), F.S.V, F.S.ra, SIM.th,
      (SIM.thrLv[1] + SIM.thrLv[2]) / 30, tostring(F.M.athr), SIM.x * math.sin(c) - SIM.z * math.cos(c), F.CFG.thrScale, F.CFG.thrTOGA, SIM.vy or 0))
  end
  ev0(F, SIM, P, el)
end
return S
