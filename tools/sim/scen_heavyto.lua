-- takeoff with LEN m ahead; a short one of Q m was flown when the plane was lighter (MK = how many times as heavy it is now; QM = the weight kept with it, 2106)
local EL = tonumber(os.getenv('EL') or 63); local S = { t0 = 1000, duration = 60, events = {} }; local LEN, Q = tonumber(os.getenv("LEN") or 600), tonumber(os.getenv("Q") or 385)
function S.init(SIM, PP) local k = tonumber(os.getenv("MK") or 1); P.mass = P.mass * k; SIM.y = 68.86 + EL - 63; SIM.groundH = function() return EL - 63 end; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x = 0; SIM.z = 0 end
local L, tail, sayd, mp, rto, vmax = nil, 99, nil, 0, nil, 0
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true; if Q > 0 then F.api.LPERF.toQ = { Q }; F.api.LPERF.toQm = tonumber(os.getenv("QM") or 2106.25) end
  if os.getenv("AUTOLEN") then F.S.onGround = true; LEN = F.api.toNeedMin(EL) + 5; S.len = LEN end; F.cmd(("rwy ends SIM 0 0 0 %d %d"):format(-LEN, EL)); F.cmd("rwy ends FAR 0 -20000 0 -23000 " .. EL); F.cmd("crz " .. EL + 87); F.cmd("dest FAR/36") end }
S.events[2] = { t = 1, fn = function(F) F.cmd("auto"); sayd = F.M.msg; if os.getenv("TWICE") then F.cmd("auto") end end }
function S.every(F, SIM, P, el)
  if F.M.phase == "ROLLOUT" and not rto then rto = -SIM.z end
  vmax = math.max(vmax, SIM.V)
  if not L and F.M.phase == "AIR" then L = -SIM.z end
  if F.M.phase == "AIR" or F.M.phase == "TAKEOFF" then mp = math.max(mp, SIM.th); if SIM.V > 40 and SIM.y < EL + 22 then tail = math.min(tail, F.api.TAIL.gap and F.api.TAIL.gap() or 99) end end
end
function S.report(F, SIM)
  if os.getenv("AUTOLEN") then LEN = S.len end; local ok = L and L + 40 < LEN and not SIM.crashed or not L and (F.M.phase == "PARKED" and SIM.z > -5 or rto and -SIM.z + 40 < LEN)
  return ("SHORTTO %d: %s | lift at %s, called off at %s, stands at %.0f %s, nose %.1f, V %.0f, y %.0f crashed=%s | %s | %s"):format(LEN, ok and "PASS" or "FAIL", L and ("%.0f"):format(L) or "-", rto and ("%.0f"):format(rto) or "-", -SIM.z, F.M.phase, mp, vmax, SIM.y, tostring(SIM.crashed), tostring(sayd), tostring(F.M.msg))
end
return S
