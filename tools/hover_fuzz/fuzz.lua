-- review 5: random flights over hills. luajit fuzz.lua core shard shards from to [crafts] [verbose seed]
local A = arg; arg = { [0] = "./x.lua", A[1] }; local core, shard, shards, from, to = A[1], tonumber(A[2]), tonumber(A[3]), tonumber(A[4]), tonumber(A[5]); local crafts = {}; for n in (A[6] or "quad,scout_heli,pp_vquad,vtol4,tiltrotor,pp_vwing,airship_small,tandem,hexa,real_copta,heli_coax,quad_vec"):gmatch("[^,]+") do crafts[#crafts + 1] = n end
local f = io.open("testmap.lua"); local s = f:read("*a"); f:close(); s = s:sub(1, s:find("\n-- 1. no map", 1, true))
CR, FR, TO, SH, SHS, VB = crafts, from, to, shard, shards, A[7]
s = s .. [==[
local lands = {
  function(k) return function(x, z) return 70 + 45 * (1 + math.sin(x / 170) * math.cos(z / 210)) + 25 * math.sin(x / 61 + z / 83) end end,
  function(k) return function(x, z) local a = math.sin(x / 260 + 0.5) * math.sin(z / 230 + 1); return 66 + 210 * max(0, a) ^ 2 + 8 * math.sin(x / 40) end end,      -- steep single mountains, some above the ceiling
  function(k) return function(x, z) local q = abs(((x + 120 * math.sin(z / 300)) % 700) - 350); return q < 80 and 66 or 66 + min(190, (q - 80) * 1.6) end end,      -- ridges with valleys
}
for seed = FR, TO do if seed % SHS == SH then
  local name = CR[seed % #CR + 1]; local ship = name:find("airship"); local R = Sim.rng(seed * 13 + 5); local cell = ({ 16, 32, 64 })[floor(R(1, 3.99))]; local lt = floor(R(1, 3.99)); local base = lands[lt](1)
  local fn0 = ship and function(x, z) return 66 + (base(x, z) - 66) * 0.4 end or base
  local pads = {}; local function place(r) local p, ok; repeat p = { x = floor(R(-r, r)), z = floor(R(-r, r)) }; if #pads == 0 then p.x, p.z = 0, 0 end; ok = true; for _, q in ipairs(pads) do if (q.x - p.x) ^ 2 + (q.z - p.z) ^ 2 < 120 ^ 2 then ok = false end end until ok; pads[#pads + 1] = p; return p end; for i = 1, 5 do place(900) end
  local spots = {}; for i = 1, 14 do spots[i] = place(1500) end      -- (level places: landing on a slope is another matter)
  local n = floor(6400 / cell); local rad2 = 900
  local fn = function(x, z) for _, p in ipairs(pads) do if (x - p.x) ^ 2 + (z - p.z) ^ 2 < rad2 then return fn0(p.x, p.z) end end; return fn0(x, z) end
  -- true ground = fn; the map holds the highest of 9 places of each cell
  local mf = function(x, z) local t = -1e9; for i = -1, 1 do for j = -1, 1 do t = max(t, fn(x + i * cell * 0.49, z + j * cell * 0.49)) end end; return t end
  local KIND = os.getenv("KIND"); local file
  if KIND == "edge" then local R2 = Sim.rng(seed + 5); local hole = {}; for i = 1, 5 do hole[i] = { R2(-1500, 1500), R2(-1500, 1500), R2(60, 400) } end; local e = R2(700, 1600)      -- holes, an edge, and a second, coarser map around
    local f1 = fn0; fn0 = function(x, z) return 66 + (f1(x, z) - 66) * 0.45 end
    local a = mk(function(x, z) for _, h in ipairs(hole) do if (x - h[1]) ^ 2 + (z - h[2]) ^ 2 < h[3] ^ 2 then return nil end end; return mf(x, z) end, cell, -floor(e / cell) * cell, -floor(e / cell) * cell, 2 * floor(e / cell), 2 * floor(e / cell)); local mf2 = function(x, z) local t = -1e9; for i = -3, 3 do for j = -3, 3 do t = max(t, fn(x + i * 21.3, z + j * 21.3)) end end; return t end
    file = a; if R2() < 0.5 then file = a .. (mk(mf2, 128, -3200, -3200, 50, 26)) end
  else file = mk(mf, cell, -3200, -3200, n, n) end
  local g = R() < 0.5 and (ship and 0.15 or 1.5) or 0; local o = { seed = seed, gust = g, wind = g > 0 and (ship and { 0.3, 0.3 } or { R(-3, 3), R(-3, 3) }) or nil, skip = 0, skipP = 0 }; if g == 0 then o.gust = nil end
  local W, H = world(fn, file, fn, name, o, 0, 0); for i = 1, 5 do local p = pads[i]; H.cmd(fmt("pad save P%d %d %d %.2f", i, p.x, p.z, fn(p.x, p.z))) end
  local log = {}; local function cmd(c) log[#log + 1] = fmt("%.0f:%s", W.T / 20, c); if VB then print(fmt("%7.1f %-10s %s %s x %.0f y %.0f z %.0f gnd %.0f | %s", W.T / 20, H.M.phase, H.M.mode, tostring(H.M.leg), W.x, W.y, W.z, fn(W.x, W.z), c)) end; return H.cmd(c) end
  local ops = {
    function() cmd(fmt("goto %.0f %.0f", R(-1500, 1500), R(-1500, 1500))) end, function() local q = spots[floor(R(1, 14.99))]; cmd(fmt("landat %d %d", q.x, q.z)) end, function() cmd("land P" .. floor(R(1, 5.99))) end, function() cmd("land P" .. floor(R(1, 5.99))) end,
    function() local q = spots[floor(R(1, 14.99))]; local x, z = q.x, q.z; cmd(fmt("landat %d %d %.2f", x, z, fn(x, z))) end,
    function() cmd("wp clear"); for i = 1, floor(R(1, 4.99)) do cmd(fmt("wp add %.0f %.0f%s", R(-1500, 1500), R(-1500, 1500), R() < 0.3 and fmt(" %.0f", R(80, 200)) or "")) end; if R() < 0.5 then cmd("wp land P" .. floor(R(1, 5.99))) end; cmd("route") end,
    function() cmd("hover") end, function() cmd(fmt("alt %.0f", R(70, 230))) end, function() cmd("alt") end, function() cmd(fmt("circle %.0f %.0f", R(20, 60), R(3, 8))) end,
    function() cmd("stick on"); cmd(fmt("stick 0 0 %.1f 0", R(0, 1))) end, function() cmd("stick off") end, function() cmd(fmt("spd %.0f", R(3, 30))) end, function() cmd("spd") end, function() cmd("goto 0 0") end, function() cmd("abort") end,
    function() log[#log + 1] = fmt("%.0f:REBOOT", W.T / 20); if not W.dark then Sim.reboot(W, R(0.3, 1.2), true) end end, function() log[#log + 1] = fmt("%.0f:LAG", W.T / 20); W.wall = W.wall + R(1, 8); W.nextGo = W.T + floor(R(2, 12)) end, function() log[#log + 1] = fmt("%.0f:NEWMAP", W.T / 20); H.newMap(file) end,
    function() cmd(fmt("terr %.0f", R(100, 300))) end, function() cmd("terr off") end }
  H.cmd("takeoff 10"); for k = 1, 3000 do Sim.tick(W); if H.M.phase == "AIR" or W.crash then break end end; 
  if KIND == "edge" then H.cmd("terr 180"); ops[20] = function() cmd("terr 180") end; ops[21] = ops[20] end; if KIND == "engine" then ops = { ops[1], ops[2], ops[3], ops[4], ops[5], ops[6], ops[10], function() if not dead and W.H.M.phase == "AIR" then local en = floor(R(1, #W.A + 0.999)); if not W.A[en].a.surf then dead = true; W.A[en].alive = false; log[#log + 1] = fmt("%.0f:DEAD %d", W.T / 20, en) end end end } end; if KIND == "fuel" then W.H.S.fuel = { endur = 9999 }; ops = { ops[1], ops[2], ops[3], ops[4], ops[5], ops[6], ops[10], ops[7], function() if not fuel and W.H.M.phase == "AIR" then fuel = W.T + 20 * R(90, 400); log[#log + 1] = fmt("%.0f:FUEL %.0f", W.T / 20, (fuel - W.T) / 20) end end } end
  dead, fuel = nil, nil; local nx, res, low, lowAt = 3, nil, 1e9, ""; local T0 = ship and 900 or 600; local land; local pg = 0; local tl
  for k = 1, (T0 + (ship and 2500 or 1200)) * 20 do
    local t = k / 20; if W.H ~= H then H = W.H end
    if not W.dark and H.M.booted then
      if t < T0 and t > nx then nx = t + (R() < 0.35 and R(0.1, 5) or R(8, 90)); ops[floor(R(1, #ops + 0.99))]() end
      if t > T0 and (not land) then land = true; tl = t; cmd("terr off"); cmd("alt"); cmd("spd"); cmd("land P1") end
      if land and H.M.phase == "PARKED" and not H.HM.pend and t > tl + 5 then break end
    end
    if KIND == "engine" and dead then if H.M.phase == "PARKED" then res = "ok down"; break end; nx = 1e9; land = land or t > 1200 end
    if KIND == "fuel" then W.H.S.fuel = { endur = fuel and max(0, (fuel - W.T) / 20) or 9999 }; if fuel then nx = 1e9; if H.M.phase == "PARKED" then res = "ok down"; break end; if fuel < W.T then res = "DRY"; break end end end
    Sim.tick(W); if VB and W.T % (tonumber(os.getenv("ST")) or 100) == 0 then print(fmt("%7.1f %-10s %s %s x %.0f y %.0f z %.0f gnd %.0f cy %.0f lo %.0f via %s v %.1f %.1f | %s | %s", W.T / 20, H.M.phase, H.M.mode, tostring(H.M.leg), W.x, W.y, W.z, fn(W.x, W.z), H.M.cy or 0, H.HM.p and H.HM.p.lo or 0, tostring(H.M.via and #H.M.via), H.S.gs or 0, H.S.vy or 0, tostring(H.HM.say()), tostring(H.M.msg))) end
    if H.M.phase == "AIR" and H.M.mode == "GOTO" and H.M.leg == "CRUISE" and not H.M.em then local h = W.y - W.gear - fn(W.x, W.z); if h < low then low = h; lowAt = fmt("%.0f", t) end end
    if os.getenv("TD") then TDB = TDB or {}; local X, S, M = H._X, H.S, H.M; local gh = W.y - fn(W.x, W.z) - W.gear      -- TD=n: the last n readings before the end, near the ground
      if X and (gh < 8 or M.phase == "SETTLE") and W.T % (tonumber(os.getenv("EV")) or 3) == 0 then TDB[#TDB + 1] = fmt("%.1f %s gh %.2f vy %.2f avg %.2f cmd %.2f | gs %.1f tilt %.1f om %.2f | ad %.2f %.2f %.2f adR %.2f | snT %.1f stN %.2f gate %s crip %s | %s", W.T / 20, M.phase, gh, W.v[2], X.vyA or 0, X.tvy or 0, sqrt(W.v[1] ^ 2 + W.v[3] ^ 2), S.tilt, X.om[3], X.ad[1], X.ad[2], X.ad[3], X.adR or 0, X.snT or 0, X.stN or 0, tostring(X.gate), tostring(X.crip), tostring(M.msg)) end
      if W.crash then for i = max(1, #TDB - tonumber(os.getenv("TD"))), #TDB do print(TDB[i]) end end end
    if os.getenv("WAY") and dead and W.T % 160 == 0 and H.M.tx then local gx = fn(W.x, W.z); print(fmt("%.0f %s %s to %.0f m free %s | gs %.1f v %.1f %.1f cmd %.1f %.1f | h %.0f wk %.0f vmax %s", W.T / 20, H.M.phase, tostring(H.M.leg), sqrt((H.M.tx - W.x) ^ 2 + (H.M.tz - W.z) ^ 2), tostring(H.M.land and H.M.land.free), sqrt(W.v[1] ^ 2 + W.v[3] ^ 2), W.v[1], W.v[3], H._X.T.vx, H._X.T.vz, W.y - W.gear - gx, H._X.wkT or 0, tostring(H._X.lim.speed))) end      -- WAY=1: the way to the emergency landing place
    if os.getenv("DIP") and H._X and H._X.spin and H.M.phase == "AIR" then local gh = W.y - fn(W.x, W.z) - W.gear; local w = abs(H._X.om[3]); DA = DA or w; DA = DA + (w - DA) * 0.05; local d = DA > 1.5 and DA - w or 0; D1, D2 = D1 or 0, D2 or 0      -- DIP=1: how much the spin drops for a moment, high up and at the ground
      if gh > 5 then D1 = max(D1, d) elseif gh < 1 then D2 = max(D2, d) end end
    if W.crash then res = "CRASH " .. W.crash; break end; if H.lastErr then res = "ERR " .. H.lastErr; break end; if H.HM.err then res = "MAPERR " .. H.HM.err; break end end
  local d = sqrt(W.x ^ 2 + W.z ^ 2); if not res then if H.M.phase ~= "PARKED" then res = "NOT DOWN" elseif d > 5 and not (KIND == "engine" or KIND == "fuel") then res = "ELSEWHERE" else res = "ok" end end
  local h = H.msgs; local m = {}; for i = max(1, #h - 5), #h do m[#m + 1] = fmt("%.0f:%s", h[i].t, h[i].s) end; local lg = {}; for i = max(1, #log - 7), #log do lg[#lg + 1] = log[i] end
  if os.getenv("SLOPE") and dead then local e = 6; local gx, gz = (fn(W.x + e, W.z) - fn(W.x - e, W.z)) / (2 * e), (fn(W.x, W.z + e) - fn(W.x, W.z - e)) / (2 * e); print(fmt("SLOPE %.2f %s %s %s gust %s tds %s td %s", sqrt(gx * gx + gz * gz), tostring(res):gsub(" ", "_"), H.M.phase, tostring(H.M.leg), tostring(o.gust), tostring(W.tds), W.td and fmt("v %.1f tilt %.0f %.1fs before", W.td.v, W.td.tilt, (W.T - W.td.t) / 20) or "-")) end
  if os.getenv("DIP") and D1 then print(fmt("DIP gust %s air %.3f ground %.3f", tostring(o.gust), D1, D2)); DA, D1, D2 = nil, nil, nil end
  print(fmt("%d|%s|land %d cell %d gust %s|%s|t %.0f|%s %s %s|x %.0f y %.0f z %.0f gnd %.0f|low %.0f at %s|%s|%s", seed, name, lt, cell, tostring(o.gust), res, W.T / 20, H.M.phase, H.M.mode, tostring(H.M.leg), W.x, W.y, W.z, fn(W.x, W.z), low, lowAt, table.concat(lg, "; "), table.concat(m, " # "))); io.flush() end end
]==]
(loadstring or load)(s, "@fuzz.lua")()
