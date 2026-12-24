-- circle pressed on the way down the final. WHEN=turn: at the first moment the FAF is the active fix (still turning,
-- far beside the centreline). WHEN=<metres>: that many metres before the FAF. Must land without a go-around.
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
S.duration = 2000
local did, log, last = {}, {}, nil
local ev0 = S.every
function S.every(F, SIM, P, el)
  local R, li = F.ROUTE(); local cur = R[li]
  local rw = F.AIRPORTS[F.PLAN.dest or ""]
  if not rw then return ev0(F, SIM, P, el) end
  local c = math.rad(rw.crs)
  local function off(x, z) return (x - rw.x) * math.cos(c) + (z - rw.z) * math.sin(c) end
  if F.M.msg ~= last then last = F.M.msg
    if last:find("GO AROUND") or last:find("APPR") or last:find("NO ROOM") or last:find("HOLD") then log[#log + 1] = ("t=%.0f %s (plane %.0f m beside the centreline)"):format(el, last, off(SIM.x, SIM.z)) end end
  local w = os.getenv("WHEN") or "turn"
  local dF = cur and math.sqrt((cur.x - SIM.x) ^ 2 + (cur.z - SIM.z) ^ 2) or 0
  if not did.a and cur and cur.kind == "faf" and F.M.phase == "AIR" and (w == "turn" or dF < tonumber(w)) then
    did.a = true; F.cmd("hold here")
    local R2, l2 = F.ROUTE(); local h = R2[l2]
    log[#log + 1] = ("t=%.0f pressed %.0f m beside the centreline, %.0f m before the FAF -> %s; fix %.0f m beside it, course %s (runway %s)"):format(
      el, off(SIM.x, SIM.z), dF, F.M.msg, off(h.x, h.z), tostring(h.hold and h.hold.crs), tostring(rw.crs))
  end
  if did.a and not did.b and F.M.hold and F.M.hold.st == "OUT" then did.b = true; F.cmd("hold exit") end
  ev0(F, SIM, P, el)
end
local rep0 = S.report
function S.report(F, SIM) return table.concat(log, "\n") .. "\n" .. rep0(F, SIM) end
return S
