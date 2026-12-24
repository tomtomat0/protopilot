-- computer switched off and on in the air on a flight without a destination. KIND=orb|area|plain (area: in lane K)
local E = os.getenv; local K = E("KIND") or "orb"
local S = { t0 = 1000, duration = tonumber(E("DUR") or 500), events = {} }
local function put(p, s) local f = fs.open(p, "w"); f.write(s); f.close() end
function S.init(SIM)
  SIM.x, SIM.z, SIM.y = 3000, -14000, 140; SIM.psi = 0; SIM.th = 4; SIM.onGround = false; SIM.vx, SIM.vy, SIM.vz = 0, 0, -95
  local h = ({ orb = "{ orb = 4000, crs = 0 }", area = "{ crs = 0, area = { w = 6000, l = 6000, s = 1000 } }", plain = "nil" })[K]
  put("/airports.txt", '{ ["B/36"] = { x = 0, z = -42000, crs = 0, elev = 63, len = 2500, apt = "B" } }')
  put("/fplan.txt", '{ crz = 140, nid = 2, wps = { { name = "ONE", x = 6000, z = -14000, id = 1, hold = ' .. h .. ' } } }')
  put("/resume.txt", ('{ t = 990, on = true, kind = "wp", pi = 1%s }'):format(K == "area" and ', ar = { ["1/6000/-14000/6000/6000/1000/0"] = { key = "1/6000/-14000/6000/6000/1000/0", id = 1, k = 4, V = 108, R = 3200, su = 1, sv = 1, n = 11 } }' or ""))
end
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true end }
local log, last, k0, d0, d1 = {}, nil, nil, 1e9, 0
function S.every(F, SIM, P, el)
  local m = tostring(F.M.msg); if m ~= last then last = m; log[#log + 1] = math.floor(el) .. ":" .. m end
  local L = F.api.FR.arCur(); if L and not k0 then k0 = L.ar end; if L then S.k = L.ar end
  if el > 300 then local d = math.sqrt((SIM.x - 6000) ^ 2 + (SIM.z + 14000) ^ 2); d0, d1 = math.min(d0, d), math.max(d1, d) end
end
function S.report(F, SIM)
  local ok = not SIM.crashed and F.M.ap and F.M.phase == "AIR" and F.M.lat == "LNAV" and not F.PLAN.dest and d1 < 14000
  if K == "area" then ok = ok and k0 == 4 and S.k >= 4 else ok = ok and F.M.hold ~= nil end
  if K == "orb" then ok = ok and d1 - d0 < 150 end
  return ("%s PATREST %s lane %s..%s d %.0f..%.0f %s/%s hold=%s | %s"):format(ok and "PASS" or "FAIL", K, tostring(k0), tostring(S.k), d0, d1, F.M.phase, F.M.lat, tostring(F.M.hold ~= nil), table.concat(log, " > "))
end
return S
