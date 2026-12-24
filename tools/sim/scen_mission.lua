-- ground start on runway SIM (crs 36), circuit with a constraint, autoland
local S = { t0 = 1000, duration = tonumber(os.getenv("DUR") or 900), events = {} }
if os.getenv("PX") then S.P = load("return " .. os.getenv("PX"))() end
local crs = 36
function S.init(SIM) SIM.y = 68.86; SIM.psi = crs; SIM.th = 0.5; SIM.onGround = true; SIM.x = 0; SIM.z = 0 end
local function ev(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
ev(0.1, function(F)
  F.FUEL.hydOk = true
  F.cmd("rwy add SIM 0 0 " .. crs .. " 63")
  local c = math.rad(crs); local dx, dz, rx, rz = math.sin(c), -math.cos(c), math.cos(c), math.sin(c)
  local function P(a, r) return math.floor(dx * a + rx * r), math.floor(dz * a + rz * r) end
  F.cmd("wp clr")
  local x, z = P(6000, 0); F.cmd(("wp add UPW %d %d"):format(x, z))
  x, z = P(7500, 5000); F.cmd(("wp add XWD %d %d"):format(x, z))
  x, z = P(-3000, 5000); F.cmd(("wp add DWN %d %d %s @"):format(x, z, os.getenv("C3") or "110"))
  x, z = P(-12000, 4500); F.cmd(("wp add BSE %d %d"):format(x, z))
  F.cmd("crz " .. (os.getenv("CRZ") or "140")); F.cmd("dest SIM")
end)
ev(1, function(F) F.cmd("auto") end)
local mx = { roll = 0, rollT = 0 }
function S.every(F, SIM, P, el)
  if not SIM.onGround then mx.roll = math.max(mx.roll, math.abs(SIM.ph)) end
  if F.M.phase == "PARKED" and el > 60 and not S.parkedT then S.parkedT = el; S.duration = el + 1 end
end
function S.report(F, SIM)
  local rw = F.AIRPORTS.SIM; local c = math.rad(rw.crs)
  local along = (SIM.x - rw.x) * math.sin(c) + (SIM.z - rw.z) * -math.cos(c)
  local lat = (SIM.x - rw.x) * math.cos(c) + (SIM.z - rw.z) * math.sin(c)
  return string.format("END phase=%s parkedT=%s along=%.0f lat=%.1f maxRoll=%.1f maxTdSink=%.2f", F.M.phase, tostring(S.parkedT), along, lat, mx.roll, SIM.maxVsTd)
end
return S
