-- no-fly zones: typed, saved, circles and areas with corners, heights, the way in to a runway, the question before the takeoff, words
local S = { t0 = 1000, duration = 16, events = {} }; local bad = 0
local function chk(n, ok, v) print((ok and "PASS " or "FAIL ") .. n .. " " .. tostring(v)); if not ok then bad = bad + 1 end end
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, -60 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("rwy ends HOME 0 0 0 -2500 63"); F.cmd("rwy ends LAKE 15000 0 15000 -2500 63"); F.cmd("wp clr"); F.cmd("dest LAKE/36") end }
S.events[2] = { t = 3, fn = function(F) local FR, A = F.api.FR, F.AIRPORTS; local function c(s) F.cmd(s); return tostring(F.M.msg) end
  chk("no zones", c("zone"):find("NO ZONES") and FR.hmId == nil)
  chk("circle", c("zone guns 7500 -1000 1500"):find("ZONE GUNS SAVED: ANY HEIGHT"), F.M.msg); chk("inside", FR.nfOn(7500, 400) == 9999 and FR.nfOn(7500, 600) == nil); chk("counts for the way", FR.hAt(7500, 0) and FR.hAt(7500, 0) > F.CFG.ceiling and FR.hAt(0, 0) == nil)
  chk("not flown over", FR.hLo(7500, 0) == nil and FR.mapAt(7500, 0) == nil)
  chk("height", c("zone guns top 120"):find("UP TO Y 120"), F.M.msg); chk("now it may fly over", FR.mapAt(7500, 0) == 120, FR.mapAt(7500, 0)); chk("ground alone", FR.mapAt(7500, 0, true) == nil)
  chk("any height again", c("zone guns top any"):find("ANY HEIGHT"), F.M.msg); chk("radius", c("zone guns r 1000"):find("SAVED") and FR.nfOn(7500, 400) == nil, F.M.msg)
  chk("bad", c("zone x"):find("NO ZONE X") and c("zone q 5 a"):find("NAME X Z RADIUS"), F.M.msg)
  chk("corner 1", c("zone base corner 4000 4000"):find("CORNER 1"), F.M.msg); c("zone base corner 6000 4000"); chk("corner 3", c("zone base corner 6000 6000"):find("BASE SAVED"), F.M.msg)
  chk("three corners", FR.nfOn(5800, 5000) == 9999 and FR.nfOn(4200, 5800) == nil); c("zone base corner 5000 4500"); chk("a fourth, bent in", FR.nfOn(5000, 4200) == 9999 and FR.nfOn(5000, 4900) == nil and FR.nfOn(5900, 5500) == 9999, #FR.nfL[2].p)
  chk("list", c("zone"):find("GUNS, BASE"), F.M.msg); chk("off", c("zone base off"):find("OFF") and FR.nfOn(5900, 5500) == nil and #FR.nfA == 1); chk("on", c("zone base on"):find("ON") and #FR.nfA == 2)
  local d = SIMDISK or {}; chk("no error", FR.hmErr == nil, FR.hmErr) end }
S.events[3] = { t = 5, fn = function(F) local FR, A, APP = F.api.FR, F.AIRPORTS, F.api.APP; local function c(s) F.cmd(s); return tostring(F.M.msg) end; c("zone clear"); chk("cleared", #FR.nfA == 0 and FR.hmId == nil)
  chk("way in free", FR.nfBad("LAKE/36") == nil and FR.noUse("LAKE/36") == nil, FR.noUse("LAKE/36"))
  c("zone guns 15000 2200 700"); local r = A["LAKE/36"]; FR.hmDo("LAKE/36"); local a = APP(r); chk("a zone before the runway: round it in a bend, or not at all", a.cv and not a.nfBad or a.nfBad, tostring(a.cv) .. " " .. tostring(a.cvA) .. " " .. tostring(r.app and r.app.nfD) .. " bad " .. tostring(a.nfBad))
  if a.cv then chk("the bend is clear of it", FR.nfWay(r, a, a.cvD) == nil) end
  chk("the other side is free", FR.noUse("LAKE/18") == nil, FR.noUse("LAKE/18"))
  c("zone guns 15000 500 900"); FR.hmDo("LAKE/36"); a = APP(r); chk("right before the threshold: blocked", a.nfBad and tostring(FR.noUse("LAKE/36")):find("NO%-FLY ZONE GUNS BEFORE LAKE/36"), FR.noUse("LAKE/36"))
  c("zone clear"); FR.hmDo("LAKE/36"); a = APP(r); chk("all as before without zones", not a.cv and not a.nfBad and not a.obsBad and not (r.app and r.app.nfD) and FR.noUse("LAKE/36") == nil, tostring(a.cv) .. tostring(FR.noUse("LAKE/36")))
  F.cmd("land flat"); r.app = { obsD = 900, obsH = 20 }; c("zone far 40000 40000 500"); FR.hmDo("LAKE/36"); chk("a hill typed by hand stays", r.app and r.app.obsD == 900 and r.app.obsH == 20, r.app and r.app.obsD); r.app = nil; c("zone clear")
  c("zone low 15000 3000 900 100"); FR.hmDo("LAKE/36"); a = APP(r); chk("a low zone under the glideslope is passed above", not a.nfBad and not a.cv, tostring(r.app and r.app.nfD)); c("zone clear") end }
S.events[4] = { t = 8, fn = function(F) local FR = F.api.FR; local function c(s) F.cmd(s); return tostring(F.M.msg) end
  c("zone clear"); c("zone lake 15000 -1200 3000"); F.cmd("dest LAKE/36"); chk("dest: said", tostring(F.M.msg):find("NO%-FLY ZONE LAKE"), F.M.msg); F.cmd("auto"); chk("asked before the takeoff", F.M.phase == "PARKED" and tostring(F.M.msg):find("AGAIN = GO"), F.M.msg)
  F.cmd("auto"); chk("second time: goes through", FR.nfSkip.LAKE and #FR.nfA == 0, F.M.phase .. " " .. tostring(F.M.msg)); F.cmd("park"); FR.nfSkip = {}; FR.nfUse()
  F.cmd("zone clear"); c("zone ring 15000 -1200 9000"); c("zone ring del"); chk("deleted", #FR.nfL == 0)
  local function sq(d) for _, w in ipairs({ { 0, 0 }, { 900, 0 }, { 900, 900 }, { 0, 900 } }) do c(("zone sq corner %d %d"):format(30000 + d + w[1], 30000 + w[2])) end end
  sq(0); c("zone clear"); sq(9000); chk("cleared: old corners are forgotten", #FR.nfL == 1 and #FR.nfL[1].p == 4 and FR.nfL[1].p[1][1] == 39000, #FR.nfL[1].p); chk("  no false alarm", not tostring(F.M.msg):find("CROSS"), F.M.msg); c("zone sq corner 38500 30450"); chk("  a fifth corner is added", #FR.nfL[1].p == 5, #FR.nfL[1].p); c("zone clear")
  c("zone clear"); for _, w in ipairs({ { 0, 0 }, { 450, 1 }, { 900, 0 }, { 900, 900 }, { 0, 900 } }) do c(("zone ln corner %d %d"):format(30000 + w[1], 30000 + w[2])) end; chk("three corners in a line first: all five are kept", #FR.nfL == 1 and FR.nfL[1].p and #FR.nfL[1].p == 5, FR.nfL[1] and FR.nfL[1].p and #FR.nfL[1].p)
  for _, w in ipairs({ { 0, 0 }, { 900, 900 }, { 900, 0 }, { 0, 800 } }) do c(("zone x corner %d %d"):format(30000 + w[1], 30000 + w[2])) end; chk("crossing sides: said", tostring(F.M.msg):find("CROSS"), F.M.msg); c("zone clear") end }
S.events[5] = { t = 12, fn = function(F) local FR = F.api.FR; F.cmd("zone away 7500 -1000 1500"); F.cmd("dest LAKE/36"); FR.hmPre(); chk("a way round is found", not tostring(FR.hmWay):find("^NO WAY"), FR.hmWay); chk("words", FR.nfTxt("NO WAY ROUND THE PEAKS: CIRCLING. WHERE TO?") == "NO WAY ROUND THE NO-FLY ZONE: CIRCLING. WHERE TO?")
  F.api.msg("NO WAY ROUND THE PEAKS: CIRCLING. WHERE TO?"); chk("saved", F.api.FR.nfL[1].n == "AWAY"); chk("no error", FR.hmErr == nil, FR.hmErr) end }
function S.every() end
function S.report() print(bad == 0 and "ALL PASS" or "SOME FAIL " .. bad) end
return S
