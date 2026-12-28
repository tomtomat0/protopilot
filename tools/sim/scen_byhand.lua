-- LANDING BY HAND: the autopilot flies to KM km before the runway, then a pilot takes it with the keys (a held key, nothing else), OFFS m beside the line and lands. He is no
-- machine: he sees everything LAG s late, his keys are down or up, and he holds each at least 0.15 s. THR=1: he works the thrust himself. GA=1: goes round at 30 m, lands with the autopilot. HO=20: gives it back with AP ON at 20 m
-- STICK=1: with a joystick instead of the keys. TG=1: touch and go, then the autopilot lands
local S = { t0 = 1000, duration = 1500, events = {} }; local K = { w = 87, s = 83, a = 65, d = 68, r = 82, f = 70 }
local log, last, td, H, st = {}, nil, nil, {}, 0; local E = os.getenv; local LAG, KM = tonumber(E("LAG") or 0.35), tonumber(E("KM") or 3); local down = {}; local xmax, bump, td2 = 0, 0, nil
local function say(f, ...) log[#log + 1] = f:format(...) end
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); if E("ML") then local i = 0; for v in E("ML"):gmatch("[^,]+") do i = i + 1; F.api.FR.mlK[i] = tonumber(v) end end; F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends CITY 0 -30000 0 -33000 63") end }
if E("PLANE") then local old = S.events[1].fn; S.events[1].fn = function(F, SIM) old(F); F.api.FR.keysNow = function() return SIM.keys end end end
if E("STICK") then local J = dofile("tools/sim/lib_stick.lua"); J.fit(); local old = S.events[1].fn; S.events[1].fn = function(F, SIM) old(F, SIM); J.keys(F) end end
S.events[2] = { t = 3, fn = function(F) for id in pairs(F.AIRPORTS) do if id:find("^CITY/36") then F.cmd("dest " .. id) end end; F.cmd("auto force") end }
local function key(SIM, k, on, el) if on then if not SIM.keys[K[k]] then SIM.keys[K[k]] = true; down[k] = el end elseif SIM.keys[K[k]] and el - (down[k] or 0) >= 0.15 then SIM.keys[K[k]] = nil end end
local G, gx, gz = tonumber(E("GUST") or 0), 0, 0; math.randomseed(tonumber(E("SEED") or 1))
function S.every(F, SIM, P, el)
  if G > 0 then gx = gx * 0.97 + (math.random() - 0.5) * G * 0.5; gz = gz * 0.97 + (math.random() - 0.5) * G * 0.5; P.windX, P.windZ = gx, gz; P.gyV = (P.gyV or 0) * 0.95 + (math.random() - 0.5) * G * 0.4; P.windY = P.gyV * math.min(1, math.max(0.1, (F and F.S.ra or 0) / 25)) end
  if not F or el < 5 then return end; F.FUEL.hydOk = true; local M, s, FR = F.M, F.S, F.api.FR
  if E("TR") and st >= 2 and (F.S.ra or 99) < tonumber(E("TR")) and el < (S.tdt or el) + 6 then local k = ""; for n, c in pairs(K) do if SIM.keys[c] then k = k .. n end end; io.stderr:write(("%.2f ra%.2f th%.1f q%.1f fpa%.1f V%.0f thr%.2f %s og%s bk%.1f [%s] y%.2f x%.0f trk%.1f bT%.1f f%.1f fx%.1f r1%.1f ff%.1f soft%s %s d%.0f\n"):format(el, s.ra, SIM.th, SIM.q, s.fpa, s.V, SIM.thr or -1, M.phase, tostring(SIM.onGround), s.roll, k, SIM.y, SIM.x, s.trk, M.bankT or 0, M.fpaT or 0, FR.ml and FR.ml.fx or 0, FR.ml and FR.ml.r1 or 0, FR.ml and FR.ml.ff or 0, tostring(FR.ml and FR.ml.soft), tostring(FR.ml and FR.ml.why), SIM.z + 30000)) end
  local d = SIM.z + 30000; local m = tostring(M.msg); if m ~= last then last = m; say("%s@%.0fs/%.0fm", m, el, s.ra or 0) end
  if SIM.crashed then S.duration = math.min(S.duration, el + 1) end
  H[#H + 1] = { el, s.ra, M.lat == "MAN" and M.fpaT or s.fpa, s.V, SIM.x, s.trk, d, s.vs, s.roll + (s.p or 0) * 1.5 }; while #H > 1 and el - H[2][1] >= LAG do table.remove(H, 1) end; local o = H[1]
  if st == 0 then if M.phase ~= "PARKED" and el > 60 and d < KM * 1000 then st = 1; S.t1 = el; S.f0, S.r0 = s.fpa, s.roll end; return end
  if st == 1 then      -- a tap does nothing, the held key takes it
    if el < S.t1 + 0.2 then SIM.keys[K.s] = true; return elseif el < S.t1 + 1 then SIM.keys[K.s] = nil; S.tap = M.ap; return end
    SIM.keys[K.s] = true; if M.lat == "MAN" then st = 2; S.t2 = el; SIM.keys[K.s] = nil; S.j = math.abs(s.fpa - S.f0) + math.abs(s.roll - S.r0); if E("OFFS") then SIM.x = SIM.x + tonumber(E("OFFS")) end; if E("THR") then F.cmd("athr off") end elseif el > S.t1 + 4 then say("NEVER TAKEN"); S.duration = el end; return end
  if st == 5 then if M.phase == "PARKED" then S.duration = math.min(S.duration, el + 2) end; return end
  if E("TG") and td and not S.tgD then      -- thrust up, pull at the call, climb, AP ON
    SIM.keys = { [K.r] = true }; if s.V > F.CFG.Vr and s.pitch < 6 then SIM.keys[K.s] = true end; if s.ra > 40 then S.tgD = true; SIM.keys = {}; F.cmd("athr spd"); F.cmd("reroute 1"); F.cmd("auto"); st = 5; S.duration = 2600 end; return end
  if SIM.onGround then SIM.keys = {}; td2 = SIM.sinkTD or td2; if not td then td = { -d, SIM.sinkTD or -s.vs, s.V, SIM.x, SIM.th, s.roll }; S.tdt = el; S.duration = math.min(S.duration, el + 90) end
    if M.phase == "PARKED" then S.duration = math.min(S.duration, el + 2) end; return end
  if td then bump = math.max(bump, s.ra) end
  local h, dd = o[2], o[7] - (el - o[1]) * s.gs      -- (he knows how far he still is)
  if E("GA") and h < 30 then SIM.keys = {}; st = 5; F.cmd("ga"); S.duration = 2600; return end
  if E("HO") and h < tonumber(E("HO")) then SIM.keys = {}; st = 5; S.h0 = { s.fpa, s.roll, el }; F.cmd("reroute 1"); F.cmd("auto"); S.duration = 2600; return end
  -- up and down: to a point 200 m in; then a round-out that gets gentler and gentler
  local V = math.max(o[4], 10); local fl = math.max(tonumber(E("FL") or 0) > 0 and tonumber(E("FL")) or math.max(3, math.min(11, 0.09 * V + 1)), -2 * (o[8] or 0))
  local gl = math.max(-math.deg(math.atan(h / math.max(dd + 250, 150))), dd < 0 and -2.5 or -3.5); if h > fl then S.gl = gl end
  local want = h > fl and gl or math.max(S.gl or -3, -math.deg(math.asin(math.min((0.6 + 0.12 * math.max(h, 0)) / V, 0.2))))
  local e = want - o[3];      -- (he looks at the mark that shows where the path is going, as on the screen and in the glasses)
  local db = h > fl and 0.35 or 0.25
  key(SIM, "s", e > db, el); key(SIM, "w", e < -db and h > 3, el)
  -- sideways: steer back to the line, wings level low down
  local x = o[5]; local trk = -math.max(-12, math.min(12, x * 57.3 / math.max(6 * V, 60))); local bk = math.max(-20, math.min(20, ((trk - (o[6] + 180) % 360 + 180) + 180) % 360 - 180)) * (V / 45); bk = math.max(-20, math.min(20, bk)); if h < 8 then bk = math.max(-3, math.min(3, bk)) end
  local eb = bk - o[9]; key(SIM, "d", eb > 3, el); key(SIM, "a", eb < -3, el); xmax = math.max(xmax, math.abs(x))
  if E("THR") then local v = F.CFG.Vapp * FR.vk(); if h < 2.5 then key(SIM, "r", false, el); key(SIM, "f", true, el) else local ev = v + 1 - V - (s.V - (H.v1 or s.V)) * 20 * 3; key(SIM, "r", ev > 1.5, el); key(SIM, "f", ev < -1.5, el) end; H.v1 = s.V end
  if d < -3500 then S.duration = el end
  local qn = math.floor(el * (h < 25 and 2 or 0.2)); if qn ~= S.q then S.q = qn; say("[d%.0f ra%.1f fpa%.1f want%.1f V%.0f x%.0f %s]", d, h, s.fpa, want, s.V, x, FR.ml and tostring(FR.ml.why) or "-") end
end
function S.report(F, SIM)
  local ok
  if E("TG") then ok = S.tgD and F.M.phase == "PARKED" and SIM.z < -29900 and SIM.z > -33300 and not SIM.crashed
  elseif E("GA") or E("HO") then ok = st == 5 and F.M.phase == "PARKED" and SIM.z < -29900 and SIM.z > -33300 and not SIM.crashed
  else ok = td and not SIM.crashed and td[2] < tonumber(E("MAXVS") or 3) and td[1] > -20 and td[1] < 1500 and math.abs(td[4]) < 14 and F.M.phase == "PARKED" and S.tap and S.j < 3 and bump < 4 and SIM.z > -33050 end
  return ("%s BYHAND %s %s tap=%s jump=%.1f bounce=%.1f %s crashed=%s z=%.0f | %s"):format(ok and "PASS" or "FAIL", E("PLANE") or "airliner", td and ("touchdown %.0f m in, %.1f m/s, V %.0f, %.0f m beside, pitch %.1f"):format(td[1], td[2], td[3], td[4], td[5]) or "NO TOUCHDOWN", tostring(S.tap), S.j or -1, bump, F.M.phase, tostring(SIM.crashed), SIM.z, table.concat(log, " "):sub(-(tonumber(E("LOGN") or 900)))) end
return S
