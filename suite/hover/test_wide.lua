-- wide random search: aircraft of every kind, each with its own mass, lag, lost frames, gusts and uneven ground; fly to a pad 50-160 m away, hold, land.
-- luajit test_wide.lua shard shards core|- set from to     set: named (craft/), old (mkcraft's random ones), wild, or one kind of mkwild.lua     (test.sh wide runs a fixed choice and counts)
local HERE = (arg[0]:match("^(.*/)") or "./"); local sv = arg; arg = { [0] = HERE .. "x.lua" }; local Sim, P = dofile(HERE .. "sim.lua"), dofile(HERE .. "mkcraft.lua"); arg = sv; dofile(HERE .. "mkwild.lua")(P)
local shard, shards = tonumber(arg[1]), tonumber(arg[2]); if arg[3] ~= "-" then Sim.core = arg[3] end
local set, from, to = arg[4], tonumber(arg[5]), tonumber(arg[6]); local sqrt, max, fmt, floor = math.sqrt, math.max, string.format, math.floor
local NAMED = { "pp_vquad", "pp_vquad_cont", "pp_pquad", "scout_heli", "quad", "quad_noyaw", "hexa", "quad_vec", "heli_coax", "heli_tail", "heli_cyclic", "tandem", "vtol4", "tiltrotor", "airship_small", "airship_big", "copta_transmission", "pp_vwing", "pp_vlow", "pp_vhexa", "real_copta" }
local function pick(R, t) return t[floor(R(1, #t + 0.999))] end
local function case(i)
  local R = Sim.rng(50000 + i); P.reset(); local c, what
  if set == "named" then what = NAMED[(i - 1) % #NAMED + 1]; c = Sim.loadCraft(what) elseif set == "old" then c = P.random(R); what = c.kind else what = set == "wild" and P.KINDS[(i - 1) % #P.KINDS + 1] or set; c = P.wild(R, what) end
  c = Sim.unser(Sim.ser(c)); local ship = c.kind == "airship"; local s = c.size.length
  local th = {}; for k = 1, #c.act do th[k] = R(0.9, 1.1) end
  local o = { seed = i, mass = R(0.8, 1.2), thrust = th, lift = R(0.92, 1.08), com = { f = R(-0.012, 0.012) * s, r = R(-0.012, 0.012) * s, u = R(-0.02, 0.02) * s }, tau = R(0.8, 1.3), drag = R(0.7, 1.3), jr = R(0.85, 1.2), jp = R(0.85, 1.2), jy = R(0.85, 1.2), live = R() < 0.75, omFrame = pick(R, { "world", "world", "body", "none" }), hdg = R(0, 360), late = floor(R(0, 2.5)) }
  o.clag = pick(R, { 0, 0, 1, 2, 3, 4, 5, 6, 7, 8 }); local sk = pick(R, { 0, 0, 0, 2, 3, 4, 5, 6 }); if sk > 0 then o.skip = sk; o.skipP = 0.12; o.clock = R() < 0.5 and "ticks" or nil end; if R() < 0.15 then o.hiccup = 9 end
  local g = pick(R, { 0, 0, 0.7, 1.2, 1.8 }); if g > 0 then o.gust = ship and g * 0.15 or g; local w = ship and 0.3 or 2.5; o.wind = { R(-w, w), R(-w, w) } end
  local dist, head = R(50, 160) + s, R(0, 6.28); local bx, bz, by = dist * math.sin(head), dist * math.cos(head), 64 + floor(R(-12, 18)); if ship then by = 64 + floor(R(-3, 6)) end; local rough = R() < 0.3 and R(0.02, 0.1) or 0
  o.terrain = function(x, z) if sqrt((x - bx) ^ 2 + (z - bz) ^ 2) < 14 + s * 0.5 then return by + rough * (x - bx) end; return 64 end
  local W = Sim.new(c, o); Sim.boot(W); for _ = 1, 10 do Sim.tick(W) end; local H = W.H; H.cmd(fmt("pad save B %.2f %.2f %d", bx, bz, by)); local tw = Sim.oracle(W); H.cmd(fmt("goto %.2f %.2f %d", bx, bz, by + max(16, s * 0.6)))
  local lim = ship and 900 or s > 50 and 600 or 260; local st, tA, hN, hW = 0, 0, 0, 0; local function away() return sqrt((W.x - bx) ^ 2 + (W.z - bz) ^ 2) end
  for t = 1, lim * 20 do Sim.tick(W); if W.crash or H.M.phase == "PARKED" and (W.flew or H.M.refused) and W.T > 40 then break end
    if st == 0 and (H.M.mode == "HOLD" and H.M.phase == "AIR" and away() < 6 or t > lim * 10) then st = 1; tA = t end
    if st == 1 and t > tA + 100 then hN = hN + 1; hW = hW + W.w[1] ^ 2 + W.w[2] ^ 2; if t > tA + 400 then st = 2; H.cmd("land B") end end end
  local d, r, res = away(), H.M.refused
  if W.crash then res = "CRASH " .. W.crash elseif H.lastErr then res = "ERROR " .. H.lastErr elseif r and not W.flew then res = tw > 1.25 and "REFUSED " .. r or "ok-refused" elseif H.M.phase ~= "PARKED" then res = "ENDLESS " .. H.M.phase .. " " .. H.M.mode .. " " .. tostring(H.M.leg) .. " " .. tostring(H.M.msg)
  elseif d > (ship and 4 or 2.5) + s * 0.02 then res = (H.M.weak or r) and tw < 1.2 and "ok-heavy" or fmt("OFF %.1f m", d) elseif W.tdWorst > 2 then res = fmt("HARD %.1f m/s", W.tdWorst) elseif W.td.tilt > 12 then res = fmt("TILTED %.0f deg", W.td.tilt) elseif (W.flick or 0) > 100 then res = "FLICKER" elseif hN > 0 and sqrt(hW / hN) > 0.12 + (o.gust or 0) * 0.08 then res = "SHAKES" else res = "ok" end
  return what, res, fmt("%.0f m, lift/weight %.2f, commands %d ticks late, lost frames %s, gusts %s, %.0f s, %.1f m off, touchdown %.1f m/s", s, tw, o.clag, tostring(o.skip or 0), tostring(o.gust or 0), W.T / 20, d, W.tdWorst or 0)
end
for i = from, to do if i % shards == shard then local ok, what, res, inf = pcall(case, i); if ok then print(fmt("%s %d %s|%s|%s", set, i, what, res, inf)) else print(fmt("%s %d ?|ERROR %s|", set, i, what)) end end end
