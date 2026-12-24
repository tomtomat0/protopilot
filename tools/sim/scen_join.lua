-- circle pressed while still turning onto the final (far off the centreline), like the real flight on 2026-12-21:
-- after the lap the plane must line up with the runway and land WITHOUT a go-around
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
S.duration = 1800
local did, log, last = {}, {}, nil
local ev0 = S.every
function S.every(F, SIM, P, el)
  local R, li = F.ROUTE(); local cur = R[li]
  if F.M.msg ~= last then last = F.M.msg
    if last:find("GO AROUND") or last:find("NO ROOM") or last:find("APPR") or last:find("JOIN") or last:find("CIRCLE") then log[#log + 1] = ("t=%.0f %s off-centreline=%.0f"):format(el, last, S.off or 0) end end
  local rw = F.AIRPORTS[F.PLAN.dest or ""]
  local off = 0
  if rw then local c = math.rad(rw.crs); off = (SIM.x - rw.x) * math.cos(c) + (SIM.z - rw.z) * math.sin(c) end
  S.off = off
  -- on the final, 5.5 km before the FAF: fly a heading 30 deg off until OFF m beside the centreline, then give the
  -- route back to the autopilot (same situation as leaving a circle that was started beside the final)
  local want = tonumber(os.getenv("OFF") or 600)
  local dF = cur and math.sqrt((cur.x - SIM.x) ^ 2 + (cur.z - SIM.z) ^ 2) or 0
  S.dF = dF
  if not did.a and rw and cur and cur.kind == "faf" and F.M.phase == "AIR" and math.abs(off) < 40 and dF < tonumber(os.getenv("AT") or 6500) then
    did.a = true; F.cmd("ap hdg " .. ((rw.crs + tonumber(os.getenv("ANG") or 30)) % 360)) end
  if did.a and not did.r and math.abs(off) > want then
    did.r = true; F.cmd("lnav")
    local nm = {}; for _, w in ipairs((F.ROUTE())) do nm[#nm + 1] = w.name end
    log[#log + 1] = ("t=%.0f route given back %.0f m off the centreline, %.0f m before the FAF"):format(el, off, dF) end
  ev0(F, SIM, P, el)
end
local rep0 = S.report
function S.report(F, SIM) return table.concat(log, "\n") .. "\n" .. rep0(F, SIM) end
return S
