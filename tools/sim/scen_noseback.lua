-- The nose direction is only corrected when the plane's own engines prove it wrong (FR.check).
-- MODE=push: parked, engines off, pushed backwards at 10 m/s for 4 s (a slope, a tow)
-- MODE=slope: rolling backwards while the engines already push, so it gets slower
-- MODE=wrong / quarter: the saved direction really is wrong: must still be found and corrected, on the first try
local MODE = os.getenv("MODE") or "push"
local BACK = MODE == "push" or MODE == "slope"
local S = { t0 = 1000, duration = BACK and 60 or 40, events = {} }; local k0, k1, cor, lift, v = nil, nil, 0, false, 10
function S.init(SIM) SIM.psi = 180; SIM.x, SIM.z = 0, 400; SIM.onGround = true end
S.events[1] = { t = 0.5, fn = function(F)
  F.FUEL.hydOk = true; F.FUEL.probed = true; F.cmd("autofix " .. (os.getenv("FIX") or "on")); F.cmd("land flat"); F.cmd("rwy ends HOME 0 0 0 3000 63"); F.cmd("dest HOME/18")
  k0 = F.CFG.frameK
  if not BACK then F.CFG.frameK = (k0 + (MODE == "wrong" and 2 or 1)) % 4; F.api.FR.surf() end
end }
S.events[2] = { t = 20, fn = function(F) F.cmd("auto") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true
  local m = tostring(F.M.msg); if m ~= S.last then S.last = m; if m:find("NOSE DIRECTION", 1, true) then cor = cor + 1 end end
  if MODE == "push" then
    if el > 4 and el < 8 then SIM.vx, SIM.vy, SIM.vz = 0, 0, -10 elseif el >= 8 and el < 12 then SIM.vx, SIM.vz = 0, 0 end      -- its nose points south (+z)
  elseif MODE == "slope" and el > 21 and el < 24.5 then
    v = math.max(v - 0.4 * (P.dt or 0.05), 8.5); SIM.vx, SIM.vy, SIM.vz = 0, 0, -v
  end
  if F.M.phase == "AIR" then lift = true end
  k1 = F.CFG.frameK
end
function S.report(F)
  local ok
  if BACK then ok = cor == 0 and k1 == k0 and lift elseif os.getenv("FIX") == "off" then ok = cor == 1 and k1 ~= k0 and not lift and F.M.phase ~= "TAKEOFF" and tostring(F.api.FR.stWarn()):find("SEEMED WRONG") else ok = cor == 1 and k1 == k0 end
  return ("%s nose %s: frame %s -> %s, corrected %d times, took off %s, %s"):format(ok and "PASS" or "FAIL", MODE, tostring(k0), tostring(k1), cor, tostring(lift), tostring(F.M.msg))
end
return S
