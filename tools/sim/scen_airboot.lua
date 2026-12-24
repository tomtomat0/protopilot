-- The computer is switched on in flight (AGL metres up, V m/s), over ground GH higher than the default.
local S = { t0 = 1000, duration = 60, events = {} }
local AGL, V0, GH = tonumber(os.getenv("AGL") or 30), tonumber(os.getenv("V0") or 90), tonumber(os.getenv("GH") or 0)
function S.init(SIM) SIM.groundH = function() return GH end; SIM.y = 68.86 + GH + AGL; SIM.psi = 36; SIM.th = 4; SIM.onGround = false
  local c = math.rad(36); SIM.vx, SIM.vz, SIM.vy = math.sin(c) * V0, -math.cos(c) * V0, 0; SIM.x, SIM.z = 0, 0 end
local st = { lo = 1e9 }
S.events[1] = { t = 0.1, fn = function(F) F.FUEL.hydOk = true end }
function S.every(F, SIM, P, el) st.first = st.first or (el > 0.3 and (F.M.phase .. "/" .. tostring(F.M.msg)) or nil); st.lo = math.min(st.lo, SIM.y - 68.86 - GH); st.ph = F.M.phase end
function S.report(F, SIM) return ("AIRBOOT started as %s, lowest %.1f m, after 60 s: %s at %.0f m, crashed=%s"):format(tostring(st.first), st.lo, st.ph, SIM.y - 68.86 - GH, tostring(SIM.crashed)) end
return S
