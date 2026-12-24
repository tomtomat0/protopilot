-- new aircraft after its first flight (flying speed known): the owner runs CONTROLS CHECK at the destination
local S = dofile(os.getenv("SIMDIR") .. "/scen_prof.lua")
local st = { maxra = 0, log = {} }
local ev = S.every
function S.every(F, SIM, P, el)
  if not F then return end
  if not st.t then ev(F, SIM, P, el); S.duration = 1500
    if F.M.phase == "PARKED" and el > 60 then st.t = el; F.cmd("ctlchk"); st.v2 = F.CFG.V2 end
  else
    if F.M.msg ~= st.last then st.last = F.M.msg; st.log[#st.log + 1] = ("+%.0f:%s"):format(el - st.t, st.last) end
    st.maxra = math.max(st.maxra, SIM.y - P.gearY - (SIM.gh or 0)); st.maxV = math.max(st.maxV or 0, SIM.V or 0)
    if el > st.t + 100 then S.duration = el end
  end
end
function S.report(F, SIM, P) return ("END CHK2 phase=%s sv=%.2f V2=%s check speed %s maxV=%.1f highest %.1f m crashed=%s | %s | %s"):format(F.M.phase, F.api.FR.sv, tostring(st.v2), tostring(F.CFG.chkV or 40), st.maxV or 0, st.maxra, tostring(SIM.crashed), table.concat(st.log, " > "), table.concat(SIM.events, " / "):sub(-260)) end
return S
