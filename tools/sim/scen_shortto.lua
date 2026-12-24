-- takeoff with LEN m of runway ahead, after a short one was flown before (Q m, default 385; Q=0: never): does it fly before the end, and how close is the tail?
local S = { t0 = 1000, duration = 60, events = {} }; local LEN, Q = tonumber(os.getenv("LEN") or 600), tonumber(os.getenv("Q") or 385)
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x = 0; SIM.z = 0 end
local L, tail, sayd, mp, rto, vmax = nil, 99, nil, 0, nil, 0
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true; if Q > 0 then F.api.LPERF.toQ = { Q } end
  F.cmd(("rwy ends SIM 0 0 0 %d 63"):format(-LEN)); F.cmd("rwy ends FAR 0 -20000 0 -23000 63"); F.cmd("crz 150"); F.cmd("dest FAR/36") end }
S.events[2] = { t = 1, fn = function(F) F.cmd("auto"); sayd = F.M.msg; if os.getenv("TWICE") then F.cmd("auto") end end }
function S.every(F, SIM, P, el)
  if F.M.phase == "ROLLOUT" and not rto then rto = -SIM.z end
  vmax = math.max(vmax, SIM.V)
  if not L and F.M.phase == "AIR" then L = -SIM.z end
  if F.M.phase == "AIR" or F.M.phase == "TAKEOFF" then mp = math.max(mp, SIM.th); if SIM.V > 40 and SIM.y < 85 then tail = math.min(tail, F.api.TAIL.gap and F.api.TAIL.gap() or 99) end end
end
function S.report(F, SIM)
  local ok = L and L + 40 < LEN and not SIM.crashed or not L and (F.M.phase == "PARKED" and SIM.z > -5 or rto and -SIM.z + 40 < LEN)
  return ("SHORTTO %d: %s | lift at %s, called off at %s, stands at %.0f %s, nose %.1f, V %.0f, y %.0f crashed=%s | %s | %s"):format(LEN, ok and "PASS" or "FAIL", L and ("%.0f"):format(L) or "-", rto and ("%.0f"):format(rto) or "-", -SIM.z, F.M.phase, mp, vmax, SIM.y, tostring(SIM.crashed), tostring(sayd), tostring(F.M.msg))
end
return S
