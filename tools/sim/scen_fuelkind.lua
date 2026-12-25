-- another fuel in flight: from AT seconds after the lift-off on the engines give K times as much (nobody tells the program). TO=1: already during the takeoff roll. Reports how it held its speed and landed
local S = dofile("tools/sim/scen_mission.lua"); local i0, e0, r0 = S.init, S.every, S.report
local K, AT, k = tonumber(os.getenv("K") or 0.5), tonumber(os.getenv("AT") or 60), 1; local lift, worst, seen, T0, m = nil, 0, nil, nil, {}
function S.init(SIM) i0(SIM); local sh = SIM.engShow; SIM.engShow = function(i) return sh(i) * k end; T0 = P.thrustMax end
function S.every(F, SIM, PP, el)
  e0(F, SIM, PP, el); if not lift and not SIM.onGround then lift = el end
  if k == 1 and (lift and el > lift + AT or os.getenv("TO") and SIM.V > 15) then k = K; P.thrustMax = T0 * K; m.t = el end
  if m.t and not seen and math.abs(F.CFG.thrScale / ((tonumber(os.getenv("THRX")) or 3) * K) - 1) < 0.06 then seen = el - m.t end
  if m.t and el > m.t + 25 and F.M.phase == "AIR" and F.M.athr == "SPD" and F.T and F.M.spdSel then worst = math.max(worst, math.abs((F.S.V or 0) - F.M.spdSel)) end
end
function S.report(F, SIM) return ("FUELKIND K=%s %s | noticed after %s s, scale %.2f, speed off by %.1f at most | %s crashed=%s"):format(K, F.M.phase == "PARKED" and not SIM.crashed and "PASS" or "FAIL", seen and ("%.0f"):format(seen) or "never", F.CFG.thrScale, worst, r0(F, SIM), tostring(SIM.crashed)) end
return S
