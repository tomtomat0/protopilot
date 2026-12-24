-- the supply that all engines share gets weaker or stops. WHEN as in scen_eng, KIND = slow80 slow0 fast0 st85 st70 st50 st35 dip3 dip10 wob off
os.execute("true"); local K, T0 = os.getenv("KIND") or "slow0", nil
local f = ({ slow80 = function(t) return math.max(0.8, 1 - t / 100) end, slow0 = function(t) return math.max(0, 1 - t / 180) end, fast0 = function(t) return math.max(0, 1 - t / 40) end,
  st85 = function() return 0.85 end, st70 = function() return 0.7 end, st50 = function() return 0.5 end, st35 = function() return 0.35 end, dip3 = function(t) return t < 3 and 0 or 1 end, dip10 = function(t) return t < 10 and 0.2 or 1 end,
  wob = function(t) return 0.85 + 0.15 * math.cos(t * 0.7) end, off = function() return 0 end })[K]
local S = dofile(os.getenv("SIMDIR") .. "/scen_eng.lua"); local ev = S.every
function S.every(F, SIM, P, el)
  if SIM.engDead[1] or T0 then T0 = T0 or el; SIM.engDead = {}; SIM.supply = f(el - T0) end
  ev(F, SIM, P, el)
end
return S
