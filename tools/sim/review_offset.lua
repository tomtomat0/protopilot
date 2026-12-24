-- review: takeoff started beside the saved centreline (LATOFF m to the right, HDGOFF deg off): the roll now steers to the saved line
local S = { t0 = 1000, duration = 40, events = {} }
local crs, LEN = 36, 3000
local c = math.rad(crs); local dx, dz, rx, rz = math.sin(c), -math.cos(c), math.cos(c), math.sin(c)
local LAT, HO = tonumber(os.getenv("LATOFF") or 35), tonumber(os.getenv("HDGOFF") or 0)
function S.init(SIM) SIM.y = 68.86; SIM.psi = crs + HO; SIM.th = 0.5; SIM.onGround = true; SIM.x = rx * LAT; SIM.z = rz * LAT end
local function ev(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
ev(0.1, function(F)
  F.FUEL.hydOk = true
  if os.getenv("NORWY") ~= "1" then F.cmd(("rwy ends SIM 0 0 %d %d 63"):format(math.floor(dx * LEN + 0.5), math.floor(dz * LEN + 0.5))) end
  F.cmd("wp clr"); F.cmd(("wp add UPW %d %d"):format(math.floor(dx * 9000), math.floor(dz * 9000)))
end)
ev(1, function(F) F.cmd("auto") end)
local maxHd, maxRoll, minLat, maxLat, lastMsg, liftLat = 0, 0, 1e9, -1e9, nil, nil
function S.every(F, SIM, P, el)
  if F.M.msg ~= lastMsg then lastMsg = F.M.msg; SIM.events[#SIM.events + 1] = ("t=%.0f MSG %s"):format(el, tostring(lastMsg)) end
  local lat = SIM.x * rx + SIM.z * rz
  if SIM.onGround and el > 1 then
    local d = math.abs(((F.S.hdg - crs + 180) % 360) - 180); maxHd = math.max(maxHd, d)
    minLat = math.min(minLat, lat); maxLat = math.max(maxLat, lat); maxRoll = math.max(maxRoll, math.abs(SIM.ph or 0))
  elseif not liftLat and el > 5 then liftLat = lat end
end
function S.report(F, SIM)
  return ("END phase=%s rwyDepId=%s start lat=%d  ground lat range %.0f..%.0f  max hdg off rwy=%.1f deg  lat at liftoff=%s crashed=%s"):format(
    F.M.phase, tostring(F.api.rwyUnder and "n/a"), LAT, minLat, maxLat, maxHd, tostring(liftLat and math.floor(liftLat)), tostring(SIM.crashed))
end
return S
