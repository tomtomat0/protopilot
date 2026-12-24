-- an aircraft that is not the first one (newplane.sh), after its first flight: what do the limits and steps of the new pages do for it? then a trip with JUST TAKE OFF
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
return L.new{ dur = 2600, r1 = -4000, fd = 14000, step = function(S, F, SIM, P, el)
  local M, q, C, FR, A = F.M, S.q, F.CFG, F.api.FR, F.AIRPORTS; local far = "FARAWY/36"
  if S.st == 0 then S.st = 1; F.cmd("dest " .. far); if os.getenv("UI") then local sv = tonumber(os.getenv("SV")); FR.first = nil; FR.setLift(F.S.mass * F.S.grav / (0.97 * 0.592 * 73.3 * sv)); return end; F.cmd("auto"); if M.phase ~= "TAKEOFF" then F.cmd("auto") end end
  if S.st == 1 and (el > 60 or os.getenv("UI") and el > 4) and M.phase == "PARKED" then S.st = 2; S.t = el
    local Ap = F.api.APP(A[far]); print(("sv %.2f Vcrz %.0f Vmo %.0f Vr %.1f V2 %.1f nrm %.1f/%.1f ifDist %.0f faf %.0f patW %.0f aim %.0f vMin %.1f spdLo %.0f lvlo %s"):format(FR.sv, C.Vcrz, C.Vmo, C.Vr, C.V2, FR.nrm.Vr, FR.nrm.V2, Ap.ifDist, Ap.fafDist, Ap.patW, Ap.aim, FR.vMin(), FR.spdLo(), tostring(F.api.LEARN.vlo)))
    T.mc().ezReset(); F.cmd("dest HOME/18"); far = "HOME/18"
    tap("PERF"); tap("APPROACH"); tap("TOUCHDOWN"); T.shot("td")
    for _, r in ipairs({ { "aim", 5 }, { "tch", 7 }, { "ifDist", 9 }, { "patW", 11 } }) do
      local v0 = F.api.APP(A[far])[r[1]]; click(24, r[2]); local v1 = F.api.APP(A[far])[r[1]]; local t1 = T.toast(); tap("ALL AUTO"); click(15, r[2]); local v2 = F.api.APP(A[far])[r[1]]; local t2 = T.toast(); tap("ALL AUTO")
      chk(r[1] .. " +/-", (v1 > v0 or t1:find("LIMIT")) and (v2 < v0 or t2:find("LIMIT")), ("%.0f +%.0f(%s) -%.0f(%s)"):format(v0, v1, t1, v2, t2)) end
    tap("PERF"); tap("TAKEOFF"); T.shot("to"); for i = 1, 40 do click(24, 4); click(15, 7) end; print("VR max / V2 min", C.Vr, C.V2, T.toast()); tap("ALL AUTO"); tap("TAP AGAIN"); for i = 1, 40 do click(15, 4); click(24, 7) end; print("VR min / V2 max", C.Vr, C.V2); tap("ALL AUTO"); tap("TAP AGAIN"); S.duration = el
    if os.getenv("VR") then S.duration = el + 200; S.st = 3; SIM.x, SIM.z = 0, 0; q.lim = os.getenv("VR"); S.w = el + 3 end
  end
  if S.st == 3 and el > S.w then S.st = 4; F.cmd("dest HOME/18")
    local LP = F.api.LPERF; for k, v in pairs(LP) do if tostring(k):find("^to%d*$") then local n = {}; if type(v) == "table" then for i, x in ipairs(v) do n[i] = ("%.0f"):format(x) end end; print("LPERF", k, table.concat(n, " ")) end end
    if os.getenv("KNOWN") then local n = tonumber(os.getenv("KNOWN")); for k, v in pairs(LP) do if tostring(k):find("^to%d*$") then LP[k] = { n, n, n } end end; LP.to = { n, n, n }; LP["to" .. math.floor(F.api.toLevels()[#F.api.toLevels()] * 10 + 0.5)] = { n, n, n }; local need = F.api.toNeedMin(); q.r = need + 5; F.AIRPORTS["HOME/36"].len = 600 + q.r; F.AIRPORTS["HOME/18"].len = 600 + q.r; F.AIRPORTS["HOME/18"].z = -q.r end
    tap("PERF"); tap("TAKEOFF"); for i = 1, 40 do if q.lim ~= "auto" then click(q.lim == "max" and 24 or 15, 4) end end; q.need = F.api.toNeedMin(); T.shot("second takeoff"); print("second takeoff, VR", C.Vr, "needed", q.need); for i = 1, 7 do if M.phase == "PARKED" then tap(has("TAP AGAIN") and "TAP AGAIN" or "JUST TAKE OFF"); print(T.toast()) end end; S.w = el; q.x, q.z = SIM.x, SIM.z end
  if S.st == 4 and q.r and -SIM.z > q.r and not q.off then q.off = SIM.V; print(("OVER THE END of the runway (%d m) on its wheels at %.0f m/s"):format(q.r, SIM.V)) end
  if S.st == 4 and M.phase == "AIR" then S.st = 5; print(("left the ground after %.0f m (needed: %d) at %.0f m/s, pitch %.1f"):format(math.sqrt((SIM.x - q.x) ^ 2 + (SIM.z - q.z) ^ 2), q.need, SIM.V, SIM.th)); chk("within the runway it asked for", math.sqrt((SIM.x - q.x) ^ 2 + (SIM.z - q.z) ^ 2) <= q.need); S.duration = el + 40 end
end }
