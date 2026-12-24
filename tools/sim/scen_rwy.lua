dofile("tools/sim/lib_air.lua")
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
  -- GSV: glideslope; FSV: where earlier landings on it touched (metres past the aim point): then it has to touch early enough, and on the runway
  local g = tonumber(os.getenv("GSV") or ""); if g then F.AIRPORTS["SIM/04"].app = { gs = g }; F.cmd("land hills"); for _, r in pairs(F.AIRPORTS) do r.clr = true end; F.cmd("crz 220"); local fv = tonumber(os.getenv("FSV") or ""); if fv then F.api.LPERF.fs = { [("%.1f"):format(g)] = { fv } } end end
  local sd = tonumber(os.getenv("SD") or ""); if sd then F.cmd("land flat"); if os.getenv("CURVE") then F.cmd("air use SERVER") end; F.cmd("limits ext"); F.cmd("crz 600"); F.api.FR.appSet("SIM/04", "gs", sd) end      -- a very steep approach
  local A = F.api.APP(F.AIRPORTS["SIM/04"])
  print(("RWY len=%d need=%d needS=%d short=%s tooShort=%s toNeed=%d"):format(LEN, A.need, A.needS, tostring(A.short), tostring(A.tooShort), F.api.toNeed()))
end)
ev(1, function(F) F.cmd(os.getenv("TOCMD") or "auto") end)
ev(2, function(F) if os.getenv("GSV") and F.M.phase == "PARKED" then F.cmd("auto") end end)
local td, ga, lastMsg = nil, 0, nil
function S.every(F, SIM, P, el)
  local pu = tonumber(os.getenv("PUSH") or ""); if pu and not S.pu and el > (S.pw or -99) + 60 and F.M.phase == (os.getenv("PUSHP") or "AIR") and F.PLAN.dest and (SIM.x * dx + SIM.z * dz) < 0 and -(SIM.x * dx + SIM.z * dz) < tonumber(os.getenv("PUSHD") or 5000) and math.abs(-SIM.x * dz + SIM.z * dx) < 900 then S.pn = (S.pn or 0) + 1; S.pu = S.pn >= tonumber(os.getenv("PUSHN") or 1) or nil; S.pw = el; print(string.format("PUSHED at %.0f m, %s", -(SIM.x * dx + SIM.z * dz), F.M.phase)); SIM.x = SIM.x + rx * pu; SIM.z = SIM.z + rz * pu end      -- thrown sideways
  if os.getenv("PH") and F.M.phase ~= S.pph then S.pph = F.M.phase; print(string.format("PHASE %s at %.0f m, %.0f m beside, Y %.0f", F.M.phase, -(SIM.x * dx + SIM.z * dz), -SIM.x * dz + SIM.z * dx, SIM.y)) end
  if os.getenv("SD") and (F.M.phase == "AIR" and el > 60) then S.low = math.min(S.low or 1e9, SIM.y - 68.86) end
  if os.getenv("SD") then S.lo = math.min(S.lo or 0, F.M.phase == "APPROACH" and F.S.fpa or 0); local g = tonumber(os.getenv("GAR") or ""); if g and not S.gaD and F.M.phase == "APPROACH" and F.S.ra < g then S.gaD = true; F.cmd("ga") end end
  if F.M.msg ~= lastMsg then lastMsg = F.M.msg; SIM.events[#SIM.events + 1] = ("t=%.0f MSG %s"):format(el, lastMsg) end
  if F.M.phase == "ROLLOUT" and not td and el > 60 then td = (SIM.x * dx + SIM.z * dz) end
  if F.M.phase == "PARKED" and el > 5 and not S.parkedT then S.parkedT = el; S.duration = el + 1 end
end
function S.report(F, SIM)
  local along = SIM.x * dx + SIM.z * dz
  if os.getenv("GSV") then local r = F.AIRPORTS["SIM/04"]; print(("STEEP %s td %s aim %.0f clr %s sink %.1f"):format((td and td > 200 and td < tonumber(os.getenv("TDX") or 520) and r.clr == true and SIM.maxVsTd < 2.8) and "GOOD" or "BAD", tostring(td), F.api.APP(r).aim, tostring(r.clr), SIM.maxVsTd)) end
  if os.getenv("SD") then local want = tonumber(os.getenv("DIVE") or 10); print(("STEEP45 %s steepest %.1f td %s sink %.1f lowest away from the runway %.0f"):format((F.M.phase == "PARKED" and S.lo < -want and td and td > 0 and td < 600 and SIM.maxVsTd < 3 and (not os.getenv("GAR") or S.gaD)) and "GOOD" or "BAD", S.lo, tostring(td), SIM.maxVsTd, S.low or -1)) end
  return string.format("END phase=%s parkedT=%s td=%s stop=%.0f len=%d overrun=%s maxTdSink=%.2f lperf=%s",
    F.M.phase, tostring(S.parkedT and math.floor(S.parkedT)), td and math.floor(td) or "-", along, LEN, tostring(along + 40 > LEN),
    SIM.maxVsTd, textutils and "" or "")
end
return S
