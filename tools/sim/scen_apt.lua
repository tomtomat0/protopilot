-- one airport with its own glideslope (GS), approach speed (DV), arrival limit (VT), hill (OBSD OBSH), gusts (GUST SEED), CMDS="a;b"; else as scen_rwy: runway with two ends (LEN m, default 3000), circuit, landing on it; reports touchdown/stop vs runway end
local S = { t0 = 1000, duration = tonumber(os.getenv("DUR") or 900), events = {} }
local crs, LEN = 36, tonumber(os.getenv("LEN") or 3000)
local c = math.rad(crs); local dx, dz, rx, rz = math.sin(c), -math.cos(c), math.cos(c), math.sin(c)
local START = tonumber(os.getenv("START") or 0)   -- start position along the runway
function S.init(SIM) SIM.y = 68.86; SIM.psi = crs; SIM.th = 0.5; SIM.onGround = true; SIM.x = dx * START; SIM.z = dz * START end
local function ev(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
local msgs = {}
ev(0.1, function(F)
  F.FUEL.hydOk = true
  F.cmd(("rwy ends SIM 0 0 %d %d 63"):format(math.floor(dx * LEN + 0.5), math.floor(dz * LEN + 0.5)))
  local function P(a, r) return math.floor(dx * a + rx * r), math.floor(dz * a + rz * r) end
  F.cmd("wp clr")
  local x, z = P(6000, 0); F.cmd(("wp add UPW %d %d"):format(x, z))
  x, z = P(7500, 5000); F.cmd(("wp add XWD %d %d"):format(x, z))
  x, z = P(-3000, 5000); F.cmd(("wp add DWN %d %d 110 @"):format(x, z))
  x, z = P(-12000, 4500); F.cmd(("wp add BSE %d %d"):format(x, z))
  local r = F.AIRPORTS["SIM/04"]
  local gs, dv, vt, hd, hh = tonumber(os.getenv("GS")), tonumber(os.getenv("DV")), tonumber(os.getenv("VT")), tonumber(os.getenv("OBSD")), tonumber(os.getenv("OBSH"))
  F.cmd("crz 140")
  if gs then F.cmd("gs " .. gs .. " SIM/04") end; if dv then F.cmd("dvapp " .. dv .. " SIM/04") end; if vt then F.cmd("vlim " .. vt .. " SIM/04") end
  if hd then r.app = r.app or {}; r.app.obsD, r.app.obsH = hd, hh end
  for c in (os.getenv("CMDS") or ""):gmatch("[^;]+") do F.cmd(c); print("CMD " .. c .. " -> " .. tostring(F.M.msg)) end
  for k, v in (os.getenv("APPS") or ""):gmatch("(%w+)=([%w.]+)") do print("APPS " .. k .. " -> " .. tostring((F.api.FR.appSet("SIM/04", k, tonumber(v) or v)))) end      -- APPS=aim=400,tch=15
  for k, v in (os.getenv("FLYS") or ""):gmatch("(%w+)=([%w.]+)") do print("CMD y -> " .. tostring((F.api.FR.setFly(k, tonumber(v))))) end      -- FLYS=Vr=60,V2=80
  F.cmd("dest SIM/04")
  local A = F.api.APP(F.AIRPORTS["SIM/04"])
  print(("APT gs=%.1f why=%s vapp=%.0f auto=%s"):format(A.gs, tostring(A.gsWhy), A.vapp, tostring(A.vAuto))); print(("RWY len=%d need=%d needS=%d short=%s tooShort=%s toNeed=%d"):format(LEN, A.need, A.needS, tostring(A.short), tostring(A.tooShort), F.api.toNeed()))
end)
ev(1, function(F) F.cmd(os.getenv("TOCMD") or "auto") end)
local td, ga, lastMsg = nil, 0, nil
local G = tonumber(os.getenv("GUST") or 0); math.randomseed(tonumber(os.getenv("SEED") or 1)); local gx, gz, bkM, hM = 0, 0, 0, 0; local VH = {}; local function md(k) local t = VH[k]; if not t then return "-" end; table.sort(t); return ("%.0f(%.0f-%.0f)"):format(t[#t // 2 + 1], t[#t // 10 + 1], t[#t * 9 // 10 + 1]) end
function S.every(F, SIM, P, el)
  if os.getenv("GA") and not S.gaDone and F.M.phase == "APPROACH" and F.S.ra < 45 then S.gaDone = true; F.cmd("ga") end      -- GA=1: one go-around on short final
  if S.gaDone and F.M.phase == "AIR" and F.S.ra > 30 then S.gaLow = math.min(S.gaLow or 1e9, F.S.ra); S.gaTop = math.max(S.gaTop or 0, F.S.y); if F.M.hold then S.gaLap = math.max(S.gaLap or 0, (F.M.hold.lap or 0) + 1) end end
  if F.M.phase == "PARKED" and S.toP and not S.roP and F.api.FR.roX then S.roP = true; print(("roX=%.1f end=%.1f"):format(F.api.FR.roX, F.NAV.locDev or 0)) end
  if F.M.phase == "TAKEOFF" then local d = math.abs(F.NAV.locDev or 0); S.toX = math.max(S.toX or 0, d); S.toL = d elseif F.M.phase == "AIR" and S.toX and not S.toP then S.toP = true; print(("TODRIFT max %.1f at liftoff %.1f %s"):format(S.toX, S.toL, S.toX < 3 and "CENTRED" or "OFF THE LINE")) end
  if G > 0 then gx = gx * 0.97 + (math.random() - 0.5) * G * 0.5; gz = gz * 0.97 + (math.random() - 0.5) * G * 0.5; P.windX, P.windZ = gx, gz
    if os.getenv("GV") then P.gyV = (P.gyV or 0) * 0.95 + (math.random() - 0.5) * G * 0.4; P.windY = P.gyV * math.min(1, math.max(0.1, (F.S.ra or 0) / 25)) end end
  if F.M.phase == "AIR" and F.NAV.dtg < 14000 and F.M.lat == "LNAV" and el > 120 then vN = math.max(vN or 0, el > (tN or 1e9) and F.S.V or 0); tN = tN or el + 12 end
  if F.M.phase == "AIR" then local V, h = F.S.V, F.M.vph
    if h and F.M.lat == "LNAV" then local t = VH[h] or {}; VH[h] = t; t[#t + 1] = V end; bkM = math.max(bkM, math.abs(F.S.roll)); hM = math.max(hM, F.S.y) end
  if tostring(F.M.msg):find("GO AROUND") and F.M.msg ~= lastMsg then ga = ga + 1 end
  if F.M.msg ~= lastMsg then lastMsg = F.M.msg; SIM.events[#SIM.events + 1] = ("t=%.0f MSG %s"):format(el, lastMsg) end
  if F.M.phase == "ROLLOUT" and not td and el > 60 then td = (SIM.x * dx + SIM.z * dz) end
  if F.M.phase == "PARKED" and el > 5 and not S.parkedT then S.parkedT = el; S.duration = el + 1 end
end
function S.report(F, SIM)
  local along = SIM.x * dx + SIM.z * dz
  if S.gaDone then print(("CMD x -> after ga: lowest %.0f top %.0f laps %s"):format(S.gaLow or -1, S.gaTop or -1, tostring(S.gaLap))) end
  print(("APTEND ga=%d near=%.0f CLB=%s CRZ=%s DES=%s bank=%.0f top=%.0f"):format(ga, vN or 0, md("CLB"), md("CRZ"), md("DES"), bkM, hM)); return string.format("END phase=%s parkedT=%s td=%s stop=%.0f len=%d overrun=%s maxTdSink=%.2f lperf=%s",
    F.M.phase, tostring(S.parkedT and math.floor(S.parkedT)), td and math.floor(td) or "-", along, LEN, tostring(along + 40 > LEN),
    SIM.maxVsTd, textutils and "" or "")
end
return S
