-- PERF pages on any other aircraft (PLANE=..): every number moves by its buttons, stays inside the limits and is readable
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot, has = T.tap, T.click, T.chk, T.shot, T.has
local W = dofile("tools/sim/walklib.lua")
local S = { t0 = 1000, duration = 12, events = {} }; local st = 0
function S.init(SIM) SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local function see(h) shot(h); W.look(T.mc(), h) end
function S.every(F, SIM, P, el)
  if not F or st > 0 or el < 4 then return end; st = 0.5
  F.FUEL.hydOk = true; local FR, A, C = F.api.FR, F.AIRPORTS, F.CFG
  local sv = tonumber(os.getenv("SV")); if sv then FR.first = nil; FR.setLift(F.S.mass * F.S.grav / (0.97 * 0.592 * 73.3 * sv)); print(("SPEEDS sv %.2f Vapp %.0f Vmo %.0f vMin %.0f"):format(FR.sv, C.Vapp, C.Vmo, FR.vMin())) end
  T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends FARAWY 3000 -30000 3000 -32000 63"); F.cmd("rwy ends SHORTY 9000 -6000 9000 -6250 63")
  local id; for k in pairs(A) do if k:find("^FAR") and k:find("/36") then id = k end end; F.cmd("dest " .. id)
  tap("PERF"); tap("SPEEDS"); see("speeds auto")
  for r, k in pairs({ [4] = "vClb", [6] = "vCrz", [8] = "vDes" }) do
    click(15, r); click(24, r); local a = FR.set[k]; click(15, r); local b = FR.set[k]; chk(k .. " moves", a and b and a > b and a - b <= 5, tostring(a) .. " " .. tostring(b) .. " " .. T.toast())
    for _ = 1, 60 do click(15, r) end; local lo = FR.set[k]; for _ = 1, 60 do click(24, r) end; local hi = FR.set[k]; chk(k .. " limits", lo and hi and lo >= FR.spdLo() - 1 and hi <= C.Vmo and hi > lo, tostring(lo) .. "-" .. tostring(hi) .. " vMin " .. FR.vMin() .. " Vmo " .. C.Vmo) end
  see("speeds highest"); tap("VERTICAL"); for r = 6, 10, 2 do for _ = 1, 20 do click(24, r) end end; see("vertical highest"); chk("standard G/S <= 8", (FR.set.gs or 3) <= 8, FR.set.gs)
  tap("APPROACH"); see("approach"); for _ = 1, 12 do click(24, 5) end; chk("G/S 8 at most", F.api.APP(A[id]).gs <= 8.01, F.api.APP(A[id]).gs .. " " .. T.toast())
  local n = FR.nrm.Vapp; for _ = 1, 12 do click(24, 7) end; local hi = F.api.APP(A[id]).vapp; for _ = 1, 24 do click(15, 7) end; local lo = F.api.APP(A[id]).vapp
  chk("Vapp around the normal one", hi > n and lo < n and hi <= n * 1.06 + 1 and lo >= n * 0.93 - 1, ("%.1f %.1f %.1f"):format(lo, n, hi)); for _ = 1, 3 do click(15, 9) end; chk("arrival limit above the approach speed", A[id].app.vT and A[id].app.vT > lo, A[id].app.vT); see("approach set")
  -- takeoff speeds, touchdown and final, missed approach: nothing goes past what this aircraft can do
  tap("TAKEOFF"); see("takeoff"); if not FR.first then for r, q in pairs({ [4] = "Vr", [6] = "V2" }) do local n = FR.nrm[q]; for _ = 1, 40 do click(24, r) end; local hi = C[q]; for _ = 1, 80 do click(15, r) end; local lo = C[q]
    chk(q .. " limits", hi > n and lo < n and hi <= n * 1.25 + 1 and lo >= n * 0.85 - 1, lo .. " " .. n .. " " .. hi) end; see("takeoff lowest") else click(24, 4); chk("VR left alone before the first flight", FR.set.Vr == nil, T.toast()) end
  tap("APPROACH"); tap("TOUCHDOWN"); see("touchdown"); for r = 5, 11, 2 do for _ = 1, 60 do click(24, r) end end; see("touchdown highest"); local hiA = F.api.APP(A[id]); for r = 5, 11, 2 do for _ = 1, 90 do click(15, r) end end; see("touchdown lowest")
  local lw = F.api.APP(A[id]); chk("touchdown limits", hiA.aim + F.api.FR.flX(hiA) <= 401 and lw.aim + F.api.FR.flX(lw) >= 149 and lw.ifDist > lw.fafDist, ("%.0f-%.0f m, final %.0f-%.0f m"):format(lw.aim, hiA.aim, lw.ifDist, hiA.ifDist))
  tap("MISSED APPR"); for _ = 1, 60 do click(24, 15) end; see("missed highest"); chk("missed under the ceiling", A[id].app.maAlt <= C.ceiling, A[id].app.maAlt); for _ = 1, 80 do click(15, 15) end; see("missed lowest"); tap("ALL AUTO"); tap("BACK"); tap("ALL AUTO"); tap("BACK")
  local k = 0; repeat tap("NEXT"); see("runway " .. k); k = k + 1 until k > 6
  tap("SYSTEMS"); see("systems"); tap("BACK"); if not has("ALL AUTO") then tap("PERF"); tap("SPEEDS") end; tap("ALL AUTO"); tap("TAP AGAIN"); chk("all automatic again", FR.isNormal()); st = 1
end
function S.report(F, SIM) chk("done", st == 1); chk("every text whole and readable", #W.warn == 0, table.concat(W.warn, " | "):sub(1, 700)); return "PERFO\n" .. T.report(F, SIM) end
return S
