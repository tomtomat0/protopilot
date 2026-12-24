-- Two complete flights in ONE run (no restart in between): state left over from the first must not spoil the second.
local S = dofile(os.getenv("SIMDIR") .. "/scen_rwy.lua")
local e0, r0, st = S.every, S.report, { n = 0 }
function S.every(F, SIM, P, el)
  local ph = F.M.phase
  if ph ~= st.ph then st.ph = ph; if ph == "TAKEOFF" then st.n = st.n + 1 end; if ph == "PARKED" and el > 5 then st.parked = (st.parked or 0) + 1; st.msg = (st.msg or "") .. " | " .. tostring(F.M.msg) end end
  if st.parked == 1 and not st.again then
    st.at = st.at or el
    if el > st.at + 4 then
      st.again = true; SIM.x, SIM.z, SIM.vx, SIM.vz = 0, 0, 0, 0; SIM.psi = 36; st.sinks = SIM.maxVsTd; st.wait = el
    end
  end
  if st.again and not st.go and el > st.wait + 4 then st.go = true; F.cmd("auto"); st.goT = el; S.duration = el + 700 end
  if st.go and st.parked == 2 then S.duration = math.min(S.duration, el + 1) end
  if not st.again then S.duration = 1500 end
end
function S.report(F, SIM) return ("TWICE takeoffs=%d landings=%s msgs%s crashed=%s"):format(st.n, tostring(st.parked), tostring(st.msg), tostring(SIM.crashed)) end
return S
