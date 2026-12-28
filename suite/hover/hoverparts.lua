-- Voice, head-up display and logbook for the hover program. The voice (pp_voice.lua) and the display (pp_hud.lua) are the plane's own add-ons: this file
-- gives them the values they look at under the names they know. An error in one of them switches only that one off, never the controls.
local L = { parts = {} }
local H, S, M, X, C
local min, max, abs, deg, rad, floor = math.min, math.max, math.abs, math.deg, math.rad, math.floor
local V, P, NAV, F = {}, {}, {}, nil      -- its S and M, seen as a plane
local FR = { set = { sound = true }, ao = { bad = {} }, mons = {}, monGen = 1, vsPos = 0.5, noSay = { minimums = true, retard = true, v1 = true } }
function FR.vk() return 1 end
function FR.canStop() return true end
function FR.vAt() return 0 end
function FR.mp() return false end
function FR.mlOff() return {} end
function FR.monAdd() end
function FR.monEdge() end
function FR.play() end
function FR.mlOn() return P.hand end
function FR.say() local s = H.warnNow and H.warnNow(); if s then return s, 2 end; return P.new and tostring(M.msg or "") or nil, 1 end
local function wrap(a) return (a + 180) % 360 - 180 end
local seen, seenT
function L.look()      -- its state, as the add-ons want it
  local fly = M.phase == "AIR"; V.x, V.y, V.z, V.V, V.gs, V.vs = S.x, S.y - X.gear, S.z, S.V or 0, S.gs or 0, S.vy or 0
  local rw = M.rw; local base = X.gndY and X.gndY - X.gear; if rw and rw.y then local u, e = H.rwAt(rw); if u > -60 and u < (rw.len or 0) + 20 and abs(e) < 40 or fly and M.leg == "FINAL" then base = rw.y end end      -- (the start, a place or a runway below it)
  if not base and H.HM.map then local ok, y, un = pcall(H.HM.gnd, S.x, S.z, 3); if ok and un == 0 and y > -1e8 then base = y end end
  V.ra = base and V.y - base or 999; V.onGround = X.ground and true or false
  V.pitch, V.roll, V.hdg = S.pitch or 0, S.roll or 0, S.hdg or 0; V.trk = V.gs > 1 and deg((math.atan2 or math.atan)(S.vx, -S.vz)) % 360 or V.hdg; V.fpa = V.gs > 1 and deg(math.atan(V.vs / V.gs)) or 0; V.clk = S.t; V.alphaM = 0
  local fin = fly and M.mode == "RWY" and M.leg == "FINAL"; P.hand = fly and (M.mode == "MAN" or M.mode == "STICK")
  P.phase = (M.phase == "PARKED" or M.phase == "TAXI") and "PARKED" or M.phase == "SETTLE" and "ROLLOUT" or (M.phase == "TAKEOFF" or M.phase == "TUNE") and (rw and "TAKEOFF" or "AIR") or fly and M.mode == "RWY" and M.leg == "ROLL" and "ROLLOUT" or (fin or fly and M.mode == "GOTO" and M.leg == "DESCEND") and "APPROACH" or "AIR"
  P.msg = M.msg; P.rotate = M.rot and true or nil; P.ap = not P.hand and M.phase ~= "PARKED"; P.pullUp = P.hand and H.HM.hill and not H.HM.hillZ and V.gs > 5 or nil
  P.athr = P.hand and "MANUAL" or (S.wb or 0) > 0.9 and "WINGS" or (S.wb or 0) > 0.05 and "WINGS+ENG" or "HOVER"; P.lat = M.mode == "GOTO" and "LNAV" or M.mode == "RWY" and "LOC" or P.hand and "MAN" or "HDG"
  P.vert = fin and "GS" or M.mode == "GOTO" and (M.leg or "") or P.hand and "HAND" or "ALT"; P.roRw = nil; P.hdgSel = M.mode == "MAN" and M.man and M.man.hd or M.mode == "VEL" and M.vh or M.hh or V.hdg; P.altSel = (M.hy or M.cy or S.y) - X.gear
  local z = rw and { x = rw.x, z = rw.z, crs = rw.hdg, len = rw.len, elev = rw.y }; local n = z and tostring(M.rwName or rw.name or "RUNWAY"); F.PLAN.dest = n; F.AIRPORTS = z and { [n] = z } or {}; P.roRw = z
  FR.vsPlan = P.phase == "APPROACH" and (fin and V.V * H.rwG(rw) or X.lim.sink) or nil      -- (it means to come down that fast)
  FR.ml = P.hand and { ldg = V.vs < 0 and V.gs < 25, rw = z } or nil
  NAV.crs, NAV.xtk, NAV.gsDev, NAV.distThr, NAV.rwyRem, NAV.wpName, NAV.wpDist, NAV.hTgt = nil, nil, nil, nil, nil, "", 0, nil
  if z then local u, e = H.rwAt(rw); NAV.crs, NAV.xtk, NAV.distThr, NAV.rwyRem = rw.hdg, e, max(-u, 0), rw.len - u; NAV.gsDev = V.y - rw.y - max(min(0.12 * rw.len, 40) - u, 0) * H.rwG(rw); NAV.wpName, NAV.wpDist = n, NAV.distThr
  elseif M.mode == "GOTO" and M.tx then NAV.crs = deg((math.atan2 or math.atan)(M.tx - S.x, S.z - M.tz)) % 360; NAV.wpName, NAV.wpDist = tostring(M.tname or "SPOT"), math.sqrt((M.tx - S.x) ^ 2 + (M.tz - S.z) ^ 2); NAV.dtg = NAV.wpDist end
  if M.msg ~= seen then seen, seenT = M.msg, S.t; local v = L.parts.voice; if v and v.note then pcall(v.note, (tostring(M.msg):gsub("^GOING AROUND", "GO AROUND"))) end end; P.new = S.t - (seenT or S.t) < 6
end
-- ---------------------------------------------------------------- logbook ---
-- the last 30 flights: where from, where to, how far, how long, how softly (/hover_logbook.txt)
local trip
local function place() local n, d = H.nearest(); return n and d < 40 and n or string.format("%d %d", floor(S.x + 0.5), floor(S.z + 0.5)) end
function L.book()
  local ph = M.phase
  if ph == "TAXI" then return end; if ph ~= "PARKED" and ph ~= "SETTLE" then
    if not trip then trip = { from = place(), t = S.t, r = os.epoch("utc") / 1000, d = 0, x = S.x, z = S.z, top = 0, day = os.day and os.day() } end
    local dx, dz = S.x - trip.x, S.z - trip.z; local d = dx * dx + dz * dz; if d > 25 then trip.d = trip.d + math.sqrt(d); trip.x, trip.z = S.x, S.z end; trip.top = max(trip.top, S.gs); if not X.ground then trip.up = true; if S.vy < -0.05 then trip.v = (trip.v or S.vy) * 0.6 + S.vy * 0.4 end end
  elseif ph == "PARKED" and trip then local q = trip; trip = nil; if not q.up then return end
    local e = { from = q.from, to = place(), d = floor(q.d + 0.5), t = floor(S.t - q.t + 0.5), r = floor(os.epoch("utc") / 1000 - q.r + 0.5), top = floor(q.top + 0.5), v = q.v and floor(-q.v * 10 + 0.5) / 10, day = q.day }; if M.refused then e.bad = tostring(M.refused):sub(1, 30) end
    local B = L.log(); B[#B + 1] = e; while #B > 30 do table.remove(B, 1) end; H.save("/hover_logbook.txt", B); L.B = B end
end
function L.log() if L.B then return L.B end; local ok, t = pcall(function() local f = fs.open("/hover_logbook.txt", "r"); local q = textutils.unserialize(f.readAll()); f.close(); return q end); L.B = ok and type(t) == "table" and t or {}; return L.B end
function L.tick() L.look(); L.book() end
function L.init(core, files)      -- files: { voice = path, hud = path }
  H = core; S, M, X, C = H.S, H.M, H._X, H.C
  F = { S = V, M = P, NAV = NAV, CFG = { Vr = 1e9, Vmo = nil, alphaProt = 90, maxBank = 60, gearOffset = 0 }, PLAN = {}, AIRPORTS = {}, T = {}, thr = function() local a, n = 0, 0; for _, o in ipairs(H.A) do if not o.surf then a = a + abs(o.f or 0); n = n + 1 end end; return n > 0 and a / n or 0 end,
    api = { FR = FR, flap = function() return 0 end, msg = function(s) H.msg(s) end } }
  L.F = F
  for n, p in pairs(files or {}) do local ok, m = pcall(function() local q = dofile(p); L.ready = nil; return q end); if ok and type(m) == "table" then L.parts[n] = m else L.err = n .. ": " .. tostring(m) end end
  return L
end
function L.run()      -- beside the controls
  while not (M.booted and S.t and S.y) do sleep(0.5) end
  L.tick(); local J = { function() while true do local ok, e = pcall(L.tick); if not ok then L.err = tostring(e) end; sleep(M.phase == "PARKED" and 0.5 or 0.1) end end }
  for n, m in pairs(L.parts) do local ok, e = pcall(m.init, F); if not ok then L.parts[n], L.err = nil, n .. ": " .. tostring(e)
    else J[#J + 1] = function() local ok2, e2 = pcall(m.loop); if not ok2 then if tostring(e2):find("Terminated", 1, true) then error(e2, 0) end; L.parts[n] = nil; L.err = n:upper() .. " OFF: " .. tostring(e2):sub(1, 60); H.msg(L.err) end; while true do sleep(3600) end end end end
  parallel.waitForAny((table.unpack or unpack)(J))
end
return L
