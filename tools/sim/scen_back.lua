-- The real flight of 2026-12-21: north 11.6 km, 2.5 km across, then back to land southwards. How wide does the turn back get?
local S = { t0 = 1000, duration = 1200, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true; F.cmd("rwy ends T 0 800 0 -800 63"); F.cmd("wp clr"); F.cmd("wp add T1 0 -11700"); F.cmd("wp add T2 2500 -11700"); F.cmd("crz 140"); F.cmd("dest T/18") end }
S.events[2] = { t = 1, fn = function(F) F.cmd("auto") end }
local st = { x = 0, v = 0 }
function S.every(F, SIM, P, el) st.x = math.max(st.x, SIM.x); st.v = math.max(st.v, F.S.V or 0)
  if F.M.phase == "PARKED" and el > 60 and not st.done then st.done = el; S.duration = el + 1 end end
function S.report(F, SIM) return ("END BACK phase=%s after %ss, widest %.0f m to the side (last stop at 2500), top %.0f m/s, crashed=%s"):format(F.M.phase, tostring(st.done and math.floor(st.done)), st.x, st.v, tostring(SIM.crashed)) end
return S
