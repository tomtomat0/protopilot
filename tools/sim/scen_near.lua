-- Very near airports, all of it from SEED: B lies 2 to 6 km from A, in any direction and with its runway pointing anywhere (also away). Two of three trips take off at A, one starts in
-- the air near B: any direction, 60 to 180 m up, 78 to 125 m/s. GUST: up to 3 m/s of gusts (0 = none), HI=1: also high runways (thin air).
-- RB=1: the computer stops for 1.6 s at some moment between the flare and the first seconds on the wheels, and the trip goes on for 25 s after that (RB=2: in the 3 s from 1.4 m up).
-- ENG=1: one engine stops 20 to 180 s after the takeoff. LAND=hills
-- One line: time and way until touchdown, tries, rounds, metres beside the line, sink.
local E = os.getenv; local seed = tonumber(E("SEED") or 1); math.randomseed(seed); for _ = 1, 5 do math.random() end
local R = math.random; local function U(a, b) return a + (b - a) * R() end
local rad, sin, cos, sqrt, abs, max, fl = math.rad, math.sin, math.cos, math.sqrt, math.abs, math.max, math.floor
local S = { t0 = 1000, duration = tonumber(E("DUR") or 1800), events = {} }
local own = not SPEC
local air = R() < 0.34 and own; local dmin, dmax = tonumber(E("DMIN") or 2000), tonumber(E("DMAX") or 6000)
local d, q, crs, hA = U(dmin, dmax), U(0, 360), fl(U(0, 360)), fl(U(0, 360)); local gust, gp, gq = U(0, tonumber(E("GUST") or 3)), U(1.5, 6), U(0, 6)
local el0 = E("HI") == "2" and fl(U(100, 150)) or (R() < 0.35) and fl(U(63, E("HI") == "0" and 63 or 150)) or 63; local len = own and 1700 or 4500
local bx, bz = d * sin(rad(q)), -d * cos(rad(q)); local dir, best = U(0, 360), R() < 0.4
local h0, v0, crzk = U(60, 180), U(80, 125) * (1 + (el0 - 63) / 220), R()      -- (never slower than it can fly in that air)
local go, up, td, way, lx, lz, ga, rnd, last, msgs, wild, fail = nil, nil, nil, 0, nil, nil, 0, 0, nil, {}, 0, nil
function S.init(SIM)
  SIM.groundH = function() return el0 - 63 end
  if air then SIM.x, SIM.z, SIM.y = 0, 0, el0 + 5.86 + h0; SIM.psi = dir; SIM.th = 3; SIM.onGround = false; SIM.vx, SIM.vy, SIM.vz = sin(rad(dir)) * v0, 0, -cos(rad(dir)) * v0
  else if own then SIM.y = el0 + 5.86; SIM.th = 0.5 end; SIM.psi = hA; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
end
S.events[1] = { t = 0.3, fn = function(F) F.FUEL.hydOk = true; F.cmd("land " .. (E("LAND") or "flat"))
  local c, h = rad(crs), rad(hA)
  if not air then F.cmd(("rwy ends A %.0f %.0f %.0f %.0f %d"):format(-20 * sin(h), 20 * cos(h), len * sin(h), -len * cos(h), el0)) end
  F.cmd(("rwy ends B %.0f %.0f %.0f %.0f %d"):format(bx - sin(c) * len / 2, bz + cos(c) * len / 2, bx + sin(c) * len / 2, bz - cos(c) * len / 2, el0))
  local ids = {}; for id, r in pairs(F.AIRPORTS) do if r.apt == "B" then ids[#ids + 1] = id end end; table.sort(ids)
  F.cmd("wp clr"); F.cmd("dest " .. (best and F.api.FR.bestRwy("B") or ids[1 + seed % 2])); local r = F.AIRPORTS[F.PLAN.dest]
  S.lo = F.api.FR.autoCrz(d, r); F.cmd("crz " .. fl(crzk < 0.6 and S.lo or S.lo + (crzk - 0.6) / 0.4 * 60)) end }
S.events[2] = { t = 2, fn = function(F) F.cmd("auto"); if not air then F.cmd("auto") end; go = true end }
function S.every(F, SIM, P, el)
  F.FUEL.hydOk = true; local M = F.M
  if go and not up and not SIM.onGround and (air or M.phase == "AIR") then up = el end
  if up and not td then
    P.windX, P.windZ = gust * sin(el * 6.28 / gp + gq), gust * sin(el * 6.28 / gp / 1.37)
    if lx then way = way + sqrt((SIM.x - lx) ^ 2 + (SIM.z - lz) ^ 2) end; lx, lz = SIM.x, SIM.z
    if E("TRACE") and el - (S.tl or -9) > 5 then S.tl = el; local r = F.AIRPORTS[F.PLAN.dest]; local c = rad(r.crs); print(("T%4.0f %-8s %-5s al%7.0f off%6.0f y%4.0f V%4.0f bank%4.0f trk%4.0f %s"):format(el - up, M.phase, tostring(F.NAV.wpName), (SIM.x - r.x) * sin(c) - (SIM.z - r.z) * cos(c), (SIM.x - r.x) * cos(c) + (SIM.z - r.z) * sin(c), SIM.y - el0 - 5.86, SIM.V or 0, SIM.ph, (F.S.trk - r.crs + 180) % 360 - 180, tostring(M.msg))) end
  end
  if M.msg ~= last then last = M.msg; local s = tostring(last); if s:find("^GO AROUND") then ga = ga + 1 end; if s:find("^NO ROOM") then rnd = rnd + 1 end; if not s:find("^SEQ") then msgs[#msgs + 1] = fl(el) .. ":" .. s end end
  if E("RB") and M.phase == "FLARE" and not S.rb and (E("RB") ~= "2" or F.S.ra < 1.4) then S.rb = el + (seed * 7.31) % (E("RB") == "2" and 3 or 14) end
  if E("ENG") and up and not S.eng and el > up + 20 + (seed * 13.7) % 160 then S.eng = el; SIM.engDead[1 + seed % 2] = true; msgs[#msgs + 1] = fl(el) .. ":ENGINE ra " .. fl(F.S.ra) .. " V " .. fl(F.S.V) end
  if S.rb and not S.rbd and el >= S.rb then S.rbd = el; SIM.offS = 1.6; msgs[#msgs + 1] = fl(el) .. ":STOP ra " .. ("%.1f"):format(F.S.ra) end
  if up and not td and (M.phase == "ROLLOUT" or M.phase == "PARKED") and SIM.onGround then td = el
    local r = F.AIRPORTS[F.PLAN.dest]; local c = rad(r.crs); S.al, S.off, S.sink = (SIM.x - r.x) * sin(c) - (SIM.z - r.z) * cos(c), (SIM.x - r.x) * cos(c) + (SIM.z - r.z) * sin(c), SIM.maxVsTd; S.duration = el + (E("RB") and 25 or 0.3) end
  if not up and go and el > 60 then S.duration = 0 end
end
function S.report(F, SIM)
  return ("NEAR %d %s %s d%.0f brg%.0f crs%.0f y%d | t %.0f way %.1f ga %d round %d al %.0f off %.1f sink %.2f gust %.1f | %s"):format(seed, SIM.crashed and "CRASH" or td and "OK" or up and "NEVER" or "NOTO", air and "air" or "gnd", d, q, crs, el0,
    td and td - up or -1, way / 1000, ga, rnd, S.al or 0, S.off or 0, S.sink or 0, gust, table.concat(msgs, " > "))
end
function S.stopped(SIM, what) return ("NEAR %d PROGRAM %s"):format(seed, tostring(what)) end
return S
