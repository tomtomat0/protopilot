-- all scenarios. luajit test.lua <shard> <shards> [core file] [only]     (test.sh runs the shards side by side)
local HERE = (arg[0]:match("^(.*/)") or "./")
local Sim = dofile(HERE .. "sim.lua"); local save = arg; arg = nil; local P = dofile(HERE .. "mkcraft.lua"); arg = save
local shard, shards, core, only = tonumber(arg[1]) or 0, tonumber(arg[2]) or 1, arg[3], arg[4]
if core == "-" or core == "" then core = nil end; Sim.core = core
Sim.time = os.clock
local sqrt, abs, max, min, fmt = math.sqrt, math.abs, math.max, math.min, string.format
local T = {}
local function test(name, fn) T[#T + 1] = { name, fn } end
local LIST = { "pp_vquad", "pp_vquad_cont", "pp_pquad", "scout_heli", "pp_airship", "quad", "quad_noyaw", "hexa", "quad_vec", "heli_coax", "heli_tail", "heli_cyclic", "tandem", "vtol4", "tiltrotor", "airship_small", "airship_big", "copta_transmission", "pp_vwing" }
local SHIP = { pp_airship = true, airship_small = true, airship_big = true }
-- fly until it stands again (or the time is over); each(W, H, t) is called every tick
local function fly(W, secs, each)
  for i = 1, secs * 20 do
    Sim.tick(W); local H = W.H
    if W.crash then break end
    if each and each(W, H, W.T / 20) then break end
    if H.M.phase == "PARKED" and W.flew and not W.dark and H.M.booted then break end
  end
  return W
end
local function start(c, o, cmds)
  local W = Sim.new(c, o); Sim.boot(W); for _ = 1, 10 do Sim.tick(W) end
  for _, s in ipairs(cmds or {}) do W.H.cmd(s) end
  return W
end
local function landed(W, x, z, lim, vmax, tilt)      -- nil = good, else what was wrong
  if W.crash then return "CRASH " .. W.crash .. fmt(" at %.0f s", W.T / 20) end
  if W.H.lastErr then return "program error " .. tostring(W.H.lastErr) end
  if W.H.M.phase ~= "PARKED" or not W.flew then return fmt("not landed (%s %s %s): %s", W.H.M.phase, W.H.M.mode, tostring(W.H.M.leg), tostring(W.H.M.msg)) end
  local e = sqrt((W.x - x) ^ 2 + (W.z - z) ^ 2)
  if e > (lim or 2) then return fmt("%.1f m from the pad", e) end
  if W.tdWorst > (vmax or 2) then return fmt("touched down at %.2f m/s", W.tdWorst) end
  if W.td.tilt > (tilt or 6) then return fmt("touched down with %.0f deg tilt", W.td.tilt) end
  if (W.flick or 0) > 100 then return fmt("flicker score %d: Create would break a shaft", W.flick) end
end
local function info(W, x, z) return fmt("%.0f s, %.2f m, %.2f m/s, tilt max %.0f%s", W.T / 20, sqrt((W.x - x) ^ 2 + (W.z - z) ^ 2), W.tdWorst or 0, W.maxTilt, W.frames and fmt(", %.0f us", W.cpu / W.frames * 1e6) or "") end
local function trueHang(W)      -- how crooked a craft under level rotors really hangs, from the true engines (degrees)
  local F, x, y, z = 0, 0, 0, 0; for _, e in ipairs(W.A) do if e.a.level then local f = e.max * e.dir[3]; F = F + f; x = x + f * e.pos[1]; y = y + f * e.pos[2]; z = z + f * e.pos[3] end end
  if W.c.kind == "airship" then for _, b in ipairs(W.B) do local p, f = b.pos or b.q, b.max * b.cap; if p then F = F + f; x = x + f * p[1]; y = y + f * p[2]; z = z + f * p[3] end end
    for _, b in ipairs(W.st) do local p, f = b.pos or b.q, b.f; if p then F = F + f; x = x + f * p[1]; y = y + f * p[2]; z = z + f * p[3] end end end
  return F > 0 and z > 0 and math.deg(math.atan2(math.sqrt(x * x + y * y), z)) or 0
end
local function trip(n, o, dist, secs, lim, vmax)
  local c = Sim.loadCraft(n); local x, z = dist, dist / 3
  local W = start(c, o, { fmt("pad save B %d %d 64", x, z), "land B" }); local tw = Sim.oracle(W); fly(W, secs)
  local r = W.H.M.refused; if tw < 0.95 and r and r:find("TOO HEAVY") and not W.crash and (W.tdWorst or 0) < 1 then return nil, fmt("rightly refused: true lift/weight %.2f", tw) end
  local hg = n == "pp_airship" and trueHang(W) or 0      -- nothing on board can tilt it: it lands the way it hangs
  return landed(W, x, z, lim, vmax, hg > 5 and hg + 1 or n == "pp_airship" and o.gust and 10.5 or nil), info(W, x, z)
end
for _, n in ipairs(LIST) do
  local d, s = n == "pp_airship" and 25 or 120, SHIP[n] and 700 or 240
  test("trip " .. n, function() return trip(n, { seed = 3 }, d, s) end)
  test("live wrong numbers " .. n, function() return trip(n, { seed = 4, mass = 1.1, thrustAll = 0.92, lift = 0.95, tau = 1.25, com = { f = 0.15, r = 0.1, u = 0.1 }, live = true, omFrame = "body" }, d, s, SHIP[n] and 3) end)
  test("gusts " .. n, function() return trip(n, { seed = 5, wind = SHIP[n] and { 0, 0 } or { 2, -1 }, gust = SHIP[n] and 0.15 or 1.5 }, d, s * 1.3, SHIP[n] and 3 or 2.5) end)
  if n ~= "pp_airship" then
    test("late, no turn rates " .. n, function() return trip(n, { seed = 6, late = 1, omFrame = "none" }, d, s) end)
    test("server lag 0.3 s " .. n, function() return trip(n, { seed = 7, skip = 5, skipP = 0.12, clock = "ticks" }, d, s * 1.4, 3) end)
    for _, k in ipairs({ 2, 4, 6, 8 }) do test(fmt("commands arrive %.1f s late ", k * 0.05) .. n, function()       -- at 0.2 s with gusts too
      local calm = n == "copta_transmission" and k == 4      -- (no way to turn, slow to lean: it waits five minutes for a calm moment and then comes down up to 10 m beside the pad)
      return trip(n, { seed = 20 + k, clag = k, late = 1, gust = k == 4 and (SHIP[n] and 0.15 or 1) or nil }, d, s * (calm and 1.8 or 1.4), calm and 10 or 3, k == 4 and 2.5 or 2) end) end
    test("server stands still 0.7 s every 9 s " .. n, function() return trip(n, { seed = 9, hiccup = 9 }, d, s) end)
    test("slow server " .. n, function() return trip(n, { seed = 8, pace = 0.5 }, d, s) end)
    test("restart " .. n, function() local c = Sim.loadCraft(n); local W = start(c, { seed = 9 }, { fmt("pad save B %d %d 64", d, d / 3), "land B" }); local st = 0
      fly(W, s * 1.5, function(W, H, t) if not W.dark and st == 0 and H.M.leg == "CRUISE" and W.x > d * 0.3 then st = 1; Sim.reboot(W, 1.5, true) elseif st == 1 and not W.dark and H.M.leg == "DESCEND" then st = 2; Sim.reboot(W, 1.5, true) end end)
      if st < 2 and not W.crash then return "the restarts did not happen" end; return landed(W, d, d / 3, 2.5), info(W, d, d / 3) end)
  end
end
for _, n in ipairs({ "pp_vquad", "pp_pquad", "scout_heli", "quad", "hexa", "tandem", "vtol4", "heli_coax" }) do
  test("commands " .. n, function()      -- everything a pilot can press, one after the other
    local c = Sim.loadCraft(n); local W = start(c, { seed = 11 }, { "terr off", "takeoff 10" }); local bad
    local q = { { 60, "goto 60 -20 100", function(H) return abs(W.x - 60) < 3 and abs(W.z + 20) < 3 and abs(W.y - 100) < 2.5 end }, { 5, "hold", function() return abs(W.v[1]) + abs(W.v[3]) < 1.5 end },
      { 12, "hdg 200", function(H) return H._X.noYaw or H._X.levelOnly or H._X.lvRoll or abs((H.S.hdg - 200 + 180) % 360 - 180) < 8 end }, { 25, "circle 30 5", function() local d = sqrt((W.x - W.H.M.tx) ^ 2 + (W.z - W.H.M.tz) ^ 2); W.cd = d; return abs(d - 30) < (W.H._X.lvRoll and 12 or 6) end },
      { 1, "stop", function() return true end }, { 1, "stick on", function() return true end }, { 7, "stick 1 0 0 0", function(H) return H.S.gs > 2 end }, { 9, "stick 0 0 0 0", function(H) return H.S.gs < 1.2 end },
      { 10, "alt 80", function() return W.y < 97 end }, { 12, "stop", function() return true end } }
    fly(W, 40, function(W, H) return H.M.phase == "AIR" and W.y > 72 end)
    for _, s in ipairs(q) do if W.crash then break end; W.H.cmd(s[2]); local e = W.T + s[1] * 20; fly(W, s[1], function() return W.T >= e end); if not W.crash and not s[3](W.H) then bad = bad or "after " .. s[2] .. fmt(": x %.0f y %.0f z %.0f v %.1f hdg %.0f %s circle %.0f", W.x, W.y, W.z, W.H.S.gs, W.H.S.hdg, W.H.M.mode, W.cd or 0) end end
    if not W.crash then W.H.cmd("home"); fly(W, 90, function(W, H) if H.M.leg == "DESCEND" and not W.ga and W.y < 76 then W.ga = true; H.cmd("abort") elseif W.ga and not W.gb and W.y > 80 then W.gb = true; H.cmd("home") end end); if not W.gb then bad = bad or "the go-around did not climb" end end
    return bad or landed(W, 0, 0), info(W, 0, 0) end)
end
-- terrain line: hills up to 150, line 150: over the hills only at 158 or higher, straight up and straight down at the ends
for _, n in ipairs({ "pp_vquad", "scout_heli", "quad", "vtol4", "tandem", "airship_small" }) do test("terrain line " .. n, function()
  local function hill(x, z) local d = sqrt(x * x + z * z); if d < 12 or sqrt((x - 260) ^ 2 + (z - 60) ^ 2) < 12 then return 64 end; return 64 + min(86, max(0, 60 * (0.5 + 0.5 * math.sin(x / 9) * math.cos(z / 7)) + 26)) end
  local low0 = n == "airship_small" and 88 or 158; local top = low0 - 72
  local W = start(Sim.loadCraft(n), { seed = 12, terrain = function(x, z) return min(hill(x, z), 64 + top) end }, { n == "airship_small" and "terr 80 8" or "terr 150 8", "pad save B 260 60 64", "land B" }); local low = 1e9
  fly(W, n == "airship_small" and 900 or 300, function(W) local a, b = sqrt(W.x ^ 2 + W.z ^ 2), sqrt((W.x - 260) ^ 2 + (W.z - 60) ^ 2); if a > 12 and b > 12 then low = min(low, W.y) end end)
  if low < low0 - 4 and not W.crash then return fmt("was at Y %.0f away from the pads", low) end; return landed(W, 260, 60), info(W, 260, 60) .. fmt(", lowest Y on the way %.0f", low) end) end
-- a dead engine in the cruise
for _, e in ipairs({ { "hexa", 1 }, { "hexa", 2 }, { "hexa", 4 }, { "pp_pquad", 5 }, { "scout_heli", 5 }, { "tandem", 3 }, { "vtol4", 5 }, { "heli_coax", 3 }, { "airship_small", 1 } }) do test("engine out " .. e[1] .. " no " .. e[2], function()
  local W = start(Sim.loadCraft(e[1]), { seed = 13 }, { "pad save B 200 60 64", "land B" }); fly(W, 600, function(W, H) if W.x > 60 and not W.dead then W.dead = true; W.A[e[2]].alive = false end end)
  if not W.dead then return "never got there: " .. tostring(W.H.M.msg) end
  if W.crash then return "CRASH " .. W.crash, info(W, 0, 0) end; if W.H.M.phase ~= "PARKED" then return "not landed: " .. tostring(W.H.M.msg), info(W, 0, 0) end
  return W.tdWorst > 3 and fmt("touched down at %.1f m/s", W.tdWorst) or nil, info(W, W.x, W.z) .. " " .. (W.H.deadList and "found: " .. table.concat(W.H.deadList, ",") or "not noticed") end) end
-- a cruise altitude below the ground: typed wrong on the ground, or left over from a lower place
for _, n in ipairs({ "vtol4", "quad", "airship_small", "pp_vwing" }) do for _, how in ipairs({ "typed", "saved" }) do test("cruise altitude in the ground, " .. how .. " " .. n, function()
  local W = start(Sim.loadCraft(n), { seed = 13 }, { "pad save B 200 60 64" }); if how == "typed" then W.H.cmd("alt -235"); if W.H.C.cruise < 64 then return "took it" end else W.H.C.cruise = 20 end; W.H.cmd("land B"); fly(W, 900); return landed(W, 200, 60), info(W, 200, 60) end) end end
-- the engine check switched off: a stopped engine is not noticed; a false alarm is forgotten, also in a forced landing, and it flies on with all engines; and a restart keeps the switch
for _, n in ipairs({ "hexa", "pp_vquad", "vtol4", "airship_small" }) do
  test("engine check off " .. n, function() local W = start(Sim.loadCraft(n), { seed = 13 }, { "engcheck off", "pad save B 200 60 64", "land B" }); local seen; fly(W, 900, function(W, H) if W.x > 60 and not W.off then W.off = W.T; W.A[1].alive = false end; if W.off and W.T > W.off + 0.4 then W.A[1].alive = true end; seen = seen or H._X.anyDead or H.deadList or H.M.phase == "EMERG" end)
    if not W.off then return "never got there: " .. tostring(W.H.M.msg) end; if seen then return "noticed all the same" end; if not (W.files["/hover_cfg.txt"] or ""):find("noEng") then return "not saved" end; return landed(W, 200, 60), info(W, 200, 60) end)
  for _, em in ipairs({ false, true }) do test("false alarm, then the check off " .. n .. (em and ", forced landing" or ""), function() local W = start(Sim.loadCraft(n), { seed = 14 }, { "pad save B 200 60 64", "land B" }); local k
    fly(W, 900, function(W, H) if W.x > 60 and not k and H.M.phase == "AIR" then k = W.T; local o = H.A[1]; H.lost(o); if em then H.M.phase = "EMERG"; H.M.emT = H.S.t end elseif k and W.T > k + 0.3 and not W.again then W.again = true; H.cmd("engcheck off")
      if H._X.anyDead or H.deadList or H.M.phase ~= "AIR" or H.A[1].health ~= 1 then W.wrong = "not forgotten" end; H.cmd("land B") end; if W.again and (H._X.anyDead or H.M.phase == "EMERG") then W.wrong = "back again" end end)
    if not W.again then return "never got there: " .. tostring(W.H.M.msg) end; return W.wrong or landed(W, 200, 60), info(W, 200, 60) end) end
end
-- a slow wing (Vs about 12 m/s, 98 sails) with one strong pusher: it must hold the speed that suits the wing, not run away, slow down in time and land on the pad
local function vwing(o) local c = Sim.loadCraft("pp_vwing"); local W = start(c, o, { "pad save B 0 -600 64", "land B" }); local vm, ym, past, wing = 0, 0, 0, false
  fly(W, 260, function(W, H) vm = max(vm, sqrt(W.v[1] ^ 2 + W.v[3] ^ 2)); ym = max(ym, W.y - 64); past = max(past, -600 - W.z); wing = wing or H._X.winged and H.S.wb == 1 end)
  local bad = landed(W, 0, -600, o.lim or 2, o.vtd or 2) or not wing and "never flew on the wing" or vm > 22 and fmt("ran away to %.0f m/s", vm) or ym > 60 and fmt("climbed to %.0f m", ym) or past > 25 and fmt("%.0f m past the pad", past)
  return bad, info(W, 0, -600) .. fmt(", top speed %.1f, highest %.0f, past the pad %.0f m", vm, ym, past) end
for _, e in ipairs({ { "nominal" }, { "mass +10 %, thrust -8 %", mass = 1.1, thrustAll = 0.92 }, { "wing 15 % stronger", wing = 1.15 }, { "wing 15 % weaker, mass +10 %", wing = 0.85, mass = 1.1 }, { "wind 2 and gusts", wind = { 2, 0 }, gust = 1, vtd = 2.7 }, { "head wind 2 and gusts", wind = { 0, 2 }, gust = 1, vtd = 2.7 }, { "server lag 0.3 s", skip = 5, skipP = 0.12, clock = "ticks" }, { "all at once", mass = 1.1, thrustAll = 0.92, wind = { 0, -2 }, gust = 1, skip = 5, skipP = 0.12, clock = "ticks", lim = 3, vtd = 2.7 } }) do
  for seed = 1, 3 do test("slow wing, pusher " .. e[1] .. " " .. seed, function() local o = Sim.copy(e); o[1] = nil; o.seed = seed; return vwing(o) end) end end
-- a lift engine dies in a hover: every lift engine, from 25 and 60 m. { craft, engines, limit m/s, limit degrees } = lands softly; share = at most this share of the speed with all engines off (25 m, 60 m)
local function drop(n, k, hh, o) local W = start(Sim.loadCraft(n), o or { seed = 14 }, { "takeoff " .. hh }); local t0
  for i = 1, 500 * 20 do Sim.tick(W); if not t0 and W.H.M.phase == "AIR" and W.y - W.gear > 62.5 + hh and abs(W.v[2]) < 0.6 then t0 = W.T; for q, e in ipairs(W.A) do if not k or q == k then e.alive = false end end end; if t0 and W.td or W.crash then break end end
  return W.td and W.td.v or 99, W.td and W.td.tilt or 180, W, t0 end
local OFF = {}
for _, e in ipairs({ { "pp_vquad", { 1, 2, 3, 4 }, 2, 6 }, { "pp_pquad", { 1, 2, 3, 4 }, 1.5, 10 }, { "vtol4", { 1, 2, 3, 4 }, 2.5, 8 }, { "quad_vec", { 1, 2, 3, 4 }, 2.5, 6 }, { "pp_vwing", { 1, 2, 3, 4 }, 3, 8 },      -- quad_vec, vtol4: two jets with 5 blocks of free room give half their power, the last metre is a small drop
  { "quad", { 1, 2, 3, 4 }, share = { 0.85, 0.7 } }, { "tiltrotor", { 1, 2 }, share = { 0.95, 0.9 } }, { "tiltrotor", { 3 }, share = { 0.85, 0.4 } } }) do      -- quad: two rotors carry 96 % of the weight and it has to spin first; tiltrotor: with one side rotor nothing can hold it, without the tail it hangs nose up
  for _, k in ipairs(e[2]) do for hi, hh in ipairs({ 25, 60 }) do test("engine out in a hover " .. e[1] .. " no " .. k .. " from " .. hh .. " m", function()
    local v, tilt, W, t0 = drop(e[1], k, hh); local key = e[1] .. hh; OFF[key] = OFF[key] or drop(e[1], nil, hh); local v0 = OFF[key]
    local what = fmt("down after %.0f s at %.1f m/s, tilt %.0f (all engines off: %.1f m/s)", (W.T - (t0 or 0)) / 20, v, tilt, v0)
    return (v > (e[3] or e.share[hi] * v0) or tilt > (e[4] or 180)) and what or nil, what end) end end end
for _, e in ipairs({ { "quad_vec", 4 }, { "heli_coax", 2 }, { "hexa", 6 }, { "pp_vquad", 4 }, { "scout_heli", 2 }, { "scout_heli", 4, 4 }, { "heli_cyclic", 2, 2 } }) do for k = e[3] or 1, e[2] do test("engine out on the way " .. e[1] .. " no " .. k, function()      -- 25 m up, at full speed (open: scout_heli without its nose rotor, no 3: only its pushers hold the nose then, and they drive it to and fro)
  local W = start(Sim.loadCraft(e[1]), { seed = 14 }, { "pad save B 900 0 64", "alt 89", "land B" }); fly(W, 200, function(W) return W.x > 350 end); if W.x <= 350 or W.crash then return "never got there: " .. tostring(W.crash) end
  W.A[k].alive = false; fly(W, 200); if W.crash then return "CRASH " .. W.crash end; if W.H.M.phase ~= "PARKED" then return "still in the air: " .. W.H.M.phase end
  return W.tdWorst > 4 and fmt("touched down at %.1f m/s", W.tdWorst) or nil, fmt("down %.0f m further on, %.1f m/s, tilt max %.0f", W.x - 350, W.tdWorst, W.maxTilt) end) end end
for _, e in ipairs({ { "pp_vquad", { 1, 2, 3, 4 } }, { "pp_pquad", { 2, 3, 4 } }, { "vtol4", { 1, 4 } }, { "quad_vec", { 1, 2, 3, 4 } } }) do for _, k in ipairs(e[2]) do test("engine out, wrong numbers " .. e[1] .. " no " .. k, function()
  local v, tilt = drop(e[1], k, 25, { seed = 4, mass = 1.1, thrustAll = 0.92, tau = 1.25, com = { f = 0.15, r = 0.1, u = 0.1 }, live = true, omFrame = "body" }); local what = fmt("down at %.1f m/s, tilt %.0f", v, tilt); return (v > 3.9 or tilt > 22) and what or nil, what end) end end      -- (3.2 to 3.8 m/s over 20 seeds)
-- the winged one turns round and round then: other seeds than the one above (the old core stayed up for ever in 4 of 64, and once came down with 6.9 m/s)
for k = 1, 4 do test("engine out in a hover, 4 seeds pp_vwing no " .. k, function() local vm = 0; for seed = 1, 4 do local v, tilt = drop("pp_vwing", k, seed % 2 == 0 and 25 or 60, { seed = seed }); vm = max(vm, v); if v > 3.2 or tilt > 12 then return fmt("seed %d: down at %.1f m/s, tilt %.0f", seed, v, tilt) end end; return nil, fmt("at most %.1f m/s", vm) end) end
-- and then it stays where it came down: in the game one slid 74 m over the grass, in the simulator they ran off with their legs on the ground
for _, e in ipairs({ { "pp_vlow", 4 }, { "pp_vhexa", 6 }, { "pp_vquad", 4 } }) do for k = 1, e[2] do test("engine out, stays where it lands " .. e[1] .. " no " .. k, function()
  local W, far = nil, 0; for seed = 1, 2 do W = start(Sim.loadCraft(e[1]), { seed = seed }, { "takeoff 25" }); local cut, tx, tz
    for i = 1, 170 * 20 do Sim.tick(W); if i == 60 * 20 then W.A[k].alive = false; cut = i; W.td = nil end; if cut and W.td and not tx then tx, tz = W.td.x, W.td.z end; if W.crash or cut and i > cut + 60 and W.H.M.phase == "PARKED" then break end end
    if W.crash then return "CRASH " .. W.crash .. " seed " .. seed end; if W.H.M.phase ~= "PARKED" then return "not landed" end
    for _ = 1, 100 do Sim.tick(W) end; far = max(far, tx and sqrt((W.x - tx) ^ 2 + (W.z - tz) ^ 2) or 99) end
  return far > 6 and fmt("%.0f m from the first touch", far) or nil, fmt("%.1f m from the first touch", far) end) end end
for _, n in ipairs({ "pp_vquad", "pp_pquad", "quad_vec", "vtol4" }) do test("gusts are no dead lift engine " .. n, function()
  for seed = 1, 3 do local W = start(Sim.loadCraft(n), { seed = seed, wind = { 2, -1 }, gust = 2 }, { "takeoff 15" }); fly(W, 90); if W.crash then return "CRASH " .. W.crash end; if W.H.deadList or W.H._X.anyDead then return "took " .. table.concat(W.H.deadList or { "one" }, ",") .. " for dead" end end; return nil, "3 x 90 s" end) end
for _, q in ipairs({ { "quad", "ONE LIFT ENGINE" }, { "tiltrotor", "LEFT OR RIGHT" }, { "heli_tail", "THE LIFT ENGINE" }, { "hexa" }, { "pp_vquad" }, { "pp_pquad" } }) do test("says whether a lift engine is spare " .. q[1], function()
  local W = start(Sim.loadCraft(q[1]), {}, { "check" }); local m = W.H.M.msg; local got = m:find("NO SPARE LIFT", 1, true); return (not q[2] == (got ~= nil) or q[2] and not m:find(q[2], 1, true)) and m or nil, m end) end
-- aircraft of real players (schematics, translated by suite/app; mass and places from there)
for _, q in ipairs({ { "real_copta", 260 }, { "real_orca", 700 } }) do test("player's craft " .. q[1], function() local W = start(Sim.loadCraft(q[1]), { seed = 3 }, { "pad save B 60 20 64", "land B" }); fly(W, q[2]); return landed(W, 60, 20, 3), info(W, 60, 20) end) end
for _, q in ipairs({ { "real_rin", "WOULD SPIN" }, { "real_ari", "ONE WAY" } }) do test("player's craft refused with the right reason " .. q[1], function() local W = start(Sim.loadCraft(q[1]), { seed = 3 }, { "takeoff" }); fly(W, 10); return (W.flew or not (W.H.M.refused or ""):find(q[2])) and "no: " .. tostring(W.H.M.refused) or nil, W.H.M.refused end) end
for b, ax in ipairs({ { { 0, -1 }, { -1, 0 } }, { { 1, 0 }, { 0, 1 } }, { { 0, 1 }, { -1, 0 } }, { { -1, 0 }, { 0, 1 } } }) do test("nozzle directions found wrong " .. b, function()      -- happened in the real game (pp_vquad flew away): it must notice, put them straight and land by leaning
  local W = start(Sim.loadCraft("pp_vquad"), { seed = 3, hdg = 254 }, { "takeoff" }); local H, done, far = W.H, false, 0
  fly(W, 150, function(W) if not done and H.K.vax and H.K.vax[2] then done = true; H.K.vax = { ax[1], ax[2] }; H.setVax(true); H.recap(true) end; far = math.max(far, math.sqrt(W.x ^ 2 + W.z ^ 2)); if W.T == 1800 then H.cmd("land") end end)
  return W.crash or H.M.phase ~= "PARKED" and "not landed: " .. tostring(H.M.msg) or far > 40 and fmt("flew %.0f m away", far) or nil, fmt("at most %.0f m away", far) end) end
-- it took off from a hill and hovers quite still over the valley, just as high as the hill: the computer restarts. It took itself for parked and let go
for _, n in ipairs({ "quad", "vtol4", "tiltrotor", "scout_heli", "airship_small" }) do for _, up in ipairs({ true, false }) do test("restart at the height of the hill it came from " .. n .. (up and "" or ", landed in the valley"), function()
  local W = start(Sim.loadCraft(n), { seed = 5, ground = 104, terrain = function(x) return x > 25 and 64 or 104 end }, { "takeoff 12" }); fly(W, 90); W.H.cmd("goto 120 0"); fly(W, 240); local y = W.H._X.gy0
  if up then W.H.cmd(fmt("alt %.1f", y)); fly(W, 90); W.H.cmd("hover"); fly(W, 60); if W.crash then return "CRASH " .. W.crash end; W.y = y; W.v[1], W.v[2], W.v[3] = 0, 0, 0; W.H.S.y = y else W.H.cmd("land"); fly(W, 200); if W.H.M.phase ~= "PARKED" then return "not landed: " .. tostring(W.H.M.msg) end end
  Sim.reboot(W, 0.6, up); fly(W, 25); local p = W.H.M.phase; if W.crash then return "CRASH " .. W.crash end
  return (up and p ~= "AIR" or not up and p ~= "PARKED") and "phase " .. p .. " " .. tostring(W.H.M.msg) or nil, p end) end end
test("a new place in fast flight is not flying away", function()
  for seed = 1, 4 do local W = start(Sim.loadCraft("pp_vwing"), { seed = seed }, { "takeoff 15" }); fly(W, 90); W.H.cmd("goto 900 0"); fly(W, 45); W.H.cmd("goto -900 " .. seed * 100); fly(W, 40)
    for _, m in ipairs(W.H.msgs) do if m.s:find("STAY STRAIGHT") then return m.s end end; if W.crash or W.H.M.mode ~= "GOTO" then return tostring(W.crash or W.H.M.msg) end end end)
test("refuses one shaft for four rotors", function() local W = start(Sim.loadCraft("copta_coupled"), {}, { "takeoff" }); fly(W, 10); return (W.flew or not W.H.M.refused) and "it took off" or nil, W.H.M.refused end)
test("refuses too heavy", function() local c = Sim.loadCraft("quad"); c.mass = c.mass * 4; local W = start(c, {}, { "takeoff" }); fly(W, 10); return (W.flew or not (W.H.M.refused or ""):find("TOO HEAVY")) and "no refusal" or nil, W.H.M.refused end)
test("heavier than the file says: found in the run-up", function() local W = start(Sim.loadCraft("quad"), { mass = 4 }, { "takeoff" }); fly(W, 40); return (W.flew or W.crash or W.H.M.phase ~= "PARKED") and "no refusal" or nil, W.H.M.refused end)
test("tanks that fill up in flight are not running out", function() local r = {}
  -- { capacity, burns, flows in, s between gushes, supply from, supply until, warning wanted }: all per second
  for i, q in ipairs({ { 1000, 20, 20, 0 }, { 1000, 20, 21, 17 }, { 1000, 20, 21, 21 }, { 4000, 20, 25, 90 }, { 1000, 20, 25, 0, 15 }, { 9000, 20, 0, 0, 0, 0, 1 }, { 9000, 20, 20, 0, 0, 200, 1 }, { 9000, 20, 22, 25, 0, 200, 1 }, { 9000, 20, 8, 15, 0, 1e9, 1 } }) do
    local W = start(Sim.loadCraft("quad"), {}, { "takeoff 8" }); local H = W.H; fly(W, 90, function() return H.M.phase == "AIR" end); if H.M.phase ~= "AIR" then return "not flying" end
    H.S.fuel = nil; local v, g, t0, at = q[1], 0, H.S.t, nil
    for n = 0, 700 do local t = n * 2; H.S.t = t0 + t; v = v - q[2] * 2; if t >= (q[5] or 0) and t < (q[6] or 1e9) then g = g + q[3] * 2; if t % math.max(q[4], 2) < 2 then v, g = v + g, 0 end end; v = max(0, min(q[1], v)); H.fuelIn(v, q[1])
      if H.S.fuel.endur and H.S.fuel.endur < 200 and v > 0 then at = t; break end; if v <= 0 then at = at or -1; break end end
    r[#r + 1] = at and fmt("%d: at %d s with %d s left", i, at, v / q[2]) or i .. ": none"
    if q[7] and not (at and at > 0 and v / q[2] > 60) or not q[7] and at then r.bad = "case " .. i .. " wrong: " .. r[#r] end end
  return r.bad, table.concat(r, ", ") end)
test("refuses nose heavy", function() local c = Sim.loadCraft("quad"); for _, a in ipairs(c.act) do a.pos.f = a.pos.f - 4.5 end; local W = start(c, {}, { "takeoff" }); fly(W, 10); return (W.flew or not (W.H.M.refused or ""):find("HEAVY")) and "no refusal" or nil, W.H.M.refused end)
for _, f in ipairs({ { "pp_pquad", { sideN = true, sideT = true } }, { "pp_pquad", { sideT = true } }, { "scout_heli", { engR = true, engL = true } }, { "scout_heli", { engL = true } } }) do test("finds reversed motors " .. f[1], function() local c = Sim.loadCraft(f[1]); local W = start(c, { flip = f[2] }, { "pad save B 60 20 64", "land B" }); fly(W, 240); return landed(W, 60, 20), info(W, 60, 20) end) end
for _, v in ipairs({ 1, -1 }) do test("finds the nozzle axes " .. v, function() local W = start(Sim.loadCraft("pp_vquad"), { vmap = { { 0, v, 0 }, { v, 0, 0 } } }, { "pad save B 60 20 64", "land B" }); fly(W, 240); return landed(W, 60, 20), info(W, 60, 20) end) end
for _, n in ipairs({ "pp_vquad", "vtol4", "quad_vec" }) do test("engine wrongly thought dead, nozzles off " .. n, function()      -- the forced landing must come down, not up
  local W = start(Sim.loadCraft(n), { seed = 5 }, { "takeoff 20" }); local H = W.H; fly(W, 90, function(W, H) return H.M.phase == "AIR" and W.y > 64 + W.gear + 18 end); H.nozzlesOff("TEST"); fly(W, 3); local y = W.y; H.lost(H.A[1]); local top = y
  fly(W, 240, function(W) top = math.max(top, W.y); return W.crash or W.H.M.phase == "PARKED" end)
  if top > y + 4 then return fmt("climbed %.0f m", top - y) end; if W.H.M.phase ~= "PARKED" and not W.crash then return fmt("still in the air at %.0f m", W.y - 64) end
  return nil, fmt("down after %.0f s%s", W.T / 20, W.crash and " (hard: " .. W.crash .. ")" or "") end) end
test("second flight needs no test movements", function() local W = start(Sim.loadCraft("pp_pquad"), {}, { "takeoff 8" }); fly(W, 90, function(W, H) return H.M.phase == "AIR" and W.T > 400 end); W.H.cmd("land"); fly(W, 60); local tn; W.H.cmd("takeoff 8"); W.flew = nil; local t0 = W.T; fly(W, 25, function(W, H) if H.M.phase == "TUNE" then tn = true end; return H.M.phase == "AIR" and W.T > t0 + 100 end); if tn then return "tested again" end; if W.H.M.phase ~= "AIR" then return "not flying: " .. tostring(W.H.M.msg) end; W.H.cmd("land"); fly(W, 60); return W.H.M.phase ~= "PARKED" and "not landed" or W.crash, info(W, 0, 0) end)
-- craft nobody has thought of: never crash one that was accepted; refuse only what cannot fly
-- a slow server whose ticks take another time every time: what the first flight measures is the same as at 20 ticks a second
test("changing TPS: it learns the same", function() local got = {}
  for i = 1, 2 do local o = { seed = 5, mass = 1.1, thrustAll = 0.92, tau = 1.25, jitter = 0 }; local W = start(Sim.loadCraft("quad"), o, { "pad save B 80 30 64", "land B" }); local r = 7
    fly(W, 200, function() if i == 2 then r = r * 16807 % 2147483647; o.pace = 0.15 + 0.85 * r / 2147483647 end end); local e = landed(W, 80, 30); if e then return e end
    local K = W.H.K; got[i] = fmt("%.4f %.4f %.4f %.4f %.4f %.4f", K.kF, K.tauK, K.eta[1], K.eta[2], K.eta[3], K.delay or 0); if i == 2 and not (W.H.rt(100) > 120) then return "times are not real time: " .. W.H.rt(100) end end
  if got[1] ~= got[2] then return got[1] .. " / " .. got[2] end end)
-- MANUAL: up, onto the wings, a 90 degree turn, let go, stop, down onto ground nobody knows the height of
local function first(n, o) local W = start(Sim.loadCraft(n), o or { seed = 11 }, { "terr off", "takeoff 12" }); local H = W.H
  local function run(t, f) for _ = 1, t * 20 do Sim.tick(W); if W.crash then return "CRASH " .. W.crash end; if H.lastErr then return "program error " .. tostring(H.lastErr) end; if f and f() then return end end; if f then return "takes too long" end end
  local e = run(90, function() return H.M.phase == "AIR" and H.M.mode == "HOLD" and H.K.tuned end); if e then return W, H, run, "first flight: " .. e end
  H.cmd("land"); e = run(120, function() return H.M.phase == "PARKED" end); return W, H, run, e and "first landing: " .. e end
local function turned(H, h) return (H.S.hdg - h + 180) % 360 - 180 end
for _, n in ipairs({ "vtol4", "tiltrotor", "pp_vwing", "pp_vquad", "pp_vhexa", "quad", "scout_heli", "heli_tail" }) do test("manual " .. n, function()
  local W, H, run, e = first(n); if e then return e end; local M, S = H.M, H.S
  if not H.cmd("man 1 0 0") then return "takes off without the switch" end; H.cmd("man on"); H.cmd("man 1 0 0"); e = run(40, function() return M.mode == "MAN" end); if e then return "takeoff: " .. e end
  H.cmd("man 1 0 0"); e = run(6); if e then return e end; H.cmd("man 0 0 0"); e = run(4); if e then return e end; local y = S.y; H.cmd("man 0 0 1"); e = run(25); if e then return e end; H.cmd("man 0 0 0"); e = run(12); if e then return e end
  local v = S.gs; if v < (n == "vtol4" and 30 or n == "heli_tail" and 6 or 9) then return fmt("only %.1f m/s", v) end; if abs(S.y - y) > 3 then return fmt("height not kept: %+.1f", S.y - y) end
  local h = S.hdg; H.cmd("man 0 1 0"); e = run(60, function() return turned(H, h) > 85 end); if e then return "turn: " .. e end; H.cmd("man 0 0 0"); e = run(10); if e then return e end; local d = turned(H, h); if d < 70 or d > 130 then return fmt("turned %.0f", d) end; if abs(S.y - y) > 4 then return "height lost in the turn" end
  H.cmd("man 0 0 -1"); e = run(60, function() return M.man.sp <= 0 end); if e then return "slowing down: " .. e end; H.cmd("man 0 0 0"); M.man.sp = 0; e = run(20); if e then return e end; if S.gs > 1.2 then return fmt("does not stand still: %.1f", S.gs) end
  H.cmd("man -0.6 0 0"); e = run(150, function() return M.phase == "PARKED" end); if e then return "landing: " .. e end; if S.tilt > 12 then return "lies on its side" end; return nil, fmt("%.0f m/s", v) end) end
-- the same by STICK: it hopped about on its legs until it tipped, because nobody knew where the ground was
for _, n in ipairs({ "vtol4", "tiltrotor", "pp_vwing", "airship_big", "airship_small", "quad" }) do test("stick down onto unknown ground " .. n, function()
  local W, H, run, e = first(n); if e and not e:find("landing") then return e end; if e then return e end; H.cmd("takeoff 12"); e = run(90, function() return H.M.phase == "AIR" end); if e then return e end
  H.cmd("stick on"); H.cmd("stick 1 0 0 0"); e = run(14); if e then return e end; H.cmd("stick 0 0 0 0"); e = run(15); if e then return e end; H.cmd("stick 0 0 -1 0"); e = run(200, function() return H.M.phase == "PARKED" end); return e and "down: " .. e end) end
test("manual: takes over from a trip and gives it back", function() local W, H, run, e = first("vtol4"); if e then return e end; local M = H.M
  H.cmd("pad save FAR 900 0 64"); H.cmd("land FAR"); e = run(60, function() return M.mode == "GOTO" and H.S.gs > 12 end); if e then return e end; local v = H.S.gs; H.cmd("man on"); if M.mode ~= "MAN" or abs(M.man.sp - v) > 3 then return "speed not taken over" end
  H.cmd("man 0 -1 0"); e = run(5); if e then return e end; H.cmd("man off"); if M.mode ~= "GOTO" or M.tname ~= "FAR" then return "the trip is gone" end; e = run(260, function() return M.phase == "PARKED" end); return e or landed(W, 900, 0, 3) end)
-- the same on airships: up, ahead, round, let go, back down to standing, and the nose stays where it was put
for _, q in ipairs({ { "pp_airship", 0.25 }, { "airship_small", 2 }, { "airship_big", 6.5 }, { "real_orca", 5 } }) do for _, wind in ipairs({ false, true }) do local n = q[1]; if not (wind and n == "pp_airship") then test("manual airship " .. n .. (wind and ", wind" or ""), function()
  local W, H, run, e = first(n, { seed = 11, gust = wind and 0.6 or nil, wind = wind and { 1, 0.5 } or nil }); if e then return e end; local M, S = H.M, H.S
  H.cmd("man on"); H.cmd("man 1 0 0"); e = run(120, function() return M.mode == "MAN" end); if e then return "takeoff: " .. e end; H.cmd("man 1 0 0"); e = run(12); if e then return e end
  local y1 = S.y; H.cmd("man 0 0 0"); e = run(20); if e then return e end; if S.y < y1 - 1 or S.y > y1 + 7 then return fmt("let go of S: %+.1f m", S.y - y1) end
  H.cmd("man 0 0 1"); e = run(15); if e then return e end; H.cmd("man 0 0 0"); e = run(5); if e then return e end; local v = S.gs; if v < q[2] - (wind and 1.2 or 0) then return fmt("only %.1f m/s", v) end
  local h = S.hdg; H.cmd("man 0 1 0"); e = run(30, function() return turned(H, h) > 60 end); if e then return "turn: " .. e end; h = S.hdg; H.cmd("man 0 0 0"); e = run(15); if e then return e end; if turned(H, h) < -5 or turned(H, h) > 30 then return fmt("let go of D: %+.0f degrees", turned(H, h)) end
  H.held.space = true; e = run(1); H.held.space = nil; if e then return e end; if M.man.sp ~= 0 then return "SPACE does not stop it" end; e = run(60); if e then return e end
  local fx, fz = S.F[1], S.F[3]; if abs(S.vx * fx + S.vz * fz) > (wind and 1.5 or 0.8) then return fmt("does not stand still: %.1f", S.gs) end; h = S.hdg; e = run(40); if e then return e end; if abs(turned(H, h)) > 6 then return fmt("the nose moved by itself: %.0f", turned(H, h)) end
  H.cmd("man -1 0 0"); e = run(200, function() return M.phase == "PARKED" end); if e then return "landing: " .. e end; if W.tdWorst > 1.6 then return fmt("touched down at %.1f m/s", W.tdWorst) end; return nil, fmt("%.1f m/s", v) end) end end end
test("manual: not with a failed engine", function() local W, H, run, e = first("airship_small"); if e then return e end; H.cmd("takeoff 12"); e = run(60, function() return H.M.phase == "AIR" end); if e then return e end; H._X.anyDead = true; if not tostring(H.cmd("man on")):find("FAILED") then return "taken with a failed engine" end end)
-- the Linked Typewriter: a short touch does nothing, a held key takes over, and the keys work through the router
for _, n in ipairs({ "vtol4", "airship_big" }) do test("manual from the seat " .. n, function() local W, H, run, e = first(n); if e then return e end; local M, X = H.M, H._X; local down, gone = {}, false; local E = W.env
  E.keys = { getName = function(k) return k end }; H.craft.typewriter = { 1, 2, 3 }; H.PR = { wrap = function(x, y, z) if gone then return nil end; return x == 1 and y == 2 and z == 3 and { getPressedKeyCodes = function() if gone then error("gone") end; return down end } or nil end }
  local co = coroutine.create(H.keyLoop); local nap = E.sleep; local function step() E.sleep = function(s) coroutine.yield() end; local ok, m = coroutine.resume(co); E.sleep = nap; assert(ok, m) end
  local function go(t, f) return run(t, function() step(); return f and f() end) end
  H.cmd("takeoff 12"); e = go(60, function() return M.phase == "AIR" end); if e then return e end; down = { "d" }; for _ = 1, 4 do Sim.tick(W); step() end; down = {}; go(1); if M.mode == "MAN" then return "a short touch took it over" end
  down = { "x", "leftShift" }; go(2); if M.mode == "MAN" then return "a wrong key took it over" end; local h = H.S.hdg; down = { "d" }; go(X.ship and 7 or 3); if M.mode ~= "MAN" then return "a held key does not take it over" end; if turned(H, h) < 5 then return "does not turn" end
  down = { "r" }; go(10); if H.S.gs < (X.ship and 3 or 6) then return "R does not speed it up" end; gone = true; go(2); if M.man.v ~= 0 then return "a key is stuck after the typewriter broke" end; gone = false; down = { "space" }; go(30); if H.S.gs > 1.5 then return fmt("SPACE does not stop it (%.1f)", H.S.gs) end end) end
-- runways: rolling takeoff, round, down on the glide path, touchdown and stop on it; also craft whose jets do not lift them off the ground
local function rwy(n, lift, o, len, f) local c = Sim.loadCraft(n); c.wheels = 4; for _, a in ipairs(c.act) do if (a.dir.u or 0) > 0.7 then a.max = a.max * lift end end
  local W = start(c, o, { "terr off" }); local H = W.H; local M = H.M; local function run(t, g) for _ = 1, t * 20 do Sim.tick(W); if W.crash then return "CRASH " .. W.crash .. " " .. tostring(M.leg) end; if H.lastErr then return "program error " .. tostring(H.lastErr) end; if g and g() then return end end; if g then return "takes too long: " .. tostring(M.msg) end end
  local e; if lift > 0.6 then H.cmd("takeoff 12"); e = run(90, function() return M.phase == "AIR" and M.mode == "HOLD" and H.K.tuned end); if e then return e end; H.cmd("land"); e = run(120, function() return M.phase == "PARKED" end); if e then return e end end
  e = H.cmd("rwy MAIN save " .. len); if e then return e end; if f then return f(W, H, run) end; e = H.cmd("rwy MAIN takeoff"); if e then return e end
  e = run(120, function() return M.phase == "AIR" and M.mode ~= "RWY" and H.K.tuned end); if e then return "takeoff: " .. e end; e = run(5) or H.cmd("rwy MAIN land"); if e then return e end
  e = run(600, function() if o.dark and M.leg == "FINAL" and H.S.y < 88 and not W.was then W.was = true; Sim.reboot(W, 1, true) end; H = W.H; M = H.M; return M.phase == "PARKED" and M.booted end); if e then return "landing: " .. e end
  local u, b = H.rwAt(H.pads.MAIN); if u < 0 or u > len then return fmt("stopped at %.0f m of %d", u, len) end; if abs(b) > 6 then return fmt("%.1f m beside the middle", b) end; if W.td.v > 2 then return fmt("touched down at %.1f m/s", W.td.v) end; return nil, fmt("stopped at %.0f m, %.1f beside, %.1f m/s down", u, b, W.td.v) end
for i, q in ipairs({ { "vtol4", 1 }, { "vtol4", 0.5 }, { "vtol4", 0.4 }, { "vtol4", 0.35 }, { "pp_vwing", 1 }, { "pp_vwing", 0.5 }, { "pp_vwing", 0.4 }, { "pp_vwing", 0.3 } }) do
  test(fmt("runway %s, lift %d %%", q[1], q[2] * 100), function() return rwy(q[1], q[2], { seed = i }, 400) end); test(fmt("runway %s, lift %d %%, wind", q[1], q[2] * 100), function() return rwy(q[1], q[2], { seed = i + 20, wind = { 3, 1 }, gust = 0.5 }, 400) end) end
test("runway: computer restarts on the final", function() return rwy("vtol4", 1, { seed = 3, dark = true }, 400) end)
-- an engine that is dead while it rolls: nobody notices a lift engine there, it idles
for _, q in ipairs({ { "push", "stops" }, { "fl" }, { "fr" }, { "bl" }, { "br" } }) do test("runway: engine " .. q[1] .. " dies in the roll", function() return rwy("vtol4", 1, { seed = 3 }, 900, function(W, H, run) local e = H.cmd("rwy MAIN takeoff"); if e then return e end
  e = run(60, function() return H.S.gs > 6 end); if e then return e end; W.by[q[1]].alive = false; if not q[2] then e = run(40, function() return H._X.anyDead end); if e then return "not noticed: " .. e end end
  e = run(200, function() return H.M.phase == "PARKED" end); if e then return e end; if q[2] and H.rwAt(H.pads.MAIN) > 400 then return "rolled on for " .. H.rwAt(H.pads.MAIN) end end) end) end
test("runway: too short, askew, no wheels", function() return rwy("vtol4", 1, { seed = 3 }, 35, function(W, H, run) if not tostring(H.cmd("rwy MAIN takeoff")):find("TOO SHORT") then return "too short is taken" end; if H.M.phase ~= "PARKED" then return "not parked" end
  H.pads.MAIN.len = 400; H.pads.MAIN.hdg = (H.pads.MAIN.hdg + 40) % 360; if not tostring(H.cmd("rwy MAIN takeoff")):find("NOSE") then return "askew is taken" end; H.craft.wheels = nil; if not tostring(H.cmd("rwy MAIN takeoff")):find("CANNOT ROLL") then return "without wheels" end end) end)
-- airports, glideslope, stops, taxiing, override
local function apt(n, o, lift, f) return rwy(n, lift or 1, o or { seed = 3 }, 900, function(W, H, run) H.pads.MAIN = nil; H.cmd("rwy CITY add 900"); return f(W, H, run, H.M, H.aptL("CITY", true)[1]) end) end
test("airport: names, sides, ends", function() return apt("vtol4", nil, 1, function(W, H, run, M, n) local p = H.pads[n]; if not n or not n:match("^CITY/%d%d$") then return "name " .. tostring(n) end
  local function add(dx) H.pads["CITY/X" .. dx] = { x = p.x + dx * math.cos(math.rad(p.hdg)), z = p.z + dx * math.sin(math.rad(p.hdg)), y = p.y, hdg = p.hdg, len = 600 } end; add(100); H.rwNames("CITY"); local num = n:match("%d%d"); if not H.pads["CITY/" .. num .. "L"] or not H.pads["CITY/" .. num .. "R"] or H.pads["CITY/" .. num .. "R"].len ~= 600 then return "not left and right: " .. table.concat(H.aptL("CITY", true), " ") end
  add(-100); H.rwNames("CITY"); if H.pads["CITY/" .. num .. "C"] == nil or H.pads["CITY/" .. num .. "C"].len ~= 900 then return "the middle one is not C" end
  local L = H.rwEnds("CITY"); if #L ~= 6 then return #L .. " ends" end; H.cmd("rwy CITY/" .. num .. "C way " .. num .. "C"); if #H.rwEnds("CITY") ~= 5 then return "one way does not count" end
  local a, b = H.rwEnd("CITY/" .. num .. "L", 1), H.rwEnd("CITY/" .. num .. "L", 2); if a.name:sub(-1) ~= "L" or b.name:sub(-1) ~= "R" then return "from behind the left one is the right one: " .. a.name .. " " .. b.name end end) end)
test("airport: a pad that is taken", function() local c = Sim.loadCraft("quad"); local W = start(c, { seed = 5 }, { "terr off" }); local H = W.H; H.pads["CITY/P1"] = { x = 60, z = 0, y = 64 }; H.pads["CITY/P2"] = { x = 90, z = 0, y = 64 }; H.link = { busy = function(x) return x == 60 and "OTHER" or nil end, ready = function() return true end }; H.gate, H.avoid = nil, nil
  local e = H.cmd("land CITY"); if e then return e end; W.flew = nil; fly(W, 200); return landed(W, 90, 0) end)
for i, q in ipairs({ { "vtol4", 3 }, { "vtol4", 6 }, { "pp_vwing", 3 }, { "pp_vwing", 8 }, { "pp_vwing", 12 }, { "pp_vwing", 15 } }) do test(fmt("glideslope %s %d degrees", q[1], q[2]), function() return apt(q[1], { seed = i }, 1, function(W, H, run, M, n)
  local e = H.cmd("rwy " .. n .. " slope " .. q[2]); if e then return e end; e = H.cmd("rwy CITY takeoff") or run(120, function() return M.phase == "AIR" and M.mode ~= "RWY" end) or run(5) or H.cmd("rwy CITY land"); if e then return e end
  local s, k = 0, 0; e = run(600, function() if H.M.leg == "FINAL" and H.M.rw and H._X.rwOn then local h = H.S.y - H.M.rw.y - H._X.gear; if h > 8 and h < 22 and H.S.vy < 0 then s, k = s + math.deg(math.atan(-H.S.vy / math.max(H.S.gs, 1))), k + 1 end end; return M.phase == "PARKED" end); if e then return e end
  if k < 5 then return "no slope seen" end; s = s / k; if abs(s - q[2]) > 0.25 * q[2] + 0.5 then return fmt("flew %.1f degrees", s) end; if W.td.v > 2 then return fmt("touched down at %.1f m/s", W.td.v) end; return nil, fmt("%.1f degrees, %.1f m/s down", s, W.td.v) end) end) end
for i, n in ipairs({ "vtol4", "pp_vwing" }) do
  test("taxi to a pad, and to the runway and off: " .. n, function() return apt(n, { seed = 10 + i }, 1, function(W, H, run, M, rw) local p = H.pads[rw]; local a = math.rad(p.hdg); H.pads["CITY/P1"] = { x = p.x + 80 * math.sin(a) + 60 * math.cos(a), z = p.z - 80 * math.cos(a) + 60 * math.sin(a), y = p.y }; local q = H.pads["CITY/P1"]
    local e = H.cmd("taxi CITY/P1") or run(200, function() return M.phase == "PARKED" end); if e then return e end; local d = math.sqrt((W.x - q.x) ^ 2 + (W.z - q.z) ^ 2); if d > 6 then return fmt("%.0f m beside the pad: %s", d, tostring(M.msg)) end
    e = H.cmd("taxi CITY takeoff") or run(260, function() return M.phase == "AIR" end); if e then return e end; return nil, fmt("%.1f m", d) end) end)
  for _, l in ipairs({ 1, 0.4 }) do test(fmt("route with stops, %s, lift %d %%", n, l * 100), function() return apt(n, { seed = 20 + i }, l, function(W, H, run, M, rw) local S = {}; H.pads["FAR/09"] = { x = 1500, z = -700, y = W.H.S.y - H._X.gear, hdg = 90, len = 900 }
    H.cmd("stay 10"); H.cmd("wp roll FAR"); if l == 1 then H.pads["FAR/P1"] = { x = 1700, z = -500 }; H.cmd("wp land FAR/P1") end; H.cmd("wp roll CITY"); local e = l == 1 and H.cmd("route") or l < 1 and H.cmd("rwy CITY takeoff route"); if e and not tostring(e):find("AFTER") then return e end
    local was; e = run(1500, function() if M.phase == "PARKED" and was and was ~= "PARKED" then S[#S + 1] = fmt("%.0f,%.0f", W.x, W.z) end; was = M.phase; return #S >= #M.route end); if e then return e .. " after " .. table.concat(S, " ") end; run(15); if M.phase ~= "PARKED" then return "flies on after the last stop" end; return nil, table.concat(S, " ") end) end) end end
test("a stop: do not go, go now", function() local c = Sim.loadCraft("quad"); local W = start(c, { seed = 5 }, { "terr off", "pad save A 40 0", "pad save B 0 40", "stay 20", "wp land A", "wp land B" }); local H = W.H; local M = H.M; local function run(t, g) for _ = 1, t * 20 do Sim.tick(W); if W.crash then return "CRASH" end; if g and g() then return end end; if g then return "takes too long: " .. tostring(M.msg) end end
  H.cmd("route"); local e = run(200, function() return M.stay end); if e then return e end; H.cmd("stay off"); run(30); if M.phase ~= "PARKED" then return "goes although told not to" end
  H.cmd("route"); e = run(200, function() return M.stay end); if e then return e end; H.cmd("stay go"); e = run(3, function() return M.phase ~= "PARKED" end); if e then return "does not go: " .. e end; e = run(200, function() return M.phase == "PARKED" end); if e then return e end; return landed(W, 0, 40) end)
test("override: a short runway, twice asked, never by radio", function() return rwy("vtol4", 1, { seed = 3 }, 35, function(W, H, run) local function no(s) local e = H.cmd(s); return tostring(e) end
  H.far = function() return true end; H.cmd("override on"); if not no("rwy MAIN takeoff"):find("TOO SHORT") or H.M.phase ~= "PARKED" then return "goes by radio" end; if no("rwy MAIN takeoff"):find("AGAIN") then return "asks by radio" end; H.far = nil
  H.cmd("override runway off"); no("rwy MAIN takeoff"); if not no("rwy MAIN takeoff"):find("TOO SHORT") then return "SAFE is not safe" end; H.cmd("override runway on")
  if not no("rwy MAIN takeoff"):find("AGAIN = GO") or H.M.phase ~= "PARKED" then return "does not ask" end; local e = H.cmd("rwy MAIN takeoff"); if e then return "does not go: " .. e end; return run(60, function() return H.M.phase == "PARKED" or H.M.phase == "AIR" end) end) end)
test("override: weight at the nose, thin air, low height", function() local c = Sim.loadCraft("quad"); local W = start(c, { seed = 5 }, {}); local H = W.H; local M = H.M; local function run(t, g) for _ = 1, t * 20 do Sim.tick(W); if g and g() then return true end end end; run(1); H.cmd("override on"); H.ceiling = function() return 100 end; H.cmd("terr 300")
  if not tostring(H.cmd("takeoff")):find("AIR TOO THIN.*AGAIN") then return "thin air: " .. tostring(M.msg) end; local e = H.cmd("takeoff"); if e then return e end; if H.lineY() ~= 95 then return "line " .. tostring(H.lineY()) end; run(120, function() return M.phase == "AIR" and M.mode == "HOLD" end); H.cmd("terr off"); H.cmd("alt 90"); run(30)
  if not tostring(H.cmd("alt 66")):find("AGAIN = GO") then return "low: " .. tostring(M.msg) end; if H.cmd("alt 66") then return "low, second time: " .. M.msg end; run(40); if abs(W.y - 66) > 1.5 then return "not low " .. W.y end; H.cmd("override off"); if W.crash then return "CRASH" end
  H.cmd("land"); run(60, function() return M.phase == "PARKED" end); local ck = H.check; H.check = function() local r = ck(); r.ok = false; r.why = "NOSE HEAVY"; return r end; if not tostring(H.cmd("takeoff")):find("NOSE HEAVY$") then return "goes without override" end; H.cmd("override on"); if not tostring(H.cmd("takeoff")):find("AGAIN = GO") then return "no warning" end; if H.cmd("takeoff") then return "does not go" end end)
-- measured by an older version (real clock): the test movements once more, with somebody on board; not when the remote sends it; and then never again
test("measured by an older version: once more", function() local c = Sim.loadCraft("quad"); local W = start(c, { seed = 5 }, { "pad save B 60 0 64", "land B" }); fly(W, 200); local e = landed(W, 60, 0); if e then return e end
  local H = W.H; if not H.K.ck then return "not marked" end; H.K.ck = nil; H.K.eta[1] = 0.6
  local function go(hand) H.touchT = hand and W.wall or nil; W.flew = nil; local t; H.cmd("land HOME"); for _ = 1, 200 * 20 do Sim.tick(W); if W.crash then return "CRASH" end; if H.M.phase == "TUNE" then t = true end; if H.M.phase == "PARKED" and W.flew then break end end; H.cmd("pad save HOME 0 0 64"); return t end
  if go(false) then return "by remote: must not wait for a test" end; if go(true) ~= true then return "not measured again" end; if not H.K.ck or H.K.eta[1] < 0.8 then return "still wrong: " .. H.K.eta[1] end; if go(true) then return "a third time" end end)
for i = 1, tonumber(os.getenv("RANDOM_N") or 96) do test("random " .. i, function()
  local R = Sim.rng(1000 + i); P.reset(); local c = P.random(R); c = Sim.unser(Sim.ser(c))
  local s = c.size.length; local th = {}; for k = 1, #c.act do th[k] = R(0.8, 1.2) * R(0.97, 1.03) end
  local e = R(-1, 1) * 0.02 * s
  local W = start(c, { seed = i, mass = R(0.8, 1.2), thrust = th, lift = R(0.85, 1.15), com = { f = e, r = R(-0.02, 0.02) * s, u = R(-0.02, 0.02) * s }, tau = R(0.8, 1.4), drag = R(0.7, 1.3), jr = R(0.85, 1.2), jp = R(0.85, 1.2), jy = R(0.85, 1.2), live = R() < 0.5, omFrame = R() < 0.3 and "body" or nil }, { "pad save B 60 20 64", "land B" })
  local tw = Sim.oracle(W); local ship = c.kind == "airship"
  fly(W, ship and 900 or 260, function(W, H) return H.M.refused and H.M.phase == "PARKED" end)
  local what = fmt("%s %d m, %d engines, true lift/weight %.2f", c.kind, s, #c.act, tw)
  if W.crash then return "CRASH " .. W.crash, what end
  if W.H.M.refused then
    local r = W.H.M.refused; local fair = tw < 1.1 or r:find("CANNOT TRAVEL") or r:find("CANNOT STEER") or r:find("CANNOT HOLD ITSELF LEVEL") and #c.act <= 4 or r:find("TOO MUCH GAS") or r:find("would hang") and (ship or trueHang(W) > 12)
    return not fair and "refused although it can fly: " .. r or nil, "refused (" .. r:sub(1, 40) .. ") " .. what end
  if W.H.M.weak and tw < 1.1 and W.H.M.phase == "PARKED" and (W.tdWorst or 0) < 2 then return nil, "took off, found itself too heavy and landed again, " .. what end
  return landed(W, 60, 20, ship and 3 or 2.5, 2, 12), what .. ", " .. info(W, 60, 20) end) end

local n, bad = 0, 0
for i, t in ipairs(T) do if (not only or only == "" or t[1]:find(only, 1, true)) and i % shards == shard then
  local ok, e, inf = pcall(t[2]); if not ok then e = "TEST ERROR " .. tostring(e) end; n = n + 1
  if e then bad = bad + 1; print("FAIL " .. t[1] .. ": " .. e .. (inf and " [" .. inf .. "]" or "")) else print("ok   " .. t[1] .. ": " .. tostring(inf)) end
end end
