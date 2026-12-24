-- PRO: "to" (or <TAKEOFF) while it is flying to its destination
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local chk = T.chk
return L.new{ dur = 600, step = function(S, F, SIM, P, el)
  local M = F.M
  if S.st == 0 then S.st = 1; F.cmd("dest FARAWY/36"); F.cmd("auto") end
  if S.st == 1 and M.phase == "AIR" and F.S.ra > 75 then S.st = 2; S.a = M.auto; F.cmd("to"); chk("a refused takeoff changes nothing", M.auto == S.a, tostring(M.msg) .. " auto " .. tostring(S.a) .. " -> " .. tostring(M.auto)) end
  if S.st == 2 and M.phase == "PARKED" then S.st = 3; S.duration = el end
  if el > 598 and S.st == 2 then S.st = 3; chk("it still lands", false, ("%s ra %.0f z %.0f %s"):format(M.phase, F.S.ra, SIM.z, tostring(M.msg))) end
end }
