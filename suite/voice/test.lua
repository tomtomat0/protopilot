-- Tests of the add-ons voice and hud in plain Lua 5.4, with artificial time and a speaker that behaves like the one of the game. From the project folder:
--   lua5.4 suite/voice/test.lua        (VOICE=, HUD=, DAT= : other files)
local bad, n = 0, 0
local function ok(c, what, more) n = n + 1; if not c then bad = bad + 1 end; print((c and "ok    " or "FAIL  ") .. what .. ((more and not c) and "  -> " .. tostring(more) or "")) end
local E = os.getenv; math.atan2 = math.atan2 or math.atan
colors = { white = 1, orange = 2, magenta = 4, lightBlue = 8, yellow = 16, lime = 32, pink = 64, gray = 128, lightGray = 256, cyan = 512, purple = 1024, blue = 2048, brown = 4096, green = 8192, red = 16384, black = 32768 }
local DISK = {}; local FULL = false; fs = { exists = function(p) return DISK[p] ~= nil end, delete = function(p) DISK[p] = nil end, move = function(a, b) assert(DISK[a] and not DISK[b], "cannot move"); DISK[b], DISK[a] = DISK[a], nil end, open = function(p, how) if how:sub(1, 1) == "r" then if not DISK[p] then return nil end return { readAll = function() return DISK[p] end, close = function() end } end local b = {}; return { write = function(s) b[#b + 1] = s end, close = function() if FULL then DISK[p] = ""; error("Out of space", 0) end; DISK[p] = table.concat(b) end } end }
textutils = { serialize = function(t) local o = {}; for k, v in pairs(t) do o[#o + 1] = ("%s=%s"):format(k, type(v) == "string" and ("%q"):format(v) or tostring(v)) end; return "{" .. table.concat(o, ",") .. "}" end, unserialize = function(s) local f = load("return " .. s); return f and f() end }
term = { nativePaletteColour = function() return 0, 0, 0 end }
local T = 5000; os.epoch = function() return math.floor(T * 1000 + 0.5) end; sleep = function(s) coroutine.yield(s) end
local dat = assert(io.open(E("DAT") or "src/pp_voice.dat", "rb")):read("a")
local OB = {}; peripheral = { find = function(k) return OB[k] end, getName = function() return "top" end, getNames = function() local l = {}; for k, v in pairs(OB.names or {}) do l[#l + 1] = k end return l end, getType = function(q) return OB.names and OB.names[q] and "monitor" end, wrap = function(q) return OB.names and OB.names[q] end }

local function plane()
  local S = { x = 0, y = 180, z = 0, V = 90, gs = 90, vs = 0, fpa = 0, hdg = 0, trk = 0, pitch = 2, roll = 0, ra = 110, onGround = false, clk = 0, alphaM = 5 }
  local M = { phase = "AIR", lat = "LNAV", vert = "VNAV", athr = "SPD", ap = true, spdSel = 90, altSel = 149, msg = "" }
  local tones = {}
  local FR = { vAt = function() return 60 end, vk = function() return 1 end, vMin = function() return 65 end, canStop = function() return true end, say = function() return nil end, mons = {}, monAdd = function(L, nm) L[#L + 1] = nm end, play = function(k) tones[#tones + 1] = k end, set = {}, ao = { mods = {}, bad = {} }, em = nil }
  local F = { S = S, M = M, T = { bank = 0, fpa = 0 }, NAV = {}, CFG = { Vr = 70, Vmo = 131, maxBank = 25, gearOffset = 2, alphaProt = 15 }, PLAN = {}, AIRPORTS = {}, thr = function() return 0.3 end, cmd = function() end, api = { FR = FR, msg = function(s) M.msg = s end, flap = function() return 0 end } }
  return F, S, M, FR, tones
end
-- the speaker: one waiting buffer, handed on when less than 0.5 s are left at the players
local function speaker()
  local o = { segs = {}, full = 0, same = 0, bad = 0, gap = 0, clip = 0, there = true, cEnd = 0, n = 0 }
  local lastTick; local pend, stopT
  o.P = { playAudio = function(b, v)
      if not o.there then if o.err then error("gone", 0) end return nil end
      if lastTick == T then o.same = o.same + 1 end; lastTick = T; o.n = o.n + 1
      if #b < 1 or #b > 131072 or v < 0 or v > 3 then o.bad = o.bad + 1 end; for i = 1, #b do if b[i] % 1 ~= 0 or b[i] < -128 or b[i] > 127 then o.bad = o.bad + 1; break end end
      if pend or stopT == T then o.full = o.full + 1; return false end; if o.used then o.clip = o.clip + 1 end; o.used = true; pend = b; return true end,      -- (clip: a second piece without a stop between: on a moving aircraft the rest is lost)
    stop = function() stopT = T; o.stopped = T; o.used = false; if o.cEnd > T + 0.01 then o.early = (o.early or 0) + 1 end end }
  function o.tick(m)
    if stopT == T then pend = nil; if o.cEnd > T then o.segs[#o.segs].b = o.segs[#o.segs].b; o.cut = T; o.cEnd = T end
    elseif pend and T >= o.cEnd - 0.5 then local at = math.max(T, o.cEnd); if at > o.cEnd + 1e-6 and o.word and o.word == o.inWord then o.gap = o.gap + 1 end; o.inWord = o.word; o.segs[#o.segs + 1] = { t = at, n = #pend }; o.cEnd = at + #pend / 48000; pend = nil end
  end
  return o
end
-- run the voice; each(t) sets the state at each tick of 0.05 s
local function fly(dur, each, F, opt)
  opt = opt or {}; local sp = opt.sp or speaker(); if not opt.none then OB.speaker = sp.P else OB.speaker = nil end
  DISK["/pp_voice.dat"] = opt.dat or (not opt.nodat and dat) or nil; if opt.set then DISK["/voice.txt"] = opt.set else DISK["/voice.txt"] = nil end
  local m = opt.m or assert(loadfile(E("VOICE") or "src/pp_voice.lua"))(); local log = {}; local t0 = T
  m.init(F); F.api.FR.ao.mods.voice = m
  m.log = function(w, k) log[#log + 1] = { t = T - t0, w = w, k = k }; if w == "say" then sp.word = #log elseif w == "cut" then sp.word = nil end end
  local c, wake = coroutine.create(m.loop), T
  while T - t0 < dur do
    F.S.clk = T - t0; if each then each(T - t0, m, sp) end
    if T >= wake - 1e-6 then local k, s = coroutine.resume(c); if not k then error(s) end; wake = T + (s or 0.05) end
    sp.tick(m); T = T + 0.05
  end
  local said = {}; for _, l in ipairs(log) do if l.w == "say" then said[#said + 1] = l.k end end
  return table.concat(said, " "), log, sp, m
end
local function at(log, k, w) for _, l in ipairs(log) do if l.k == k and l.w == (w or "say") then return l.t end end end

print("--- voice")
do      -- a descent from 1100 m at 60 m/s, slower below 120 m
  local F, S, M = plane(); S.ra, S.y = 1100, 1163; local cross = {}
  local said, log, sp = fly(60, function(t) local r = S.ra; S.vs = S.ra > 120 and -60 or S.ra > 1 and -4 or 0; S.ra = math.max(0, S.ra + S.vs * 0.05); M.phase = S.ra < 200 and "APPROACH" or "AIR"
    for _, h in ipairs { 1000, 500, 100, 50, 40, 30, 20, 10 } do if r > h and S.ra <= h then cross["h" .. h] = t end end end, F)
  ok(said:gsub("sink ?", "") == "h1000 h500 h100 minimums h50 h40 h30 h20 h10 retard", "all heights in order", said)
  local w = 0; for k, t in pairs(cross) do w = math.max(w, math.abs((at(log, k) or 99) - t)) end; ok(w < 0.35, "every height within 0.35 s of the height itself", w); print(("      largest difference %.2f s"):format(w))
  ok(sp.same == 0 and sp.bad == 0 and sp.gap == 0 and sp.clip == 0 and not sp.early, "every callout in one piece on a cleared speaker, nothing cut off", sp.same .. " " .. sp.bad .. " " .. sp.gap .. " " .. sp.clip .. " " .. tostring(sp.early))
end
do      -- fast descent: a late callout is left out, never two at once
  local F, S, M = plane(); S.ra = 60; M.phase = "APPROACH"; F.T.fpa = -40; F.api.FR.syOn = true
  local said, log, sp = fly(6, function() S.vs = -40; S.ra = math.max(1, S.ra - 2) end, F); print("      at 40 m/s down: " .. said)
  local last = 0; for _, l in ipairs(log) do if l.w == "say" then last = l.t end end; ok(last < 2.2 and #said > 0 and not said:find("h50 h40 h30"), "falling at 40 m/s: only what is still true is said", said .. " " .. last)
end
do      -- a warning interrupts a callout
  local F, S, M = plane(); local m0; local said, log, sp, m = fly(8, function(t, m, sp) if math.abs(t - 1) < 0.01 then m.say("positive") end; if math.abs(t - 1.4) < 0.01 then M.pullUp = true end; if t > 5 then M.pullUp = nil end end, F)
  local a, b = at(log, "positive", "cut"), at(log, "pull"); ok(a and b and b - a <= 0.11 and b - 1.4 < 0.26, "a warning cuts a callout off", said .. " " .. tostring(a) .. " " .. tostring(b)); ok(sp.cut, "the speaker was stopped")
  local N = select(2, said:gsub("pull", "")); ok(N >= 1 and N <= 2, "pull up for 3.6 s: said once or twice, not every tick", said)
end
do      -- a callout does not interrupt a warning, the most urgent first
  local F, S, M = plane(); local said, log = fly(8, function(t, m) if math.abs(t - 1) < 0.01 then m.say("goaround"); m.say("bank"); m.say("low") end; if math.abs(t - 1.3) < 0.01 then m.say("h100") end end, F)
  ok(said:match("^low") and not said:find("h100"), "the most urgent first, a callout that is too late is dropped", said)
end
do      -- two aircraft share the work: what is to be done comes after "traffic, traffic"; what no longer holds is not said
  local function run(L, dur) local F = plane(); local i = 1; return fly(dur or 9, function(t, m) while L[i] and t >= L[i][1] do m.note(L[i][2], "warn"); i = i + 1 end end, F) end
  local a, log = run({ { 0.5, "TRAFFIC AC2: CLIMBING TO 170" }, { 6, "CLEAR OF TRAFFIC" } }); ok(a == "traffic climb clear", "climb, then clear of conflict", a); ok((at(log, "climb") or 99) < 2.6, "climb within 2.1 s", at(log, "climb"))
  local b = run({ { 0.5, "TRAFFIC PP-7: DESCENDING TO 130" } }); ok(b == "traffic descend", "descend", b)
  local c = run({ { 0.5, "TRAFFIC AC2: CLIMBING TO 170" }, { 3.4, "TRAFFIC AC2: DESCENDING TO 120" } }); ok(c == "traffic climb descend", "the other way: said at once, without traffic again", c)
  local d = run({ { 0.5, "TRAFFIC AC2: LEVEL AT 130" } }); ok(d == "traffic", "it only stops earlier: no climb, no descend", d)
  local e = run({ { 0.5, "TRAFFIC AC2: CLIMBING TO 170" }, { 0.8, "CLEAR OF TRAFFIC" } }); ok(e == "traffic clear", "over before it was said", e)
  local f = run({ { 0.5, "TRAFFIC RULES ON" } }); ok(f == "", "the switch says nothing", f)
end
do      -- messages, tones
  local F, S, M, FR, tones = plane(); local names = { ["GO AROUND"] = "goaround", ["AUTOPILOT OFF: YOU FLY"] = "apoff", ["ENGINE 2 OUT"] = "engine", ["TRAFFIC 300 m LEFT"] = "traffic", ["PULL UP"] = "pull", ["BELOW MSA: CLIMBING"] = "low", ["MOUNTAIN AHEAD: CLIMBING"] = "pull", ["SPEED LOW"] = "speed", ["TRAFFIC B-12 CLOSE, 180 M"] = "traffic", ["CLEAR OF TRAFFIC"] = "clear", ["TRAFFIC RULES ON"] = "", ["LINK: ON OFF CODE NAME REMOTE TRAFFIC SHARE"] = "", ["FUEL LOW"] = "", ["AP ON"] = "" }
  for s, k in pairs(names) do local G, _, MM = plane(); local said = fly(2.5, function(t, m) if math.abs(t - 0.5) < 0.01 then MM.msg = s; m.note(s, "warn") end end, G); ok(said == k, "message " .. s, said) end
  local said = fly(2, function(t, m) if math.abs(t - 1) < 0.01 then M.msg = "GO AROUND"; FR.play("warn"); M.msg = "FUEL LOW"; FR.play("warn"); FR.play("h50"); FR.play("info") end end, F); ok(table.concat(tones, " ") == "warn info", "tones: silent where the voice says it, the others stay", table.concat(tones, " "))
end
for _, on in ipairs { false, true } do local F, S, M, FR = plane(); FR.syOn = on and 80 or nil; S.alphaM = 14; local said = fly(3, function(t, m) if math.abs(t - 1) < 0.01 then m.note("ALPHA PROT", "warn") end end, F); ok((said == "speed") == not on, on and "slow on purpose before a steep descent: no speed warning" or "close to the stall: speed", said) end
for _, q in ipairs { { "no speaker", { none = true }, "NO SPEAKER" }, { "no sound file", { nodat = true }, "NO FILE" }, { "sound file cut off", { dat = dat:sub(1, 30000) }, "NO FILE" }, { "voice off", { set = "{on=false}" }, "OFF" } } do
  local F, S, M, FR, tones = plane(); local said, _, sp, m = fly(3, function(t, m) if math.abs(t - 1) < 0.01 then M.pullUp = true; M.msg = "PULL UP"; m.note("PULL UP"); FR.play("warn"); FR.play("h50") end end, F, q[2]); ok(said == "" and table.concat(tones, " ") == "warn h50" and m.status() == q[3], q[1] .. ": the tones stay, " .. q[3], said .. "|" .. table.concat(tones, " ") .. "|" .. m.status())
end
for _, er in ipairs { false, true } do      -- taken away while it speaks, put back
  local F, S, M = plane(); local sp = speaker(); sp.err = er; local mid; local said, log, _, m = fly(16, function(t, m) if math.abs(t - 1) < 0.01 then m.say("pull") end; if math.abs(t - 1.5) < 0.01 then sp.there = false; OB.speaker = nil end; if math.abs(t - 5.5) < 0.01 then mid = m.status(); m.say("pull") end; if math.abs(t - 6) < 0.01 then sp.there = true; OB.speaker = sp.P end; if math.abs(t - 12) < 0.01 then m.say("bank") end end, F, { sp = sp })
  ok(mid == "NO SPEAKER" and said == "pull bank" and m.status() == "ON", "speaker taken away in the middle of a word and put back" .. (er and " (error)" or " (nil)"), said .. " " .. tostring(mid) .. " " .. m.status())
end
do      -- switches
  local F, S, M = plane(); local m = assert(loadfile(E("VOICE") or "src/pp_voice.lua"))(); fly(0.2, nil, F, { m = m }); m.cmd("voice", { "voice", "hgt", "off" }); m.cmd("voice", { "voice", "vol", "9" }); ok(DISK["/voice.txt"]:find("hgt=false") and DISK["/voice.txt"]:find("vol=5"), "settings are kept in a file", DISK["/voice.txt"])
  FULL = true; m.cmd("voice", { "voice", "vol", "2" }); FULL = false; ok((DISK["/voice.txt"] or ""):find("vol=5") and not DISK["/voice.txt.tmp"], "a full disk: the settings saved before stay")
  local keep = DISK["/voice.txt"]; local G, SS, MM = plane(); SS.ra = 56; MM.phase = "APPROACH"; local said = fly(4, function() SS.vs = -4; SS.ra = SS.ra - 0.2 end, G, { set = keep }); ok(said == "", "heights switched off: not said", said)
end

print("--- head-up display")
local function screen(w, h, isGlass)
  local o = { w = w, h = h, blits = 0, bad = 0, there = true, owners = 1, T = {}, F = {}, B = {}, when = {} }
  for y = 1, h do o.T[y], o.F[y], o.B[y] = (" "):rep(w), ("0"):rep(w), ("-"):rep(w) end; local cy = 1
  local M = { getSize = function() return o.w, o.h end, setCursorPos = function(x, y) cy = y; if x ~= 1 then o.bad = o.bad + 1 end end, getOwnerCount = isGlass and function() return o.owners end or nil, setTextScale = not isGlass and function() end or nil, setTextShadow = isGlass and function(s) o.edge = s end or nil,
    blit = function(a, f, b) o.blits = o.blits + 1; o.when[#o.when + 1] = T; if #a ~= #f or #f ~= #b or #a ~= o.w or not f:find("^%x+$") or not (isGlass and b:find("^[%x ]+$") or b:find("^%x+$")) then o.bad = o.bad + 1 end; o.T[cy], o.F[cy], o.B[cy] = a, f, b end,
    clear = function() o.cleared = T; for y = 1, h do o.T[y] = (" "):rep(w) end end, setCursorBlink = function() end, setBackgroundColour = function(c) o.bg = c end, setPaletteColour = function() end }
  o.P = setmetatable({}, { __index = function(_, k) if not M[k] then return nil end return function(...) if not o.there then if o.err then error("gone", 0) end return nil end return M[k](...) end end }); return o
end
local function hud(dur, F, opt, each)
  DISK["/hud.txt"] = opt.set; OB.hud_glasses = opt.g and opt.g.P; OB.names = opt.mon and { left = opt.mon.P } or {}; local m = assert(loadfile(E("HUD") or "src/pp_hud.lua"))(); m.init(F); local c, wake, t0 = coroutine.create(m.loop), T, T
  while T - t0 < dur do F.S.clk = T - t0; if each then each(T - t0, m) end; if T >= wake - 1e-6 then local k, s = coroutine.resume(c); if not k then error(s) end; wake = T + s end; T = T + 0.05 end; return m
end
local function find(o, s, from) for y = 1, o.h do local x = o.T[y]:find(s, from or 1, true); if x then return x, y end end end
local function sym(o, ch, col) for y = 3, o.h - 2 do local p = 1; while true do local x = o.T[y]:find(ch, p, true); if not x then break end; if o.F[y]:sub(x, x) == col then return x, y end; p = x + 1 end end end
do
  local F, S, M = plane(); local g, mo = screen(80, 28, true), screen(57, 24); local m = hud(20, F, { g = g, mon = mo, set = '{on=true,lay="AUTO",mon="left"}' }, function(t) S.roll = 20 * math.sin(t); S.V = 90 + t; S.hdg = (t * 5) % 360 end)
  local per, mx = {}, 0; for _, t in ipairs(g.when) do per[t] = true end; local L = {}; for t in pairs(per) do L[#L + 1] = t end; for _, a in ipairs(L) do local k = 0; for _, b in ipairs(L) do if b >= a and b < a + 1 - 1e-6 then k = k + 1 end end; mx = math.max(mx, k) end
  ok(mx >= 3 and mx <= 5, "glasses: 3 to 5 pictures a second while it moves", mx); ok(g.bad == 0 and mo.bad == 0, "only whole, well-formed lines", g.bad .. " " .. mo.bad)
  ok(m.status() == "ON" and g.edge == "shadow", "status ON, letters with a dark edge", m.status())
end
do
  local F, S, M = plane(); local g = screen(80, 28, true); local n; hud(10, F, { g = g }, function(t) if math.abs(t - 3) < 0.01 then n = g.blits end end); ok(n > 0 and g.blits == n, "nothing changes: nothing is sent", g.blits - n)
  g = screen(80, 28, true); g.owners = 0; local m = hud(5, F, { g = g }); ok(g.blits == 0 and m.status() == "NOT WORN", "nobody wears the glasses: nothing is drawn", g.blits .. m.status())
  g = screen(80, 28, true); m = hud(8, F, { g = g }, function(t, m) if math.abs(t - 3) < 0.01 then m.cmd("hud", { "hud", "off" }) end; if math.abs(t - 4) < 0.01 then n = g.blits end end); ok(g.cleared and g.blits == n and m.status() == "OFF" and g.bg == 0, "switched off: wiped, see-through, nothing more is sent")
end
for _, er in ipairs { false, true } do
  local F, S, M = plane(); local g, mo = screen(80, 28, true), screen(57, 24); g.err, mo.err = er, er; local mid, a, b
  local m = hud(20, F, { g = g, mon = mo, set = '{on=true,lay="AUTO",mon="left"}' }, function(t, m) S.V = 90 + t; if math.abs(t - 5) < 0.01 then g.there, mo.there = false, false; OB.hud_glasses = nil; OB.names = {} end; if math.abs(t - 8) < 0.01 then mid = m.status(); a, b = g.blits, mo.blits; g.there, mo.there = true, true; OB.hud_glasses = g.P; OB.names = { left = mo.P } end end)
  ok(mid == "NO GLASSES" and g.blits > a and mo.blits > b and m.status() == "ON", "glasses and monitor taken away and put back" .. (er and " (error)" or " (nil)"), tostring(mid))
end
do      -- what is drawn is where it belongs. Runway 0 (north, -z) at the origin; the plane comes from the south
  local function shot(set, x, y, z, xtk, gsDev, roll, trk) local F, S, M, FR = plane(); S.x, S.y, S.z, S.hdg, S.trk, S.pitch, S.roll, S.fpa, S.vs = x, y, z, 0, trk or 0, 0, roll or 0, -3, -4; S.ra = y - 65; M.phase, M.lat, M.vert = "APPROACH", "LOC", "GS"; F.PLAN.dest = "A/36"; F.AIRPORTS["A/36"] = { x = 0, z = 0, crs = 0, len = 1000, elev = 63 }
    F.NAV.xtk, F.NAV.gsDev, F.NAV.distThr = xtk, gsDev, z; local g = screen(80, 28, true); hud(2, F, { g = g, set = '{on=true,lay="' .. set .. '"}' }); return g end
  local cx = 40; local x = sym(shot("LANDING", 100, 160, 1500, 100, 0), "\30", "0"); ok(x and x < cx, "right of the line: the runway is drawn on the left", x)
  x = sym(shot("LANDING", -100, 160, 1500, -100, 0), "\30", "0"); ok(x and x > cx, "left of the line: the runway is drawn on the right", x)
  local g = shot("LANDING", 100, 160, 1500, 100, 0); local lx; for q in g.T[25]:gmatch("()\4") do lx = q end; ok(g.T[25]:find("\4", 1, true) < cx, "and the LOC mark is on the left too")
  local function gsm(o) for y = 4, 24 do local p = o.T[y]:find("\4", 60, true); if p then return y end end end
  ok(gsm(shot("LANDING", 0, 160, 1500, 0, 12)) > 13, "too high: the glide path mark is below the middle"); ok(gsm(shot("LANDING", 0, 130, 1500, 0, -12)) < 13, "too low: it is above the middle")
  local bh = shot("LANDING", 0, 160, -1400, 0, 0); local c = 0; for y = 3, 24 do for q in bh.F[y]:gmatch("()0") do if bh.T[y]:sub(q, q):find("[|/\\\175_\30]") then c = c + 1 end end end; ok(c == 0, "runway behind the plane: not drawn", c)
  local fr = shot("LANDING", 0, 90, 300, 0, 0); c = 0; for y = 3, 24 do for q in fr.F[y]:gmatch("()0") do if fr.T[y]:sub(q, q):find("[|/\\\175_]") then c = c + 1 end end end; ok(c > 8, "runway in front: its outline is drawn", c)
  local f = shot("LANDING", 0, 160, 1500, 0, 0, 0, 5); x = find(f, "(\183)"); ok(x and x + 1 > cx, "drifting to the right: the flight path mark is on the right", x); local _, y = find(f, "(\183)"); ok(y and y > 13, "descending: it is below the nose", y)
  local h = shot("NORMAL", 0, 160, 1500, 0, 0, 20); local ya, yb; for r = 3, 25 do for q in h.T[r]:gmatch("()[\175%-_]") do if q >= 8 and q <= 12 then ya = r elseif q >= 68 and q <= 73 then yb = yb or r end end end; ok(ya and yb and ya > yb, "right wing down: the horizon falls to the left and rises to the right", tostring(ya) .. " " .. tostring(yb))
end
do      -- every state, every size: no error
  local err, c = nil, 0
  for _, ph in ipairs { "PARKED", "TAXI", "CHECK", "TAKEOFF", "AIR", "APPROACH", "FLARE", "ROLLOUT" } do for _, lay in ipairs { "AUTO", "MINIMAL", "NORMAL", "LANDING" } do for _, sz in ipairs { { 80, 28 }, { 15, 10 }, { 36, 24 }, { 36, 10 }, { 57, 24 }, { 79, 38 }, { 164, 81 }, { 256, 128 }, { 7, 5 }, { 4, 1 } } do
    local F, S, M, FR = plane(); M.phase = ph; S.onGround = ph == "TAXI" or ph == "TAKEOFF" or ph == "ROLLOUT" or ph == "PARKED"; if S.onGround then S.ra, S.V, S.gs = 0, 0, 0 end; S.pitch, S.roll = 88, 179; F.PLAN.dest = "A"; F.AIRPORTS.A = { x = S.x, z = S.z, crs = 40 }; M.roRw = F.AIRPORTS.A; FR.say = function() return ("LONG WORDS "):rep(9), 3 end
    local g, mo = screen(sz[1], sz[2], true), screen(sz[1], sz[2]); local k, e = pcall(hud, 0.6, F, { g = g, mon = mo, set = '{on=true,lay="' .. lay .. '",mon="left"}' }); c = c + 1; if not k then err = err or e elseif g.bad + mo.bad > 0 then err = err or "bad line" elseif g.blits == 0 or mo.blits == 0 then err = err or ("nothing drawn %s %s %dx%d"):format(ph, lay, sz[1], sz[2]) end
  end end end; ok(not err, c .. " mixtures of phase, layout and size (also upside down)", err)
end
do      -- the flight computer leaves this monitor alone, the others not
  local F, S, M, FR = plane(); hud(0.2, F, { set = '{on=true,mon="left"}' }); local L = {}; FR.monAdd(L, "left"); FR.monAdd(L, "right"); ok(#L == 1 and L[1] == "right", "the chosen monitor is left to the display, the others not", #L)
end
print(("%d checks, %d wrong"):format(n, bad)); os.exit(bad == 0 and 0 or 1)
