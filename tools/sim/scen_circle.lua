-- "circle here" pressed on final approach (between IF and FAF): after the lap it must carry on to FAF, not go back to IF
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
S.duration = tonumber(os.getenv("DUR") or 1600)
local did, log, lastMsg = {}, {}, nil
local every0 = S.every
function S.every(F, SIM, P, el)
  local R, li = F.ROUTE()
  local cur = R[li]
  if F.M.msg ~= lastMsg then lastMsg = F.M.msg; log[#log + 1] = ("t=%.0f %s"):format(el, lastMsg) end
  if not did.a and cur and cur.kind == "faf" and F.NAV.wpDist < 6000 and F.NAV.wpDist > 5000 then
    did.a = true; F.cmd("hold here"); F.cmd("hold here")
    local nm = {}; for i, w in ipairs(R) do nm[#nm + 1] = (i == select(2, F.ROUTE()) and ">" or "") .. w.name end
    log[#log + 1] = "route after CIRCLE: " .. table.concat(nm, " ") .. "  apprActive=" .. tostring(F.api.apprActive())
  end
  if did.a and not did.b and F.M.hold and F.M.hold.st == "OUT" then did.b = true; F.cmd("hold exit") end
  if did.b and not did.c and not F.M.hold then
    did.c = true
    log[#log + 1] = ("after exit: lat=%s next=%s lap=%s"):format(F.M.lat, tostring(R[li] and R[li].name), "1")
  end
  every0(F, SIM, P, el)
end
local rep0 = S.report
function S.report(F, SIM) return table.concat(log, "\n") .. "\n" .. rep0(F, SIM) end
return S
