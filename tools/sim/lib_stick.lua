-- a joystick for the simulator: four redstone signals, two at the computer, two at a relay. J.sig = { l, r, u, d } 0..15; J.gone: the relay is away
local J = { sig = { l = 0, r = 0, u = 0, d = 0 } }
function J.fit()      -- before the program starts
  redstone = { getAnalogInput = function(s) return s == "left" and J.sig.l or s == "back" and J.sig.r or 0 end }
  local gn, gt, call = peripheral.getNames, peripheral.getType, peripheral.call
  peripheral.getNames = function() local l = gn(); if not J.gone then l[#l + 1] = "redstone_relay_0" end; return l end
  peripheral.getType = function(n) if n == "redstone_relay_0" then return not J.gone and "redstone_relay" or nil end; return gt(n) end
  peripheral.call = function(n, f, s) if n == "redstone_relay_0" then if J.gone then error("No such peripheral", 0) end; return s == "top" and J.sig.u or s == "front" and J.sig.d or 0 end; return call(n, f, s) end
end
J.map = { l = "c:left", r = "c:back", u = "redstone_relay_0:top", d = "redstone_relay_0:front" }
function J.keys(F)      -- another scenario's W S A D arrive as the stick; there is no typewriter for them any more
  local FR = F.api.FR; FR.set.jy = J.map; local kn = FR.keysNow
  FR.keysNow = function() local k = kn(); local P = { l = 65, r = 68, u = 83, d = 87 }; for d, c in pairs(P) do J.sig[d] = k[c] and 15 or 0; k[c] = nil end; return k end
end
return J
