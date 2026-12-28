-- TAKEOFF BY HAND: lined up on the runway, a pilot (LAG s late) puts the thrust up with R and holds it, steers with A/D, pulls with S at the call, lets go at 5 degrees nose up, flies a
-- climb and gives it to the autopilot. STOP=12: pulls the thrust back at 12 m/s. STICK=1: with a joystick. CROOK=8: stands that many degrees crooked. EARLY=1: pulls S from the start
local E = os.getenv; local S = { t0 = 1000, duration = 420, events = {} }; local K = { w = 87, s = 83, a = 65, d = 68, r = 82, f = 70 }
local LAG = tonumber(E("LAG") or 0.35); local keys, H, log, last = {}, {}, {}, nil; local st, lo, tail, off, tEnd = 0, nil, 0, 0, nil; local mx = 0
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = tonumber(E("CROOK") or 0) % 360; SIM.onGround = true; SIM.x, SIM.z = tonumber(E("SIDE") or 0), 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2900 63"); F.cmd("rwy ends CITY 0 -30000 0 -33000 63"); F.api.FR.keysNow = function() return keys end; F.api.FR.hands = function() return true end end }
if E("STICK") then local J = dofile("tools/sim/lib_stick.lua"); J.fit(); local old = S.events[1].fn; S.events[1].fn = function(F, SIM) old(F, SIM); J.keys(F) end end
S.events[2] = { t = 3, fn = function(F) for id in pairs(F.AIRPORTS) do if id:find("^CITY/36") then F.cmd("dest " .. id) end end; F.cmd("crz 150"); F.cmd("man on"); F.cmd("man on") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, s, FR = F.M, F.S, F.api.FR; local m = tostring(M.msg); if m ~= last then last = m; log[#log + 1] = ("%s@%.0f"):format(m, el) end
  if SIM.crashed then S.duration = math.min(S.duration, el + 1); return end
  H[#H + 1] = { s.V, s.pitch, SIM.x, SIM.psi, s.ra, s.roll, m }; if #H > LAG / 0.05 then table.remove(H, 1) end; local o = H[1]
  if SIM.onGround and st >= 2 then tail = math.max(tail, SIM.th); off = math.max(off, math.abs(SIM.x)) end
  if E("TR") and el % 1 < 0.05 then io.stderr:write(("%.0f %s st%d V%.1f th%.1f ra%.1f x%.1f psi%.1f bk%.1f thr%.2f/%.2f el%.2f %s\n"):format(el, M.phase, st, s.V, SIM.th, s.ra, SIM.x, SIM.psi, s.roll, M.thrMan or -1, FR.thrNow(), SIM.el, m)) end
  if st == 0 then if el > 6 then st = 1 end; return end
  local function set(c, on) keys[K[c]] = on or nil end; keys = {}
  local psi = (o[4] + 180) % 360 - 180; local stw = -(o[3] * 0.12 + psi)      -- (back to the middle line)
  if st < 4 and el > 8 then if stw > 1.2 then set("d", true) elseif stw < -1.2 then set("a", true) end end
  if st == 1 then set("r", true); if M.phase == "MANUAL" and s.V > 8 then st = 2 end; if el > 40 then S.duration = el end; return end
  if st == 2 then set("r", (M.thrMan or 0) < 1); if E("EARLY") then set("s", true) end; if E("STOP") and o[1] > tonumber(E("STOP")) then st = 9 elseif o[7]:find("ROTATE") or s.V > F.CFG.Vr * 1.25 and s.V > 40 or m:find('LIFTOFF') then st = 3 end; return end
  if st == 9 then set("f", true); if s.V < 0.5 then S.duration = math.min(S.duration, el + 6) end; return end
  if st == 3 then set("s", o[2] < 5); if s.ra > 3 and not lo then lo = { el, s.V, -SIM.z, M.phase } end; if s.ra > 40 then st = 4; tEnd = el + 20; F.cmd("athr spd") end; return end
  if st == 4 then set("s", (M.fpaT or 0) < 3); set("w", (M.fpaT or 0) > 6); if el > tEnd then st = 5; F.cmd("reroute 1"); F.cmd("auto"); S.duration = 1500 end; mx = math.max(mx, math.abs(s.roll)) end
end
function S.report(F, SIM)
  local ok = not SIM.crashed and off < 14 and tail < (tonumber(E("TAILMAX")) or 12)
  if E("STOP") then ok = ok and F.S.V < 1 and F.M.phase ~= "MANUAL" and F.M.phase ~= "AIR" else ok = ok and lo and F.M.phase == "PARKED" and SIM.z < -29000 end
  return ("%s TOHAND %s %s nose on the ground %.1f, %.0f m beside, bank %.0f, end %s V%.0f crashed=%s | %s"):format(ok and "PASS" or "FAIL", E("PLANE") or "airliner", lo and ("liftoff %.0f m/s after %.0f m"):format(lo[2], lo[3]) or "no liftoff", tail, off, mx, F.M.phase, F.S.V, tostring(SIM.crashed), table.concat(log, " "):sub(-tonumber(E("LOGN") or 260)))
end
return S
