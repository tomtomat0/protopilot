-- PERF pages and the approach page of every airport, by taps only: speeds, angles, bank, glideslope, Vapp, arrival limit; then a flight with them
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot, has = T.tap, T.click, T.chk, T.shot, T.has
local W = dofile("tools/sim/walklib.lua")
local S = { t0 = 1000, duration = 1500, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local st, q, vs, nxt = 0, {}, {}, 0
local function see(h) shot(h); W.look(T.mc(), h) end
local function near(a, b, d) return a and math.abs(a - b) <= (d or 0.01) end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); tap("PERF"); tap("APPROACH"); see("no runway"); F.cmd("land flat")
  F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends FARAWY 3000 -30000 3000 -32000 63"); F.cmd("rwy ends SHORTY 9000 -6000 9000 -6620 63") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, S1, FR, A = F.M, F.S, F.api.FR, F.AIRPORTS
  if el >= nxt then nxt = el + 1; T.mc().dump() end
  local far = "FARAWY/36"
  if st == 0 and el > 3 then st = 1
    tap("PERF"); tap("SPEEDS"); see("speeds auto"); chk("all automatic", FR.isNormal() and not has("ALL AUTO"))
    do local c0 = F.CFG.alphaCrz; F.CFG.alphaCrz = 2; F.cmd("vcrz 125"); chk("says what the altitude allows", tostring(M.msg):find("ONLY %d+ AT Y"), M.msg); T.mc().dump(); see("faster than it can"); chk("on the page too", has("top speed at Y")); F.CFG.alphaCrz = c0; F.cmd("vcrz auto"); T.mc().dump() end
    tap("Climb AUTO"); chk("auto already", T.toast():find("ALREADY"), T.toast())
    click(15, 4); chk("climb slower", FR.set.vClb == 80, FR.set.vClb); chk("auto cruise as at the cruise altitude", FR.spdAuto("vCrz") > 120, FR.spdAuto("vCrz")); for _ = 1, 4 do click(15, 6) end; chk("cruise 110", FR.set.vCrz == 110, FR.set.vCrz); click(24, 8); chk("descent above it", FR.set.vDes == 115, FR.set.vDes)
    for _ = 1, 40 do click(15, 6) end; chk("not below the slowest", FR.set.vCrz >= FR.vMin() + 2, FR.set.vCrz .. " " .. T.toast()); for _ = 1, 40 do click(24, 6) end; chk("not above VMO", FR.set.vCrz == F.CFG.Vmo, FR.set.vCrz .. " " .. T.toast())
    for _ = 1, 4 do click(15, 6) end; for _ = 1, 30 do click(24, 14) end; chk("bank at most 30", F.CFG.maxBank == 30, T.toast()); for _ = 1, 30 do click(15, 14) end; chk("bank at least 15", F.CFG.maxBank == 15, T.toast()); see("speeds set")
    tap("Bank limit AUTO"); chk("bank auto", F.CFG.maxBank == FR.nrm.bank, F.CFG.maxBank); tap("VERTICAL"); see("vertical"); for _ = 1, 20 do click(24, 6) end; chk("climb angle at most 9", F.CFG.climbFpa == 9, T.toast()); for _ = 1, 20 do click(24, 8) end; chk("descent angle at most 5", F.CFG.descFpa == 5, T.toast())
    click(24, 10); click(24, 10); chk("standard glideslope 3.5", FR.set.gs == 3.5 and near(F.api.APP(A[far]).gs, 3.5), T.toast()); see("vertical set")
    tap("Climb FPA AUTO"); tap("Desc. FPA AUTO"); chk("angles auto", F.CFG.climbFpa == 7 and F.CFG.descFpa == 3); click(24, 4); see("cruise altitude")
    F.api.savePerf(); chk("PRO keeps the normal values", F.CFG.climbFpa == FR.nrm.climbFpa and FR.set.vCrz == 110, FR.set.vCrz)
    F.cmd("dest " .. far); tap("APPROACH"); see("approach"); chk("own page of the destination", has("APPR FARAWY 36"))
    click(24, 5); chk("4.0 there", near(A[far].app.gs, 4), T.toast()); click(20, 5); chk("4.1", near(A[far].app.gs, 4.1), T.toast()); chk("others keep theirs", near(F.api.APP(A["HOME/36"]).gs, 3.5)); for _ = 1, 9 do click(24, 5) end; chk("10 at most", A[far].app.gs <= 10, T.toast()); for _ = 1, 30 do click(11, 5) end; for _ = 1, 9 do click(7, 5) end; chk("2 at least", A[far].app.gs >= 2, T.toast())
    tap("G/S AUTO"); chk("glideslope auto", A[far].app == nil or A[far].app.gs == nil, T.toast()); for _ = 1, 9 do click(24, 7) end; chk("Vapp at most 5 % more", F.CFG.Vapp == 92, F.CFG.Vapp .. " " .. T.toast()); for _ = 1, 16 do click(15, 7) end; chk("Vapp at most 6 % less", F.CFG.Vapp == 83, F.CFG.Vapp .. " " .. T.toast())
    for _ = 1, 6 do click(15, 9) end; chk("arrival limit 100", A[far].app.vT == 100, T.toast()); click(24, 11); chk("final higher", A[far].app.fafAgl == 90, T.toast()); click(15, 13); chk("left pattern", A[far].app.via == "L", T.toast()); see("approach set"); click(15, 13); click(15, 13); chk("straight in again", A[far].app.via == nil, T.toast())
    local k = 0; repeat tap("NEXT"); k = k + 1 until has("SHORTY 36") or k > 8; see("short runway"); chk("slower there by itself", F.api.APP(A["SHORTY/36"]).vAuto and has("slow: short runway"), F.api.APP(A["SHORTY/36"]).vapp)
    local h = A["SHORTY/18"]; h.app = { obsD = 500, obsH = 40 }; k = 0; repeat tap("NEXT"); k = k + 1 until has("SHORTY 18") or k > 8; see("obstacle"); h.app = nil
    tap("FPLN"); tap("LANDING"); see("arrival"); tap("APPROACH SETUP"); see("approach setup"); chk("from there: the destination", has("APPR FARAWY 36")); tap("MISSED APPR"); see("missed approach"); tap("BACK"); click(24, 5); chk("glideslope 4 again", near(A[far].app.gs, 4), T.toast())
    tap("PERF"); tap("SYSTEMS"); see("systems"); tap("BACK"); tap("FLY"); see("ready") end
  if st == 1 and el > 8 then st = 2; F.cmd("crz 120"); F.cmd("auto"); F.cmd("auto") end
  if st == 2 and M.phase == "AIR" and M.lat == "LNAV" then st = 3; q.t = el end
  if st == 3 and M.vph == "CRZ" and el > q.t + 60 and F.NAV.dtg > 16000 then vs[#vs + 1] = S1.V; if not q.c then q.c = true; tap("FLY"); see("cruise"); tap("PERF"); tap("SPEEDS"); see("speeds in flight"); tap("FLY") end end
  if os.getenv("TR") and st == 3 and F.NAV.dtg < 22000 and math.floor(el) ~= q.tr then q.tr = math.floor(el); print(("TR %.0f dtg %.0f V %.1f Vt %s thr %.2f vph %s y %.0f fpa %.1f %s"):format(el, F.NAV.dtg, S1.V, tostring(F.T.spd), F.thr(), tostring(M.vph), S1.y, S1.fpa, tostring(M.vtS))) end
  if st == 3 and F.NAV.dtg < 13500 and not q.l and M.phase == "AIR" then q.l = S1.V; q.m = FR.vMin() end
  if st == 3 and M.phase == "APPROACH" and S1.ra < 60 then st = 4; q.gs = F.api.APP(A[far]).gs; tap("PERF"); tap("APPROACH"); click(7, 5); chk("locked on final", T.toast():find("TOO LATE") and F.api.APP(A[far]).gs == q.gs, T.toast()); click(24, 7); chk("Vapp locked too", T.toast():find("TOO LATE") and F.CFG.Vapp == 83, T.toast()); tap("FLY"); see("final") end
  if st == 4 and S1.ra > 25 and S1.ra < 32 then q.v = S1.V end
  if st == 4 and M.phase == "PARKED" then st = 5; table.sort(vs); local m = vs[#vs // 2 + 1]
    chk("cruised at 110", near(m, 110, 3), m); chk("arrival limit kept", q.l <= math.max(100, (83 + 8) * FR.vk(), q.m) + 4, q.l .. " vMin " .. q.m); chk("final slower than usual", q.v < 86 and q.v > 74, q.v); chk("landed there", tostring(M.msg):find("ARRIVED FARAWY"), M.msg); chk("softly", FR.last.sink < 2.4, FR.last.sink)
    tap("PERF"); tap("SPEEDS"); tap("ALL AUTO"); chk("asks first", FR.set.vCrz == 110, T.toast()); tap("TAP AGAIN"); chk("all automatic again", FR.isNormal() and F.CFG.maxBank == FR.nrm.bank and near(F.CFG.descFpa, 3)); chk("the airport keeps its own", near(A[far].app.gs, 4) and A[far].app.vT == 100); S.duration = el + 1 end
end
function S.report(F, SIM) chk("finished", st == 5, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); chk("every text whole and readable", #W.warn == 0, table.concat(W.warn, " | "):sub(1, 900)); return "PERF\n" .. T.report(F, SIM) end
return S
