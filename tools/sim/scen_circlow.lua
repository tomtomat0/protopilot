-- CIRCLE HERE pressed LOW m up right after takeoff: must climb, stay up, fly a small circle, leave it on CONTINUE and land
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); S.duration = 1600
local LOW = tonumber(os.getenv("LOW") or 20)
local d, log, lastMsg, b = {}, {}, nil, { x0 = 1e9, x1 = -1e9, z0 = 1e9, z1 = -1e9, lo = 1e9, hi = -1e9 }
local ev0, rep0 = S.every, S.report
function S.every(F, SIM, P, el)
  if F.M.msg ~= lastMsg then lastMsg = F.M.msg; log[#log + 1] = ("%.0f:%s"):format(el, lastMsg) end
  local ra = SIM.y - 68.86
  if not d.a and F.M.phase == "AIR" and ra > LOW then d.a = el; F.cmd("hold here") end
  if d.a and not d.b then
    b.x0, b.x1, b.z0, b.z1 = math.min(b.x0, SIM.x), math.max(b.x1, SIM.x), math.min(b.z0, SIM.z), math.max(b.z1, SIM.z)
    if el > d.a + 30 then b.lo, b.hi = math.min(b.lo, ra), math.max(b.hi, ra) end
    if el > d.a + 260 then d.b = el; F.cmd("hold exit") end
  end
  ev0(F, SIM, P, el)
end
function S.report(F, SIM) local w = math.max(b.x1 - b.x0, b.z1 - b.z0)
  local ok = F.M.phase == "PARKED" and not SIM.crashed and b.lo > 40 and w < 7000
  return ("%s CIRCLOW box %.0f x %.0f m, height %.0f..%.0f m | "):format(ok and "PASS" or "FAIL", b.x1 - b.x0, b.z1 - b.z0, b.lo, b.hi) .. table.concat(log, " > "):sub(1, 420) .. "\n" .. rep0(F, SIM) end
return S
