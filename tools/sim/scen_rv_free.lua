-- takeoff speeds and JUST TAKE OFF. RUN = metres of runway ahead, VR=max: fastest VR; then: what stays behind after the takeoff
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
local RUN = tonumber(os.getenv("RUN") or 2400)
return L.new{ dur = tonumber(os.getenv("DUR") or 150), r1 = -RUN, r0 = 100, elev = tonumber(os.getenv("ELEV") or 63), step = function(S, F, SIM, P, el)
  local M, q, C, FR = F.M, S.q, F.CFG, F.api.FR; local ra = F.S.ra or 0
  if S.st == 0 then S.st = 1; q.n0 = F.api.toNeedMin(); if os.getenv("CRZ") then F.cmd("crz " .. os.getenv("CRZ")); FR.setFly("crzY", tonumber(os.getenv("CRZ"))) end
    if os.getenv("CEIL") then C.ceiling = tonumber(os.getenv("CEIL")); F.api.AIR.ceil = C.ceiling end; F.cmd("dest FARAWY/36"); tap("PERF"); tap("TAKEOFF"); local v = os.getenv("VR")
    if v == "max" then for i = 1, 20 do click(24, 4) end elseif v == "min" then for i = 1, 20 do click(15, 4); click(15, 7) end elseif v == "mix" then for i = 1, 20 do click(24, 4); click(15, 7) end end
    T.shot("takeoff"); print("VR", C.Vr, "V2", C.V2, "needed", F.api.toNeedMin())
    for i = 1, 6 do if M.phase == "TAKEOFF" then break end; if has("TAP AGAIN") then tap("TAP AGAIN") else tap("JUST TAKE OFF") end; print(i, T.toast(), M.phase, "dest", F.PLAN.dest) end end
  if S.st == 1 and M.phase == "AIR" then S.st = 2; S.t = el; q.lz = -SIM.z; q.lv = SIM.V end
  if S.st == 1 and not q.over and -SIM.z > RUN then q.over = SIM.V end
  if S.st == 2 then q.mn = math.min(q.mn or 1e9, ra); q.v = math.min(q.v or 999, SIM.V); q.top = math.max(q.top or 0, SIM.y); q.p = math.max(q.p or 0, SIM.th) end
  if el > S.duration - 1 and not q.d then q.d = 1; tap("PERF"); print("altSel", M.altSel, M.vert, M.lat, "ceil", C.ceiling, "y", SIM.y, M.phase, M.msg)
    chk("off the ground before the end", not q.over and q.lz and q.lz < RUN and not SIM.crashed, ("runway %d, needed before %d, left the ground at %s m with %s m/s, past the end on the wheels: %s"):format(RUN, q.n0, tostring(q.lz), tostring(q.lv), tostring(q.over)))
    if q.lz then local n1 = F.api.toNeedMin(63); print("needed now", n1, "slowest", q.v, "lowest", q.mn, "top", q.top, "pitch", q.p); FR.setFly("Vr", nil); FR.set.Vr = nil; FR.tosPut(); chk("needed runway as before", n1 <= q.n0 * 1.05, q.n0 .. " -> " .. n1) end end
end }
