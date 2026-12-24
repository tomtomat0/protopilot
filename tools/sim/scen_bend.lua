-- a curved final: CV=L|R, CA=degrees, GSX=glideslope, GAD=metres before the runway where a go-around is ordered, LEN. Measures how well it stays on the bend.
dofile("tools/sim/lib_air.lua")
local S = { t0 = 1000, duration = 1500, events = {} }; local id, crs = "B/18", 180; local LEN = tonumber(os.getenv("LEN") or 1600); local BZ = tonumber(os.getenv("BZ") or 20000); local EL = tonumber(os.getenv("EL") or 63)
local m = { mo = 0, mb = 0, n = 0 }; local FROM = tonumber(os.getenv("FROMX") or 0)
function S.init(SIM) SIM.y = 68.86; SIM.psi = tonumber(os.getenv("PSI") or 180); SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0; SIM.groundH = function(x, z) return (z > BZ - 500 and z < BZ + LEN + 300 and math.abs(x - FROM) < 200) and EL - 63 or 0 end end
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true; if os.getenv("EXT") then F.api.FR.set.ext = true; for k, v in (os.getenv("PX") or ""):gmatch("(%w+)=([%d.-]+)") do F.api.FR.ext[k] = tonumber(v) end end; F.cmd("rwy ends A 0 0 0 1600 63"); F.cmd(("rwy ends B %d %d %d %d %d"):format(FROM, BZ, FROM, BZ + LEN, EL)); if os.getenv("CURVE") then F.cmd("air use SERVER") end; F.cmd("wp clr")
  local r = F.AIRPORTS[id]; r.app = { cv = os.getenv("CV") or "R", cvA = tonumber(os.getenv("CA") or 60), gs = tonumber(os.getenv("GSX") or "") }
  if os.getenv("LAND") then F.cmd("land " .. os.getenv("LAND")); r.clr = true end; F.cmd("dest " .. id); F.cmd("crz " .. math.floor(F.api.FR.autoCrz(9000))); F.cmd("auto"); local a = F.api.APP(r); m.a = a end }
S.events[2] = { t = 2, fn = function(F) if F.M.phase == "PARKED" then F.cmd("auto") end end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M = F.M; local r = F.AIRPORTS[id]
  -- TPX/TPZ/TPH: put the plane there (metres from the threshold, heading) once it flies, at 130 m/s: too near the IF to turn round for it
  if os.getenv("TPX") and el > 60 and not m.tp then m.tp = true; SIM.x, SIM.z = FROM + tonumber(os.getenv("TPX")), BZ + tonumber(os.getenv("TPZ")); SIM.psi = tonumber(os.getenv("TPH")); local h = math.rad(SIM.psi); SIM.vx, SIM.vz, SIM.vy = math.sin(h) * 130, -math.cos(h) * 130, 0; SIM.y = 365; m.nt = el + 1 end
  if m.nt and el > m.nt then m.nt = nil; F.cmd("dest A/18"); F.cmd("dest " .. id) end
  if M.phase == "APPROACH" and r then
    local a = F.api.APP(r); local d, o, dt, b = F.api.FR.fin(r, a)
    if a.vr and d < a.cvD - 300 and d > a.cvF then m.n = m.n + 1; m.mo = math.max(m.mo, math.abs(o)); m.mb = math.max(m.mb, math.abs(F.S.roll)); m.dg = math.max(m.dg or 0, math.abs(F.NAV.gsDev or 0)) end
    if d < a.cvF and not m.oF then m.oF = o; m.vF = F.S.V; m.hF = F.S.ra; m.dtF = dt end
    if not m.v0 and d < a.cvD then m.v0, m.d0 = F.S.V, d end
    if d < 900 and not m.o9 then m.o9 = o end
    local g = tonumber(os.getenv("GAD") or ""); if g and not m.ga and d < g then m.ga = true; F.cmd("ga") end
  end
  if os.getenv("TRX") and el > (m.t or 100) and M.phase ~= "PARKED" then m.t = el + 5; m.tr = (m.tr or "") .. ("%4.0f %-8s %-5s x%.0f z%.0f y%.0f V%.0f roll%.0f %s\n"):format(el, M.phase, tostring(F.NAV.wpName), SIM.x, SIM.z, SIM.y, F.S.V, F.S.roll, tostring(M.msg)) end
  if tostring(M.msg):find("GO AROUND") and m.lm ~= M.msg then m.g = (m.g or "") .. M.msg .. ";" end; m.lm = M.msg
  if el > 100 and M.phase == "PARKED" then S.duration = el end
end
function S.report(F, SIM)
  if os.getenv("TEFF") then print("TEFF", F.api.FR.tEff) end
  if m.tr then print(m.tr) end; local a = m.a or {}; local r = F.AIRPORTS[id]; local ok = F.M.phase == "PARKED" and SIM.z > BZ - 100 and not SIM.crashed
  return ("CURVE %s %s%.0f R %.0f F %.0f D %.0f if %.0f gs %.1f | %s in bend: off %.0f bank %.0f gsdev %.0f n%d | V start %.0f end %.0f | at straight: off %.0f dir %.1f h %.0f | 900m: off %.1f | stop %.0f side %.1f %s %s"):format(ok and "PASS" or "FAIL", tostring(a.cv), math.deg(a.cvW or 0), a.cvR or 0, a.cvF or 0, a.cvD or 0, a.ifDist or 0, a.gs or 0, F.M.phase, m.mo, m.mb, m.dg or 0, m.n, m.v0 or 0, m.vF or 0, m.oF or 0, m.dtF or 0, m.hF or 0, m.o9 or 0, SIM.z - BZ, SIM.x - FROM, m.g or "", tostring(F.M.msg))
end
return S
