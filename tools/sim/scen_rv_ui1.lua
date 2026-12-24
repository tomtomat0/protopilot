-- on the ground: pages and limits
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
return L.new{ dur = 8, step = function(S, F, SIM, P, el)
  if S.st > 0 or el < 3 then return end; S.st = 1; local A, FR, C = F.AIRPORTS, F.api.FR, F.CFG; local far = "FARAWY/36"
  F.cmd("dest " .. far)
  local Ap = F.api.APP(A[far]); print(("Vcrz %.0f Vmo %.0f Vr %.0f V2 %.0f ifDist %.0f faf %.0f patW %.0f aim %.0f lim if %d-%d vclb %.0f ceil %s crz %s"):format(C.Vcrz, C.Vmo, C.Vr, C.V2, Ap.ifDist, Ap.fafDist, Ap.patW, Ap.aim, F.api.APPLIM.ifDist[1], F.api.APPLIM.ifDist[2], C.Vclb, C.ceiling, tostring(F.PLAN.crz)))
  tap("PERF"); tap("APPROACH"); tap("TOUCHDOWN"); if os.getenv("SHOT") then T.shot("td") end
  for _, r in ipairs({ { "aim", 5, "aim" }, { "tch", 7, "tch" }, { "ifDist", 9, "ifDist" }, { "patW", 11, "patW" } }) do
    local v0 = F.api.APP(A[far])[r[1]]; click(24, r[2]); local v1 = F.api.APP(A[far])[r[1]]; local t1 = T.toast(); tap("ALL AUTO"); click(15, r[2]); local v2 = F.api.APP(A[far])[r[1]]; local t2 = T.toast(); tap("ALL AUTO")
    chk(r[1] .. " + or - does something", v1 ~= v0 or v2 ~= v0, ("%.0f +%.0f(%s) -%.0f(%s)"):format(v0, v1, t1, v2, t2)); chk(r[1] .. " + goes up, - goes down", v1 >= v0 and v2 <= v0, ("%.0f +%.0f -%.0f"):format(v0, v1, v2)) end
  -- the takeoff limits
  tap("PERF"); tap("TAKEOFF"); for i = 1, 40 do click(24, 4); click(15, 7) end; print("VR max / V2 min", C.Vr, C.V2, T.toast()); tap("VR AUTO"); tap("V2 AUTO")
  for i = 1, 40 do click(15, 4); click(24, 7) end; print("VR min / V2 max", C.Vr, C.V2); tap("VR AUTO"); tap("V2 AUTO")
  -- back from the missed approach page when it was opened from the arrival page after another way in
  tap("FPLN"); tap("LANDING"); tap("APPROACH SETUP"); tap("TOUCHDOWN"); tap("MISSED APPR"); tap("BACK"); chk("abort -> touchdown", has("Aim point")); tap("BACK"); chk("-> approach", has("G/S")); tap("BACK"); chk("-> arrival", has("ARRIVAL")); tap("BACK"); chk("-> plan", has("F-PLAN"))
  -- NEXT runway in the approach page, touchdown, back
  tap("PERF"); tap("APPROACH"); tap("NEXT"); local a = table.concat(T.mc().dump(), "\n"):match("APPR (%S+ %d+)"); tap("TOUCHDOWN"); tap("MISSED APPR"); print("other runway:", a, table.concat(T.mc().dump(), "\n"):match("on (%S+ runway %d+)")); click(24, 15); print(T.toast()); tap("BACK"); tap("BACK"); chk("same runway after back", has("APPR " .. a), a)
  -- a runway without a saved ground height (old file)
  A["OLD/09"] = { x = 5000, z = -3000, crs = 90, len = 2000, apt = "OLD" }; local ok, e = pcall(function() F.cmd("dest OLD/09"); tap("FPLN"); tap("LANDING"); tap("MISSED APPR"); click(24, 15) end); chk("runway without elev", ok, e); A["OLD/09"] = nil; F.cmd("dest " .. far)
  -- new trips always at Y: circuit, and a short hop
  F.cmd("crz 220"); tap("PERF"); tap("VERTICAL"); tap("NEW TRIPS"); print(T.toast()); F.cmd("dest HOME/36"); T.mc().dump()
  print("circuit crz", (function() local r = A["HOME/36"]; return math.max(FR.autoCrz(0, r), 63 + 95) end)(), "normal", FR.autoCrz(0, A["HOME/36"], true))
  FR.normal(); chk("ALL AUTO also takes the fixed altitude back, or is it shown?", FR.set.crzY == nil, tostring(FR.set.crzY) .. " isNormal=" .. tostring(FR.isNormal()))
end }
