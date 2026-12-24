-- One engine stops at ANY moment, all of it from SEED: WHEN = roll rot clb circ app fla ga (else the seed picks one). Airports A and B 2 to 12 km apart, up to Y 150
-- (thin air), sometimes thicker or thinner air than usual, half of the trips calm and half with gusts up to 3 m/s, four of ten with another weight (0.88 to 1.2).
-- NOENG=1: the same trips and no engine stops (LAG=1: with server pauses; LEV=1: with the lever moved): any engine message is a false alarm.
-- One line: verdict, cause, moment, the state when it stopped, when the emergency landing began and at the ground, what the computer said. TRACE=1: every 0.5 s after it.
local E = os.getenv; local seed = tonumber(E("SEED") or 1); math.randomseed(seed); for _ = 1, 5 do math.random() end
local R = math.random; local function U(a, b) return a + (b - a) * R() end
local rad, sin, cos, sqrt, abs, max, min, fl = math.rad, math.sin, math.cos, math.sqrt, math.abs, math.max, math.min, math.floor
local S = { t0 = 1000, duration = tonumber(E("DUR") or 1500), events = {} }
local WHENS = { "roll", "rot", "clb", "clb", "circ", "circ", "app", "app", "fla", "ga" }
local W = E("WHEN") or WHENS[seed % #WHENS + 1]
local d, q, crs, hA, dead = U(2000, 12000), U(0, 360), fl(U(0, 360)), fl(U(0, 360)), 1 + fl(U(0, 1.999))
local gust, gp, gq = (R() < 0.5) and 0 or U(0.5, 3), U(1.5, 6), U(0, 6)
local el0 = (R() < 0.35) and fl(U(63, 150)) or 63
local mk = (R() < 0.4) and U(0.88, 1.2) or 1
local ak = R(); ak = ak < 0.15 and U(1.05, 1.25) or ak < 0.3 and U(0.85, 0.97) or 1      -- the air as a whole
local u1, u2 = R(), R(); local len = 1700
local bx, bz = d * sin(rad(q)), -d * cos(rad(q)); local crzk = R()
local go, up, st, em, last, msgs, ph0 = nil, nil, nil, nil, nil, {}, nil
if E("MK") then mk = tonumber(E("MK")) end; if E("GUST") then gust = tonumber(E("GUST")) end
S.P = { mass = 2106.25 * mk }
local function pr0(y)
  local T = { { 63, 1.0 }, { 70, .972 }, { 80, .934 }, { 100, .862 }, { 120, .796 }, { 140, .734 }, { 160, .678 }, { 180, .626 }, { 200, .578 }, { 250, .473 }, { 300, .306 }, { 400, .1 } }
  if y <= T[1][1] then return 1 end
  for i = 2, #T do if y <= T[i][1] then local a, b = T[i - 1], T[i]; return a[2] + (b[2] - a[2]) * (y - a[1]) / (b[1] - a[1]) end end
  return 0.1
end
function S.init(SIM) if ak ~= 1 then SIM.worldP = function(y) return pr0(y) * ak end end
  SIM.groundH = function() return el0 - 63 end; SIM.y = el0 + 5.86; SIM.th = 0.5; SIM.psi = hA; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.3, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat")
  local c, h = rad(crs), rad(hA)
  F.cmd(("rwy ends A %.0f %.0f %.0f %.0f %d"):format(-20 * sin(h), 20 * cos(h), len * sin(h), -len * cos(h), el0))
  F.cmd(("rwy ends B %.0f %.0f %.0f %.0f %d"):format(bx - sin(c) * len / 2, bz + cos(c) * len / 2, bx + sin(c) * len / 2, bz - cos(c) * len / 2, el0))
  F.cmd("wp clr"); F.cmd("dest " .. (F.api.FR.bestRwy("B"))); local r = F.AIRPORTS[F.PLAN.dest]
  local lo = F.api.FR.autoCrz(d, r); F.cmd("crz " .. fl(crzk < 0.6 and lo or lo + (crzk - 0.6) / 0.4 * 60)) end }
S.events[2] = { t = 2, fn = function(F) F.cmd("auto"); F.cmd("auto"); go = true end }
local function state(F, SIM) return ("ra%.0f V%.0f vs%+.1f p%+.1f r%+.0f b%+.0f thr%.2f"):format(SIM.y - el0 - 5.86, SIM.V or 0, SIM.vy, SIM.th, SIM.ph, SIM.beta or 0, F.api.FR.thrNow()) end
function S.every(F, SIM, P, el)
  F.FUEL.hydOk = true; local M, FR = F.M, F.api.FR; local ra = SIM.y - el0 - 5.86
  if go and not up and not SIM.onGround and M.phase == "AIR" then up = el end
  if up then P.windX, P.windZ = gust * sin(el * 6.28 / gp + gq), gust * sin(el * 6.28 / gp / 1.37) end
  if not st then
    local hit
    if W == "roll" then hit = M.phase == "TAKEOFF" and SIM.V > 12 + 58 * u1
    elseif W == "rot" then hit = M.phase == "TAKEOFF" and SIM.V > 65 and (SIM.V > 68 + 14 * u1 or not SIM.onGround) or up
    elseif W == "clb" then hit = up and ra > 2 + 70 * u1 ^ 1.5
    elseif W == "circ" then hit = up and el > up + 15 + 150 * u1
    elseif W == "app" then hit = M.phase == "APPROACH" and ra < 12 + 130 * u1
    elseif W == "fla" then hit = M.phase == "FLARE" and ra < 1 + 18 * u1
    elseif W == "ga" then if not S.g and M.phase == "APPROACH" and ra < 12 + 50 * u1 then S.g = el; F.cmd("ga") end; hit = S.g and el > S.g + 0.5 + 12 * u2 ^ 1.5 end
    if hit then st = el; S.s0 = state(F, SIM); S.p0 = M.phase; if not E("NOENG") then SIM.engDead[dead] = true; if E("DEAD") == "all" then SIM.engDead[3 - dead] = true end end end
    S.stop0 = SIM.thrLv[dead]
  end
  if E("LAG") and (S.lt or 5) < el then S.lt = el + 0.3 + 25 * R() ^ 2; SIM.lagS = 0.1 + 1.4 * R() end
  if E("LEV") and SIM.lever and up and (S.lv or up + 8) < el then S.lv = el + 6 + 40 * R(); SIM.lever.state = fl(16 * R()) end
  if FR.em and not em then em = el; S.sE = state(F, SIM) end
  if st then S.minV = min(S.minV or 999, SIM.onGround and 999 or SIM.V); S.mb = max(S.mb or 0, abs(SIM.beta or 0)); S.mr = max(S.mr or 0, abs(SIM.ph)) end
  if st and (el - st) % 0.5 < 0.05 and E("TRACE") and not (S.dn and el > S.dn + 2) then local p = FR.em and FR.em.p; if p and FR.em.fl then local f = FR.em.fl; p = { d = f.D, h = f.k * 100, u = -1, t = f.t } end; print(("%6.1f %-8s %-5s %s cap%.2f nd%.2f av%.2f rud%+.1f ail%+.1f trk%4.0f %s| %s | q%+.1f al%.1f el%+.2f"):format(el - st, M.phase, tostring(F.NAV.wpName), state(F, SIM), FR.thrCap or -1, FR.nd or -1, FR.av or -1, FR.yawU or 0, FR.rollU or 0, F.S.trk, p and ("d%.0f h%.0f u%.0f t%.0f J%.1f "):format(p.d, p.h, p.u, p.t, FR.em.j) or "", tostring(M.msg):sub(1, 12), SIM.q, SIM.alpha or 0, SIM.el)) end
  if st and SIM.onGround and up and not S.dn and (M.phase ~= "AIR") then S.dn = el end
  if M.msg ~= last then last = M.msg; local s = tostring(last); if s:find("^GO AROUND") then S.ga = (S.ga or 0) + 1 end; if not s:find("^SEQ") and (st or E("NOENG")) then msgs[#msgs + 1] = fl(el - (st or 0)) .. ":" .. s end end
  if M.phase == "PARKED" and go and (st or up) and el > 20 and not S.pk then S.pk = el; S.duration = el + 0.2
    local function on(a, x0, z0, c, l) local dx, dz = SIM.x - x0, SIM.z - z0; local al, of = dx * sin(c) - dz * cos(c), dx * cos(c) + dz * sin(c); return al > -30 and al < l + 30 and abs(of) < 25 end
    local c = rad(crs); S.on = on("A", 0, 0, rad(hA), len) and "A" or on("B", bx - sin(c) * len / 2, bz + cos(c) * len / 2, c, len) and "B" or "grass" end
end
function S.report(F, SIM)
  local td, nt = nil, 0; for _, e in ipairs(SIM.events) do if e:find("TOUCHDOWN") then td = e; nt = nt + 1; if e:find("CRASH") then break end end end
  local vs, p, r = (td or ""):match("vs=([%-%d%.]+) pitch=([%-%d%.]+) roll=([%-%d%.]+)"); vs, p, r = tonumber(vs) or 0, tonumber(p) or 0, tonumber(r) or 0
  local c = "-"
  if SIM.crashed then c = ((S.mr or 0) > 50 or (S.mb or 0) > 40) and "CONTROL" or abs(r) > 12 and "ROLL" or p < -2 and vs > -4 and "NOSE" or (S.minV or 99) < 42 * mk and "STALL" or "SINK" end
  return ("ENG2 %d %s %s %s m%.2f y%d ak%.2f g%.1f d%.0f | %s %s | em %s %s | ga%d maxbeta%.0f maxbank%.0f minV%.0f touch%d on %s | %s | %s"):format(seed, SIM.crashed and "CRASH" or S.pk and "OK" or not up and not st and "REFUSED" or "NEVER", c, W, mk, el0, ak, gust, d,
    tostring(S.p0), tostring(S.s0), em and ("%.1f"):format(em - st) or "no", tostring(S.sE), S.ga or 0, S.mb or 0, S.mr or 0, S.minV or 0, nt, tostring(S.on), tostring(td), table.concat(msgs, " > "))
end
function S.stopped(SIM, what) return ("ENG2 %d PROGRAM %s"):format(seed, tostring(what)) end
return S
