-- An elevator that works the other way round from just after the liftoff on: noticed in the air and swapped, and after that it must fly round and land as
-- always. The moment of the swap was once kept in FR.flT, the seconds of the flare: "Landing dist 18000 m" on the PLANE page, and a flare minutes long (seen in the game)
local E = os.getenv; local S = { t0 = 1000, duration = tonumber(E("DUR") or 1400), events = {} }; local R = { flips = 0 }
local L = tonumber(E("RL") or 3000)
function S.init(SIM, P) SIM.psi = 180; SIM.x, SIM.z = 0, 40; SIM.onGround = true end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.FUEL.probed = true; F.cmd("autofix " .. (E("FIX") or "on")); F.cmd("land flat"); F.cmd(("rwy ends HOME 0 0 0 %d 63"):format(L)); F.cmd("dest HOME/18") end }
S.events[2] = { t = 4, fn = function(F) R.need0 = F.api.ldgNeed(F.api.APPDEF.aim, false); R.fl0 = F.api.FR.flT; F.cmd("auto") end }
local down
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, FR = F.M, F.api.FR
  if M.msg ~= S.last then S.last = M.msg; print(("%5.0f %-8s Y%.0f V%.0f %s"):format(el, M.phase, SIM.y, F.S.V, tostring(M.msg))); end
  local g = F.CFG.sign.pitch or 1; if R.inv and R.g and g ~= R.g then R.flips = R.flips + 1; R.at = R.at or el end; R.g = g
  if not R.inv and M.phase == "AIR" and F.S.ra > (tonumber(E("AGL")) or 8) then R.inv = el; SIM.inv = { pitch = true }; print(("%5.0f the elevator now works the other way round"):format(el)) end
  if tostring(M.msg):find("REVERSED: SEE CONTROLS") and not R.said then R.said = ("%.1f s after it was turned round"):format(el - R.inv); if E("FIX") == "off" then S.duration = el + 3 end end
  if M.phase == "FLARE" and not R.fl then R.fl = F.S.ra end
  if tostring(M.msg):find("GO AROUND") and S.g ~= M.msgT then S.g = M.msgT; R.ga = (R.ga or 0) + 1 end
  if R.at and not R.need1 and el > R.at + 5 then R.need1 = F.api.ldgNeed(F.api.APPDEF.aim, false) end
  if M.phase == "PARKED" and el > 60 and not down then down = el; S.duration = el + 1 end
end
function S.report(F, SIM)
  if E("FIX") == "off" then return ("%s flips %d, said %s"):format(R.flips == 0 and R.said and "NOFIX PASS" or "NOFIX FAIL", R.flips, tostring(R.said)) end
  local ok = down and tostring(F.M.msg):find("ARRIVED") and SIM.maxVsTd < 3 and (R.flips > 0 or E("NOFLIP")) and not R.ga and (not R.need1 or R.need1 < 1.6 * R.need0) and F.api.FR.flT == R.fl0
  return ("%s flips %d at %s, landing dist %s -> %s, flare began at %.0f m, go-arounds %d, down at %s with %.1f m/s, %s %s"):format(ok and "FLIP PASS" or "FLIP FAIL", R.flips, tostring(R.at), tostring(R.need0), tostring(R.need1), R.fl or -1, R.ga or 0, tostring(down), SIM.maxVsTd or -1, F.M.phase, tostring(F.M.msg))
end
return S
