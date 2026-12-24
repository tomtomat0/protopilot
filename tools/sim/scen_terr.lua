-- Real terrain: take off from LOW (height 63), fly to HIGH, a sloped runway on a plateau (threshold 93, far end 99)
-- with a ridge HILLH m high HILLD m before its threshold. Then take off from HIGH towards that ridge.
local S = { t0 = 1000, duration = tonumber(os.getenv("DUR") or 1500), events = {} }
local HD, HH = tonumber(os.getenv("HILLD") or 900), tonumber(os.getenv("HILLH") or 45)
local ELEV_ERR = tonumber(os.getenv("ELEVERR") or 0)       -- the saved runway height is wrong by this much
local crs = 36; local c = math.rad(crs); local dx, dz, rx, rz = math.sin(c), -math.cos(c), math.cos(c), math.sin(c)
local HX, HZ = math.floor(dx * 16000 + rx * 3000), math.floor(dz * 16000 + rz * 3000)      -- HIGH threshold
local LEN = 1600
local function rel(x, z) return (x - HX) * dx + (z - HZ) * dz, (x - HX) * rx + (z - HZ) * rz end
local function ground(x, z)
  local al, lt = rel(x, z)
  local r = math.sqrt(al * al + lt * lt)
  local base = 30 * math.max(0, math.min(1, (5500 - r) / 2500))                 -- plateau, ramp between 5.5 and 3 km out
  local rwy = 6 * math.max(0, math.min(1, al / LEN))                            -- runway climbs 6 m along its length
  local hill = (math.abs(lt) < 2500) and HH * math.max(0, 1 - math.abs(al + HD) / 250) or 0
  return base + ((r < 3000) and rwy or 0) + hill
end
local LEG2 = os.getenv("LEG") == "2"
function S.init(SIM) SIM.y = 68.86; SIM.psi = crs; SIM.th = 0.5; SIM.onGround = true; SIM.x = 0; SIM.z = 0; SIM.groundH = ground
  if LEG2 then local a2 = tonumber(os.getenv("START2") or 1500); SIM.x, SIM.z = HX + dx * a2, HZ + dz * a2; SIM.psi = (crs + 180) % 360; SIM.y = 68.86 + ground(SIM.x, SIM.z) end
end
local function ev(t, fn) S.events[#S.events + 1] = { t = t, fn = fn } end
local st = { hillClr = 1e9, msgs = {} }
ev(0.1, function(F)
  F.FUEL.hydOk = true
  F.cmd(("rwy ends LOW 0 0 %d %d 63"):format(math.floor(dx * 1600 + 0.5), math.floor(dz * 1600 + 0.5)))
  local A = F.api
  A.saveRwyEnds("HIGH", HX, HZ, math.floor(HX + dx * LEN + 0.5), math.floor(HZ + dz * LEN + 0.5), 93 + ELEV_ERR, nil, 99 + ELEV_ERR)
  local id; for k, r in pairs(F.AIRPORTS) do if k:match("^HIGH") and math.abs(r.crs - crs) < 5 then id = k end end
  st.id = id; st.opp = A.FR.oppRwy(id)
  F.AIRPORTS[id].app = { obsD = HD, obsH = HH, note = "RIDGE BEFORE RWY" }
  F.cmd("wp clr"); F.cmd("terrain " .. (93 + HH + 2)); F.cmd("crz 140"); F.cmd("dest " .. id)
  local Ap = A.APP(F.AIRPORTS[id])
  print(("HIGH %s opp %s: gs=%.2f aim=%.0f fafAgl=%.0f fafAlt=%.0f adj=%s bad=%s floor=%.0f"):format(id, tostring(st.opp), Ap.gs, Ap.aim, Ap.fafAgl, Ap.fafAlt, tostring(Ap.obsAdj), tostring(Ap.obsBad), A.FR.terrFloor()))
end)
ev(LEG2 and 3 or 1, function(F)
  if LEG2 then F.cmd("dest LOW/04"); F.cmd("auto"); st.m2 = F.M.msg; st.g2 = F.S.y - F.CFG.gearOffset - F.S.ra; if os.getenv("TWICE") then F.cmd("auto") end; st.p1 = -1e9; st.fin = true
  else F.cmd("auto") end
end)
local last
function S.every(F, SIM, P, el)
  if F.M.msg ~= last then last = F.M.msg; SIM.events[#SIM.events + 1] = ("t=%.0f MSG %s"):format(el, last) end
  local al, lt = rel(SIM.x, SIM.z)
  if math.abs(al + HD) < 250 and math.abs(lt) < 2500 and not SIM.onGround then st.hillClr = math.min(st.hillClr, SIM.y - P.gearY - ground(SIM.x, SIM.z)) end
  if not SIM.onGround and el > 30 then st.minClr = math.min(st.minClr or 1e9, SIM.y - P.gearY - ground(SIM.x, SIM.z)); st.maxV = math.max(st.maxV or 0, F.S.V or 0) end
  if F.M.phase == "ROLLOUT" and not st.td and el > 60 then st.td = al; st.raTd = F.S.ra end
  if not LEG2 and F.M.phase == "PARKED" and el > 60 and not st.p1 then
    st.p1 = el; st.stop = al; st.raPark = nil; st.t1 = el
    st.leg1 = ("leg 1: lowest over the ridge %.1f m, touchdown %.0f m in (ra said %.1f), stopped %.0f m in, sink %.2f"):format(st.hillClr, st.td or -1, st.raTd or -9, al, SIM.maxVsTd)
    st.hillClr = 1e9
  end
  if st.p1 and not st.fin then st.fin = true; st.raPark = F.S.ra; st.gndPark = F.S.y - F.CFG.gearOffset; S.duration = el + 4 end
  if LEG2 and F.M.phase == "PARKED" and el > 60 and not st.p2 then st.p2 = el; S.duration = el + 1 end
end
function S.report(F, SIM)
  return (st.leg1 or "leg 1 NOT FINISHED") .. ("\nparked on HIGH: ra %.2f, ground taken as %.1f (real %.1f)"):format(st.raPark or -9, st.gndPark or -9, 63 + ground(HX + dx * (st.stop or 0), HZ + dz * (st.stop or 0)))
    .. ("\nground at start taken as %s; first answer '%s', lowest over the ridge %.1f m, end phase %s, lowest over any ground in flight %.1f m, top speed %.0f, crashed=%s wowOk=%s")
      :format(tostring(st.g2), tostring(st.m2), st.hillClr, F.M.phase, st.minClr or -1, st.maxV or 0, tostring(SIM.crashed), tostring(F.S.wowOk))
end
return S
