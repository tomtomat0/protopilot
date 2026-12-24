-- One simulated flight for the tuner (ppimport/tune.py): from runway A to runway B, flown by the autopilot alone. What happens is written
-- as lines "@@ key=value"; the files the flight leaves on the computer's disk as "@F name text". SPEC.pp.job says what is special about it:
--   lenA, lenB runway lengths, dist from A to B, gust m/s, seed, gaAt height of a go-around, deadAt = "climb"|"cruise" + dead = engine number,
--   track = true: twice a second one line "@T t x y z speed pitch bank heading phase", at once, for a picture of the flight while it is flown,
--   gs / dV / bank ... already stand in the files, need = true: B is exactly as long as the autopilot says it needs,
--   line = the terrain line of the server (no mountain is higher than this Y)
local J = SPEC.pp.job
local S = { t0 = 1000, duration = J.max or 900, events = {} }
local st, R = { msgs = {}, bank = 0, slip = 0, ga = 0 }, {}
local ang = math.rad(36); local dx, dz = math.sin(ang), -math.cos(ang)
local A0, B0 = J.lenA or 5000, J.lenB or 5000
local D = J.dist or 24000; local BX, BZ = math.floor(dx * D + 3000), math.floor(dz * D)
math.randomseed(J.seed or 1)
local gp, gq = 1.5 + 4.5 * math.random(), 6 * math.random()
-- the world's own air (SPEC.pp.air), as tools/sim/curvelib.lua gives it: pressure(y) and the points the game would tell
local function curve(p)
  return function(y)
    if y <= p[1].altitude then return p[1].value end
    for i = 2, #p do local A, B = p[i - 1], p[i]; if y <= B.altitude then local h = B.altitude - A.altitude; local t = (y - A.altitude) / h
      return math.max(0, (2*t^3-3*t^2+1)*A.value + (t^3-2*t^2+t)*h*A.slope + (-2*t^3+3*t^2)*B.value + (t^3-t^2)*h*B.slope) end end
    return p[#p].value end, p
end
function S.init(SIM, P) if SPEC.pp.air then SIM.worldP, SIM.srvPts = curve(SPEC.pp.air) end; SIM.psi = 36; SIM.x, SIM.z = 0, 0; SIM.onGround = true; st.noise = P.sensorNoise end
if J.track then io.stdout:setvbuf("line") end
local function ends(F, id, x, z, l) F.cmd(("rwy ends %s %d %d %d %d 63"):format(id, x, z, math.floor(x + dx * l + 0.5), math.floor(z + dz * l + 0.5))) end
S.events[1] = { t = 0.2, fn = function(F)
  F.FUEL.hydOk = true; if SPEC.pp.air then F.cmd("air use SERVER") end; F.cmd(J.line and ("terrain %d"):format(J.line) or "land flat")
  ends(F, "A", 0, 0, A0); ends(F, "B", BX, BZ, B0); F.cmd("wp clr"); F.cmd("dest B/04")
  local ap = F.api.APP(F.AIRPORTS["B/04"]); R.need, R.needS, R.gs, R.vapp = ap.need, ap.needS, ap.gs, ap.vapp; R.toNeed = F.api.toNeedMin()
  if J.need then B0 = math.max(math.ceil(ap.needS * (J.need == true and 1 or J.need)) + 1, 120); ends(F, "B", BX, BZ, B0); F.cmd("dest B/04") end
  R.lenB = B0; R.Vapp, R.V2, R.Vcrz, R.Vmo, R.bankLim = F.CFG.Vapp, F.CFG.V2, F.CFG.Vcrz, F.CFG.Vmo, F.CFG.maxBank
  R.ceil = F.api.AIR.ceil or F.CFG.ceiling
end }
S.events[2] = { t = 3, fn = function(F) F.cmd("auto"); if F.M.phase ~= "TAKEOFF" then st.no = tostring(F.M.msg); F.cmd("auto") end; st.go = F.M.phase == "TAKEOFF" end }
function S.every(F, SIM, P, el)
  if not F then return end
  local M = F.M
  if J.track and el >= (st.tr or 0) then st.tr = el + 0.5
    io.stdout:write(("@T %.1f %.0f %.1f %.0f %.1f %.1f %.1f %.0f %s\n"):format(el, SIM.x, SIM.y, SIM.z, SIM.V, SIM.th, SIM.ph, SIM.psi, (tostring(M.phase == "AIR" and M.vph or M.phase):gsub("%s", "_")))) end
  if M.msg ~= st.last then st.last = M.msg; local m = tostring(M.msg)
    if m:find("GO.?AROUND") then st.ga = st.ga + 1 end
    if not m:match("^SEQ") and #st.msgs < 60 then st.msgs[#st.msgs + 1] = ("%.0f:%s"):format(el, m) end end
  if not st.up and not SIM.onGround and SIM.minClr and SIM.y - P.gearY > 1.5 then st.up = el; R.vlo = SIM.V; R.run = math.sqrt(SIM.x ^ 2 + SIM.z ^ 2); R.pitchLo = SIM.th end
  if J.gust and st.up then local g = J.gust; P.windX, P.windZ = g * math.sin(el * 6.28 / gp + gq), g * math.sin(el * 6.28 / gp / 1.37) end
  if st.up and (M.phase == "AIR" or M.phase == "APPROACH" or M.phase == "FLARE") then
    st.bank = math.max(st.bank, math.abs(SIM.ph)); st.pmin = math.min(st.pmin or 99, SIM.th); st.pmax = math.max(st.pmax or -99, SIM.th)
    st.vmin = math.min(st.vmin or 1e9, SIM.V)
    if M.phase == "AIR" and M.vph ~= "CRZ" and not st.crz then st.v3 = (st.v3 or SIM.vy) + (SIM.vy - (st.v3 or SIM.vy)) * 0.02; if el > st.up + 8 then R.climb = math.max(R.climb or 0, st.v3) end end
    if M.phase == "AIR" and M.vph == "CRZ" and not J.gaT then st.crz = st.crz or el; if el > st.crz + 40 then
      R.vcrz = math.max(R.vcrz or 0, SIM.V); R.crzY = SIM.y; local dv = SIM.y - (F.NAV.hTgt or SIM.y); st.hd = math.max(st.hd or 0, math.abs(dv)); st.pc0, st.pc1 = math.min(st.pc0 or 99, SIM.th), math.max(st.pc1 or -99, SIM.th)
      R.thr = F.thr and F.thr() or F.api.FR.thrNow() end end
    if math.abs(SIM.el or 0) > 0.93 then st.stop = (st.stop or 0) + 0.05 end
    if J.dead and not st.dead and (J.deadAt == "climb" and SIM.y - P.gearY > 25 or J.deadAt ~= "climb" and st.crz and el > st.crz + 50) then st.dead = el; SIM.engDead[J.dead] = true end
    if J.gaAt and not st.gad and (M.phase == "APPROACH" or M.phase == "FLARE") and SIM.y - P.gearY < J.gaAt then st.gad = true; F.cmd("ga"); st.low = 1e9 end
    if st.gad and M.phase == "AIR" then st.low = math.min(st.low or 1e9, SIM.y - P.gearY) end
  end
  if st.up and SIM.onGround and not st.td and el > st.up + 5 then      -- the wheels touch: where, seen from the start of runway B
    st.td = el; local x, z = SIM.x - BX, SIM.z - BZ
    R.td = x * dx + z * dz; R.off = x * -dz + z * dx; R.vtd = SIM.V; R.thtd = SIM.th; R.phtd = SIM.ph
  end
  if st.up and not R.tuneT and el < st.up + 120 then      -- before the autopilot has measured its controls: how far off the line of the runway, how much it rocks
    if tostring(M.msg):find("TUNED") then R.tuneT = el else
      if el < st.up + 8 then R.xmax = math.max(R.xmax or 0, math.abs(SIM.x * -dz + SIM.z * dx)); R.wob0 = math.max(R.wob0 or 0, math.abs(SIM.ph)) end
      st.ps, st.pn = (st.ps or 0) + math.abs(SIM.p), (st.pn or 0) + 1; R.wob = st.ps / st.pn end end
  if st.go and M.phase == "PARKED" and el > 8 and not st.park then st.park = el; S.duration = el + 2 end
  if not st.go and el > 6 then S.duration = 0 end
  if st.dead and SIM.maxBeta then st.slip = SIM.maxBeta end
end
local function out(k, v) if v ~= nil then print("@@ " .. k .. "=" .. tostring(v)) end end
local function report(F, SIM, P, why)
  if SIM.crashed or why then R.result = why and "STOPPED" or "CRASH"
  elseif not st.go then R.result = "REFUSED"
  elseif not st.up then R.result = "NO TAKEOFF"
  elseif not st.park or not st.td then R.result = "NEVER DOWN" else R.result = "OK" end
  if st.td then local x, z = SIM.x - BX, SIM.z - BZ; R.stop = x * dx + z * dz; R.roll = R.stop - R.td; R.sink = SIM.maxVsTd end
  R.bank, R.pmin, R.pmax, R.vmin, R.ga, R.hdev, R.elStop, R.slip, R.gaLow = st.bank, st.pmin, st.pmax, st.vmin, st.ga, st.hd, st.stop, st.slip, st.low
  R.pswing = st.pc0 and st.pc1 - st.pc0; R.why = why or st.no; R.t = st.park or SIM.t - S.t0; R.tdT = st.td; R.up = st.up; R.dead = st.dead
  if F then local C = F.CFG; R.elEff, R.ailEff, R.sv, R.elMa, R.pDamp, R.qDamp, R.elCv = C.elEff, C.ailEff, F.api.FR.sv, C.elMa, C.pDamp, C.qDamp, C.elCv end
  for k, v in pairs(R) do out(k, v) end
  local n = 0; for _, e in ipairs(SIM.events) do if e:find("TAILSTRIKE") then n = n + 1 elseif e:find("CRASH") then out("event", e) end end; out("tailstrike", n)
  print("@M " .. table.concat(st.msgs, " > "))
  if J.keep then for k, v in pairs(SIM.disk) do if J.keep[k] then print("@F " .. k .. " " .. v:gsub("\\", "\\\\"):gsub("\n", "\\n")) end end end
end
function S.report(F, SIM, P) report(F, SIM, P); return "" end
function S.stopped(SIM, what) report(_G.FMS, SIM, P, tostring(what)); return "" end
return S
