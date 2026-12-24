-- a flight round a place. KIND=orb|area|plain, RAD, AW, AL, AS, CRS, DEST=1 (else none), WX WZ place, GOAL seconds of circling; then DIVERT (or EXIT HOLD with DEST) and landing. OWN profile or PLANE=
local E = os.getenv; local N = function(k, d) return tonumber(E(k)) or d end
local S = { t0 = 1000, duration = N("DUR", 6000), events = {} }
local K, X, Z = E("KIND") or "orb", N("WX", 6000), N("WZ", -14000)
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true
  F.cmd("rwy ends HOME 0 0 0 -2000 63"); F.cmd("rwy ends FAR 3000 -46000 3000 -48000 63"); F.cmd("land flat")
  if E("DEST") then F.cmd("dest FAR/36") else F.PLAN.dest = nil end
  local h; if K == "orb" then h = { orb = N("RAD", 4000), turn = E("TURN") or "R", crs = 0 } elseif K == "area" then h = { area = { w = N("AW", 6000), l = N("AL", 6000), s = N("AS", 1000) }, crs = N("CRS", 0) } end
  if E("ALT") and h then h.alt = N("ALT") end
  if E("ZONE") then F.cmd("zone " .. E("ZONE")) end      -- "N X Z R"
  F.PLAN.wps = { { name = "PT1", x = X, z = Z, id = 1, hold = h } }; F.PLAN.nid = 2; F.PLAN.crz = N("CRZ", 158); F.api.savePlan(); F.api.buildRoute(0, 0) end }
local st, log, last, e, n, nx, cov = 0, {}, nil, {}, 0, 0, {}
local function say(s) log[#log + 1] = s end
function S.every(F, SIM, P, el)
  local M = F.M; F.FUEL.hydOk = true; local m = tostring(M.msg); if m ~= last then last = m; if not m:find("^SEQ") then say(math.floor(el) .. ":" .. m) end end
  if os.getenv("TR") and math.floor(el / 10) ~= S.trq then S.trq = math.floor(el / 10); do local o = {}; for k, q in ipairs((F.ROUTE())) do o[#o + 1] = ("%s:%s%s(%.0f,%.0f)"):format(k, q.kind, q.ent and "E" or q.hold and "H" or "", q.x, q.z) end; o = table.concat(o, " "); if o ~= S.ro then S.ro = o; print("RT " .. math.floor(el) .. " " .. o:sub(1, 400)) end end; local R, i = F.ROUTE(); local r = R[i] or {}; local at = F.api.FR.arAt or {}; print(("TR %.0f V %.0f y %.0f roll %.0f trk %.0f xtk %.0f wp %.0f ar %s%s x %.0f z %.0f R %s Vp %s nR %d"):format(el, F.S.V, SIM.y, F.S.roll, F.S.trk, F.NAV.xtk or 0, F.NAV.wpDist or 0, tostring(r.ar), r.arO and "o" or "", SIM.x, SIM.z, tostring(at.R), tostring(at.V), #R)) end
  if SIM.fuel and E("FUEL0") and el - (S.fl or -9) > 5 then S.fl = el; local U = F.FUEL; U.fuelN = (U.fuelN or 0) + 1; U.tanks = {}; U.e[1], U.e[2] = SIM.fuelOf(1), SIM.fuelOf(2) end
  if E("ZONE") and F.S.ra > 30 then for _, q in ipairs(F.api.FR.nfL or {}) do local zd = math.sqrt((SIM.x - q.x) ^ 2 + (SIM.z - q.z) ^ 2) - q.r; S.zd = math.min(S.zd or 1e9, zd) end end
  if st == 0 and el > 14 then st = 1; F.cmd("auto") end
  local dx, dz = SIM.x - X, SIM.z - Z; local d = math.sqrt(dx * dx + dz * dz)
  if st == 1 and K == "area" and F.api.FR.arAt then st = 2; S.t = el end
  if st == 1 and K ~= "area" and M.hold then st = 2; S.t = el; say("HOLD@" .. math.floor(el)) end
  if st == 2 and K == "area" then
    local at = F.api.FR.arAt; local c = math.rad(N("CRS", 0)); local u = dx * math.sin(c) - dz * math.cos(c); local R, i = F.ROUTE(); local r = R[i]
    if r and r.ar and r.arE and not r.arO and math.abs(u) < N("AL", 6000) / 2 then local x = F.NAV.xtk or 0; local b = cov[r.ar] or { 0, 1e9, -1e9 }; cov[r.ar] = b; b[1] = math.max(b[1], math.abs(x)); b[2] = math.min(b[2], u); b[3] = math.max(b[3], u) end
    if at and at.done or not at then st = 3; S.t = el; say("DONE@" .. math.floor(el)) end end
  if st == 2 and K ~= "area" and el > S.t + 150 then n = n + 1; e[1] = (e[1] or 0) + d; e[2] = math.min(e[2] or 1e9, d); e[3] = math.max(e[3] or 0, d) end
  if st == 2 and K ~= "area" and el > S.t + N("GOAL", 900) then S.lap = M.hold and M.hold.lap; F.cmd("hold exit"); say("EXIT@" .. math.floor(el)); st = 3; S.t = el end
  if E("FUEL0") and M.phase ~= "PARKED" then st = math.max(st, 2); S.t = S.t or el; if el > 200 then st = 5 end end
  if st == 3 and not E("DEST") and el > S.t + (K == "area" and 400 or 30) then S.still = M.hold ~= nil; F.cmd("divert FAR/36"); st = 4 end
  if st == 5 and el > 200 and M.phase == "PARKED" and not S.ok then S.still = true; K = "fuel" end
  if st >= 3 and M.phase == "PARKED" and not S.ok then S.duration = el + 1; S.ok = true; S.at = (F.PLAN.dest or "-") .. (" x%.0f z%.0f"):format(SIM.x, SIM.z) end
end
function S.report(F, SIM)
  local c, lo, k, w = {}, true, 0, 0; for q, b in pairs(cov) do k = k + 1; w = math.max(w, b[1]); if b[1] > 100 or b[2] > -N("AL", 6000) / 2 + 100 or b[3] < N("AL", 6000) / 2 - 100 then lo = false; c[#c + 1] = ("%d:%.0f[%.0f,%.0f]"):format(q, b[1], b[2], b[3]) end end
  if K == "fuel" then lo = true end; if E("ZONE") and K == "area" then lo = k >= N("WANT", 4) and S.zd > 0; c[#c + 1] = k .. " lanes" elseif K == "area" then local want = math.max(1, math.ceil(N("AW", 6000) / N("AS", 1000) - 0.05)); if k ~= want then lo = false end; c[#c + 1] = k .. " of " .. want .. " flown, worst " .. math.floor(w) .. " m beside" end
  local ok = S.ok and not SIM.crashed and lo and (E("DEST") or S.still)
  return ("%s PAT %s at=" .. tostring(S.at) .. " zone=" .. tostring(S.zd and math.floor(S.zd)) .. " ok=%s still=%s lap=%s r mean %.0f min %.0f max %.0f t=%.0f lanes %s | %s"):format(ok and "PASS" or "FAIL", K, tostring(S.ok), tostring(S.still), tostring(S.lap), (e[1] or 0) / math.max(n, 1), e[2] or 0, e[3] or 0, S.duration, table.concat(c, " "), table.concat(log, " > "))
end
return S
