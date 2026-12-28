-- AP ON out of a steep bank flown by hand (bank protection off, BANK degrees, nose NOSE degrees down): it levels out without losing the plane, then goes on with the trip and lands
local E = os.getenv; local S = { t0 = 1000, duration = 1500, events = {} }; local st, y0, lo, rmax, t1 = 0, 0, 1e9, 0, 0; local BANK = tonumber(E("BANK") or 60); local keys = {}
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends CITY 0 -30000 0 -33000 63"); F.api.FR.keysNow = function() return keys end; F.api.FR.hands = function() return true end end }
S.events[2] = { t = 3, fn = function(F) for id in pairs(F.AIRPORTS) do if id:find("^CITY/36") then F.cmd("dest " .. id) end end; F.cmd("crz 300"); F.cmd("auto force") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, s, FR = F.M, F.S, F.api.FR; if SIM.crashed then S.duration = math.min(S.duration, el + 1); return end
  if st == 0 and M.phase == "AIR" and s.ra > 70 and math.abs(s.fpa) < 0.5 then st = 1; F.cmd("protect gnd on"); F.cmd("protect bank off"); t1 = el
  elseif st == 1 then keys = { [68] = true }; if math.abs(s.roll) > BANK or el > t1 + 60 then st = 2; S.got = s.roll; keys = {}; y0 = s.y; S.ra0 = s.ra; t1 = el; F.cmd("protect all on"); F.cmd("reroute 1"); F.cmd("auto") end
  elseif st == 2 then if el < t1 + 40 then lo = math.min(lo, s.y) end; rmax = math.max(rmax, math.abs(s.roll)); if el < t1 + 40 and not S.lv and math.abs(s.roll) < 35 then S.lv = el - t1 end; if M.phase == "PARKED" then S.duration = math.min(S.duration, el + 2) end end
end
function S.report(F, SIM) local ok = st == 2 and not SIM.crashed and F.M.phase == "PARKED" and SIM.z < -29900 and S.lv
  return ("%s APBANK %s given back at bank %.0f, most %.0f, below 35 after %.1f s, %.0f m lower (started %.0f m up), end %s crashed=%s | %s"):format(ok and "PASS" or "FAIL", E("PLANE") or "airliner", S.got or -1, rmax, S.lv or -1, y0 - lo, S.ra0 or 0, F.M.phase, tostring(SIM.crashed), tostring(F.M.msg)) end
return S
