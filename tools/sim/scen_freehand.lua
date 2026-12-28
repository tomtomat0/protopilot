-- no destination at all: take off by hand, own thrust all the time, fly on, land by hand on another saved runway straight ahead (or, FIELD=1, on open ground with the ground protection off)
local E = os.getenv; local S = { t0 = 1000, duration = 900, events = {} }; local K = { w = 87, s = 83, a = 65, d = 68, r = 82, f = 70 }; local keys, H, log, last = {}, {}, {}, nil; local st, td, athr = 0, nil, false; local v1
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); if not E("NORWY") then F.cmd("rwy ends HOME 0 600 0 -2900 63"); if not E("FIELD") then F.cmd("rwy ends CITY 0 -14000 0 -17000 63") end end; F.api.FR.keysNow = function() return keys end; F.api.FR.hands = function() return true end end }
S.events[2] = { t = 3, fn = function(F) if E("FIELD") or E("NORWY") then F.cmd("protect gnd off") end; F.cmd("man on"); F.cmd("man on") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, s, FR = F.M, F.S, F.api.FR; local m = tostring(M.msg); if m ~= last then last = m; log[#log + 1] = ("%s@%.0f/%.0fm"):format(m, el, s.ra or 0) end
  if SIM.crashed then S.duration = math.min(S.duration, el + 1); return end
  H[#H + 1] = { s.V, s.pitch, SIM.x, s.trk, s.ra, s.roll + (s.p or 0) * 1.5, M.fpaT or s.fpa, SIM.z, s.vs }; if #H > 7 then table.remove(H, 1) end; local o = H[1]; keys = {}; local function k(c, on) if on then keys[K[c]] = true end end
  if st == 0 then if el > 6 then k("r", true); if s.V > F.CFG.Vr then st = 1 end end; return end
  if st == 1 then k("r", (M.thrMan or 0) < 1); k("s", o[2] < 5); if s.ra > 30 then st = 2 end; return end
  if M.phase == "PARKED" then S.duration = math.min(S.duration, el + 1); return end
  if SIM.onGround then if not td then td = { SIM.sinkTD or -s.vs, s.V, SIM.x, SIM.z } end; if E("FIELD") or E("NORWY") then k("f", true) end; return end
  athr = athr or M.athr ~= "OFF" and el; local d = o[8] + 14000 + (o[1] * 0.35); local h = o[5]; local V = math.max(o[1], 10); local way = d > 2600
  local want; if way then want = math.max(-3, math.min(4, (110 - h) * 0.06)) else local fl = math.max(3, math.min(11, 0.09 * V + 1)); local gl = math.max(-math.deg(math.atan(h / math.max(d + 250, 150))), -3.5); want = h > fl and gl or -math.deg(math.asin(math.min((0.6 + 0.12 * math.max(h, 0)) / V, 0.2))) end
  local e = want - o[7]; k("s", e > 0.35); k("w", e < -0.35 and h > 3)
  local trk = -math.max(-12, math.min(12, o[3] * 57.3 / math.max(6 * V, 60))); local bk = math.max(-20, math.min(20, ((trk - (o[4] + 180) % 360 + 180) + 180) % 360 - 180)) * V / 45; bk = math.max(-20, math.min(20, bk)); if h < 8 then bk = math.max(-3, math.min(3, bk)) end; k("d", bk - o[6] > 3); k("a", bk - o[6] < -3)
  local v = way and F.CFG.Vapp * FR.vk() * 1.35 or F.CFG.Vapp * FR.vk() + 1; if h < 2.5 and not way then k("f", true) else local ev = v - V - (s.V - (v1 or s.V)) * 60; k("r", ev > 1.5); k("f", ev < -1.5) end; v1 = s.V
end
function S.report(F, SIM) return ("%s FREE %s %s end %s z=%.0f crashed=%s own thrust %s dest=%s | %s"):format(td and not SIM.crashed and F.M.phase == "PARKED" and "PASS" or "FAIL", E("PLANE") or "airliner", td and ("touchdown %.1f m/s, V %.0f, %.0f m beside, at z %.0f"):format(table.unpack(td)) or "no touchdown", F.M.phase, SIM.z, tostring(SIM.crashed), athr and "taken away after " .. math.floor(athr) or "kept", tostring(F.PLAN.dest), table.concat(log, " "):sub(-520)) end
return S
