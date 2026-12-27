-- everything PRO can set, set on the Easy screen by taps only; then a flight that uses it
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot = T.tap, T.click, T.chk, T.shot; local has = T.has
local W = dofile("tools/sim/walklib.lua")
local S = { t0 = 1000, duration = 2200, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local st, q, nxt = 0, {}, 0
local function see(h) shot(h); W.look(T.mc(), h) end
local function near(a, b, d) return a and math.abs(a - b) <= (d or 0.01) end
local function many(n, x, y) for _ = 1, n do click(x, y) end end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat")
  F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends FARAWY 3000 -30000 3000 -32000 63") end }
local far = "FARAWY/36"
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, S1, FR, A, C = F.M, F.S, F.api.FR, F.AIRPORTS, F.CFG
  if el >= nxt then nxt = el + 1; T.mc().dump() end
  if st == 0 and el > 3 then st = 1
    tap("PERF"); tap("TAKEOFF"); see("takeoff auto"); local vr, v2 = C.Vr, C.V2
    many(40, 24, 4); chk("VR limit", C.Vr > vr and C.Vr <= vr * 1.25 + 1, C.Vr .. " " .. T.toast()); many(60, 15, 4); chk("VR lowest", C.Vr < vr and C.Vr >= vr * 0.85 - 1, C.Vr)
    tap("VR AUTO"); chk("VR auto", C.Vr == vr and FR.set.Vr == nil, C.Vr); click(24, 4); q.vr = C.Vr; click(24, 6); chk("V2 up", C.V2 > v2, C.V2); see("takeoff set"); chk("not normal", not FR.isNormal())
    F.api.savePerf(); chk("PRO save keeps the normal ones", FR.nrm.Vr == vr and FR.nrm.V2 == v2 and C.Vr == q.vr, FR.nrm.Vr)
    tap("VERTICAL"); see("vertical"); tap("NEW TRIPS"); chk("always this altitude", FR.set.crzY, T.toast()); F.cmd("crz 150"); tap("NEW TRIPS"); tap("NEW TRIPS"); chk("150 always", FR.set.crzY == 150, FR.set.crzY)
    chk("a new trip takes it", FR.autoCrz(30000, A[far]) == 150, FR.autoCrz(30000, A[far])); see("vertical always")
    F.cmd("dest " .. far); tap("APPROACH"); see("approach"); tap("TOUCHDOWN"); see("touchdown")
    click(24, 5); chk("aim point", A[far].app.aim == 320, T.toast()); many(30, 24, 5); chk("aim limit", A[far].app.aim <= 400, A[far].app.aim); many(30, 15, 5); chk("aim not negative", A[far].app.aim >= 150, A[far].app.aim)
    tap("Aim point AUTO"); chk("aim auto", A[far].app == nil or A[far].app.aim == nil); click(24, 7); chk("TCH", A[far].app.tch == 4, T.toast()); click(24, 9); chk("final leg", A[far].app.ifDist == 11000, T.toast())
    many(30, 15, 9); chk("final leg not too short", A[far].app.ifDist >= 900 and A[far].app.ifDist >= F.api.APP(A[far]).fafDist + 299, A[far].app.ifDist); tap("Final leg AUTO"); click(24, 11); chk("pattern width", A[far].app.patW == 3500, T.toast()); see("touchdown set")
    tap("MISSED APPR"); see("missed"); click(24, 15); chk("missed altitude", A[far].app.maAlt == 160, T.toast()); many(40, 15, 15); chk("missed not low", A[far].app.maAlt >= 63 + 50, A[far].app.maAlt); many(40, 24, 15); chk("missed not above ceiling", A[far].app.maAlt <= C.ceiling, A[far].app.maAlt)
    click(5, 11); click(5, 11); click(5, 11); chk("3 laps", A[far].app.maHold == 3, T.toast()); see("missed set"); tap("ALL AUTO"); chk("missed auto", A[far].app.maAlt == nil and A[far].app.maHold == nil); tap("BACK"); tap("ALL AUTO"); chk("touchdown auto", A[far].app == nil)
    tap("BACK"); chk("back on the approach page", has("APPR FARAWY 36") and has("G/S"))
    -- a waypoint with a hold: leg and altitude; saved under a name
    F.cmd("wp add MID 0 -12000"); tap("FPLN"); click(5, 4); see("waypoint"); tap("SAVE THIS WPT"); see("save waypoint"); T.mc().char("Q"); T.mc().char("7"); tap("ONLY SAVE IT"); chk("saved as Q7", F.WPDB.Q7 and near(F.WPDB.Q7.z, -12000, 1), T.toast()); chk("back at the waypoint", has("MID"))
    F.cmd("hold MID"); T.mc().dump(); if not F.PLAN.wps[1].hold then F.PLAN.wps[1].hold = { crs = 0, turn = "R", legT = 60, laps = 1 } end
    T.mc().dump(); local b = table.concat(T.mc().easyButtons(), "|"); q.b = b
    tap("HOLD PATTERN")
    see("hold"); if has("DO WHAT?") then click(24, 8); chk("leg longer", F.PLAN.wps[1].hold.legT == 75, T.toast()); many(30, 24, 8); chk("leg at most 5 min", F.PLAN.wps[1].hold.legT == 300); click(5, 5); click(24, 15); chk("hold altitude", F.PLAN.wps[1].hold.alt == 160, T.toast()); see("hold set")
      tap("Hold alt AUTO"); chk("hold altitude auto", F.PLAN.wps[1].hold.alt == nil, T.toast()) else chk("hold page", false, b) end
    -- the plan saved under a name
    tap("MORE"); see("more"); b = table.concat(T.mc().easyButtons(), "|"); tap("SAVED F-PLANS (0)")
    if has("SAVE WITH A NAME") then tap("SAVE WITH A NAME"); see("save as"); tap("SAVE"); chk("needs a name", T.toast():find("NAME"), T.toast()); T.mc().type("WEEKEND99X"); tap("SAVE"); chk("plan saved, 9 letters", F.ROUTES.WEEKEND99 and #F.ROUTES.WEEKEND99.wps == 1, T.toast()); see("plans") else chk("plans page", false, b) end
    F.cmd("wp clr"); tap("PLANE"); see("plane"); tap("FLIGHT DATA"); see("data ground"); tap("BACK"); tap("PERF"); tap("SYSTEMS"); see("systems ground"); click(24, 6); chk("no flaps on the ground", not M.flapOvr, T.toast())
    -- takeoff without a trip
    tap("PERF"); tap("TAKEOFF"); tap("JUST TAKE OFF"); chk("asks first", M.phase == "PARKED" and T.toast():find("AGAIN"), T.toast()); W.look(T.mc(), "asks takeoff"); tap("TAP AGAIN"); chk("rolls", M.phase == "TAKEOFF" and not F.PLAN.dest, M.phase .. " " .. T.toast()) end
  if st == 1 and M.rotate and not q.r then q.r = S1.V end
  if st == 1 and M.phase == "AIR" and M.vert == "ALT" and math.abs(S1.vs) < 0.3 and S1.y > 146 then st = 2; q.t = el
    chk("rotated at the chosen VR or later", q.r and q.r >= q.vr - 1, q.r); chk("levels at 150, heading held", near(S1.y, 150, 5) and M.lat == "HDG", ("%.0f %s"):format(S1.y, M.lat)); see("fly")
    tap("ALT"); see("alt page"); click(24, 12); chk("asks for altitude? already ALT", M.rate == 1, tostring(M.rate)); tap("BACK"); tap("ALT")
    click(15, 15); T.mc().char("1"); T.mc().char("8"); T.mc().char("0"); see("typed"); tap("SET"); chk("typed altitude 180", M.altSel == 180, T.toast()); many(2, 24, 13); chk("climb angle 1.5", M.rateA == 1.5, tostring(M.rateA)); see("angle"); tap("BACK"); see("panel with angle") end
  if st == 2 and el > q.t + 12 then st = 3; chk("climbs at 1.5 deg", near(math.deg(math.asin(S1.vs / S1.V)), 1.5, 0.3), math.deg(math.asin(S1.vs / S1.V))) end
  if st == 3 and M.vert == "ALT" and math.abs(S1.y - 180) < 2 and math.abs(S1.vs) < 0.4 then st = 4; q.t = el
    tap("HDG"); see("heading page"); click(15, 13); T.mc().type("400"); tap("SET"); chk("400 refused", T.toast():find("360"), T.toast()); T.mc().type("045"); tap("SET"); chk("heading 045 typed", M.hdgSel == 45, T.toast())
    chk("back on the panel", has("SPEED") and has("ALT"))
    tap("SPEED"); see("speed page"); click(15, 15); T.mc().type("125"); tap("SET"); chk("speed 125 typed", M.spdSel == 125, T.toast()); tap("THRUST BY HAND"); chk("thrust by hand", M.athr == "OFF", T.toast()); see("hand thrust"); tap("AUTO") ; F.cmd("spd managed"); chk("back to automatic", M.athr ~= "OFF")
    tap("PERF"); tap("SYSTEMS"); see("systems air"); click(24, 6); chk("flaps 3", M.flapOvr == 3, T.toast()); see("flaps set"); tap("Flaps AUTO"); chk("flaps auto", not M.flapOvr); click(24, 6)
    tap("ENGINE CHECK"); chk("engine check asks", not FR.set.noEng, T.toast()); tap("ENGINE CHECK"); chk("engine check off", FR.set.noEng == true, T.toast()); see("engine check off"); chk("no drill button", not has("DRILL")); tap("ENGINE CHECK"); chk("engine check on", not FR.set.noEng, T.toast())
    tap("ENG. DRILL"); see("drill"); tap("ENGINE 1"); chk("drill asks", not FR.drill, T.toast()); tap("TAP AGAIN"); chk("drill runs", FR.drill and FR.drill.i == 1, T.toast()); see("drill on"); tap("END IT NOW"); chk("drill ends", not FR.drill or FR.drill.over, T.toast()); see("drill off"); tap("PLANE"); tap("FLIGHT DATA"); see("data air"); tap("BACK") end
  if st == 4 and el > q.t + 20 then st = 5; F.cmd("dest " .. far); F.cmd("wp add OFF 9000 -15000"); tap("FPLN"); tap("LANDING"); see("arrival"); tap("DIRECT TO FINAL"); chk("final asks", T.toast():find("SKIPS"), T.toast()); tap("TAP AGAIN"); chk("direct to final, lands by itself", M.lat == "LNAV" and M.auto and M.vert == "VNAV", T.toast() .. " " .. tostring(M.msg)); see("to final") end
  if st == 5 and M.phase == "APPROACH" then st = 6 end
  if st == 6 and not q.fl and S1.ra < 60 then q.fl = true; chk("flaps automatic again", not M.flapOvr and not FR.drill) end
  if st == 6 and M.phase == "PARKED" then st = 7; T.mc().ezReset(); see("parked"); tap("PERF"); tap("TAKEOFF"); tap("ALL AUTO"); tap("TAP AGAIN"); chk("all normal", FR.isNormal() and C.Vr == FR.nrm.Vr, C.Vr)
    tap("MORE"); see("more ground") end
end
function S.report(F, SIM) chk("finished", st == 7, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); chk("every text whole and readable", #W.warn == 0, table.concat(W.warn, " | "):sub(1, 900)); return T.report(F, SIM) end
return S
