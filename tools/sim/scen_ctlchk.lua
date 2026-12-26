-- controls check on the ground. SURFINV=pitch,roll,yaw makes those axes answer the wrong way round. FLY=1: fly afterwards.
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
local FLY = os.getenv("FLY")
S.duration = FLY and 1700 or 110
local log, did, last = {}, {}, nil
local function L(el, s) log[#log + 1] = ("t=%.0f %s"):format(el, s) end
table.remove(S.events, 2)      -- no scripted takeoff
local ev0 = S.every
local mx = { p = 0, r = 0, v = 0, d = 0, ra = 0 }
function S.every(F, SIM, P, el)
  local M = F.M
  if M.msg ~= last then last = M.msg; L(el, "MSG " .. last) end
  if el > 3 and not did.a then did.a = true; did.x, did.z = SIM.x, SIM.z; F.cmd("autofix " .. (os.getenv("FIX") or "on")); F.cmd("ctlchk") end
  if M.phase == "CHECK" then
    mx.p = math.max(mx.p, SIM.th); mx.r = math.max(mx.r, math.abs(SIM.ph)); mx.v = math.max(mx.v, SIM.V); mx.ra = math.max(mx.ra, SIM.y - 68.86)
  end
  if did.a and not did.b and M.phase == "PARKED" and el > 20 then did.b = true
    local c = F.api.FR.chk or {}
    local inv = F.api.FR.file.inv or {}
    L(el, ("check done: rolled %.0f m, max V %.0f, max pitch %.1f, max roll %.1f, max height %.2f; measured %s; swapped: %s%s%s; wiring key %s"):format(
      math.sqrt((SIM.x - did.x) ^ 2 + (SIM.z - did.z) ^ 2), mx.v, mx.p, mx.r, mx.ra, textutils.serialize(c.res or {}):gsub("%s+", " "),
      inv.pitch and "pitch " or "", inv.roll and "roll " or "", inv.yaw and "yaw" or "", tostring(F.api.FR.surfKey)))
    if FLY then F.cmd("auto") end
  end
  if FLY then ev0(F, SIM, P, el) end
end
local rep0 = S.report
function S.report(F, SIM) return table.concat(log, "\n") .. "\n" .. (FLY and rep0(F, SIM) or "") end
return S
