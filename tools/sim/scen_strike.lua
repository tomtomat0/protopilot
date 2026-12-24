-- strike protection: tail clearance during rotation and flare, wing tips near the ground. FAULT=tail: tail sensor stuck at 0.4 m
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
local st = { tailTO = 99, tailLD = 99, tip = 99, pTO = 0, liftT = nil }
local ev0 = S.every
function S.every(F, SIM, P, el)
  if os.getenv("TOX") then F.CFG.toMaxX = tonumber(os.getenv("TOX")) end
  st.vAll = math.max(st.vAll or 0, SIM.V); st.thrAll = math.max(st.thrAll or 0, F.api.thrCmd and F.api.thrCmd() or 0)
  if os.getenv("TOMAX") then F.CFG.toMaxX = tonumber(os.getenv("TOMAX")) end
  if SIM.V > (st.vmax or 0) and (SIM.y - 68.86) < 30 then st.vmax = SIM.V end
  local FLT = os.getenv("FAULT")
  if FLT and not SIM.distFault then
    local which = ({ tail = 2.86, nose = 3.22, wing = 5.07 })[FLT]
    SIM.distFault = function(d0, d) return (d0 == which) and (tonumber(os.getenv("STUCK")) or 0.4) or d end
  end
  local tailTip = 2.86 + (SIM.y - 68.86) - 32 * (math.sin(math.rad(SIM.th)) - math.sin(math.rad(0.5)))   -- tail END (5 m behind the sensor)
  local tip = 4.9 + (SIM.y - 68.86) - 39 * math.abs(math.sin(math.rad(SIM.ph)))
  local ra = SIM.y - 68.86
  if F.M.phase == "TAKEOFF" or (F.M.phase == "AIR" and ra < 8 and not st.cruise) then
    if tailTip < st.tailTO then st.tailTO = tailTip; st.pTO = SIM.th end
    if not SIM.onGround and not st.liftT then st.liftT = el; st.liftX = math.sqrt(SIM.x ^ 2 + SIM.z ^ 2) end
  end
  if ra > 30 then st.cruise = true end
  if st.cruise and (F.M.phase == "FLARE" or F.M.phase == "ROLLOUT") then st.tailLD = math.min(st.tailLD, tailTip) end
  if ra < 12 then st.tip = math.min(st.tip, tip) end
  ev0(F, SIM, P, el)
end
local rep0 = S.report
function S.report(F, SIM)
  local P = F.api.PROT
  local function ago(k) return P[k] and "yes" or "no" end
  return ("lowest tail end: takeoff %.2f m (pitch %.1f), landing %.2f m; lowest wing tip near ground %.2f m; liftoff after %s m\nprotection used: tail=%s nose=%s wing=%s tailSensorDistrusted=%s  TAIL=%s\n"):format(
    st.tailTO, st.pTO, st.tailLD, st.tip, tostring(st.liftX and math.floor(st.liftX)), ago("tail"), ago("nose"), ago("wing"), tostring(F.S.optBadT ~= nil),
    textutils.serialize({ F.api.TAIL.to, F.api.TAIL.ldg }):gsub("%s+", " ")) .. ("\nmax speed below 30 m: %.0f; max speed of the flight %.0f; liftoff at t=%.1f s\n"):format(st.vmax or 0, st.vAll or 0, st.liftT or -1) .. rep0(F, SIM)
end
return S
