-- flights without a destination, the cases an independent review found (24 Dec 2026). They begin in the air. RV=two|leg|clear|grow|edge|gone|laps|stop|else|beside, and the altitude changed in the middle of an area: up|upturn|down|downturn|again; low = a lower place, then one as cruise
local K = os.getenv("RV") or "two"; local V = 0; local E = {}      -- E: what went wrong
local function W(t) return '{ crz = 140, nid = 4, wps = { ' .. t .. ' } }' end
local function D(SIM, x, z) return math.sqrt((SIM.x - x) ^ 2 + (SIM.z - z) ^ 2) end
local function bad(c, t) if c and not E[t] then E[t] = true; E[#E + 1] = t end end
local PK = { { 5000, -20000, 600, 420 }, { -5000, -20000, 600, 420 }, { 0, -15000, 600, 420 }, { 0, -25000, 600, 420 } }
-- the altitude (or nothing at all) changes at the time t: every lane flown once, in order of its number, and at most lim metres beside it from edge to edge
local LN, SEEN = nil, {}
local function area(t, to, lim, dur) return { dur = dur or 1100, plan = W '{ name = "A1", x = 0, z = -9000, id = 1, hold = { crs = 0, area = { w = 6000, l = 5000, s = 1000 } } }',
  ev = { { t, function(F) if to then F.PLAN.wps[1].alt = to end; F.api.replan() end } }, want = "SEQ A1",
  each = function(F, SIM, el) F.api.FR.keepY = nil; local R, i = F.ROUTE(); local r = R[i]
    if r and r.ar and r.arE and not r.arO and math.abs(SIM.z + 9000) < 2500 then local x = math.abs(F.NAV.xtk or 0); V = math.max(V, x); bad(x > lim, ("lane %d %d m off"):format(r.ar, math.floor(x))); local k = math.floor(r.x + 0.5)
      if LN ~= k then LN = k; bad(SEEN[k], "a lane flown twice"); SEEN[k] = true; SEEN.n = (SEEN.n or 0) + 1 end elseif r and math.abs(SIM.z + 9000) > 3500 then LN = nil end end,
  fin = function() bad((SEEN.n or 0) < 2, "only " .. (SEEN.n or 0) .. " lanes") end } end
local C = ({
  up = area(340, 221, 80), upturn = area(200, 221, 80, 1300), down = area(340, 100, 80), downturn = area(450, 100, 80), again = area(350, nil, 80),
  low = { dur = 420, plan = W '{ name = "L", x = 0, z = -14000, alt = 105, altType = "@", id = 1 }, { name = "B", x = 0, z = -34000, id = 2 }', want = "SEQ L", each = function(F, SIM, el) F.api.FR.keepY = nil
    if SIM.z < -13200 and SIM.z > -13800 then bad(SIM.y > 114, "not down at the low place: " .. math.floor(SIM.y)) end; if SIM.z < -24000 then bad(SIM.y < 132, "not up again: " .. math.floor(SIM.y)); SEEN.up = true end end, fin = function() bad(not SEEN.up, "did not get there") end },
  two = { dur = 900, plan = W '{ name = "A1", x = 0, z = -9000, id = 1, hold = { crs = 0, area = { w = 1000, l = 3000, s = 1000 } } }, { name = "A2", x = 16000, z = -9000, id = 2, hold = { crs = 0, area = { w = 2000, l = 3000, s = 1000 } } }',
    want = "AREA FLOWN > SEQ A2 > HOLD A2" },
  leg = { dur = 420, plan = W '{ name = "B", x = 0, z = -40000, id = 1 }', ev = { { 30, function(F) F.cmd("zone GUN 0 -15000 2000") end } }, each = function(F, SIM) bad(D(SIM, 0, -15000) < 2000, "in the zone") end, want = "ROUTE GOES ROUND > HOLD B" },
  clear = { dur = 420, plan = W '{ name = "O1", x = 0, z = -9000, id = 1, hold = { orb = 5000, crs = 0 } }', ev = { { 160, function(F) F.cmd("zone GUN 5000 -9000 1000") end } }, each = function(F, SIM, el) bad(el > 165 and D(SIM, 5000, -9000) < 1000, "in the zone") end, want = "NO CLEAR CIRCLE" },
  grow = { dur = 500, z = -20000, peaks = { { -2700, -26200, 700, 420 } }, plan = W '{ name = "ONE", x = 0, z = -20000, id = 1, hold = { orb = 3500, crs = 0 } }', ev = { { 200, function(F) F.cmd("hold orb 9000") end } }, each = function(F, SIM, el) bad(el > 260 and D(SIM, 0, -20000) > 4000, "left the circle") end, want = "THAT CIRCLE IS BLOCKED" },
  edge = { dur = 400, z = -20000, peaks = PK, plan = W '{ name = "ONE", x = 0, z = -20000, id = 1, hold = { orb = 3500, crs = 0 } }', ev = { { 200, function(F) F.cmd("hold orb 8000") end } }, want = "NO CLEAR CIRCLE > THAT CIRCLE IS BLOCKED" },
  zone = { dur = 460, plan = W '{ name = "ONE", x = 6000, z = -30000, id = 1, hold = { orb = 13500, crs = 0 } }', zones = '{ { n = "BIG", x = 6000, z = -30000, r = 14000 } }', ev = { { 250, function(F) F.cmd("hold exit") end } }, each = function(F, SIM) bad(D(SIM, 6000, -30000) < 14000, "in the zone") end, want = "NO CLEAR CIRCLE > NO CLEAR CIRCLE" },
  gone = { dur = 420, plan = W '{ name = "A1", x = 0, z = -9000, id = 1, hold = { crs = 0, area = { w = 6000, l = 5000, s = 1000 } } }', ev = { { 200, function(F) F.PLAN.wps = {}; F.api.replan() end } }, want = "NO PLACE LEFT > HOLD CIRCLE" },
  laps = { dur = 800, plan = W '{ name = "O1", x = 0, z = -9000, id = 1, hold = { orb = 4000, crs = 0 } }, { name = "B", x = 20000, z = -9000, id = 2 }', ev = { { 300, function(F) F.cmd("hold laps 1") end }, { 380, function(F) F.PLAN.wps[2].alt = 150; F.api.replan() end } }, each = function(F, SIM, el) bad(el > 382 and el < 440 and not F.M.hold, "left at once") end, want = "HOLD CHANGED > HOLD EXIT O1 > HOLD B" },
  stop = { dur = 700, dest = "B/36", plan = '{ dest = "B/36", crz = 140, nid = 4, wps = { { name = "W1", x = 3000, z = -3000, id = 1 }, { name = "A1", x = 0, z = -14000, id = 2, hold = { crs = 0, area = { w = 6000, l = 5000, s = 1000 } } } } }',
    ev = { { 250, function(F) local R, i = F.ROUTE(); table.insert(R, i, { x = F.S.x + 500, z = F.S.z + 4000, name = "RND0", kind = "avd" }); F.cmd("hold exit") end } }, want = "SEQ W1 > AREA STOPPED > SEQ IF > ARRIVED B/36" },
  ["else"] = { dur = 850, plan = W '{ name = "B", x = 0, z = -40000, id = 1 }, { name = "C", x = 3000, z = -40000, id = 2 }', zones = '{ { n = "BIG", x = 0, z = -40000, r = 9000 } }', each = function(F, SIM) bad(D(SIM, 0, -40000) < 9000, "in the zone") end, want = "CIRCLING. WHERE TO > NO ANSWER: GOING TO H/36" },
  beside = { dur = 1100, plan = W '{ name = "A1", x = 0, z = -9000, id = 1, hold = { crs = 0, area = { w = 6000, l = 5000, s = 1000 } } }', each = function(F, SIM) local R, i = F.ROUTE(); local r = R[i]; if r and r.ar and r.arE and not r.arO and math.abs(SIM.z + 9000) < 2500 then V = math.max(V, math.abs(F.NAV.xtk or 0)); bad(V > 120, "beside the lane") end end, want = "SEQ A1" },
})[K]
local S = { t0 = 1000, duration = C.dur, events = {} }
local function put(p, s) local f = fs.open(p, "w"); f.write(s); f.close() end
local function map(P)      -- a terrain map with peaks { x, z, radius, top }, and the same ground for the simulator
  local function gnd(x, z) local h = 63; for _, p in ipairs(P) do if (x - p[1]) ^ 2 + (z - p[2]) ^ 2 < p[3] ^ 2 then h = math.max(h, p[4]) end end; return h end
  local c, n, x0, z0 = 128, 500, -32000, -48000; local o, last, q = {}, nil, 0; local function fl() while q > 0 do local k = math.min(q, 255); o[#o + 1] = string.char(last, k); q = q - k end end
  for k = 0, n - 1 do for i = 0, n - 1 do local v = math.ceil((gnd(x0 + (i + .5) * c, z0 + (k + .5) * c) + 64) / 2); if v ~= last then fl(); last = v end; q = q + 1 end end; fl()
  local d = table.concat(o); return ("PPH1 %d %d %d %d %d %d t\n"):format(c, x0, z0, n, n, #d) .. d, function(x, z) return gnd(x, z) - 63 end
end
function S.init(SIM)
  SIM.x, SIM.z, SIM.y = 0, C.z or 0, 140; SIM.psi = 0; SIM.th = 4; SIM.onGround = false; SIM.vx, SIM.vy, SIM.vz = 0, 0, -95
  if C.peaks then local m, g = map(C.peaks); SIM.disk["/heights.dat"] = m; SIM.groundH = g end; if C.zones then put("/zones.txt", C.zones) end
  put("/airports.txt", '{ ["B/36"] = { x = 0, z = -42000, crs = 0, elev = 63, len = 2500, apt = "B" }, ["H/36"] = { x = 0, z = 0, crs = 0, elev = 63, len = 2500, apt = "H" } }')
  put("/fplan.txt", C.plan); put("/resume.txt", ('{ t = 990, on = true, kind = "wp", pi = 1, dest = %s }'):format(C.dest and '"' .. C.dest .. '"' or "nil"))
end
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true end }; for _, e in ipairs(C.ev or {}) do S.events[#S.events + 1] = { t = e[1], fn = e[2] } end
local log, last = {}, nil
function S.every(F, SIM, P, el) if not F then return end; F.FUEL.hydOk = true; local m = tostring(F.M.msg); if m ~= last then last = m; log[#log + 1] = math.floor(el) .. ":" .. m end; if C.each and el > 5 then C.each(F, SIM, el) end end
function S.report(F, SIM)
  local all, i = table.concat(log, " > "), 1; bad(SIM.crashed, "crashed"); bad(F.api.FR.hmErr, "error " .. tostring(F.api.FR.hmErr))
  if C.fin then C.fin() end
  for w in (C.want .. " > "):gmatch("(.-) > ") do local _, e = all:find(w, i, true); if e then i = e else bad(true, "no " .. w) end end
  return (#E == 0 and "PASS" or "FAIL") .. " PATRV " .. K .. " " .. table.concat(E, ", ") .. " | worst " .. math.floor(V) .. " | " .. all
end
return S
