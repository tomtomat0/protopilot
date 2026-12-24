-- shared by scen_rv_*: a trip HOME -> FARAWY, helpers for steps
local T = dofile("tools/sim/lib_taps.lua"); local L = { T = T }
function L.new(o) o = o or {}
  local S = { t0 = 1000, duration = o.dur or 1500, events = {} }
  local e = o.elev or 63
  function S.init(SIM) if e ~= 63 then SIM.groundH = function() return e - 63 end end; SIM.y = e + 5.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
  S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat")
    F.cmd(("rwy ends HOME 0 %d 0 %d %d"):format(o.r0 or 600, o.r1 or -2400, e)); F.cmd(("rwy ends FARAWY %d %d %d %d %d"):format(o.fx or 3000, -(o.fd or 20000), o.fx or 3000, -(o.fd or 20000) - 2000, o.fe or e)) end }
  S.st, S.q = 0, {}
  local lastm, tr = nil, os.getenv("TR")
  function S.every(F, SIM, P, el)
    if not F then return end; F.FUEL.hydOk = true; S.el = el
    if tr and F.M.msg ~= lastm then lastm = F.M.msg; print(("%6.1f %-9s y%.0f ra%.0f V%.0f | %s"):format(el, F.M.phase, SIM.y, F.S.ra or 0, SIM.V or 0, tostring(lastm))) end
    if el > 2 then o.step(S, F, SIM, P, el) end
  end
  function S.report(F, SIM) return T.report(F, SIM) end
  return S
end
return L
