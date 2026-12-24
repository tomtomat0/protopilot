-- the engine-off drill: the computer must notice it by itself, fly on, and find the engine running again
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); local log, last, st = {}, nil, {}
local ev0 = S.every
function S.every(F, SIM, P, el)
  if el > 90 and not st.d and F.M.phase == "AIR" and F.S.ra > 60 then st.d = el; F.cmd("drill 2 20") end
  local m = tostring(F.M.msg); if m ~= last then last = m; log[#log + 1] = ("%.0f:%s"):format(el, m) end
  ev0(F, SIM, P, el)
end
local rep0 = S.report
function S.report(F, SIM) local t = table.concat(log, " > "); local ok = t:find("ENGINE 2 OUT") and t:find("ENGINE 2 RUNNING AGAIN") and t:find("ARRIVED"); return (ok and "PASS DRILL " or "FAIL DRILL ") .. t .. "\n" .. rep0(F, SIM) end
return S
