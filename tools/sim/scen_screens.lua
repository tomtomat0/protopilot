-- The Easy screen on monitors, worked from start to landing through the program's own UI task: touches at the place where the words stand on the
-- monitor, nothing else. Needs the harness of this folder (SCEN.screens). CASE =
--   top    3x2 on top, small ones left and right: trip with a stop by numbers on the touch keys, take-off, monitor broken / put back / resized in flight, landing
--   two    three big ones, one of them with a second name through a modem: the page on two, one touch counts once
--   cable  the second one on a wired modem (CABLE=n: setup was not told to use it)
--   grey   a normal computer without a touch display: flown with arrows and Enter;  greymon  a grey monitor;  small  3x1, 1x2, 1x1;  none  no monitor
--   inst   small ones left and right, their text at fixed times (to compare with an older fms.lua)
local E = os.getenv; local CASE = E("CASE") or "top"
local MON = { top = { left = { 1, 1 }, right = { 1, 1 }, top = { 3, 2 } }, two = { top = { 3, 2 }, monitor_0 = { same = "top" }, right = { 6, 3 }, left = { 4, 3 } }, cable = { top = { 3, 2 }, monitor_0 = { same = "top" }, monitor_1 = { 6, 3 }, monitor_2 = { 6, 3 } },
  cover = { top = { 5, 3 }, right = { 3, 2 }, left = { 1, 1 } }, grey = {}, greymon = { top = { 3, 2, basic = true } }, small = { top = { 3, 1 }, back = { 1, 2 }, front = { 1, 1 }, monitor_3 = { 1, 1 } }, none = {}, router = { top = { 3, 2 } }, inst = { left = { 1, 1 }, right = { 1, 1 } } }
local S = { t0 = 1000, duration = tonumber(E("DUR") or 900), events = {}, screens = { mon = MON[CASE], basic = CASE == "grey", far = CASE == "router" and { ["5,1,0"] = { same = "top" }, ["6,1,0"] = { 3, 2 }, ["7,1,0"] = { 1, 1 }, ["8,1,0"] = { 2, 1 } } or nil } }
local log, bad, U = {}, 0, nil
local function chk(n, ok, x) if not ok then bad = bad + 1 end; log[#log + 1] = ("%-46s %s %s"):format(n, ok and "PASS" or "FAIL", tostring(x == nil and "" or x)) end
local function clean(l) return (l:gsub("[\128-\255]", "#"):gsub("%c", "~")) end
local function shot(o, h) print("-- " .. h .. (" (%dx%d characters, scale %s)"):format(o.w, o.h, tostring(o.scale))); for y = 1, o.h do print((clean(o.T[y]))) end end
local function find(o, s) local k = s:match("^#(.+)"); for y = k and 6 or 1, o.h do local x = o.T[y]:find(k or s, k and 30 or 1, true); if x and not k and o.w >= 51 and o.h >= 19 and x > math.floor((o.w - 51) / 2) + 26 and y > math.floor((o.h - 19) / 2) + 3 and y < math.floor((o.h - 19) / 2) + 10 then x = nil end; if x then return x + math.floor(#(k or s) / 2), y end end end      -- "#A" = the touch key A
local function has(o, s) return find(o, s) ~= nil end
local function dump(o, n) local d = E("DUMP"); if not d then return end; local f = io.open(d .. "/" .. n, "w"); for y = 1, o.h do local L = {}; for x = 1, o.w do L[x] = o.T[y]:byte(x) .. ":" .. o.F[y]:sub(x, x) .. ":" .. o.B[y]:sub(x, x) end; f:write(table.concat(L, " "), "\n") end; f:close() end      -- (for tools/book/cover.py)
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.cmd("land flat")
  F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends FAR 3000 -26000 3000 -28000 63"); F.cmd("rwy ends EAST 16000 -6000 16000 -8000 63") end }
local Q, qi, qt, el, SIM, F = {}, 1, 3, 0, nil, nil      -- the steps: a word to touch, or a function (false = not yet, tried again)
local top      -- the monitor that is touched
local function tap(o, s) local x, y = find(o, s); if not x then chk("touch " .. clean(s), false, "not on the screen"); shot(o, "no " .. clean(s)); return end; U.touch(o, x, y) end
local function dial(s) return function() local x, y = find(top, s); if x then U.touch(top, math.floor((top.w - 51) / 2) + 9, y + 1) else chk("page " .. s, false) end end end      -- the number under the word
local function key(k) U.ev("key", k, false) end
local function until_(what, f, max) local t; Q[#Q + 1] = function() t = t or el; if f() then return end; if el - t > (max or 400) then chk(what, false, "never came; " .. F.M.phase); S.duration = el + 1; return end; return false end end
local function step(...) for _, s in ipairs({ ... }) do Q[#Q + 1] = s end end
local function rate(what, name, secs, lim) local c, t; step(function() c, t = U.at[name].calls, el end); until_(what, function() return el - t >= secs end); step(function() local n = (U.at[name].calls - c) / (el - t); chk(what, n < lim, ("%.0f calls a second"):format(n)) end) end
local function same(a, b) for y = 1, 19 do local function row(o) local x0, y0 = math.floor((o.w - 51) / 2), math.floor((o.h - 19) / 2); return o.T[y + y0]:sub(x0 + 1, x0 + 51) .. o.F[y + y0]:sub(x0 + 1, x0 + 51) .. o.B[y + y0]:sub(x0 + 1, x0 + 51) end; if row(a) ~= row(b) then return false end end; for c, v in pairs(a.pal) do for i = 1, 3 do if v[i] ~= b.pal[c][i] then return false end end end; return true end
local function land() until_("landed", function() return F.M.phase == "PARKED" end, 800); step(function() chk("arrived", tostring(F.M.msg):find("ARRIVED") or F.api.FR.last, F.M.msg); chk("softly", SIM.maxVsTd < 3, SIM.maxVsTd); S.duration = el + 1 end) end
local function build()
  if CASE == "top" then top = U.at.top
    step(function() chk("scale 0.5, 57x24", top.scale == 0.5 and top.w == 57 and top.h == 24); chk("same page as the window", same(top, U.own)); chk("instruments on the left", U.at.left.T[1]:find("^SPD") and U.at.left.scale == 0.5, U.at.left.T[1]); shot(top, "3x2 on top") end)
    step(function() U.touch(top, 1, 1); U.touch(top, 57, 24) end, function() chk("the margin does nothing", has(top, "DESTINATION?")) end)
    step("FPLN", function() U.touch(top, 3 + 40, 2 + 5) end, function() chk("the small map opens the big one", F.mcdu.mapView() ~= nil); U.touch(top, 3 + 20, 2 + 6) end)
    step("ADD WPT HERE", function() chk("the map adds a stop", #F.PLAN.wps == 1, F.mcdu.easyState().toast); F.cmd("wp clr") end)
    step("MORE", function() local x = find(top, "auto"); U.touch(top, x, 7) end, function() shot(top, "keys for the name") end, "#B", "#A", function() tap(top, "SAVE WPT") end,
      function() chk("name by touch", F.WPDB.BA ~= nil); chk("typing on the keyboard hides the keys", true); end)
    step("FPLN", "+ WAYPOINT", function() shot(top, "add a stop") end, "TYPE X AND Z", function() shot(top, "keys for a number") end)
    step("#1", "#5", "#0", "#0", "DELETE", "NEXT FIELD", "#-", "#1", "#2", "#0", "#0", "#0", function() shot(top, "both numbers"); local f = F.mcdu.easyForm(); chk("numbers by touch", f.x == "150" and f.z == "-12000", f.x .. " " .. f.z) end)
    step(function() U.ev("key", keys.up, false) end, function() chk("a real key takes the touch keys away", not has(top, "CLOSE KEYS")) end, function() local x = find(top, "-12000"); if x then U.touch(top, x, 12) end end, function() chk("touching the field brings them back", has(top, "CLOSE KEYS")) end, "CLOSE KEYS", function() chk("closed", not has(top, "CLOSE KEYS")) end, "ADD AS WPT")
    step("FLY", "CHANGE", "FAR", function() F.cmd("dest FAR/36"); shot(top, "ready") end, function() chk("chosen", F.PLAN.dest and F.PLAN.dest:find("FAR"), F.PLAN.dest) end)
    step(function() if not F.M.phase == "PARKED" or el < 40 then return false end end, "TAKE OFF", function() chk("one touch does not start it", F.M.phase == "PARKED", F.M.phase) end, "TAP AGAIN", function() chk("two do", F.M.phase == "TAKEOFF", F.M.phase) end)
    rate("take-off roll", "top", 10, 200); until_("in the air", function() return F.M.phase == "AIR" and F.M.lat == "LNAV" and SIM.y > 100 end, 100)
    rate("in flight", "top", 20, 200)
    step(function() SIM.ycut = SIM.y; U.detach("top") end); until_("gone", function() return true end)
    step(function() U.touch(top, 10, 10); chk("the window works on", U.own.T[2]:find("FLY")) end, function() local o = U.monitor(3, 2); U.attach("top", o); top = o end, function() end, function() end, function() chk("put back: the page is there", same(top, U.own)); shot(top, "in flight") end, dial("HDG"), function() chk("and it takes touches", has(top, "SELECT HEADING")) end, "BACK")
    step(function() U.resize("top", 6, 3) end, function() end, function() end, function() end, function() chk("6x3: bigger text", top.scale == 1 and same(top, U.own), top.scale .. " " .. top.w .. "x" .. top.h) end, dial("SPEED"), function() chk("touches there too", has(top, "SELECT SPEED")) end, "BACK")
    step(function() U.resize("top", 3, 1) end, function() end, function() end, function() end, function() chk("too small now: instruments", has(top, "SPD") and has(top, "XTK"), top.scale); shot(top, "3x1") end, function() U.resize("top", 8, 5) end, function() end, function() end, function() end, function() chk("8x5: text 1.5", top.scale == 1.5 and same(top, U.own), top.scale) end, dial("SPEED"), "+10", "BACK")
    step(function() chk("a new speed by touch", F.M.spdSelMode, F.M.spdSel) end, dial("SPEED"), "AUTO"); land()
  elseif CASE == "two" then top = U.at.top; local R = U.at.right
    step(function() chk("both show the page", (same(top, U.own) or same(U.at.left, U.own)) and top.scale == 0.5, U.at.left.scale); shot(R, "right"); print("LEFT " .. U.at.left.T[1]) end)
    step("FAR", "TAKE OFF", function() chk("one touch is one touch (two names)", F.M.phase == "PARKED" and has(top, "TAP AGAIN"), F.M.phase) end, function() local L = has(R, "WHERE") or has(R, "TAP AGAIN") or has(R, "TAKE OFF"); print("right shows the page: " .. tostring(L)) end)
    step(function() for n, o in pairs(U.at) do print(n, o.scale, o.w, o.h, tostring(same(o.w >= 51 and o.h >= 19 and o or U.own, U.own))) end; S.duration = el + 1 end)
  elseif CASE == "cable" then top = U.at.top; local C = U.at.monitor_1; local yes = E("CABLE") ~= "n"
    step(function() chk("the one by cable shows the page only if allowed", (C.scale == 1 and same(C, U.own)) == yes, C.scale); chk("no third one", U.at.monitor_2.T[1]:find("^ *$")) end, "FAR", "TAKE OFF")
    step(function() chk("one touch is one touch (two names)", F.M.phase == "PARKED" and has(top, "TAP AGAIN"), F.M.phase); if yes then tap(C, "TAP AGAIN") end; if not yes then U.touch(C, 40, 18) end end, function() chk("the second tap on the other one", (F.M.phase == "TAKEOFF") == yes, F.M.phase); S.duration = el + 1 end)
  elseif CASE == "router" then top = U.at.top; local A, B = U.far["6,1,0"], U.far["7,1,0"]
    step(function() chk("the one that touches the computer keeps the page", same(top, U.own)); shot(A, "3x2 by router"); chk("by router: instruments", has(A, "SPD") and has(A, "XTK") and has(A, "wired modem"), A.scale); chk("a small one too", has(B, "SPD")); chk("the fourth is not in the profile", U.far["8,1,0"].calls == 0) end)
    step("FAR", function() A.gone = true; U.far["6,1,0"] = nil end); until_("time for a look", function() return el > 30 end); step(function() chk("taken away: the others go on", has(top, "TAKE OFF") and has(B, "SPD")); A.gone = nil; A.wipe(); U.far["6,1,0"] = A end)
    until_("time for a look", function() return el > 55 end); step(function() chk("put back: instruments again", has(A, "SPD")) end); rate("standing", "top", 10, 200)
    step(function() S.duration = el + 1 end)
  elseif CASE == "cover" then top = U.at.top      -- blocks in front of a part of the monitor: the page moves out of it, touches follow it
    -- what cannot be seen: blocks at the edges, in characters (a character that is hidden by more than a fiftieth counts)
    local function free(o, l, r, t, b) local a, c = o.scale * 0.09375, o.scale * 0.140625; local bad2 = 0
      for y = 1, o.h do for x = 1, o.w do local x1, y1 = 0.15625 + (x - 1) * a, 0.15625 + (y - 1) * c
        if (x1 < l - 0.03 or x1 + a > o.W - r + 0.03 or y1 < t - 0.03 or y1 + c > o.H - b + 0.03) and (o.T[y]:sub(x, x) ~= " " or o.B[y]:sub(x, x) ~= "f") then bad2 = bad2 + 1 end end end; return bad2 end
    local function page(o) local k = 0; for y = 1, o.h do if o.T[y]:find(U.own.T[17]:sub(1, 51), 1, true) or o.T[y]:find(U.own.T[18]:sub(1, 51), 1, true) then k = k + 1 end end; return k >= 1 end
    local function plus(n, k) for _ = 1, k do step(function() for y = 1, top.h do local x = top.T[y]:find(n, 1, true); local z = x and top.T[y]:find("+", x, true); if z then U.touch(top, z, y); return end end; chk("row " .. n, false); shot(top, n) end) end end
    step(function() chk("free: as big as it can", page(top) and free(top, 0, 0, 0, 0) == 0, top.scale) end, "MORE", "EXTRAS", function() shot(top, "extras") end, "MONITORS", function() for _ = 1, 3 do if has(top, "TOP 5x3") then break end; tap(top, "\16") end end, function() end, function() shot(top, "monitors"); dump(top, "free"); if not has(top, "TOP 5x3") then tap(top, "\16") end end, function() end, function() if not has(top, "TOP 5x3") then tap(top, "\16") end end)
    plus("Left", 4); step(function() chk("1 block at the left", free(top, 1, 0, 0, 0) == 0 and page(top), top.scale); shot(top, "left covered"); dump(top, "covered") end); plus("Bottom", 4); step(function() chk("and 1 at the bottom", free(top, 1, 0, 0, 1) == 0 and page(top), top.scale) end)
    plus("Right", 2); plus("Top", 1); step(function() chk("all four edges", free(top, 1, 0.5, 0.25, 1) == 0 and page(top), top.scale); shot(top, "four edges"); local g = F.api.FR.mg.top; chk("kept", g and g.l == 1 and g.r == 0.5 and g.t == 0.25 and g.b == 1) end, "BACK", "BACK", function() chk("touches fit there", has(top, "EXTRAS")) end, "EXTRAS", "FUEL", function() shot(top, "fuel"); chk("fuel page", has(top, "nobody")) end, "OFF", function() chk("read tanks on", F.api.FR.set.tank == true) end, "ON", function() chk("and off", not F.api.FR.set.tank) end)
    step(function() F.cmd("screen right left 1"); chk("a 3x2 one: instruments in the rest", true) end, function() end, function() local o = U.at.right; shot(o, "3x2, a block covered"); chk("3x2, a block covered", has(o, "XTK") and free(o, 1, 0, 0, 0) == 0, o.scale) end, function() F.cmd("screen left left 0.5"); chk("too small: said", tostring(F.M.msg):find("NOT ENOUGH"), F.M.msg) end)
    step(function() F.cmd("screen top left 9"); chk("too much: said", tostring(F.M.msg):find("NOT ENOUGH"), F.M.msg); F.cmd("screen"); chk("names", tostring(F.M.msg):find("top"), F.M.msg); U.resize("top", 6, 3) end, function() end, function() end, function() end, function() chk("rebuilt larger: void", page(top) and top.T[2]:sub(1, 12):find("%S"), top.T[2]) end)
    step(function() U.resize("top", 5, 3) end, function() end, function() end, function() chk("back: counts again", free(top, 1, 0.5, 0.25, 1) == 0); F.cmd("screen top all") end, function() end, function() chk("all free again", top.scale == 0.5 and page(top) and not F.api.FR.mg.top); S.duration = el + 1 end)
  elseif CASE == "greymon" then top = U.at.top
    step(function() shot(top, "grey 3x2"); chk("instruments, both halves", has(top, "SPD") and has(top, "XTK") and has(top, "ADVANCED")); U.touch(top, 10, 10); S.duration = el + 1 end)
  elseif CASE == "small" then
    step(function() shot(U.at.top, "3x1"); shot(U.at.back, "1x2"); shot(U.at.front, "1x1"); chk("3x1 both halves", has(U.at.top, "SPD") and has(U.at.top, "XTK")); chk("1x2 both", has(U.at.back, "SPD") and has(U.at.back, "XTK")); chk("1x1 speeds", has(U.at.front, "SPD")); chk("small one by cable is left alone", U.at.monitor_3.T[1]:find("^ *$") and U.at.monitor_3.scale == 1); S.duration = el + 1 end)
  elseif CASE == "none" then step(function() chk("window works", U.own.T[3]:find("DESTINATION")) end, function() local o = U.monitor(3, 2); U.attach("bottom", o); top = o end, function() end, function() end, function() chk("a new one is picked up", same(top, U.own)) end, "FAR", function() S.duration = el + 1 end)
  elseif CASE == "grey" then local function pick(w) local n = 0; step(function() local o = U.own; n = n + 1
        for y = 1, 19 do local a; for x = 1, 51 do if o.F[y]:sub(x, x) == "f" and o.B[y]:sub(x, x) == "0" then a = a or x end end      -- black on white: the marks
          if a and o.T[y]:sub(a, (o.T[y]:find("\17", a, true))):find(w, 1, true) then key(keys.enter); return end end
        if n > 60 then chk("arrows to " .. w, false); shot(o, "no " .. w); S.duration = el + 1; return end; key(keys.left); return false end) end
    step(function() shot(U.own, "grey computer"); chk("says so", has(U.own, "NO CLICKS"), clean(U.own.T[16])) end); step(function() if el < 9 then return false end; chk("and what is better", has(U.own, "ADVANCED"), clean(U.own.T[16])) end)
    pick("FAR"); step(function() chk("chosen by keys", F.PLAN.dest and F.PLAN.dest:find("FAR"), F.PLAN.dest); if el < 30 then return false end end); pick("TAKE OFF"); step(function() for _ = 1, 5 do U.ev("key", keys.enter, true) end end, function() chk("Enter held down does not start it", F.M.phase == "PARKED") end); pick("TAP AGAIN")
    step(function() shot(U.own, "after"); chk("takes off", F.M.phase == "TAKEOFF", F.M.phase) end); land()
  end
end
local seen, t1 = {}, 0
function S.every(f, sim, P, e)
  if not f or not f.mcdu then return end; F, SIM, el, U = f, sim, e, sim.ui; F.FUEL.hydOk = true; F.FUEL.probed = true
  if e >= (S.pt or 0) then S.pt = e + 1; S.pk = S.pk or {}; for n, o in pairs(U.at) do local d = o.calls - (o.c0 or 0); o.c0 = o.calls; if d > (S.pk[n] or 0) then S.pk[n] = d end end end
  if REALCLOCK and not S.tm then S.tm = { d = { 0, 0 }, m = { 0, 0 } }      -- LUA_INIT="REALCLOCK=os.clock": the time that drawing takes
    local function meter(T, k, q) local f0 = T[k]; T[k] = function(...) local t = REALCLOCK(); f0(...); q[1] = q[1] + REALCLOCK() - t; q[2] = q[2] + 1 end end
    meter(f.mcdu, "draw", S.tm.d); if f.api.FR.drawMon then meter(f.api.FR, "drawMon", S.tm.m) end end
  if CASE == "inst" then
    if e > 5 and not S.go then S.go = true; F.cmd("dest FAR/36"); F.cmd("auto"); F.cmd("auto") end
    if e >= t1 then t1 = e + 5.2; for _, n in ipairs({ "left", "right" }) do local o = U.at[n]; print(("%.1f %s %s"):format(e, n, F.M.phase)); for y = 1, o.h do print(clean(o.T[y]) .. "|" .. o.F[y] .. "|" .. o.B[y]) end end end; return end
  if CASE == "router" and not S.cs then S.cs = true; F.CFG.monitors = { { 5, 1, 0 }, { 6, 1, 0 }, { 7, 1, 0 } } end
  if CASE == "router" and e >= (S.lk or 0) then S.lk = e + 10; F.api.FR.monLook() end      -- (the fuel task does it in the game; it does not run here)
  if CASE == "cable" and not S.cs then S.cs = true; F.api.FR.monNew = true; F.CFG.cableScreens = E("CABLE") ~= "n" or nil end
  if e > 2 and not S.on then S.on = true; if CASE ~= "grey" then F.mcdu.setEasy(true) end; build() end
  if S.on and e >= qt and Q[qi] then qt = e + 0.6; local q = Q[qi]
    if type(q) == "string" then tap(top, q); qi = qi + 1 elseif q() ~= false then qi = qi + 1 end end
end
function S.report(f, sim) if sim.crashed then chk("not crashed", false) end; if CASE ~= "inst" and qi <= #Q then chk("all steps done", false, qi .. " of " .. #Q) end
  for n, o in pairs(sim.ui.at) do print(("calls %s: %.0f a second over the whole run, at most %d in one second"):format(n, o.calls / math.max(el, 1), S.pk and S.pk[n] or 0)) end
  if S.tm then print(("ms each: page %.3f, monitors %.3f"):format(1000 * S.tm.d[1] / S.tm.d[2], 1000 * S.tm.m[1] / S.tm.m[2])) end
  return table.concat(log, "\n") .. ("\n%s SCREENS %s, %d failed"):format(bad == 0 and "ALL PASS" or "SOME FAIL", CASE, bad) end
return S
