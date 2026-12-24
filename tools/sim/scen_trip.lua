-- one random trip of the owner's plane: SEED -> runway direction, length, height, waypoints, cruise height, things that happen on the way
local S = { t0 = 1000, duration = 2400, events = {} }
local seed = tonumber(os.getenv("SEED") or 1); math.randomseed(seed); for _ = 1, 5 do math.random() end
local R = math.random; local function U(a, b) return a + (b - a) * R() end
local T = { c0 = R(0, 359), c1 = R(0, 359), len = math.floor(U(1000, 2600)), e1 = (R() < 0.4) and math.floor(U(63, 130)) or 63, crz = math.floor(U(100, 215)), n = R(0, 4), wps = {}, ev = ({ "none", "none", "circle", "divert", "hdg", "ga", "crz" })[R(1, 7)], evT = U(40, 160) }
local a, d = U(0, 6.283), U(9000, 26000); T.x, T.z = math.floor(d * math.cos(a)), math.floor(d * math.sin(a))
for i = 1, T.n do T.wps[i] = { math.floor(U(-14000, 14000)), math.floor(U(-14000, 14000)), (R() < 0.3) and math.floor(U(100, 200)) or nil } end
-- CURVE=file: the world has that air; cruise heights up to 600, airports up to 230
local WP, WPP
if os.getenv("CURVE") then
  local f = assert(io.open(os.getenv("CURVE"))); local js = f:read("a"); f:close(); local pts = {}
  for a, v, m in js:gmatch('"altitude"%s*:%s*([-%d.eE]+)%s*,%s*"value"%s*:%s*([-%d.eE]+)%s*,%s*"slope"%s*:%s*([-%d.eE]+)') do pts[#pts + 1] = { tonumber(a), tonumber(v), tonumber(m) } end
  assert(#pts > 3, "no curve points"); WPP = {}; for i, q in ipairs(pts) do WPP[i] = { altitude = q[1], value = q[2], slope = q[3] } end
  WP = function(y) for i = 1, #pts - 1 do local a, b = pts[i], pts[i + 1]; if y <= b[1] or i == #pts - 1 then local h = b[1] - a[1]; local t = math.max(0, math.min(1, (y - a[1]) / h))
    return math.max(0, (2 * t ^ 3 - 3 * t ^ 2 + 1) * a[2] + (t ^ 3 - 2 * t ^ 2 + t) * h * a[3] + (-2 * t ^ 3 + 3 * t ^ 2) * b[2] + (t ^ 3 - t ^ 2) * h * b[3]) end end end
  T.crz = math.floor(U(120, 600)); if T.e1 > 63 then T.e1 = math.floor(U(63, 230)) end; T.crz = math.max(T.crz, T.e1 + 60)
end
local r1 = math.rad(T.c1); local dx, dz = math.sin(r1), -math.cos(r1)
-- HILLS=1: a hill before the runway, told to the plane as a runway rule
local HL = os.getenv("HILLS") and { d = math.floor(U(700, 4000)), h = math.floor(U(20, 85)), r = U(150, 350) } or nil
if HL then HL.h = math.min(HL.h, math.floor(HL.d * 0.075)); HL.x, HL.z = T.x - dx * HL.d, T.z - dz * HL.d; HL.clr = 1e9 end
local function gh0(x, z) local q = math.sqrt((x - T.x) ^ 2 + (z - T.z) ^ 2); if q < 4500 then return T.e1 - 63 elseif q < 8000 then return (T.e1 - 63) * (8000 - q) / 3500 end return 0 end
local function gh(x, z)
  local g = gh0(x, z)
  if HL then local q = math.sqrt((x - HL.x) ^ 2 + (z - HL.z) ^ 2); if q < HL.r then g = math.max(g, T.e1 - 63 + HL.h * math.min(1, 2 * (1 - q / HL.r))) end end
  return g
end
function S.init(SIM) SIM.worldP = WP; SIM.srvPts = WPP; SIM.groundH = gh; SIM.y = 68.86; SIM.psi = T.c0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.1, fn = function(F)
  F.FUEL.hydOk = true; local q = math.rad(T.c0)
  if WP then F.cmd("air use SERVER") end
  F.cmd(("rwy ends A 0 0 %d %d 63"):format(math.floor(3000 * math.sin(q)), math.floor(-3000 * math.cos(q))))
  F.cmd(("rwy ends B %d %d %d %d %d"):format(T.x, T.z, math.floor(T.x + dx * T.len), math.floor(T.z + dz * T.len), T.e1)); F.cmd("wp clr")
  for i, w in ipairs(T.wps) do F.cmd(("wp add W%d %d %d%s"):format(i, w[1], w[2], w[3] and (" " .. w[3] .. " @") or "")) end
  for k, rw in pairs(F.AIRPORTS) do if k:match("^B/") and math.abs((rw.crs - T.c1 + 540) % 360 - 180) < 2 then T.id = k end end
  if HL then F.AIRPORTS[T.id].app = { obsD = math.floor(HL.d - HL.r * 0.5), obsH = HL.h } end
  F.cmd("crz " .. T.crz); F.cmd("dest " .. tostring(T.id)); S.dmsg = tostring(F.M.msg) end }
S.events[2] = { t = 1, fn = function(F) F.cmd("auto"); S.first = tostring(F.M.msg) end }
local log, last, m = {}, nil, { lo = 1e9, roll = 0 }
function S.every(F, SIM, P, el)
  local s = tostring(F.M.msg); if s ~= last then last = s; if not s:find("^SEQ") then log[#log + 1] = math.floor(el) .. ":" .. s end; if s:find("^PULL UP") then m.pu = true end end
  if F.M.phase == "AIR" and el > T.evT and not T.did and T.lo then T.did = el
    if T.ev == "circle" then F.cmd("hold here"); T.ex = el + 150 elseif T.ev == "hdg" then F.cmd("ap hdg " .. R(0, 359)); T.ex = el + 60 elseif T.ev == "crz" then F.cmd("crz " .. R(100, 215)) elseif T.ev == "divert" then F.cmd("divert") end end
  if T.ex and el > T.ex then T.ex = nil; F.cmd(T.ev == "circle" and "hold exit" or "vnav") end
  if T.ev == "ga" and F.M.phase == "APPROACH" and F.S.ra < 50 and not T.gone then T.gone = true; F.cmd("ga") end
  if SIM.onGround and F.M.phase == "ROLLOUT" and not m.td then local rw = F.AIRPORTS[F.PLAN.dest]; if rw then local q = math.rad(rw.crs); m.td = (SIM.x - rw.x) * math.cos(q) + (SIM.z - rw.z) * math.sin(q); m.al = (SIM.x - rw.x) * math.sin(q) - (SIM.z - rw.z) * math.cos(q); m.len = rw.len end end
  if HL and not SIM.onGround and math.sqrt((SIM.x - HL.x) ^ 2 + (SIM.z - HL.z) ^ 2) < HL.r then HL.clr = math.min(HL.clr, SIM.y - 68.86 - gh(SIM.x, SIM.z)) end
  -- once 60 m below the highest point and going down on the arrival, climbing again by more than 25 m is a wasted dip (reclimb)
  if not SIM.onGround and F.M.phase == "AIR" and T.ev == "none" and not F.M.gaT and not tostring(F.M.msg):find("^GO") then local W = F.NAV.wpName
    if W == "BASE" or W == "IF" or W == "FAF" then if SIM.y >= (m.hi or 0) then m.dmin = SIM.y end; m.dmin = math.min(m.dmin or 1e9, SIM.y); if m.hi and m.hi - m.dmin > 60 then m.re = math.max(m.re or 0, SIM.y - m.dmin) end end; m.hi = math.max(m.hi or 0, SIM.y) end
  if not SIM.onGround then m.roll = math.max(m.roll, math.abs(SIM.ph)); if el > 60 then T.lo = true end end
  if F.M.phase == "PARKED" and el > 60 then S.duration = math.min(S.duration, el + 0.5); m.stop = m.stop or (function() local rw = F.AIRPORTS[F.PLAN.dest]; local q = math.rad(rw.crs); return (SIM.x - rw.x) * math.sin(q) - (SIM.z - rw.z) * math.cos(q) end)() end
end
function S.report(F, SIM)
  local refused = F.M.phase == "PARKED" and not T.lo
  local ok = not SIM.crashed and F.M.phase == "PARKED" and m.td and math.abs(m.td) < 8 and m.stop and m.stop < (m.len or 1e9) + 5
  if HL then ok = ok and (HL.clr > 5 or tostring(S.dmsg):find("NOT CLEARED") ~= nil); T.ev = T.ev .. (" hill %dm@%dm clear=%.0f"):format(HL.h, HL.d, HL.clr) end
  return ("%s TRIP %d %s c1=%d len=%d elev=%d crz=%d wps=%d dist=%.0f | off=%s td=%s stop=%s roll=%.0f sink=%.1f%s | %s"):format(refused and "REFUSED" or (ok and "PASS" or "FAIL"), seed, T.ev, T.c1, T.len, T.e1, T.crz, T.n, d,
    m.td and ("%.1f"):format(m.td) or "-", m.al and ("%.0f"):format(m.al) or "-", m.stop and ("%.0f"):format(m.stop) or "-", m.roll, SIM.maxVsTd or 0, (m.pu and " PULLUP" or "") .. ((m.re or 0) > 25 and (" RECLIMB%.0f"):format(m.re) or ""), table.concat(log, " > "):sub(1, 700))
end
return S
