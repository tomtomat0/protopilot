-- the test airliner over the REAL ground of a world (heights of every 16x16 block from tools/heights.py, file work/ground16.txt): TEST/18 -> random runway site, SEED
-- KIND=mountains|hills|flat|none ; the site is levelled over its length + 100 m. Reports the smallest room over the ground.
local seed = tonumber(os.getenv("SEED") or 1); math.randomseed(seed); for _ = 1, 5 do math.random() end
dofile("tools/sim/lib_air.lua"); local SC = tonumber(os.getenv("SC") or 1)
local G, sites = {}, {}
-- a made-up landscape, known everywhere: TOP = highest peak, one more ridge RH high RD metres before the runway
crs=nil
local st, crs, el, X, Z, dx, dz = true, math.random(0, 35) * 10, 64, 0, 0; local LEN = tonumber(os.getenv("LEN") or 1600); X, Z = 7000 + 14000 * math.sin(seed), 6000 + 14000 * math.cos(seed); X, Z = math.floor(X), math.floor(Z)
do local r = math.rad(crs); dx, dz = math.sin(r), -math.cos(r) end
local PK, TOP = {}, tonumber(os.getenv("TOP") or 120); for i = 1, 60 do PK[i] = { X + math.random(-9000, 9000), Z + math.random(-9000, 9000), TOP * (0.35 + 0.65 * math.random()), 200 + 350 * math.random() } end
local RD, RH = tonumber(os.getenv("RD") or 0), tonumber(os.getenv("RH") or 0)
local function hill(x, z) local h = 0; for _, p in ipairs(PK) do local d2 = (x - p[1]) ^ 2 + (z - p[2]) ^ 2; if d2 < 9 * p[4] ^ 2 then h = math.max(h, p[3] * math.exp(-d2 / (2 * p[4] ^ 2)) - 4) end end
  local a, b = (x - X) * dx + (z - Z) * dz, math.abs((x - X) * -dz + (z - Z) * dx); local e = math.max(-a, a - LEN, 0); h = math.min(h, math.max(0, b - 90) / 4 + math.max(0, e - 200) / 11)
  if RH > 0 and b < 700 then h = math.max(h, RH * math.exp(-(a + RD) ^ 2 / 7200)) end
  if (x - 7000) ^ 2 + (z - 5700) ^ 2 < 2500 ^ 2 then h = 0 end; return math.floor(h) end
local S = { t0 = 1000, duration = 2400, events = {} }
local function gh(x, z) local a, c = (x - X) * dx + (z - Z) * dz, math.abs((x - X) * -dz + (z - Z) * dx); if a > -100 and a < LEN + 100 and c < 60 then return el - 63 end
  return hill(x, z) end
local m = { lo = 1e9 }
-- HM=cell: a terrain map (/heights.dat) of 9.5 km round the runway, squares of that size, from the same ground
local function hmap(c)
  local n = 2 * math.floor(9600 / c); local x0, z0 = math.floor(X / c) * c - n / 2 * c, math.floor(Z / c) * c - n / 2 * c; local b, v0, q = {}, nil, 0
  local function put() if v0 then b[#b + 1] = string.char(v0, q) end end
  for k = 0, n - 1 do for i = 0, n - 1 do
    local h, known; for u = 8, c - 1, 16 do for w = 8, c - 1, 16 do local x, z = x0 + i * c + u, z0 + k * c + w; known = true; local y = gh(x, z) + 63; if not h or y > h then h = y end end end
    local v = known and math.max(1, math.min(255, math.ceil((h + 64) / 2))) or 0
    if v == v0 and q < 255 then q = q + 1 else put(); v0, q = v, 1 end end end; put()
  local d = table.concat(b); return ("PPH1 %d %d %d %d %d %d sim\n"):format(c, x0, z0, n, n, #d) .. d
end
function S.init(SIM) if os.getenv("HM") then SIM.disk["/heights.dat"] = hmap(tonumber(os.getenv("HM"))) end; SIM.groundH = gh; SIM.y = 68.86; SIM.psi = 180; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 7000, 5000
  if os.getenv("REV") then SIM.psi = crs; SIM.x, SIM.z = X + dx * 60, Z + dz * 60; SIM.y = SIM.y + el - 63 end end      -- REV=1: the other way round, takeoff between the hills
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true; F.cmd("rwy ends A 7000 4900 7000 6500 63")
  F.cmd(("rwy ends B %d %d %d %d %d"):format(math.floor(X), math.floor(Z), math.floor(X + dx * LEN), math.floor(Z + dz * LEN), el)); F.cmd("wp clr")
  local k = os.getenv("KIND") or "mountains"; if os.getenv("EXT") then F.api.FR.set.ext = true end; if SC > 1 then F.api.FR.world = { top = 640, bottom = -64 } end; if os.getenv("CURVE") then F.cmd("air use SERVER") end; if k ~= "none" then F.cmd("land " .. k) end
  for n, rw in pairs(F.AIRPORTS) do if n:match("^B/") and math.abs((rw.crs - crs + 540) % 360 - 180) < 2 then S.id = n end end
  -- TELL=1: the pilot types the highest top of the last 3 km; 6: the highest of every 500 m
  if os.getenv("LP") then local L = F.api.LPERF; L.float, L.roll = { 17, 10, 0, 24, 0 }, { 281, 283, 282, 278, 279 } end      -- LP=1: the landing distances the real plane has learned
  local n = tonumber(os.getenv("TELL") or 0); if n > 0 then
    local far = math.max(3, math.ceil((F.api.APP(F.AIRPORTS[S.id]).fafDist + 300) / 1000)) * 1000; local cut = { 60, 260, 460, 660, 860 }; for k = 1000, far, 500 do cut[#cut + 1] = k end; if n > 1 then n = #cut - 1 end      -- as far as the question on the screen says
    for i = 1, n do local lo, hi, b = n > 1 and cut[i] or 60, n > 1 and cut[i + 1] or far, nil
      for d = lo, hi, 16 do for c = -(60 + d * 0.1), 60 + d * 0.1, 16 do local x, z = X - dx * d - dz * c, Z - dz * d + dx * c; local h = gh(x, z) + 63; if not b or h > b[2] then b = { x, h, z } end end end
      F.cmd(("hill %s %d %d %d"):format(S.id, math.floor(b[1]), b[2], math.floor(b[3]))) end end
  local r = F.AIRPORTS[S.id]; if os.getenv("REV") then S.id = "A/36"; F.cmd("dest A/36"); S.bad = not os.getenv("GOANY") and F.api.FR.toDry(); S.bad = S.bad and tostring(S.bad):find("HILL") and S.bad or nil else S.bad = F.api.FR.noUse(S.id) end
  F.cmd("dest " .. tostring(S.id)); F.cmd("crz " .. math.floor(F.api.FR.autoCrz(9000))) end }
S.events[2] = { t = 1, fn = function(F) F.cmd("auto") end }; for k = 2, 5 do S.events[k + 1] = { t = k, fn = function(F) if F.M.phase == "PARKED" then F.cmd("auto") end end } end
local GAAT = tonumber(os.getenv('GAAT') or ''); local last; local TRX = os.getenv("TRX")
function S.every(F, SIM, P, el2)
  if not F then return end; F.FUEL.hydOk = true
  if os.getenv("REV") and not os.getenv("GOANY") and F.M.phase == "PARKED" and el2 < 20 and tostring(F.M.msg):find("^HILL AHEAD: ") then S.bad = tostring(F.M.msg); S.duration = el2 end
  if S.bad and el2 > 3 then S.duration = el2 end
  if os.getenv("REV") then local H = F.M.depHill; if H and not S.dh then S.dh = { d = H.d, h = H.h, est = H.est, x = SIM.x, z = SIM.z } end; local h = S.dh
    if F.M.phase == "LIFTOFF" and not S.lift then S.lift = math.sqrt((SIM.x - (h and h.x or SIM.x)) ^ 2 + (SIM.z - (h and h.z or SIM.z)) ^ 2) end
    if h and not h.y and math.sqrt((SIM.x - h.x) ^ 2 + (SIM.z - h.z) ^ 2) >= h.d then h.y = SIM.y; print(("HILL seed %d d %.0f needs %.0f forecast %.0f reached %.0f (%.0f m over the ground there), lifted off at %s, V %.0f"):format(seed, h.d, h.h, h.est or 0, SIM.y, SIM.y - P.gearY - gh(SIM.x, SIM.z) - 0, S.lift and math.floor(S.lift), F.S.V)) end end
  if (F.M.phase == "AIR" or F.M.phase == "APPROACH") and F.S.V > 40 and not F.M.liftT then local r = SIM.y - P.gearY - gh(SIM.x, SIM.z); if r < m.lo then m.lo, m.x, m.z, m.y, m.ph, m.w = r, SIM.x, SIM.z, SIM.y, F.M.phase, tostring(F.NAV.wpName) end end
  if os.getenv("LOWP") and el2 > (S.lp or 30) and F.M.phase ~= "PARKED" then S.lp = el2 + 2; local R, i = F.ROUTE(); local a, c = (SIM.x - X) * dx + (SIM.z - Z) * dz, (SIM.x - X) * -dz + (SIM.z - Z) * dx
    print(("L %.0f %s > %s past %.0f side %.0f y %.0f over %.0f map %s V %.0f fpa %.1f roll %.0f tgt %s | %s"):format(el2, F.M.phase, tostring(R[i] and R[i].name), a, c, SIM.y, SIM.y - P.gearY - gh(SIM.x, SIM.z), tostring(F.api.FR.hAt and F.api.FR.hAt(SIM.x, SIM.z)), F.S.V, F.S.fpa, F.S.roll, tostring(F.NAV.hTgt), tostring(F.M.msg))) end
  if os.getenv("PROF") and not S.prf and el2 > 1 then S.prf = true; local o = {}; for d = -40, 1000, 40 do o[#o + 1] = ("%d:%.0f"):format(d, gh(X - dx * d, Z - dz * d) + 63) end; print("PROFILE before the threshold " .. table.concat(o, " ")); local A = F.api.APP(F.AIRPORTS[S.id]); print("APP gs " .. A.gs .. " " .. tostring(A.gsWhy) .. " obsD " .. tostring(A.obsD) .. " obsH " .. tostring(A.obsH) .. " aim " .. A.aim .. " bad " .. tostring(A.obsBad)); local r = F.AIRPORTS[S.id]; local q = F.api.FR.hmId and F.api.FR.hmTops(r, A); print("APP known " .. tostring(q and q.known) .. " hmOk " .. tostring(r.hmOk) .. " hmPt " .. tostring(r.hmPt) .. " unk " .. tostring(F.api.FR.unkR(r)) .. " said " .. tostring(F.M.msg)); for _, t in ipairs(q and q.T or {}) do print(("APP top %.0f m before, %.0f high"):format((X - t[1]) * dx + (Z - t[3]) * dz, t[2])) end end
  S.dbg = (S.dbg or 0) + 1; if TRX and (F.M.phase == "FLARE" or F.M.phase == "APPROACH" or F.M.phase == "AIR") and F.S.ra < 110 and el2 >= (S.tt or 60) then S.tt = el2 + 0.7
    local a, c = (SIM.x - X) * dx + (SIM.z - Z) * dz, (SIM.x - X) * -dz + (SIM.z - Z) * dx
    S.buf = S.buf or {}; S.buf[#S.buf + 1] = (("T %.0f %s %s past %.0f side %.0f y %.0f ra %.1f true %.1f vs %.1f V %.0f th %.1f | %s"):format(el2, F.M.phase, tostring(F.NAV.wpName), a, c, SIM.y, F.S.ra, SIM.y - P.gearY - gh(SIM.x, SIM.z), F.S.vs, F.S.V, F.S.pitch, tostring(F.M.msg))) end
  if F.M.phase == "ROLLOUT" or F.M.phase == "PARKED" and S.fl then local a = (SIM.x - X) * dx + (SIM.z - Z) * dz; if not m.t0 then m.t0 = a end; m.t1 = a end
  if GAAT and not S.gaD and F.M.phase == "APPROACH" and F.S.ra < GAAT then S.gaD = true; F.cmd("ga") end
  local s = tostring(F.M.msg); if s ~= last then last = s; m.log = (m.log or "") .. (s:match("GO AROUND") or s:match("AHEAD") or s:match("TOO HIGH") or s:match("PULL") or "") end
  if F.M.phase ~= "PARKED" and el2 > 60 then S.fl = true elseif S.fl and F.M.phase == "PARKED" then S.duration = el2 end
end
function S.report(F, SIM) print("DBG", TRX, S.dbg, S.tt, #(S.buf or {})); for i = math.max(1, #(S.buf or {}) - 26), #(S.buf or {}) do print(S.buf[i]) end; if S.bad then local A = F.api.APP(F.AIRPORTS[S.id]); print(("REAL %d refused: %s | hill %s m high %s m before, gs %.1f, steep: %s"):format(seed, S.bad, tostring(A.obsH), tostring(A.obsD), A.gs, tostring(A.stNo))); return end; local A = F.api.APP(F.AIRPORTS[S.id] or {})
  print(("REAL %d %s el %d gs %.1f faf %.0f : %s lowest %.0f m over ground at x %.0f z %.0f Y %.0f (%s %s) %s"):format(seed, tostring(S.id), el, A.gs, A.fafAlt or 0, S.fl and F.M.phase or "NOT FLOWN " .. tostring(F.M.msg), m.lo, m.x or 0, m.z or 0, m.y or 0, tostring(m.ph), tostring(m.w), (m.log or "") .. (m.t1 and (" | touched %.0f stopped %.0f of %.0f%s"):format(m.t0, m.t1, LEN, (m.t0 < 0 or m.t1 > LEN) and " OFF THE RUNWAY" or "") or ""))) end
return S
