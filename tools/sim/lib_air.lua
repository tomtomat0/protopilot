-- CURVE=file: the world has that air (from scen_curve.lua)
if not os.getenv("CURVE") then return end
local pts = {}
do local f = assert(io.open(os.getenv("CURVE"))); local s = f:read("a"); f:close()
  for a, v, m in s:gmatch('"altitude":%s*([%-%d%.]+),%s*"value":%s*([%-%d%.]+),%s*"slope":%s*([%-%d%.]+)') do pts[#pts + 1] = { altitude = tonumber(a), value = tonumber(v), slope = tonumber(m) } end end
assert(#pts >= 2, "no curve points")
local function H(y)
  if y <= pts[1].altitude then return pts[1].value end
  for i = 2, #pts do local A, B = pts[i - 1], pts[i]
    if y <= B.altitude then local h = B.altitude - A.altitude; local t = (y - A.altitude) / h
      return math.max(0, (2*t^3-3*t^2+1)*A.value + (t^3-2*t^2+t)*h*A.slope + (-2*t^3+3*t^2)*B.value + (t^3-t^2)*h*B.slope) end end
  return pts[#pts].value
end
SIM.srvPts = pts; SIM.worldP = H
