-- nose down held towards the ground for 40 s: how calmly does the protection hold it there?
local E = os.getenv; local S = { t0 = 1000, duration = 400, events = {} }; local keys = {}; local t1; local n, q2, lo, hi, el2 = 0, 0, 1e9, 0, 0
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); F.api.FR.setMp("gnd", true); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.api.FR.keysNow = function() return keys end; F.api.FR.hands = function() return true end end }
S.events[2] = { t = 3, fn = function(F) F.cmd("to force"); F.cmd("to force") end }
function S.every(F, SIM, P, el) if not F then return end; F.FUEL.hydOk = true; local s = F.S; if SIM.crashed then S.duration = math.min(S.duration, el + 1) return end
  if E('TR') and t1 and math.floor(el*3) ~= S.lp then S.lp = math.floor(el*3); local L = F.api.FR.ml or {}; print(('ZF %.1f ra%.1f vs%.1f V%.0f vS%.0f fpa%.1f f%.1f fx%.1f el%.2f q%.1f al%.1f th%.2f why=%s %s ath %s'):format(el-t1, s.ra, s.vs, s.V, L.vs or 0, s.fpa, L.f or 0, L.fx or 0, SIM.el or 9, s.q, s.alpha, F.api.FR.ml and F.S.V or 0, tostring(L.why), tostring(F.M.msg), F.M.athr)) end
  if not t1 then if F.M.phase == "AIR" and s.ra > 80 and not F.M.liftT then t1 = el; F.cmd("ap off"); S.duration = el + 60 end; return end
  keys = { [87] = not E('HOFF') or nil }; if el > t1 + 25 then n = n + 1; q2 = q2 + s.q ^ 2; el2 = el2 + SIM.el ^ 2; lo = math.min(lo, s.ra); hi = math.max(hi, s.ra) end end
function S.report(F, SIM) return ("FLOOR %s height %.0f to %.0f m, nose swings %.1f deg/s, elevator %.2f crashed=%s"):format((E("PLANE") or "airliner"):match("[^/]+$") .. (E("HOFF") and " hands off" or ""), lo, hi, math.sqrt(q2 / math.max(n, 1)), math.sqrt(el2 / math.max(n, 1)), tostring(SIM.crashed)) end
return S
