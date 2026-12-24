-- An aircraft that cannot leave a high runway (default: PLANE=tools/sim/planes60/20.lua, ELEV=107, 3700 m): its springs lift it 0.65 m, which read as
-- "in the air", and it rolled off the end at 102 m/s. It must stop on the runway and say that the air is too thin there.
local E = os.getenv; os.getenv = function(k) if k == "ELEV" then return E(k) or "107" elseif k == "RLEN" then return E(k) or "3700" end return E(k) end
local S = dofile(E("SIMDIR") .. "/scen_prof.lua"); local e0 = S.every; local far, said, word = 0
function S.every(F, SIM, P, el)
  if not F then return end
  e0(F, SIM, P, el); far = math.max(far, math.sqrt(SIM.x ^ 2 + SIM.z ^ 2))
  local m = tostring(F.M.msg); if m:find("^RTO") then said = said or m; word = word or F.api.FR.say() end
end
function S.report(F, SIM) local ok = said and said:find("THIN AIR") and far < 3700 and not SIM.crashed
  return ("HIGH %s | rolled %.0f m | %s | screen: %s"):format(ok and "PASS" or "FAIL", far, tostring(said), tostring(word)) end
return S
