-- a flight key during the automatic landing (AX = vert | lat), then AUTO at HEIGHT / HEADING (ORDER = v | l | vl | lv): it must land
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); S.duration = 1200; local ev0, st = S.every, {}
local O = os.getenv("ORDER") or "v"
function S.every(F, SIM, P, el)
  local M = F.M
  if M.phase == "APPROACH" and not st.t and SIM.y < 130 then st.t = el; if (os.getenv("AX") or "vert") == "vert" then M.vert = "MAN" else M.lat = "MAN" end end
  if st.t then for i = 1, #O do if el > st.t + 1 + i * 0.7 and not st[i] then st[i] = true; F.cmd(O:sub(i, i) == "v" and "ap vnav" or "lnav") end end end
  ev0(F, SIM, P, el)
end
local r0 = S.report; function S.report(F, SIM) return ("LEFT left=%s auto=%s crashed=%s "):format(tostring(st.t), tostring(F.M.auto), tostring(SIM.crashed)) .. r0(F, SIM) end
return S
