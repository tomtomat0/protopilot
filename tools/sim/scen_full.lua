-- the computer's disk is full from 60 s on (every write fails, as in the game: "Out of space"): the flight must not notice
local S = dofile("tools/sim/scen_reboot.lua"); local ev = S.every; local n, last = 0, nil
function S.every(F, SIM, P, el)
  if el > 60 and not S.full then S.full = true; local o = fs.open
    fs.open = function(p, m) if m == "w" or m == "a" then return { write = function() error("Out of space", 0) end, close = function() end } end; return o(p, m) end end
  if F and F.M.msg ~= last then last = F.M.msg; if tostring(last):find("RESTART") then n = n + 1 end end
  return ev(F, SIM, P, el) end
local rep = S.report; function S.report(F, SIM) local r = rep(F, SIM); return "FULL DISK: control loop restarted " .. n .. " times\n" .. r end
return S
