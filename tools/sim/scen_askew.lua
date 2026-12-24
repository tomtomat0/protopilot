-- takeoff from a runway while standing askew on it (ASKEW degrees, default -7): line-up first, then stay on the centreline
local S = dofile(os.getenv("SIMDIR") .. "/scen_rwy.lua")
local A = tonumber(os.getenv("ASKEW")) or -7
local init0, ev0, st = S.init, S.every, { lat = 0, vmaxLine = 0 }
function S.init(SIM) init0(SIM); st.crs = SIM.psi; SIM.psi = (SIM.psi + A) % 360 end
function S.every(F, SIM, P, el)
  if F.M.phase == "TAKEOFF" then
    local c = math.rad(st.crs); local lat = SIM.x * math.cos(c) + SIM.z * math.sin(c)
    st.lat = math.max(st.lat, math.abs(lat)); st.along = SIM.x * math.sin(c) - SIM.z * math.cos(c)
    if F.M.lineUp then st.vmaxLine = math.max(st.vmaxLine, SIM.V); st.lineEnd = el; st.lineAlong = st.along end
  end
  ev0(F, SIM, P, el)
end
local rep0 = S.report
function S.report(F, SIM) return ("askew %d: line-up until t=%s (%s m rolled, max %.0f m/s), furthest off the centreline in the takeoff roll %.1f m, liftoff by %s m\n"):format(A, tostring(st.lineEnd and math.floor(st.lineEnd)), tostring(st.lineAlong and math.floor(st.lineAlong)), st.vmaxLine, st.lat, tostring(st.along and math.floor(st.along))) .. rep0(F, SIM) end
return S
