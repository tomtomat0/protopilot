-- review2: one distance sensor reads BIAS metres wrong (SENS = tail | nose | wr | wl), e.g. a 1-block step/hole under it.
-- Reports whether the fault was noticed (optOk false) and what the tail did.
local S = dofile(os.getenv("SIMDIR") .. "/scen_strike.lua")
local D0 = ({ tail = 2.86, nose = 3.22, wr = 5.07, wl = 4.90 })[os.getenv("SENS") or "tail"]
local BIAS = tonumber(os.getenv("BIAS") or "1.0")
local ev0 = S.every
local st = { n = 0, ok = 0, maxPitchGnd = 0, rto = nil }
function S.every(F, SIM, P, el)
  SIM.distFault = function(d0, d) return (d0 == D0) and (d + BIAS) or d end
  if F.M.phase == "TAKEOFF" then
    st.n = st.n + 1; if F.S.optOk then st.ok = st.ok + 1 end
    if SIM.onGround then st.maxPitchGnd = math.max(st.maxPitchGnd, SIM.th) end
  end
  if F.M.msg and F.M.msg:find("RTO") and not st.rto then st.rto = ("%s at t=%.1f V=%.0f"):format(F.M.msg, el, F.S.V) end
  ev0(F, SIM, P, el)
end
local rep0 = S.report
function S.report(F, SIM)
  local strikes = 0
  for _, e in ipairs(SIM.events) do if e:find("TAILSTRIKE") then strikes = strikes + 1 end end
  for i = #SIM.events, 1, -1 do if SIM.events[i]:find("TAILSTRIKE") then table.remove(SIM.events, i) end end
  return ("REVIEW2 bias: sensor d0=%.2f bias %+.1f m: trusted (optOk) in %d of %d takeoff ticks; max pitch on the ground %.2f; TAILSTRIKE ticks %d; rto=%s\n"):format(
    D0, BIAS, st.ok, st.n, st.maxPitchGnd, strikes, tostring(st.rto)) .. rep0(F, SIM)
end
return S
