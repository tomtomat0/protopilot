-- Computer switched back on in flight: does it go on with the trip and land?   KIND=wp|if|rwy|hold|stale, X Z HDG
local S = { t0 = 1000, duration = 900, events = {} }
local E = os.getenv; local KIND = E("KIND") or "wp"
local X, Z, H = tonumber(E("X") or 0), tonumber(E("Z") or -4000), tonumber(E("HDG") or 0)
local function put(p, s) local f = fs.open(p, "w"); f.write(s); f.close() end
function S.init(SIM)
  SIM.x, SIM.z, SIM.y = X, Z, 68.86 + tonumber(E("AGL") or 80); SIM.psi = H; SIM.th = 4; SIM.onGround = false
  local c = math.rad(H); SIM.vx, SIM.vy, SIM.vz = math.sin(c) * 85, 0, -math.cos(c) * 85
  if tonumber(E("FREEZE") or 0) > 0 then SIM.vx, SIM.vz = 0, 0 end
  put("/airports.txt", '{ ["B/36"] = { x = 0, z = -22000, crs = 0, elev = 63, len = 1500, apt = "B" } }')
  put("/fplan.txt", '{ dest = "B/36", crz = 140, wps = { { name = "ONE", x = 0, z = -2000, id = 1 }, { name = "TWO", x = 5000, z = -7000, id = 2 } } }')
  put("/resume.txt", ('{ t = %d, on = %s, kind = "%s", pi = %s, dest = "B/36" }'):format(KIND == "stale" and -5000 or 990, KIND == "hold" and "false" or "true", (KIND == "hold" or KIND == "stale") and "wp" or KIND, KIND == "wp" and "2" or "nil"))
end
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true end }
local log, last = {}, nil
local FZ = tonumber(E("FREEZE") or 0); local keep
function S.every(F, SIM, P, el)
  if FZ > 0 then      -- the world stands still for the first seconds
    if not keep then keep = { SIM.x, SIM.y, SIM.z, SIM.vx, SIM.vy, SIM.vz } end
    if el < FZ then SIM.x, SIM.y, SIM.z = keep[1], keep[2], keep[3]; SIM.vx, SIM.vy, SIM.vz = 0, 0, 0; S.sawParked = F.M.phase == "PARKED"; return
    elseif not S.freed then S.freed = true; SIM.vx, SIM.vy, SIM.vz = -0 + math.sin(math.rad(H)) * 85, 0, -math.cos(math.rad(H)) * 85 end
  end
  local m = tostring(F.M.msg); if m ~= last then last = m; log[#log + 1] = math.floor(el) .. ":" .. m end
  if F.M.phase == "PARKED" and el > 30 then S.duration = math.min(S.duration, el + 1) end
  if (KIND == "hold" or KIND == "stale") and el > 30 then S.duration = 31 end
end
function S.report(F, SIM)
  local ok; if KIND == "hold" or KIND == "stale" then ok = F.M.lat == "HDG" else ok = F.M.phase == "PARKED" and not SIM.crashed and math.abs(SIM.x) < 25 and SIM.z < -21900 end
  if FZ > 0 then print("parked while frozen: " .. tostring(S.sawParked)) end
  if SIM.notes then print("NOTES " .. SIM.notes) end
  return ("%s RESUME %s x=%.0f z=%.0f %s | %s"):format(ok and "PASS" or "FAIL", KIND, SIM.x, SIM.z, F.M.phase .. "/" .. F.M.lat, table.concat(log, " > "))
end
return S
