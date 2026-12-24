-- unknown mountains between two airports. MH = ridge height, MW = half width (slope), CRZ, TOP0 = base land height, AGAIN=1: second flight with the learned map
local S = { t0 = 1000, duration = tonumber(os.getenv("DUR") or 700), events = {} }
local MH, MW, B, MZ = tonumber(os.getenv("MH") or 120), tonumber(os.getenv("MW") or 1500), tonumber(os.getenv("TOP0") or 0), tonumber(os.getenv("MZ") or -12000)
local function g(x, z) local d = math.abs(z - MZ); return B + MH * math.max(0, 1 - d / MW) end
function S.init(SIM) SIM.groundH = g; SIM.y = 68.86 + B; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x = 0; SIM.z = 0 end
local log, last, st = {}, nil, { clr = 1e9 }
S.events[1] = { t = 0.2, fn = function(F) F.FUEL.hydOk = true; if os.getenv("RADAR") then F.api.FR.radarFind() end
  F.cmd(("rwy add A/36 0 0 0 %d"):format(63 + B)); F.cmd(("rwy add B/36 0 -26000 0 %d"):format(63 + B)); F.cmd("dest B/36"); F.cmd("crz " .. (os.getenv("CRZ") or (110 + B))) end }
S.events[2] = { t = os.getenv("RADAR") and 60 or 4, fn = function(F) F.cmd("auto") end }
function S.every(F, SIM, P, el)
  local clr = SIM.y - 68.86 - g(SIM.x, SIM.z) + 0
  if F.M.phase == "AIR" and SIM.z < -3000 and clr < st.clr then st.clr = clr; st.z = SIM.z end
  st.maxY = math.max(st.maxY or 0, SIM.y)
  local m = tostring(F.M.msg); if m ~= last then last = m; log[#log + 1] = ("%.0f:%s"):format(el, m) end
  if F.M.phase == "PARKED" and el > 60 and not st.p then st.p = el; S.duration = el + 1 end
end
function S.report(F, SIM)
  local n = 0; for _ in pairs(F.api.FR.map) do n = n + 1 end
  return ("%s MTN ridge %d m, half width %d: lowest clearance %.0f m at z=%.0f, highest %.0f, squares known %d, end %s z=%.0f\n  %s"):format((not SIM.crashed and st.clr > 10 and st.clr < 1e8) and "PASS" or "FAIL", MH, MW, st.clr, st.z or 0, st.maxY, n, F.M.phase, SIM.z, table.concat(log, " > "):sub(1, 420))
end
return S
