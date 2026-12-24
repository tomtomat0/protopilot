-- Another aircraft (PLANE=...) in the mountains: first flight A > B over flat land as in scen_prof, then hills (SEED, TOP=height) stand everywhere but on the runways, it gets the
-- terrain map (HM=0: none, only the terrain line) and flies back B > A. Smallest room over the ground, where, and how it ended.
local S = dofile((os.getenv("SIMDIR") or "tools/sim") .. "/scen_prof.lua"); local ev, D, L = S.every, 24000, tonumber(os.getenv("RLEN") or 5000)
local seed, TOP, HM = tonumber(os.getenv("SEED") or 1), tonumber(os.getenv("TOP") or 140), os.getenv("HM") ~= "0"
local c = math.rad(36); local dx, dz = math.sin(c), -math.cos(c); local R = { { 0, 0 }, { math.floor(dx * D + 3000), math.floor(dz * D) } }
local g, X0, Z0, N = tonumber(os.getenv("CELL") or 64), tonumber(os.getenv("X0") or -8000 - 8000 % 64), tonumber(os.getenv("Z0") or -34000), 520; X0 = math.floor(X0 / g) * g; Z0 = math.floor(Z0 / g) * g
local H = {}      -- heights over 63 at the corners of 64 m squares
local function make() math.randomseed(seed); for _ = 1, 5 do math.random() end; local P = {}
  for i = 1, tonumber(os.getenv("NPK") or 150) do P[i] = { X0 + math.random() * N * g, Z0 + math.random() * N * g, TOP * (0.35 + 0.65 * math.random()), 250 + 450 * math.random() } end
  for i = 0, N do for k = 0, N do H[i * 1024 + k] = 0 end end
  for _, p in ipairs(P) do local r = p[4] * 2.4; for i = math.max(0, math.floor((p[1] - r - X0) / g)), math.min(N, math.ceil((p[1] + r - X0) / g)) do for k = math.max(0, math.floor((p[2] - r - Z0) / g)), math.min(N, math.ceil((p[2] + r - Z0) / g)) do
    local d2 = (X0 + i * g - p[1]) ^ 2 + (Z0 + k * g - p[2]) ^ 2; local h = p[3] * math.exp(-d2 / (2 * (p[4] * 0.8) ^ 2)) - 6; local id = i * 1024 + k; if h > H[id] then H[id] = h end end end end
  for id in pairs(H) do local x, z = X0 + math.floor(id / 1024) * g, Z0 + (id % 1024) * g      -- the runways lie in valleys: flat, then rising 1 in 5 beside them and 1 in 14 before and behind
    for _, r in ipairs(R) do local a, b = (x - r[1]) * dx + (z - r[2]) * dz, math.abs((x - r[1]) * -dz + (z - r[2]) * dx); local e = math.max(-a, a - L, 0); H[id] = math.min(H[id], math.max(0, b - 130) / 5 + math.max(0, e - 200) / 14) end end end
-- WALL="distance half-width height": one ridge across the final of A/22, everything else as the hills say (NPK=0: flat)
local mk = make; if os.getenv("WALL") then local wd, ww, wh = os.getenv("WALL"):match("(%S+) (%S+) (%S+)"); wd, ww, wh = tonumber(wd), tonumber(ww), tonumber(wh)
  make = function() mk(); for id in pairs(H) do local x, z = X0 + math.floor(id / 1024) * g, Z0 + (id % 1024) * g; local a, b = x * dx + z * dz - L - wd, math.abs(x * -dz + z * dx)
    H[id] = math.max(H[id], wh * math.max(0, 1 - math.abs(a) / 600) * math.min(1, math.max(0, (ww - b) / 600))) end end end
local on = false
local function gh(x, z) if not on then return 0 end; local u, v = (x - X0) / g, (z - Z0) / g; local i, k = math.floor(u), math.floor(v); if i < 0 or k < 0 or i >= N or k >= N then return 0 end; u, v = u - i, v - k; local q = i * 1024 + k
  return (H[q] * (1 - u) + H[q + 1024] * u) * (1 - v) + (H[q + 1] * (1 - u) + H[q + 1025] * u) * v end
local function map() local b, v0, q = {}, nil, 0
  for k = 0, N - 1 do for i = 0, N - 1 do local id = i * 1024 + k; local v = math.max(1, math.min(255, math.ceil((math.max(H[id], H[id + 1], H[id + 1024], H[id + 1025]) + 63 + 64) / 2)))
    if v == v0 and q < 255 then q = q + 1 else if v0 then b[#b + 1] = string.char(v0, q) end; v0, q = v, 1 end end end; b[#b + 1] = string.char(v0, q)
  local d = table.concat(b); return ("PPH1 %d %d %d %d %d %d sim\n"):format(g, X0, Z0, N, N, #d) .. d end
local ini = S.init; function S.init(SIM, P) ini(SIM, P); SIM.groundH = gh end
S.duration = 2600; local st, t0, m, log, last = 0, 0, { lo = 1e9 }, {}, nil
function S.every(F, SIM, P, el)
  if not F then return end; local M = F.M
  if st == 0 then ev(F, SIM, P, el); S.duration = 2600
    if M.phase == "PARKED" and el > 60 then st, t0 = 1, el end
  elseif st == 1 and el > t0 + 2 then st = 2; make(); on = true
    if HM then SIM.disk["/heights.dat"] = map(); local ok, e = pcall(F.api.FR.hmLoad); if not ok then print("LOAD " .. tostring(e)) end else F.cmd("terrain " .. 63 + TOP) end
    F.cmd("wp clr"); F.cmd("dest A/22"); F.cmd("crz " .. math.floor(F.api.FR.autoCrz(24000)))
  elseif st == 2 and el > t0 + 6 then if M.phase ~= "PARKED" then st = 3 elseif el > t0 + 24 then st = 9; m.why = tostring(M.msg); S.duration = el elseif el > (S.nx or 0) then S.nx = el + 3; local o = os.getenv("OPP") and tostring(M.msg):match("BETTER (%S+)"); if o then F.cmd("dest " .. o); m.opp = o end; F.cmd("auto"); if M.phase == "PARKED" and tostring(M.msg):find("^HILL AHEAD") then st = 9; m.why = tostring(M.msg); S.duration = el end end
  elseif st == 3 then
    if (M.phase == "FLARE" or M.phase == "ROLLOUT") and not S.sd and F.S.onGround then for k, r in pairs(F.AIRPORTS) do if k == F.PLAN.dest then local q = math.rad(r.crs); S.sd = math.abs((SIM.x - r.x) * math.cos(q) + (SIM.z - r.z) * math.sin(q)) end end end
    if os.getenv("TRC") and M.phase ~= "ROLLOUT" and el > (S.pp or 0) and #log < 14 then S.pp = el + tonumber(os.getenv("TRC")); local a, b = -((SIM.x - dx * L) * dx + (SIM.z - dz * L) * dz), (SIM.x - R[1][1]) * -dz + (SIM.z - R[1][2]) * dx; local A = F.api.APP(F.AIRPORTS["A/22"])
      if a > -14000 then print(("P %.0f %s %s a %.0f side %.0f y %.0f gnd %.0f V %.0f vmin %.0f fpa %.1f | gs %.1f aim %.0f vapp %.0f faf %.0f hi %.0f fafD %.0f ifD %.0f bad %s"):format(el, M.phase, tostring(F.NAV.wpName), a, b, SIM.y, gh(SIM.x, SIM.z) + 63, F.S.V, F.api.FR.vMin(), F.S.fpa, A.gs, A.aim, A.vapp, A.fafAlt or 0, A.hiAlt or 0, A.fafDist, A.ifDist, tostring(A.obsBad))) end end
    if (M.phase == "AIR" or M.phase == "APPROACH") and F.S.ra > 0 then local x, z = SIM.x, SIM.z; local r = SIM.y - P.gearY - gh(x, z); local far = true
      for _, q in ipairs(R) do local a, b = (x - q[1]) * dx + (z - q[2]) * dz, math.abs((x - q[1]) * -dz + (z - q[2]) * dx); if b < 300 and a > -2500 and a < L + 2500 then far = false end end
      if far and r < m.lo then m.lo, m.x, m.z, m.y, m.w = r, x, z, SIM.y, M.phase .. " " .. tostring(F.NAV.wpName) end end
    if M.phase == "PARKED" and el > t0 + 60 then st = 4; S.duration = el + 1 end end
  if st >= 2 and M.msg ~= last then last = M.msg; if not tostring(last):match("^SEQ") then log[#log + 1] = tostring(last):sub(1, 44) end end
end
function S.report(F, SIM, P) local a = -((SIM.x - dx * L) * dx + (SIM.z - dz * L) * dz)
  return ("END MTN %s seed %d %s | lowest %.0f m at x %.0f z %.0f Y %.0f (%s) top %d | touched %.0f m beside, stopped %.0f m into A/22 | %s"):format(tostring(F.CFG.profile), seed, st == 4 and "LANDED" or st == 9 and "REFUSED " .. m.why or "STATE " .. st .. " " .. F.M.phase .. (SIM.crashed and " CRASHED" or ""), m.lo, m.x or 0, m.z or 0, m.y or 0, m.w or "", F.CFG.ceiling, S.sd or -1, a, table.concat(log, " > "):sub(1, 420)) end
function S.stage() return st end      -- 2: standing at B, about to fly back; 3: on the way
return S
