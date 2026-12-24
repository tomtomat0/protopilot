-- scen_fuzz.lua with a player who takes off again after an aborted takeoff, up to three times, from the same place (an abort alone is no failure)
-- One hard random trip, all of it from SEED: runways (length, slope, height up to Y 250, as near as 2 km), land between them, hills, air, cruise
-- height, one to three landings, and up to three things that happen on the way. PLANE= another aircraft (it takes off from a long runway first).
-- ONLY=kind[,kind]: only these things happen; NOEV=1: nothing happens; OFFV=no reboots etc. (OFF=reboot,pause leaves kinds out)
-- Prints one line: SEED, verdict, what was wrong, the world, what happened, what the computer said.
local E = os.getenv
local seed = tonumber(E("SEED") or 1); math.randomseed(seed); for _ = 1, 5 do math.random() end
local R = math.random; local function U(a, b) return a + (b - a) * R() end
local function LU(a, b) return math.exp(U(math.log(a), math.log(b))) end
local own = not SPEC
local fl, rad, sin, cos, sqrt, abs, max, min = math.floor, math.rad, math.sin, math.cos, math.sqrt, math.abs, math.max, math.min
local S = { t0 = 1000, duration = tonumber(E("DUR") or 3600), events = {} }
local T = { ev = {}, bad = {}, log = {}, note = {}, land = {}, hard = 0 }
local function wrap(a) return (a + 180) % 360 - 180 end
-- ---------------------------------------------------------------- the world
local base = 63
T.near = R() < 0.3
T.hi = R(); T.hi = T.hi < 0.4 and 0 or T.hi < 0.75 and 87 or 187      -- how high its airports may lie above 63
if not own and T.hi > 87 then T.hi = 87 end
do local q = R(); T.thinK = q < 0.2 and U(1.15, 1.9) or q < 0.32 and U(0.5, 0.8) or 1 end      -- > 1: the air ends lower, < 1: higher
if R() < 0.88 then T.hi = min(T.hi, max(168 / T.thinK - 80, 0)) end      -- (seldom a runway the air is too thin for: that is refused in words)
T.insist = own and R() < 0.08      -- the player insists on a runway that is too short
local AP = {}
local function seg(a, px, pz)      -- distance to the runway, and how far along it (0..1)
  local dx, dz = a.x2 - a.x1, a.z2 - a.z1; local f = max(0, min(1, ((px - a.x1) * dx + (pz - a.z1) * dz) / (dx * dx + dz * dz)))
  return sqrt((a.x1 + f * dx - px) ^ 2 + (a.z1 + f * dz - pz) ^ 2), f
end
local function mk(n, x, z, crs, len, e1, e2) local c = rad(crs); return { n = n, x1 = fl(x), z1 = fl(z), x2 = fl(x + sin(c) * len), z2 = fl(z - cos(c) * len), e1 = e1, e2 = e2, crs = crs, len = len } end
local function apart(a, b) local m = 1e9; for i = 0, 10 do m = min(m, (seg(a, b.x1 + (b.x2 - b.x1) * i / 10, b.z1 + (b.z2 - b.z1) * i / 10))) end return m end
local function elev() return (T.hi == 0) and 63 or fl(63 + U(0, T.hi)) end
local LEN = {}      -- filled in event 1, when the program can say how much runway it needs; the places are chosen with 1500 m
local crsA = R(0, 359)
AP[1] = mk("A", 0, 0, crsA, own and fl(U(1450, 2800)) or fl(U(3500, 5000)), elev()); AP[1].e2 = AP[1].e1
for i, n in ipairs({ "B", "C" }) do
  for try = 1, 60 do
    local d, q = (T.near and i == 1) and LU(2000, 6500) or LU(5000, 26000), U(0, 6.2832)
    local ax, az = (AP[1].x1 + AP[1].x2) / 2, (AP[1].z1 + AP[1].z2) / 2
    local a = mk(n, ax + d * cos(q), az + d * sin(q), R(0, 359), 2600, elev()); a.d = d
    local ok = true
    for _, b in ipairs(AP) do local m = apart(a, b); if m < 700 then ok = false end; if abs(a.e1 - b.e1) > 0.02 * max(m - 600, 0) then a.e1 = fl(b.e1 + (a.e1 > b.e1 and 1 or -1) * 0.02 * max(m - 600, 0)) end end      -- (land between two near airports no steeper than about 2 in 100)
    for _, b in ipairs(AP) do if abs(a.e1 - b.e1) > 0.03 * max(apart(a, b) - 600, 0) then ok = false end end
    if ok then a.e2 = a.e1; a.wish = R() < 0.35 and U(1, 1.15) or U(1.05, 2.4); a.slope = (T.hi > 0 and R() < 0.3) and U(-0.012, 0.012) or 0; AP[#AP + 1] = a; break end
  end
end
-- hills: "rule" = entered at the runway, "terrain" = the highest ground entered, "hills" = only the word "hills" chosen, "small" = nobody
-- told, but lower than the cruise, "big" = nobody told and higher than the plane flies
local HL = {}
do local q = R(); T.hill = q < 0.55 and "none" or q < 0.65 and "rule" or q < 0.78 and "terrain" or q < 0.88 and "hills" or q < 0.97 and "small" or "big" end
local function gh0(x, z)
  local s, w = (base) / 5 ^ 3, 1 / 5 ^ 3
  for _, a in ipairs(AP) do local d, f = seg(a, x, z); local e = a.e1 + (a.e2 - a.e1) * f; local v = 1 / max((d - 300) / 1000, 0.02) ^ 3; s = s + v * e; w = w + v end
  return s / w - 63
end
local function gh(x, z)
  local g = gh0(x, z)
  for _, h in ipairs(HL) do local q = sqrt((x - h.x) ^ 2 + (z - h.z) ^ 2); if q < h.r then g = max(g, h.y - 63 - max(0, 2 * q / h.r - 1) * h.h) end end
  return g
end
-- the air: the standard curve, or one that ends lower
local WP, WPP
if T.thinK ~= 1 then
  local D = { { -38.37, 1.5, -0.006 }, { 63, 1, -0.004 }, { 263, 0.449, -0.0018 }, { 280, 0.42, -0.00168 }, { 320, 0, -0.021 } }
  WPP = {}; for i, q in ipairs(D) do WPP[i] = { altitude = q[1] > 63 and 63 + (q[1] - 63) / T.thinK or q[1], value = q[2], slope = q[3] * (q[1] >= 63 and T.thinK or 1) } end
  WP = function(y) if y <= WPP[1].altitude then return WPP[1].value end
    for i = 2, #WPP do local A, B = WPP[i - 1], WPP[i]; if y <= B.altitude then local h = B.altitude - A.altitude; local t = (y - A.altitude) / h
      return max(0, (2*t^3-3*t^2+1)*A.value + (t^3-2*t^2+t)*h*A.slope + (-2*t^3+3*t^2)*B.value + (t^3-t^2)*h*B.slope) end end return 0 end
end
-- ---------------------------------------------------------------- what happens on the way
local K = { "circle", "dest", "opp", "divert", "crz", "hdg", "ga", "keys", "lever", "spd", "pause", "reboot", "engine", "fuel", "dir" }
local W = { circle = 2, dest = 2, opp = 1.5, divert = 1, crz = 1.5, hdg = 1, ga = 1.5, keys = own and 1.5 or 0, lever = own and 1 or 0, spd = 0.7, pause = 2.5, reboot = 2.5, engine = 1, fuel = 0.8, dir = 0.5 }
if E("ONLY") then for k in pairs(W) do if not ("," .. E("ONLY") .. ","):find("," .. k .. ",", 1, true) then W[k] = 0 end end end
for k in (E("OFF") or ""):gmatch("%a+") do W[k] = 0 end
local nEv = E("NOEV") and 0 or ({ 0, 1, 1, 1, 2, 2, 3 })[R(1, 7)]
T.legs = ({ 1, 1, 2, 2, 3 })[R(1, 5)]
local PHC = {      -- moments, as a condition over F, SIM, seconds since the lift-off
  roll = function(F, a) return F.M.phase == "TAKEOFF" and F.S.V > a * 75 * F.api.FR.sv end, rot = function(F) return F.M.phase == "TAKEOFF" and F.M.rotate and F.S.pitch > 1.5 end,
  lift = function(F, a) return F.M.phase == "AIR" and T.up and F.S.ra > 2 + a * 45 end, air = function(F, a, el) return F.M.phase == "AIR" and T.up and el > T.up + 5 + a * 260 end,
  pat = function(F) local n = F.NAV.wpName; return F.M.phase == "AIR" and (n == "BASE" or n == "IF" or n == "FAF") end,
  app = function(F, a) return F.M.phase == "APPROACH" and F.S.ra < 8 + a * 75 end, flare = function(F, a) return F.M.phase == "FLARE" and F.S.ra < 1 + a * 19 end,
  td = function(F) return F.M.phase == "ROLLOUT" and F.M.td end, ro = function(F, a) return F.M.phase == "ROLLOUT" and F.S.V < 10 + a * 65 end }
local WHEN = { pause = { "roll", "rot", "lift", "air", "pat", "app", "app", "flare", "td", "ro" }, reboot = { "roll", "rot", "lift", "air", "pat", "app", "app", "flare", "td", "ro" }, engine = { "roll", "rot", "lift", "air", "air", "pat", "app" },
  ga = { "app", "app", "flare" }, opp = { "air", "pat", "app" }, dest = { "air", "air", "pat", "app" }, keys = { "lift", "air", "pat", "app", "flare" }, lever = { "roll", "air", "pat", "app", "flare" }, dir = { "air", "pat" } }
do local sum = 0; for _, k in ipairs(K) do sum = sum + W[k] end
  for i = 1, sum > 0 and nEv or 0 do local q = U(0, sum); for _, k in ipairs(K) do q = q - W[k]; if q <= 0 and W[k] > 0 then local w = WHEN[k] or { "air", "air", "pat" }
    T.ev[#T.ev + 1] = { k = k, w = w[R(1, #w)], a = R(), leg = R(1, T.legs), u = R(), v = R(), n = R() }; break end end end end
for _, e in ipairs(T.ev) do if e.k == "fuel" then T.fuel = e end end
T.crz = R() < 0.45 and "auto" or U(0, 1)      -- cruise height as the screen proposes it, or somewhere between 45 m over the highest airport and the top
-- ---------------------------------------------------------------- run
function S.init(SIM)
  SIM.worldP, SIM.srvPts, SIM.groundH = WP, WPP, gh
  if own then SIM.y = 68.86 + gh(0, 0); SIM.th = 0.5 end
  SIM.x, SIM.z, SIM.psi, SIM.onGround = 0, 0, crsA, true
end
local st = { s = "go", t = 2, tries = 0, leg = 1 }
local function bad(s) if not T.bad[s] then T.bad[s] = true; T.bad[#T.bad + 1] = s end end
local function say(el, s) T.log[#T.log + 1] = fl(el) .. ":" .. s end
local function apOf(id) for _, a in ipairs(AP) do if tostring(id):match("^[^/]+") == a.n then return a end end end
local function known(F) return F.PLAN.dest and F.AIRPORTS[F.PLAN.dest] end
local function pick(F, not1)      -- a random other airport, and one of its two directions
  local l = {}; for _, a in ipairs(AP) do if a.n ~= not1 then for _, id in ipairs(a.ids) do l[#l + 1] = id end end end; return l[R(1, #l)]
end
local function cruise(F, id)
  local r = F.AIRPORTS[id]; local d = sqrt((r.x - F.S.x) ^ 2 + (r.z - F.S.z) ^ 2); local auto = F.api.FR.autoCrz(d, r)
  if T.crz == "auto" then return auto end
  local lo, hi = 63, F.CFG.ceiling - 10; for _, a in ipairs(AP) do lo = max(lo, a.e1, a.e2) end; lo = lo + 45; return fl(lo + T.crz * max(hi - lo, 0))
end
S.events[1] = { t = 0.2, fn = function(F)
  F.FUEL.hydOk = true; if WP then F.cmd("air use SERVER") end
  local FR = F.api.FR
  local function need(a)      -- metres this plane asks for there: landing, and the takeoff for the next trip
    F.AIRPORTS["X/36"] = { x = 0, z = 0, crs = 0, elev = max(a.e1, a.e2), len = 9000, apt = "X" }; local n = F.api.APP(F.AIRPORTS["X/36"]); F.AIRPORTS["X/36"] = nil
    return max(n.needS, F.api.toNeedMin()) + 5
  end
  if T.hill ~= "terrain" and T.hill ~= "hills" then F.cmd("land flat") end
  for i, a in ipairs(AP) do
    if i > 1 then
      a.need = need(a); a.len = fl(a.need * a.wish); if own and a.wish > 1.15 then a.len = fl(max(a.need, 790) * a.wish) end; if T.insist and i == 2 then a.len = fl(U(900, 1100)) end
      local c = rad(a.crs); a.x2, a.z2 = fl(a.x1 + sin(c) * a.len), fl(a.z1 - cos(c) * a.len); a.e2 = fl(a.e1 + a.slope * a.len)
    end
    F.cmd(("rwy ends %s %d %d %d %d %d"):format(a.n, a.x1, a.z1, a.x2, a.z2, a.e1)); a.ids = {}
    for id, r in pairs(F.AIRPORTS) do if r.apt == a.n then a.ids[#a.ids + 1] = id; local fwd = abs(wrap(r.crs - a.crs)) < 90
      r.elev, r.elev2 = fwd and a.e1 or a.e2, nil; if a.e1 ~= a.e2 then r.elev2 = fwd and a.e2 or a.e1 end end end
    table.sort(a.ids)
  end
  F.api.saveApts()
  T.first = AP[2].ids[R(1, 2)]
  -- hills, now that the runways are where they are
  local top = 63; for _, a in ipairs(AP) do top = max(top, a.e1, a.e2) end
  if T.hill == "rule" then
    local id = T.first; local r = F.AIRPORTS[id]; local c = rad(r.crs); local d = U(900, 4000); local h = min(U(20, 85), d * 0.075); local rr = U(150, 350)
    local x, z = r.x - sin(c) * d, r.z + cos(c) * d; HL[1] = { x = x, z = z, r = rr, h = h, y = r.elev + h }
    for _, b in ipairs(AP) do if (seg(b, x, z)) < rr + 150 then HL[1] = nil end end
    r.app = { obsD = fl(d - rr * 0.6), obsH = math.ceil(h) }; T.rule = id; F.api.saveApts()
  elseif T.hill ~= "none" then
    local a = AP[2]; for i = 1, R(1, 3) do
      local f = U(0.25, 0.75); local x, z = AP[1].x2 + (a.x1 - AP[1].x2) * f + U(-1500, 1500), AP[1].z2 + (a.z1 - AP[1].z2) * f + U(-1500, 1500)
      local h = (T.hill == "small") and U(10, 30) or (T.hill == "big") and U(80, 160) or U(30, 110); if T.hill == "hills" then h = min(h, 160 - top) end
      local m = 1e9; for _, b in ipairs(AP) do m = min(m, (seg(b, x, z))) end
      local rr = min(U(500, 2500), m - 2500); if rr > 300 and h > 5 then HL[#HL + 1] = { x = x, z = z, r = rr, h = h, y = top + h } end
    end
    if #HL == 0 then T.hill = "none"; F.cmd("land flat") end
    local t2 = 0; for _, h in ipairs(HL) do t2 = max(t2, h.y) end
    if T.hill == "terrain" then F.cmd("terrain " .. math.ceil(t2)) elseif T.hill == "hills" then F.cmd("land hills") end
  end
  if T.fuel then SIM.burn = 40 / #(SPEC and SPEC.engines or { 1, 1 }) end
  F.cmd("wp clr"); F.cmd("dest " .. T.first)
  if R() < 0.35 then local r, h = known(F), nil; for i = 1, R(1, 2) do F.cmd(("wp add W%d %.0f %.0f"):format(i, r.x * U(0.2, 0.8) + U(-4000, 4000), r.z * U(0.2, 0.8) + U(-4000, 4000))) end
    if R() < 0.4 then h = F.PLAN.wps[#F.PLAN.wps]; h.hold = { crs = R(0, 359), turn = R() < 0.5 and "L" or "R", legT = 60, laps = 1 }; F.api.savePlan() end end
  F.cmd("crz " .. cruise(F, T.first))
  -- the screen lets nobody pick a runway the plane cannot use: then the other direction, or no trip
  if FR.noUse(T.first) and not T.insist then local o = FR.oppRwy(T.first); if o and not FR.noUse(o) then F.cmd("dest " .. o) else T.noUse = FR.noUse(T.first) end end
end }

local function fin(v, el) if not T.verdict then T.verdict = v; S.duration = min(S.duration, el + 0.2) end end
local function where(SIM, a) local c = rad(a.crs); local dx, dz = SIM.x - a.x1, SIM.z - a.z1; return dx * sin(c) - dz * cos(c), dx * cos(c) + dz * sin(c) end      -- along, beside
local function onRwy(SIM) for _, a in ipairs(AP) do local al, la = where(SIM, a); if al > -15 and al < a.len + 15 and abs(la) < 25 then return a, al, la end end end
local kw = own and 1 or 2      -- (other aircraft: twice the room)
local function fire(F, SIM, el, e)
  local M, k = F.M, e.k; e.at = el; T.last = k; T.lastT = el; T.note[#T.note + 1] = ("%s@%.0f/%s%s"):format(k, el, M.phase, M.phase == "TAKEOFF" and (" V%.0f"):format(F.S.V) or (" ra%.0f"):format(F.S.ra))
  if k == "circle" then F.cmd("hold here " .. (e.u < 0.5 and "L" or "R")); if e.n < 0.4 then F.cmd("hold alt " .. fl(SIM.y + U(-20, 60))) end; e.off = el + 30 + e.v * 300; e.fn = function(F) F.cmd("hold exit") end
  elseif k == "dest" then local id = pick(F, tostring(F.PLAN.dest):match("^[^/]+")); if F.api.FR.noUse(id) then id = F.PLAN.dest end; F.cmd("dest " .. id); T.note[#T.note] = T.note[#T.note] .. ">" .. id
  elseif k == "opp" then local id = F.api.FR.oppRwy(F.PLAN.dest); if id and not F.api.FR.noUse(id) then F.cmd("dest " .. id) end
  elseif k == "divert" then F.cmd("divert") elseif k == "ga" then F.cmd("ga"); T.gaCmd = true
  elseif k == "crz" then local lo = 63; for _, a in ipairs(AP) do lo = max(lo, a.e1, a.e2) end; F.cmd("crz " .. fl(U(lo + 45, max(F.CFG.ceiling - 10, lo + 46))))
  elseif k == "hdg" then F.cmd("ap hdg " .. R(0, 359)); if e.n < 0.5 then F.cmd("ap alt " .. fl(max(SIM.y + U(-30, 60), gh(SIM.x, SIM.z) + 63 + 60))) end; e.off = el + 20 + e.v * 80; e.fn = function(F) F.cmd("vnav") end
  elseif k == "keys" then e.key = ({ 65, 68, 87, 83 })[R(1, 4)]; SIM.keys[e.key] = true; e.off = el + 0.4 + e.u * 3; e.fn = function(F, SIM, el) SIM.keys[e.key] = nil; e.off = el + 2 + e.v * 12; e.fn = function(F) if not SIM.onGround then F.cmd("vnav") end end end
  elseif k == "lever" then if SIM.lever then SIM.lever.state = fl(e.u * 15.99) end; e.off = el + 4 + e.v * 40; e.fn = function(F, SIM) if not SIM.onGround then F.cmd("spd managed") end end
  elseif k == "spd" then F.cmd("spd " .. fl(F.CFG.Vcrz * U(0.8, 1.5))); e.off = el + 20 + e.v * 100; e.fn = function(F) F.cmd("spd man") end
  elseif k == "pause" then e.c = e.c or 1 + fl(e.n * 4); SIM.lagS = 0.2 + e.u ^ 1.5 * 2.8; e.c = e.c - 1; if e.c > 0 then e.off = el + SIM.lagS + 0.5 + e.v * 25; e.fn = function(F, SIM, el) fire2(F, SIM, el, e) end end
  elseif k == "reboot" then SIM.offS = 1.6
  elseif k == "engine" then local n = SPEC and #SPEC.engines or 2; local i = R(1, n); SIM.engDead[i] = true; T.dead = true; if e.u < 0.4 then e.off = el + 3 + e.v * 40; e.fn = function(F, SIM) SIM.engDead[i] = nil; T.note[#T.note + 1] = "back" end
    elseif e.u < 0.8 then e.off = el + 5 + e.v * 20; e.fn = function(F) if not SIM.onGround then F.cmd("divert") end end end
  elseif k == "dir" then F.cmd("dir FAF")
  elseif k == "fuel" then local d = max(F.NAV.dtg or 0, 5000); local s = d / 85 * (0.35 + e.u * 1.3); T.fuelS = s; T.fuelSet = true end
end
fire2 = function(F, SIM, el, e) e.off = nil; fire(F, SIM, el, e) end
function S.every(F, SIM, P, el)
  local M, FR = F.M, F.api.FR; F.FUEL.hydOk = true
  if SIM.boots ~= T.boots then T.boots = SIM.boots; T.lastMsg = nil; say(el, "#ON") end
  -- fuel: the burn of the last seconds tells how much to leave for the wanted time
  if T.fuel then
    local n = SPEC and #SPEC.engines or 2; local lv = 0; for i = 1, n do lv = lv + SIM.engLv(i) / 15 / n end
    if M.phase == "AIR" and T.up and el > T.up + 20 then T.lvM = (T.lvM or lv) + (lv - (T.lvM or lv)) * 0.002 end
    if T.fuelSet and T.lvM then T.fuelSet = nil; SIM.fuel, SIM.fuel0 = {}, T.lvM * SIM.burn * T.fuelS; T.fuelB = SIM.fuel0; for i = 1, n do SIM.fuel[i] = SIM.fuel0 end; if F.api.LEARN.burn == nil then F.api.LEARN.burn = T.lvM * SIM.burn * n end end
    if SIM.fuel and el - (T.fT or -9) >= 2 then T.fT = el; F.FUEL.fuelN = (F.FUEL.fuelN or 0) + 1; F.FUEL.tanks = {}; for i = 1, n do F.FUEL.e[i] = SIM.fuelOf(i) end end
  end
  if M.msg ~= T.lastMsg then T.lastMsg = M.msg; local s = tostring(M.msg); if not s:find("^SEQ") and not s:find("ready$") then say(el, s) end
    if s:find("^GO AROUND") and not T.gaCmd and not s:find("LEVER") then T.ga = (T.ga or 0) + 1 end; T.gaCmd = nil
    if s:find("^NO ROOM") then T.round = (T.round or 0) + 1 end
    if s:find("SIGN FLIPPED") then bad("FLIPPED") end; if s:find("ERR ") or s:find("^%u+ RESTART: [^HN]") or s:find("loop restarted") then bad("PROGRAM ERROR") end
    if (s:find("^ENGINE %d OUT") or s:find("^ENGINES OUT") or s:find("GIVES NO THRUST")) and not T.dead and not T.fuel then bad("FALSE ENGINE ALARM") end
    if s:find("^PULL UP") then T.pull = true end; if s:find("LANDING AHEAD") then T.em = true elseif s:find("FLYING ON") or s:find("^TAKEOFF") then T.em = nil end; if s:find("^LANDED: ENGINE") or s:find("^LANDED IN THE F") then st.field = true end
    if s:find("^RTO") then st.rto = true end
    if s:find("^ALPHA PROT") then T.aprot = true end
    if s:find("^RTO") and #T.ev == 0 then T.rtoN = (T.rtoN or 0) + 1 end
    if s:find("^ARRIVED") then local a = onRwy(SIM); if not a or a.n ~= s:match("ARRIVED ([^/]+)") then bad("SAYS ARRIVED") end end
  end
  -- what happens
  for _, e in ipairs(T.ev) do
    if not e.at and e.leg == st.leg and st.s == "fly" and PHC[e.w](F, e.a, el) and not (e.k ~= "pause" and e.k ~= "reboot" and SIM.offS) then fire(F, SIM, el, e) end
    if e.off and el > e.off then local f = e.fn; e.off, e.fn = nil, nil; f(F, SIM, el) end
  end
  -- the way of the plane
  if M.phase == "AIR" and not T.up and not SIM.onGround then T.up = el; T.upN = #T.note end
  if not SIM.onGround and el > (T.up or 1e9) + 3 then
    T.roll = max(T.roll or 0, abs(SIM.ph)); if abs(SIM.ph) > 48 or SIM.th < -20 or SIM.th > 32 then if not T.wild then T.wild = el; say(el, ("#WILD bank %.0f nose %.0f"):format(SIM.ph, SIM.th)) end end
    if M.phase == "AIR" and el > T.up + 30 then local m = 1e9; for _, a in ipairs(AP) do m = min(m, (seg(a, SIM.x, SIM.z))) end
      if m > 1500 then local c = SIM.y - P.gearY - gh(SIM.x, SIM.z); if c < (T.clr or 1e9) then T.clr = c; T.clrT = el end end; if m > 60000 then fin("AWAY", el) end end
    -- arrival time shown, one minute after the lift-off
    if el > T.up + 60 and not T.eta and M.phase == "AIR" and M.lat == "LNAV" and #T.note == T.upN and (F.NAV.dtg or 0) > 0 then T.eta = { el, FR.timeTo(F.NAV.dtg) + (FR.circT and FR.circT(F.ROUTE()) or 0), F.PLAN.dest } end
  end
  if SIM.onGround and M.phase == "ROLLOUT" and T.up and not st.td then
    local rw = known(F); st.td = el; st.dest = F.PLAN.dest; st.field = F.PLAN.dest == "FIELD" or FR.em ~= nil or T.em
    local a, al, la = onRwy(SIM); st.a = a
    if a then local rev = false; if rw then rev = abs(wrap(rw.crs - a.crs)) > 90 end; T.land[#T.land + 1] = ("%s td%.0f of %d off%.1f sink%.1f"):format(a.n, rev and a.len - al or al, a.len, la, SIM.maxVsTd) else T.land[#T.land + 1] = ("- sink%.1f"):format(SIM.maxVsTd) end
    if T.eta then local real = el - T.eta[1]; local e = T.eta[2] / real - 1; if #T.note == T.upN and F.PLAN.dest == T.eta[3] and not T.ga and not T.round and (abs(e) > 0.35 and abs(T.eta[2] - real) > 60) then bad(("ETA %.0f REAL %.0f"):format(T.eta[2], real)) end; T.eta = nil end
  end
  if st.td and M.phase == "ROLLOUT" and SIM.V > 5 and not st.field and not T.em then local a, _, la = onRwy(SIM); if st.a and not a and not st.left then st.left = true; if T.forced then T.over = SIM.V else bad(("LEFT RUNWAY AT %.0f M/S"):format(SIM.V)) end end end
  if SIM.onGround and M.phase == "TAKEOFF" and SIM.V > 15 then local a, _, la = onRwy(SIM); if not a and not st.leftTo and not T.insist then st.leftTo = true; bad("ROLLED OFF THE END TAKING OFF") end end
  if SIM.onGround and M.phase == "ROLLOUT" and not T.up and SIM.V > 3 and not onRwy(SIM) and not st.left then st.left = true; bad(("RTO LEFT RUNWAY AT %.0f M/S"):format(SIM.V)) end
  -- the player on the ground
  if T.noUse then T.ref = T.noUse; say(el, T.noUse); T.noUse = nil; fin("REFUSED", el); return end
  if st.s == "go" and el > st.t and not T.verdict then
    if M.phase == "TAKEOFF" or M.phase == "AIR" and st.tries > 0 then st.s = "fly"; T.up = nil; st.td, st.left, st.field = nil, nil, nil
    elseif M.phase == "PARKED" then
      st.tries = st.tries + 1; st.t = el + 2; F.cmd("auto")
      if M.phase ~= "TAKEOFF" then local s = tostring(M.msg)
        if s:find("RWY SHORT") or s:find("TOO SHORT") then T.forced = true end      -- (told so, and he goes on)
        if st.tries > 12 or not (s:find("^STILL") or T.insist and st.tries < 3 and not (s:find("RWY SHORT") and st.leg > 1 and not st.turned)) then
          if s:find("RWY SHORT") and st.leg > 1 and not st.turned then st.turned = true; st.s = "turn"; F.cmd("drive go"); F.cmd("drive turn"); st.t = el + 3
          else T.ref = s; fin("REFUSED", el) end end end
    end
  elseif st.s == "turn" and el > st.t then if M.phase == "PARKED" and SIM.V < 0.3 then if not onRwy(SIM) then bad("TURNED OFF THE RUNWAY") end; st.s = "go"; st.tries = 0; st.t = el + 1 end
  elseif st.s == "fly" and M.phase == "PARKED" and SIM.V < 0.3 and el > (T.up or 0) then
    if not T.up then st.again = (st.again or 0) + 1; if st.again > 3 or T.dead then st.stopped = true; fin("STOPPED", el); return end; st.s = "go"; st.tries = 0; st.t = el + 3; if st.leg == 1 then SIM.x, SIM.z = AP[1].x1, AP[1].z1 end; return end      -- (the player goes back to the start and tries again, as the screen says: three times)
    local a, al, la = onRwy(SIM); local rw = known(F)
    if st.field or T.em then fin("FIELD", el)
    elseif not a then bad("NOT ON A RUNWAY") elseif rw and F.PLAN.dest:match("^[^/]+") ~= a.n then bad("WRONG AIRPORT") end
    if a and (al < 0 or al > a.len) then bad("OVER THE END") end
    if a and abs(la) > 10 * kw then bad(("STOPPED %.0f M BESIDE"):format(la)) end
    if SIM.maxVsTd > 3 and not T.em then bad(("HARD %.1f"):format(SIM.maxVsTd)) end; SIM.maxVsTd = 0
    if st.leg >= T.legs or #T.bad > 0 or T.dead or SIM.fuel then fin("LANDED", el)
    else st.leg = st.leg + 1; st.turned = nil; st.s = "go"; st.tries = 0; st.t = el + 4
      F.cmd("wp clr"); F.cmd("dest " .. pick(F, a.n)); F.cmd("crz " .. cruise(F, F.PLAN.dest)); say(el, "#LEG " .. st.leg .. " " .. F.PLAN.dest); T.upN = nil end
  end
end
function S.report(F, SIM)
  local M = F.M
  local v = SIM.crashed and "CRASH" or T.verdict or "NEVER"
  local soft = {}; if T.ga then soft[#soft + 1] = "TRIES" .. T.ga end; if T.round then soft[#soft + 1] = "ROUND" .. T.round end; if T.wild then soft[#soft + 1] = "WILD" end; if T.clr and T.clr < 15 then soft[#soft + 1] = ("LOW%.0f@%.0f"):format(T.clr, T.clrT) end
  if T.over then soft[#soft + 1] = ("OVERRUN%.0f"):format(T.over) end
  if T.rtoN then soft[#soft + 1] = "RTOx" .. T.rtoN end; if T.pull then soft[#soft + 1] = "PULLUP" end; if v == "STOPPED" then soft[#soft + 1] = "RTO" end
  local w = {}; for _, a in ipairs(AP) do w[#w + 1] = ("%s %d/%s@%d%s c%d"):format(a.n, a.len, a.need and fl(a.need) or "-", a.e1, a.e2 ~= a.e1 and ("-" .. a.e2) or "", a.crs) end
  local h = {}; for _, q in ipairs(HL) do h[#h + 1] = ("Y%.0f r%.0f"):format(q.y, q.r) end
  local fail = v == "CRASH" or v == "NEVER" or v == "AWAY" or #T.bad > 0
  return ("FUZZ %d %s %s | %s | %s | d=%.0f crz=%s ceil=%.0f air=%.2f hill=%s %s%s | %s | %s | %s"):format(seed, fail and "FAIL" or (#soft > 0 and "SOFT" or "OK"), v, table.concat(T.bad, ", ") .. " " .. table.concat(soft, " "),
    table.concat(T.note, " "), AP[2].d, tostring(F.PLAN.crz), F.CFG.ceiling, T.thinK, T.hill, table.concat(h, " "), T.insist and " INSIST" or "", table.concat(w, "; "), table.concat(T.land, "; "), table.concat(T.log, " > "))
end
function S.stopped(SIM, what) return ("FUZZ %d FAIL PROGRAM | %s"):format(seed, tostring(what)) end
return S
