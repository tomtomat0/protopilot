-- A Harrier-like VTOL with several landings in a row: HOME pad > CITY pad > PORT runway > HOME pad, by itself after the first tap. KIND=pads|mix. OFFH=1: the computer stops for 3 s while it waits
local T = dofile(os.getenv("SIMDIR") .. "/lib_taps.lua"); local E = os.getenv; local mix = E("KIND") == "mix"
local S = { t0 = 1000, duration = tonumber(E("DUR") or 1100), events = {} }
function S.init(SIM) SIM.y = P.gearY; SIM.th = 0; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local st, dT, lm, L, land, ph = 0, 0, nil, {}, {}, nil
function S.every(F, SIM, P, el)
  F.FUEL.hydOk = true; if el >= dT + 0.5 then dT = el; T.mc().dump() end
  if F.M.msg ~= lm then lm = F.M.msg; L[#L + 1] = ("%.0f %s"):format(el, tostring(lm)); print("      " .. L[#L]) end
  if F.M.phase == "PARKED" and ph and ph ~= "PARKED" then land[#land + 1] = ("%s %.1f"):format(F.api.FR.legs()[1] and "->" .. F.api.FR.legs()[1] or "end", 0); print(("      %.0f STANDS at %.1f %.1f"):format(el, SIM.x, SIM.z)); S.at = { SIM.x, SIM.z }; S.n = (S.n or 0) + 1 end; ph = F.M.phase
  if st == 0 and el > 3 then st = 1; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("pad HOME"); F.cmd("pad CITY 0 -9000 63"); if mix then F.cmd("rwy ends PORT 6000 -9000 6000 -10500 63") else F.cmd("pad PORT 6000 -9000 63") end
    F.cmd(mix and "dest CITY/P1" or "dest CITY/P1"); F.cmd("leg add PORT"); F.cmd("leg add HOME"); T.shot("legs")
  elseif st == 1 and el > 6 then st = 2; F.cmd("auto")
  elseif st == 2 and S.n and S.n >= 3 then S.duration = 0 end
  if S.n == 1 and not S.sh and F.M.phase == "PARKED" and el % 5 < 0.06 then S.sh = 1; T.shot("waiting") end
end
function S.report(F, SIM)
  local a = S.at or { 1e9, 1e9 }; local d = math.sqrt(a[1] ^ 2 + a[2] ^ 2); local ok = S.n == 3 and d < 5 and not SIM.crashed and SIM.maxVsTd < 3
  return ("%s VTOLLEGS %s landings %d, %.1f m from home, touchdown %.2f, dest %s, t=%.0f"):format(ok and "PASS" or "FAIL", mix and "mix" or "pads", S.n or 0, d, SIM.maxVsTd, tostring(F.PLAN.dest), SIM.t - S.t0)
end
return S
