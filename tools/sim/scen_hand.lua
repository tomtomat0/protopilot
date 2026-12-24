-- hand flying, then back to the route: does it still land?   KIND=man|off|alt   BACK=lnav|vnav
local S = { t0 = 1000, duration = 900, events = {} }
local KIND, BACK = os.getenv("KIND") or "man", os.getenv("BACK") or "lnav"
local function put(p, s) local f = fs.open(p, "w"); f.write(s); f.close() end
function S.init(SIM)
  SIM.x, SIM.z, SIM.y = 0, 0, 68.86 + 100; SIM.psi = 0; SIM.th = 4; SIM.onGround = false; SIM.vx, SIM.vy, SIM.vz = 0, 0, -95
  put("/airports.txt", '{ ["B/36"] = { x = 1000, z = -26000, crs = 0, elev = 63, len = 1500, apt = "B" } }'); put("/fplan.txt", '{ dest = "B/36", crz = 150, wps = {} }')
end
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true end }
S.events[2] = { t = 5, fn = function(F) F.cmd("reroute 1"); F.cmd("auto") end }
S.events[3] = { t = 30, fn = function(F) if KIND == "man" then F.cmd("man") elseif KIND == "off" then F.cmd("ap off") else F.cmd("ap off"); F.cmd("ap alt 150") end end }
S.events[4] = { t = 40, fn = function(F) F.cmd(BACK) end }
local last, log = nil, {}
function S.every(F, SIM, P, el)
  local m = tostring(F.M.msg); if m ~= last then last = m; log[#log + 1] = math.floor(el) .. ":" .. m end
  if F.M.phase == "PARKED" and el > 60 then S.duration = math.min(S.duration, el + 1) end
end
function S.report(F, SIM)
  local ok = F.M.phase == "PARKED" and not SIM.crashed and math.abs(SIM.x - 1000) < 25 and SIM.z < -26000 and SIM.z > -27500
  if KIND == "alt" and BACK == "lnav" then ok = F.M.phase == "AIR" and not SIM.crashed and table.concat(log):find("NOT LANDING") end      -- height by hand: flies past, but says so
  return ("%s HAND %s/%s stopped x=%.0f z=%.0f %s %s/%s | %s"):format(ok and "PASS" or "FAIL", KIND, BACK, SIM.x, SIM.z, F.M.phase, F.M.lat, F.M.vert, table.concat(log, " > "))
end
return S
