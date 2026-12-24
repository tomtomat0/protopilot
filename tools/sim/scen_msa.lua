-- The terrain line: "no ground on this server is higher than Y 350". Trips over real mountains up to 350 (work/ground16.txt, heights times SC, laid side by side),
-- flat only round the runways (3.5 km) and under their finals. The judge does not ask the program: outside the climb-out, the approach, the landing and the climb of a
-- go-around the plane must never be below MSA = line + 40 m, and it may leave the 3.5 km round a runway only at MSA or higher.
-- CASE = base lowwp lowcrz lowboth circle holdalt planhold divert ga ga10 maalt late reroute ext curve near eng boot bootlow north free destgone stp patl clbalt clbexit
dofile("tools/sim/lib_air.lua")
local C = os.getenv("CASE") or "base"; local LINE = tonumber(os.getenv("LINE") or 350); local TOL = tonumber(os.getenv("TOL") or 0)
local S = { t0 = 1000, duration = tonumber(os.getenv("DUR") or 2400), events = {} }
local G, x0, x1, z0, z1, top = {}, 1e9, -1e9, 1e9, -1e9, 0
do local L, m = {}, 0
  for l in io.lines("work/ground16.txt") do local a, b, h = l:match("(%-?%d+) (%-?%d+) (%-?%d+)"); a, b, h = tonumber(a), tonumber(b), tonumber(h); if a then L[#L + 1] = { a, b, h }; m = math.max(m, h) end end
  for _, q in ipairs(L) do local a, b, h = q[1], q[2], q[3]; if h > 62 then h = math.floor(62 + (h - 62) * (LINE - 62) / (m - 62)) end; G[a .. "," .. b] = h; top = math.max(top, h)
    x0, x1, z0, z1 = math.min(x0, a), math.max(x1, a), math.min(z0, b), math.max(z1, b) end end
local far = (C == "near") and { 9000, 6000 } or { 9000, 38000 }
local RW = { A = { 0, 0, 0, 1600 }, B = { far[1], far[2], far[1] + 1500, far[2] + 1500 }, C = { -9000, 24000, -9000, 26000 } }      -- both ends
if C == "north" then RW.B = { 9000, -38000, 10500, -39500 } end      -- behind the start: it turns round first
local CL = math.max(7000, (LINE - 10) / 0.0612 + 900)      -- as long as a final from MSA + 14 at 3.5 degrees
local function seg(x, z)      -- metres to the nearest runway, and beside and before its final
  local best, bn, corr = 1e9, nil, false
  for n, r in pairs(RW) do
    local dx, dz = r[3] - r[1], r[4] - r[2]; local L = math.sqrt(dx * dx + dz * dz); dx, dz = dx / L, dz / L
    local a, c = (x - r[1]) * dx + (z - r[2]) * dz, math.abs((x - r[1]) * -dz + (z - r[2]) * dx); local e = math.max(-a, a - L, 0)
    local d = math.sqrt(e * e + c * c); if d < best then best, bn = d, n end
    if e > 0 and e < CL and c < 400 + 0.1 * e then corr = true end
  end
  return best, bn, corr
end
local function gh(x, z)
  local d, _, corr = seg(x, z); if d < 3500 or corr or C == "curve" and d < 7000 then return 0 end
  local a, b = math.floor(x / 16), math.floor(z / 16); local w, h = x1 - x0 + 1, z1 - z0 + 1
  return math.max((G[x0 + a % w .. "," .. z0 + b % h] or 62) + 1 - 63, 0)
end
local MSA
local m = { st = "climb", lo = 1e9, room = 1e9, log = {}, bad = {} }
function S.init(SIM) SIM.groundH = gh; SIM.y = 68.86; SIM.psi = 180; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 100 end
S.events[1] = { t = 0.1, fn = function(F) local FR = F.api.FR
  F.FUEL.hydOk = true; if os.getenv("CURVE") then F.cmd("air use SERVER") end; if C == "ext" then FR.set.ext = true end
  for n, r in pairs(RW) do F.cmd(("rwy ends %s %d %d %d %d 63"):format(n, r[1], r[2], r[3], r[4])) end
  F.cmd("land mountains"); F.cmd("terrain " .. LINE); MSA = LINE + 40
  for _, r in pairs(F.AIRPORTS) do r.clr = true end      -- (the question about hills before the runway is answered: none)
  for id, r in pairs(F.AIRPORTS) do if id:match("^B/") and (S.id == nil or (id < S.id) == (os.getenv("SIDE") ~= "2")) then S.id = id end end
  F.cmd("wp clr"); F.cmd("dest " .. S.id); F.cmd("crz " .. ((C == "lowcrz" or C == "lowboth") and 120 or 420))
  local b = F.AIRPORTS[S.id]
  if C == "lowwp" or C == "lowboth" then F.cmd("wp add LOW 3000 16000 130 @"); F.cmd("wp add LOB 6000 26000 150 B") end
  if C == "planhold" then F.cmd("wp add LOW 3000 16000 130 @"); F.PLAN.wps[1].hold = { crs = 180, turn = "R", legT = 30, laps = 1, alt = 130 } end
  if C == "maalt" then b.app = { maAlt = 100 } elseif C == "curve" then b.app = { cv = "L" } elseif C == "stp" then FR.set.ext = true; b.app = { sd = 15 } elseif C == "patl" then b.app = { via = "L" } end
  S.dmsg = tostring(F.M.msg) end }
S.events[2] = { t = 1, fn = function(F) F.cmd(C == "free" and "to free" or "auto"); if F.M.phase == "PARKED" then F.cmd(C == "free" and "to free" or "auto") end end }
local did, last = {}, nil
local function once(k, c, f) if c and not did[k] then did[k] = true; f() end end
function S.every(F, SIM, P, el)
  if not F or not MSA then return end; F.FUEL.hydOk = true
  local M, FR = F.M, F.api.FR; local ph = M.phase; local y = SIM.y; local d, rn, corr = seg(SIM.x, SIM.z)
  if C == "curve" and ph == "APPROACH" and d < 7000 then corr = true end      -- (round the bend: its ground is flat enough here, see gh)
  local s = tostring(M.msg); if s ~= last then last = s; m.log[#m.log + 1] = ("%.0f:%s"):format(el, s) end
  -- what happens on the way
  if ph == "AIR" and el > 60 then
    local up = m.st == "up"
    if C == "circle" then once("a", up and SIM.z > 14000, function() F.cmd("hold here") end); once("b", did.a and M.hold and M.hold.lap >= 1, function() F.cmd("hold exit") end) end
    if C == "holdalt" then once("a", up and SIM.z > 14000, function() F.cmd("hold here") end); once("c", did.a and M.hold, function() F.cmd("hold alt 130") end); once("b", did.c and M.hold and M.hold.lap >= 1, function() F.cmd("hold exit") end) end
    if C == "divert" then once("a", up and SIM.z > 20000, function() for id in pairs(F.AIRPORTS) do if id:match("^C/") then F.cmd("divert " .. id); break end end end) end
    if C == "eng" then once("a", up and SIM.z > 12000, function() SIM.engDead[1] = true end) end
    if C == "destgone" then once("a", up and SIM.z > 20000, function() F.cmd("crz 120"); for id in pairs(F.AIRPORTS) do if id:match("^B/") then F.AIRPORTS[id] = nil end end end) end
  end
  if C == "clbalt" then once("a", M.hold and m.st == "climb", function() F.cmd("hold alt 200") end) end
  if C == "clbexit" then once("a", M.hold and m.st == "climb", function() F.cmd("hold exit") end) end      -- the pilot's order: it leaves below the MSA (judged FAIL on purpose, it must still land)
  local app = ph == "APPROACH"
  if C == "ga" or C == "ga10" or C == "maalt" then once("ga", app and F.S.ra < (C == "ga10" and 10 or 60), function() F.cmd("ga") end) end
  if C == "gahand" then once("ga", app and F.S.ra < 60, function() M.auto = false; F.cmd("ga") end) end
  if C == "late" then once("ga", app and F.S.ra < 150, function() for id in pairs(F.AIRPORTS) do if id:match("^A/") then F.cmd("dest " .. id); break end end end) end
  if C == "reroute" then once("ga", app and F.S.ra < 150, function() F.cmd("divert C/18") end) end
  if C == "bootlow" or C == "bootfin" then once("boot", app and F.S.ra < 200 and (C == "bootfin" or F.S.ra < 120), function() M.phase = "AIR"; if C == "bootlow" then F.cmd("dest C/18") end; SIM.offS = 8 end) end
  if C == "boot" then once("boot", m.st == "climb" and ph == "AIR" and F.S.ra > 90, function() SIM.offS = 5 end) end
  -- the judge
  local fin = ph == "APPROACH" or ph == "FLARE" or ph == "ROLLOUT" or ph == "PARKED"
  if SIM.onGround then m.st = "climb"
  elseif y >= MSA - TOL then m.st = "up"; if ph == "AIR" then m.top = math.max(m.top or 0, y) end; if fin then m.st = "app" end
  else
    if fin and m.st ~= "climb" then m.st = "app" elseif m.st == "app" then m.st = "climb" end
    local rule = m.st == "up" and "BELOW MSA" or m.st == "climb" and d > 3500 and not corr and "LEFT THE AIRPORT BELOW MSA" or m.st == "app" and not corr and d > 3500 and "APPROACH BEGAN TOO EARLY" or nil
    if rule then local b = m.bad[rule] or { lo = 1e9, n = 0, t = el }; m.bad[rule] = b; b.n = b.n + 1; if y < b.lo then b.lo, b.d, b.at = y, d, ("t %.0f %s %s to %s"):format(el, ph, tostring(M.vert), tostring(F.NAV.wpName)) end end
  end
  if d > 3500 and not corr then local r = y - P.gearY - gh(SIM.x, SIM.z); if r < m.room then m.room, m.rat = r, ("t %.0f %s y %.0f d %.0f"):format(el, ph, y, d) end end
  if ph == "AIR" and m.st == "up" then m.lo = math.min(m.lo, y) end
  if M.hold and m.st == "climb" then m.circ = true end
  if os.getenv("TR") and el >= (S.tt or 0) then S.tt = el + tonumber(os.getenv("TR")); print(("T %.0f %s %s/%s y %.1f roll %.0f al %.1f T.fpa %.1f vM %.0f thr %.2f fpa %.1f V %.0f to %s wd %.0f d %.0f st %s h %s"):format(el, ph, M.lat, M.vert, y, F.S.roll, F.S.alpha or 0, F.T.fpa or 0, FR.vMin(), F.thr() or 0, F.S.fpa, F.S.V, tostring(F.NAV.wpName), F.NAV.wpDist or 0, d, m.st, tostring(F.NAV.hTgt))) end
  if ph ~= "PARKED" and el > 60 then S.fl = true; S.pk = nil elseif S.fl and ph == "PARKED" and SIM.onGround then S.pk = S.pk or el; S.duration = math.min(S.duration, el + 1) end
  if (C == "free" or C == "destgone" or C == "gahand") and el > 700 then S.duration = el end
end
function S.report(F, SIM)
  local ok = not SIM.crashed and next(m.bad) == nil and m.room > 20 and S.fl and (m.top or 0) >= MSA - TOL and (F.M.phase == "PARKED" or C == "free" or C == "destgone" or C == "gahand"); local b = ""
  for k, v in pairs(m.bad) do b = b .. (" | %s: %.0f m too low for %.0f s, %.0f m from the runway (%s)"):format(k, MSA - v.lo, v.n * 0.05, v.d, v.at) end
  if os.getenv("SHOW") then print(table.concat(m.log, "\n")) end
  return ("%s MSA %s line %d top %d msa %.0f lowest en route %.0f, room over the ground %.0f m (%s)%s phase %s%s | %s"):format(ok and "PASS" or "FAIL", C, LINE, top, MSA, m.lo, m.room, tostring(m.rat), m.circ and " (circled up)" or "", F.M.phase, b, table.concat(m.log, " ", math.max(1, #m.log - 4)):sub(1, 200))
end
return S
