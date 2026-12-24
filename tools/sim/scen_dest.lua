-- The destination is changed by command in flight: does the route follow, and does the plane land on the new runway?  KIND=plain|hold|appr
local S = { t0 = 1000, duration = 1500, events = {} }
local KIND = os.getenv("KIND") or "plain"
local function put(p, s) local f = fs.open(p, "w"); f.write(s); f.close() end
function S.init(SIM)
  SIM.x, SIM.z, SIM.y = 0, 0, 68.86 + 100; SIM.psi = 0; SIM.th = 4; SIM.onGround = false; SIM.vx, SIM.vy, SIM.vz = 0, 0, -95
  put("/airports.txt", '{ ["B/36"] = { x = 0, z = -26000, crs = 0, elev = 63, len = 1500, apt = "B" }, ["C/09"] = { x = 16000, z = -9000, crs = 90, elev = 63, len = 1500, apt = "C" } }')
  put("/fplan.txt", '{ dest = "B/36", crz = 150, wps = { { name = "ONE", x = 1500, z = -7000, id = 1 } } }')
end
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true end }
S.events[2] = { t = 5, fn = function(F) F.cmd("auto"); F.cmd("reroute 1") end }
local done, last, log = false, nil, {}
local function route(F) local L = F.api and F.NAV end
function S.every(F, SIM, P, el)
  local m = tostring(F.M.msg); if m ~= last then last = m; log[#log + 1] = math.floor(el) .. ":" .. m end
  if KIND == "hold" and el > 20 and not S.h then S.h = true; F.cmd("hold here") end
  if KIND == "hold" and el > 260 and not S.x then S.x = true; F.cmd("hold exit") end
  local go = (KIND == "appr") and (F.M.phase == "APPROACH" and F.S.ra < 70) or (KIND ~= "appr" and el > 60)
  if go and not done then done = el; F.cmd("dest C/09") end
  if F.M.phase == "PARKED" and el > 60 then S.duration = math.min(S.duration, el + 1) end
end
function S.report(F, SIM)
  local ok = F.M.phase == "PARKED" and not SIM.crashed and math.abs(SIM.z + 9000) < 25 and SIM.x > 16000 and SIM.x < 17500
  return ("%s DEST %s changed at %s, stopped x=%.0f z=%.0f %s t=%.0f | %s"):format(ok and "PASS" or "FAIL", KIND, tostring(done), SIM.x, SIM.z, F.M.phase, S.duration, table.concat(log, " > "))
end
return S
