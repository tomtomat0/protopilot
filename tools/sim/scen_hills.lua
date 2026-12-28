-- FLYING BY HAND CLOSE TO HILLS: it must let him. WHAT=dive: nose down held until the ground; hill: hands off towards a slope (HOUT=1: with a radar below); valley: through the height
-- where the ground was, over a valley, level; low: held low over rolling hills by keys. UP=1: PULL UP switched on: then dive and hill must not hit.
local E = os.getenv; local W, UP = E("WHAT") or "dive", E("UP"); local S = { t0 = 1000, duration = 420, events = {} }; local K = { w = 87, s = 83 }; local st, t1, keys, said, log, last = 0, 0, {}, {}, {}, nil
local X = { why = {}, df = 0, ra = 999 }
local function g(x, z)
  local d = -z - 26000; if d < 0 then return 63 end
  if W == "hill" then return 63 + math.min(d * 0.2, UP and 110 or 260) elseif W == "valley" then return d > 300 and 20 or 63 elseif W == "low" then return 63 + 25 * (1 - math.cos(d / 700)) end
  return 63
end
function S.init(SIM) SIM.groundH = function(x, z) return g(x, z) - 63 end; if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); if E("RADAR") then F.api.FR.radarFind() end; F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends CITY 0 -90000 0 -93000 63"); F.api.FR.keysNow = function() return keys end end }
S.events[2] = { t = E("RADAR") and 60 or 3, fn = function(F) for id in pairs(F.AIRPORTS) do if id:find("^CITY/36") then F.cmd("dest " .. id) end end; F.cmd("crz 150"); F.cmd("auto force") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, s, FR = F.M, F.S, F.api.FR; local m = tostring(M.msg); if m ~= last then last = m; if st > 0 then log[#log + 1] = ("%s@%.0f"):format(m, el) end end
  if SIM.crashed then X.crash = true; S.duration = math.min(S.duration, el + 0.5); return end
  if st == 0 then if el > 150 and M.phase == "AIR" and s.ra > 60 and math.abs(s.vs) < 2 then st = 1; t1 = el; X.athr = M.athr; FR.mlTake(); M.fpaT = 0; F.cmd("athr spd"); if UP then FR.setMp("gnd", true) end; SIM.z = -24500 + (W == "dive" and 0 or -500); SIM.y = ({ dive = 200, hill = 150, valley = 63 + F.CFG.gearOffset + 9, low = 63 + F.CFG.gearOffset + 25 })[W] end; return end
  if M.phase ~= "AIR" then X.phase = M.phase; S.duration = math.min(S.duration, el + 1); return end
  local L = FR.ml or {}; if L.why then X.why[L.why] = true end; if M.pullUp and not X.warn then X.warn = el end; X.t = el; X.ap = X.ap or M.ap
  local h = SIM.y - F.CFG.gearOffset - g(SIM.x, SIM.z); if el > t1 + 2 then X.ra = math.min(X.ra, h) end
  keys = {}; local T = el - t1
  if W == "dive" then keys[K.w] = true; X.df = math.min(X.df, s.fpa)
  elseif W == "hill" then if T > 6 then X.df = math.max(X.df, math.abs(s.fpa - (X.f0 or s.fpa))); X.f0 = X.f0 or s.fpa end
  elseif W == "valley" then      -- down to where the ground was and level there for a while, then on down
    local y = 63 + F.CFG.gearOffset; local want = SIM.z > -26500 and math.max(math.min((y + 9 - SIM.y) * 0.3, 3), -3) or T < 60 and math.max(math.min((y + 0.2 - SIM.y) * 0.3, 2), -2) or -2; local e = (M.fpaT or 0) - want; if e > 0.25 then keys[K.w] = true elseif e < -0.25 then keys[K.s] = true end
    if T > 60 then X.df = math.min(X.df, s.fpa) end; if T > 72 then X.done = true; S.duration = el end
  elseif W == "low" then local n = g(0, SIM.z - s.V * 2.5); local want = math.deg(math.atan((n + F.CFG.gearOffset + 25 - SIM.y) / (s.V * 2.5))); local e = (M.fpaT or 0) - want; if e > 0.4 then keys[K.w] = true elseif e < -0.4 then keys[K.s] = true end; if T > 100 then X.done = true; S.duration = el end end
end
function S.report(F, SIM)
  local w = {}; for k in pairs(X.why) do w[#w + 1] = k end; local lead = X.warn and X.crash and X.t - X.warn or 0; local ok
  if W == "dive" or W == "hill" then if UP then ok = not X.crash and X.ra > 4 elseif W == "dive" then ok = X.crash and not X.why.GROUND and not X.ap and X.df < -5 and lead > 1.5 else ok = X.crash and not X.why.GROUND and not X.ap and X.df < 1.5 and (not E("RADAR") or lead > 1.5) end
  elseif W == "valley" then ok = X.done and X.df < -1.4 and not X.crash and not X.phase else ok = X.done and not X.crash and (UP or not X.why.GROUND) and not X.ap end
  return ("%s HILLS %s %s%s crashed=%s lowest %.0f m, path %.1f, warned %.1f s before, helped by [%s] phase %s athr %s | %s"):format(ok and "PASS" or "FAIL", (E("PLANE") or "airliner"):match("[^/]+$"), W, UP and " (pull up on)" or "", tostring(X.crash or false), X.ra, X.df, lead, table.concat(w, " "), tostring(X.phase), tostring(X.athr), table.concat(log, " "):sub(-tonumber(E("LOGN") or 200)))
end
return S
