-- new aircraft, first flight from a long runway A to a runway B of RLENB metres: what the computer says it needs, and where it stops
local S = dofile(os.getenv("SIMDIR") .. "/scen_prof.lua")
local LB = tonumber(os.getenv("RLENB") or 900); local c = math.rad(36); local dx, dz = math.sin(c), -math.cos(c)
local D = 24000; local X, Z = math.floor(dx * D + 3000), math.floor(dz * D); local n = {}
S.events[1] = { t = 0.2, fn = function(F)
  F.FUEL.hydOk = true
  F.cmd(("rwy ends A 0 0 %d %d 63"):format(math.floor(dx * 5000), math.floor(dz * 5000)))
  F.cmd(("rwy ends B %d %d %d %d 63"):format(X, Z, X + math.floor(dx * LB), Z + math.floor(dz * LB))); F.cmd("wp clr"); F.cmd("dest B/04")
  local A = F.api.APP(F.AIRPORTS["B/04"])
  n[#n + 1] = ("before first flight: landing needs %d (short field %d), takeoff needs %d; B is %d m: tooShort=%s short=%s"):format(A.need, A.needS, F.api.toNeed(), LB, tostring(A.tooShort), tostring(A.short))
end }
local ev = S.every; local mx = -1e9
function S.every(F, SIM, P, el)
  ev(F, SIM, P, el); if not F then return end
  if SIM.onGround and el > 60 then local al = (SIM.x - X) * dx + (SIM.z - Z) * dz; if al > -500 and al < LB + 5000 then mx = math.max(mx, al); if al > LB and not n.over then n.over = true; n[#n + 1] = ("LEFT THE END OF THE RUNWAY at %.0f m/s"):format(SIM.V) end end end
end
local rep = S.report
function S.report(F, SIM, P)
  local L = F.api.LPERF; local function l(t) return type(t) == "table" and table.concat(t, ",") or "-" end
  n[#n + 1] = ("stopped %.0f m after the threshold of a %d m runway; lists now float={%s} roll={%s} to={%s}; needs now: landing %d, takeoff %d"):format(mx, LB, l(L.float), l(L.roll), l(L.to), F.api.ldgNeed(F.api.APPDEF.aim, false), F.api.toNeed())
  return table.concat(n, "\n") .. "\n" .. rep(F, SIM, P):sub(1, 330)
end
return S
