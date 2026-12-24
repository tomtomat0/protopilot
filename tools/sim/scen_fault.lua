-- A fault in the control program (FAULT=route: a point of the route without a place; FAULT=all: every control step fails) at FWHEN (a Lua condition over F, M, S, el).
-- The aircraft must stay in the air at its height, or stop on the ground. PLANE=: another aircraft
local base = dofile((os.getenv("SIMDIR") or "tools/sim") .. "/" .. "scen_reboot.lua")
local ev, rp = base.every, base.report; local kind, when = os.getenv("FAULT") or "route", os.getenv("FWHEN") or "M.phase=='AIR' and S.ra>120"
local cond = assert(load("local F,M,S,el=... return " .. when)); local T, y0, lo, hi, mb = nil, 0, 1e9, -1e9, 0
base.duration = 1e4
function base.every(F, SIM, P, el)
  if not T then
    if ev then ev(F, SIM, P, el) end
    if cond(F, F.M, F.S, el) then T = el; y0 = SIM.y
      if kind == "all" then F.api.FR.keysNow = function() error("test fault") end else local R, i = F.ROUTE(); for k = 1, #R do R[k].x = nil end end end
    return
  end
  if el > T + 20 then lo, hi = math.min(lo, SIM.y), math.max(hi, SIM.y) end; mb = math.max(mb, math.abs(F.S.roll))
  if el > T + 150 or SIM.crashed then base.duration = 0; SIM.stop = true end
end
function base.report(F, SIM)
  local ok = T and not SIM.crashed and (SIM.onGround and SIM.V and F.S.V < 3 or not SIM.onGround and lo > math.min(y0, 1e9) - 25)
  return ("END FAULT %s %s: fault at %.0f Y %.0f | later Y %.0f..%.0f bank<=%.0f V %.0f %s %s | %s"):format(kind, ok and "PASS" or "FAIL", T or -1, y0, lo, hi, mb, F.S.V, F.M.phase, SIM.crashed and "CRASHED" or "", tostring(F.M.msg))
end
return base
