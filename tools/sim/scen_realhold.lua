-- the pilot presses HOLD at a random moment of a trip over the real land: does the circle stay clear? (AT = seconds after the takeoff)
local S = dofile("tools/sim/scen_realland.lua"); local ev = S.every; local on; S.duration = 1500; local lo = 1e9
function S.every(F, SIM, P, el) ev(F, SIM, P, el); if F and F.M.phase == "AIR" and el > tonumber(os.getenv("AT") or 120) then if not on then on = el; F.cmd("hold here" .. (os.getenv("SIDE") == "L" and " L" or "")); print("HOLDMSG", tostring(F.M.msg)) end
  lo = math.min(lo, SIM.y - P.gearY - SIM.groundH(SIM.x, SIM.z)) end end
local rp = S.report; function S.report(F, SIM) rp(F, SIM); return ((not SIM.crashed and not F.api.FR.hmErr and on and lo >= 15) and "HOLD PASS" or "HOLD FAIL") .. (SIM.crashed and " CRASHED" or "") .. (" HOLDLOW %.0f since %s phase %s hold %s"):format(lo, tostring(on and math.floor(on)), F.M.phase, tostring(F.M.hold ~= nil)) end
return S
