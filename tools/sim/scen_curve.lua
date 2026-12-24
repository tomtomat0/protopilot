-- The world uses another air curve (CURVE = Sable JSON file). Fly 60 km at height CRZ with the SERVER curve selected, land.
local S = dofile(os.getenv("SIMDIR") .. "/scen_cruise.lua")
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
local CR = tonumber(os.getenv("CRZ") or 140); local st = { mx = 0, mn = 1e9, msgs = {} }
S.duration = 2400
local c = math.rad(36); local dx, dz = math.sin(c), -math.cos(c)
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true
  F.cmd("rwy ends A 0 0 941 -1294 63"); local X, Z = math.floor(dx * 60000), math.floor(dz * 60000)
  F.cmd(("rwy ends B %d %d %d %d 63"):format(X, Z, X + 941, Z - 1294)); F.cmd("wp clr"); if os.getenv("TURN") then F.cmd(("wp add C1 %d %d"):format(math.floor(dx * 28000), math.floor(dz * 28000))); F.cmd(("wp add C2 %d %d"):format(math.floor(dx * 28000 - dz * 12000), math.floor(dz * 28000 + dx * 12000))) end; if os.getenv("VMO") then F.cmd("vmo " .. os.getenv("VMO")) end; F.cmd("dest B/04"); F.cmd("air use SERVER") end }
S.events[2] = { t = 3, fn = function(F) st.ceil = F.CFG.ceiling; F.cmd("crz " .. CR); st.crz = F.PLAN.crz; F.cmd("auto") end }
local e0 = S.every
function S.every(F, SIM, P, el) e0(F, SIM, P, el)
  if F.M.phase == "AIR" then st.mx = math.max(st.mx, SIM.y)
    if math.abs(SIM.y - (F.NAV.hTgt or 0)) < 6 and SIM.y > CR - 8 and not st.lvl then st.lvl = el end
    if st.lvl and el > st.lvl + 40 and (F.NAV.hTgt or 0) == F.PLAN.crz and F.M.vph ~= 'DES' then st.lo = math.min(st.lo or 1e9, SIM.y); st.hi = math.max(st.hi or 0, SIM.y); st.vs = (st.vs or 0) + F.S.V; st.n = (st.n or 0) + 1; st.pr = F.S.press; st.pit = F.S.pitch end end
  if F.M.msg ~= st.last then st.last = F.M.msg; if not st.msgs[st.last] and not tostring(st.last):match("^SEQ") then st.msgs[st.last] = true; st.msgs[#st.msgs + 1] = st.last end end
end
function S.report(F, SIM) return (((st.lo and st.lo < CR - 25) and "SAGGED " or "") .. "END CURVE phase=%s crz=%s top height=%s | level flight between %.1f and %.1f at %.0f m/s, pitch %.1f, air %.3f | highest %.0f | sink %.2f crashed=%s | %s"):format(F.M.phase, tostring(st.crz), tostring(st.ceil), st.lo or -1, st.hi or -1, (st.vs or 0) / math.max(st.n or 0, 1), st.pit or 0, st.pr or 0, st.mx, SIM.maxVsTd, tostring(SIM.crashed), table.concat(st.msgs, " > "):sub(1, 330)) end
return S
