-- review2: go-around ordered in the flare at RA metres (default 2); optional BIAS on the tail sensor. Tail end and nose clearance.
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
local RA, BIAS = tonumber(os.getenv("RA") or 2), tonumber(os.getenv("BIAS") or 0)
local st = { tail = 99, nose = 99, pmax = -99, pmin = 99, ok = 0, n = 0 }
local ev0 = S.every
function S.every(F, SIM, P, el)
  if BIAS ~= 0 then SIM.distFault = function(d0, d) return (d0 == 2.86) and (d + BIAS) or d end end
  local ra = SIM.y - 68.86
  if F.M.phase == "FLARE" and ra < RA and not st.t then st.t = el; F.cmd("ga") end
  if st.t and el < st.t + 12 then
    local tailEnd = 2.86 + ra - 32 * (math.sin(math.rad(SIM.th)) - math.sin(math.rad(0.5)))
    local nose = 3.22 + ra + 39 * (math.sin(math.rad(SIM.th)) - math.sin(math.rad(0.12)))
    if tailEnd < st.tail then st.tail = tailEnd; st.at = ("ra=%.1f pitch=%.1f"):format(ra, SIM.th) end
    st.nose = math.min(st.nose, nose); st.pmax = math.max(st.pmax, SIM.th); st.pmin = math.min(st.pmin, SIM.th)
    st.minRa = math.min(st.minRa or 99, ra)
    st.n = st.n + 1; if F.S.optOk then st.ok = st.ok + 1 end
  end
  if st.t and el > st.t + 12 then S.duration = el end
  ev0(F, SIM, P, el)
end
function S.report(F, SIM)
  local n = 0; for _, e in ipairs(SIM.events) do if e:find("TAILSTRIKE") then n = n + 1 end end
  local ev = {}; for _, e in ipairs(SIM.events) do if not e:find("TAILSTRIKE") then ev[#ev + 1] = e end end; SIM.events = ev
  return ("REVIEW2 ga at %.0f m, tail bias %+.1f: lowest wheels %.2f m, lowest tail end %.2f m (%s), lowest nose %.2f m, pitch %.1f..%.1f, sensors trusted %d/%d ticks, TAILSTRIKE ticks %d, prot tail=%s nose=%s, phase=%s"):format(
    RA, BIAS, st.minRa or -1, st.tail, tostring(st.at), st.nose, st.pmin, st.pmax, st.ok, st.n, n, tostring(F.api.PROT.tail ~= nil), tostring(F.api.PROT.nose ~= nil), F.M.phase)
end
return S
