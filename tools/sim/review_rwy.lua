-- runway with two ends (LEN m, default 3000), circuit, landing on it; reports touchdown/stop vs runway end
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
  F.cmd("crz 140"); F.cmd("dest SIM/04")
  local A = F.api.APP(F.AIRPORTS["SIM/04"])
  print(("RWY len=%d need=%d needS=%d short=%s tooShort=%s toNeed=%d"):format(LEN, A.need, A.needS, tostring(A.short), tostring(A.tooShort), F.api.toNeed()))
end)
ev(1, function(F) F.cmd(os.getenv("TOCMD") or "auto") end)
local td, ga, lastMsg = nil, 0, nil
function S.every(F, SIM, P, el)
  if F.M.msg ~= lastMsg then lastMsg = F.M.msg; SIM.events[#SIM.events + 1] = ("t=%.0f MSG %s"):format(el, lastMsg) end
  if F.M.phase == "ROLLOUT" and not td and el > 60 then td = (SIM.x * dx + SIM.z * dz) end
  if F.M.phase == "PARKED" and el > 5 and not S.parkedT then S.parkedT = el; S.duration = el + 1 end
end
function S.report(F, SIM)
  local along = SIM.x * dx + SIM.z * dz
  return string.format("END phase=%s parkedT=%s td=%s stop=%.0f len=%d overrun=%s maxTdSink=%.2f lperf=%s",
    F.M.phase, tostring(S.parkedT and math.floor(S.parkedT)), td and math.floor(td) or "-", along, LEN, tostring(along + 40 > LEN),
    SIM.maxVsTd, textutils.serialize(F.api.LPERF):gsub("%s+", ""))
end
return S
