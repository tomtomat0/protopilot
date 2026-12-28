-- FROM AND TO ANY PLACE BY HAND, ALL PROTECTIONS ON: off open ground with own thrust, low and hard round a corner, then LAND HERE on ground that has no runway, steeply
-- (STEEP=12: how steep he dives at it). GH=20: the ground there is 20 m higher than at the start (he sets it unless there is a radar: RADAR="down"); ERR=5: he sets it 5 m wrong
local E = os.getenv; local S = { t0 = 1000, duration = 600, events = {} }; local K = { w = 87, s = 83, a = 65, d = 68, r = 82, f = 70 }; local keys, H, log, last = {}, {}, {}, nil; local st, td, t1, h1 = 0, nil, 0, nil; local mx = { b = 0, s = 0 }
local GH, ERR, ST = tonumber(E("GH") or "0"), tonumber(E("ERR") or "0"), tonumber(E("STEEP") or "4")
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0; if GH ~= 0 then SIM.groundH = function(x, z) local d = math.sqrt(x * x + z * z); return GH * math.max(0, math.min(1, (d - 2500) / 800)) end end end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); if E("RADAR") then F.api.FR.radarFind() end; F.api.FR.keysNow = function() return keys end; F.api.FR.hands = function() return true end end }
local T0 = E("RADAR") and 60 or 3; S.events[2] = { t = T0, fn = function(F) F.cmd("man on"); F.cmd("man on") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, s, FR = F.M, F.S, F.api.FR; local m = tostring(M.msg); if m ~= last then last = m; log[#log + 1] = ("%s@%.0f"):format(m, el) end
  if E('TR') and st == 4 and math.floor(el*2) ~= S.lp then S.lp = math.floor(el*2); local L = FR.ml or {}; print(('WL %.1f h%.1f ra%.1f vs%.1f V%.0f fpa%.1f f%.1f fx%.1f el%.2f q%.1f al%.1f ldg=%s soft=%s why=%s key%s'):format(el-t1, SIM.y-(P.gearY or 68.86)-(SIM.groundH and SIM.groundH(SIM.x,SIM.z) or 0), s.ra, s.vs, s.V, s.fpa, L.f or 0, L.fx or 0, SIM.el or 9, s.q, s.alpha, tostring(L.ldg), tostring(L.soft), tostring(L.why)..' '..M.athr..' sel'..tostring(M.spdSel)..' thr'..tostring(M.thrMan)..' vmo'..tostring(F.CFG.Vmo)..tostring(L.fl), keys[87] and 'W' or keys[83] and 'S' or '-')) end
  if SIM.crashed then S.duration = math.min(S.duration, el + 1); return end
  keys = {}; local function k(c, on) if on then keys[K[c]] = true end end; local h = SIM.y - (P.gearY or 68.86) - (SIM.groundH and SIM.groundH(SIM.x, SIM.z) or 0)      -- (what he sees out of the window)
  H[#H + 1] = { s.V, h, s.roll + (s.p or 0) * 1.2, M.fpaT or s.fpa, s.fpa }; if #H > 7 then table.remove(H, 1) end; local o = H[1]
  if st == 0 then if el > T0 + 3 then k("r", true); if s.V > F.CFG.Vr then st = 1 end end; return end
  if st == 1 then k("r", (M.thrMan or 0) < 1); k("s", s.pitch < 6); if h > 30 then st = 2; t1 = el; h1 = s.trk; mx.own = M.athr == "OFF" end; return end
  if M.phase == "PARKED" then S.duration = math.min(S.duration, el + 1); return end
  if SIM.onGround and st >= 4 then if not td then td = { SIM.sinkTD or -s.vs, s.V, s.roll, SIM.x, SIM.z } end; k("f", true); return end
  mx.b = math.max(mx.b, math.abs(s.roll)); local e, bk = 0, 0
  if st == 2 then e = (h < 70 and 4 or 0) - o[4]; k("s", e > 0.5); k("w", e < -0.5); k("d", true); if math.abs((s.trk - h1 + 180) % 360 - 180) > 85 then st = 3; F.cmd("athr spd") end; return end
  if st == 3 then local tg = ST > 6 and 100 or 60; e = math.max(-3, math.min(5, (tg - h) * 0.08)) - o[4]; k("s", e > 0.5); k("w", e < -0.5); k("a", o[3] > 4); k("d", o[3] < -4)
    if math.abs(s.roll) < 5 and math.abs(h - tg) < 12 and SIM.x * SIM.x + SIM.z * SIM.z > 3600 ^ 2 then st = 4; t1 = el; F.cmd("landhere"); if FR.lh.src ~= "radar" then F.cmd("landhere y " .. math.floor(63 + GH + ERR + 0.5)) end; mx.src = FR.lh.src end; return end
  if el - t1 < 14 then e = math.max(-3, math.min(3, ((ST > 6 and 100 or 60) - h) * 0.08)) - o[4] else local V = math.max(o[1], 10); local fl = math.max(3, 0.09 * V + 1) + math.max(ST - 3, 0) * 0.02 * V
    e = (h > fl and -ST or -math.deg(math.asin(math.min((0.6 + 0.12 * math.max(o[2], 0)) / V, 0.2)))) - o[4] end
  mx.s = math.max(mx.s, -s.vs); k("s", e > 0.35); k("w", e < -0.35 and h > 3); k("a", o[3] > 3); k("d", o[3] < -3)
end
function S.report(F, SIM) return ("%s WILDLAND %s dive %d ground %+d (%s, %d off): %s | bank up to %.0f, sank with up to %.1f m/s, own thrust after liftoff %s, end %s crashed=%s | %s"):format(td and not SIM.crashed and F.M.phase == "PARKED" and td[1] < 3.5 and "PASS" or "FAIL", (E("PLANE") or "airliner"):match("[^/]+$"), ST, GH, tostring(mx.src), ERR,
  td and ("touchdown %.1f m/s, V %.0f, roll %.1f"):format(table.unpack(td)) or "no touchdown", mx.b, mx.s, mx.own and "kept" or "LOST", F.M.phase, tostring(SIM.crashed), table.concat(log, " "):sub(-430)) end
return S
