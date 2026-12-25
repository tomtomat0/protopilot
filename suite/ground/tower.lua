-- Protopilot tower: a live map of all aircraft with the same group code, orders to them, and a board like in an airport. For an advanced computer with an
-- ender modem and as many advanced monitors as you like. Type  tower  to start it; it starts by itself after a reboot.
-- It only shows and asks: an aircraft checks every order itself, and whoever sits at the controls of it always wins.
local HERE = shell and fs.getDir(shell.getRunningProgram()) or ""
local function part(f)
  for _, d in ipairs({ HERE, "" }) do local p = "/" .. fs.combine(d, f); if fs.exists(p) then return assert(loadfile(p, nil, _ENV))() end end
  error(f .. " is missing on this computer: copy all files of the tower onto it", 0)
end
local radio, G = part("pp_radio.lua"), part("pp_ground.lua")
local K, round, clamp, km = G.K, G.round, G.clamp, G.km
local floor, max, min, abs, fmt = math.floor, math.max, math.min, math.abs, string.format
local SET, FLEET = "/tower.json", "/tower-fleet.json"
local T = { views = {}, st = G.settings(SET), pages = {}, said = {} }
if type(T.st.scr) ~= "table" then T.st.scr = {} end
local fleet = G.fleet(G.load(FLEET)); T.fleet = fleet
local R
local function save() local ok = G.save(SET, T.st); if not ok then return "COULD NOT BE SAVED: THE DISK IS FULL" end end

-- ---------------------------------------------------------------- screens ---
-- a view = one screen (a monitor, or "own": the computer itself): what it shows is its own business, so two monitors can show different things
local function pref(V) local s = T.st.scr[V.name]; if type(s) ~= "table" then s = {}; T.st.scr[V.name] = s end; return s end
local function toast(V, s, col) V.toast, V.toastT, V.toastC = s, G.now(), col end
local function arm(V, k) if V.arm == k and G.now() - V.armT < 4 then V.arm = nil; return true end; V.arm = k; V.armT = G.now(); return false end      -- important buttons need a second tap
local function armed(V, k) return V.arm == k and G.now() - V.armT < 4 end
function T.fitText(V)      -- the biggest letters with which everything still fits; the board is read from further away than the map
  if V.own then return end
  local s, w, h = V.t.getTextScale(), V.t.getSize(); if not s or not w then return end
  local bw, bh = floor(w * s * 6 / 64 + 0.8125), floor(h * s * 9 / 64 + 0.8125); V.blocks = bw .. "x" .. bh      -- its size in blocks
  local nw, nh = 57, 24; if V.page == "board" and not V.scr and not T.form then nw, nh = 38, 12 end
  local best = 1; for i = 10, 2, -1 do if (bw - 0.3125) / (i * 3 / 64) >= nw - 0.5 and (bh - 0.3125) / (i * 4.5 / 64) >= nh - 0.5 then best = i; break end end
  best = clamp(best + (tonumber(pref(V).text) or 0), 1, 10); if best / 2 ~= s then V.t.setTextScale(best / 2) end
end
function T.resize(V)
  local w, h = V.t.getSize(); if type(w) ~= "number" or type(h) ~= "number" then return false end
  if not V.c or V.c.w ~= w or V.c.h ~= h then V.c = G.canvas(w, h); V.fit = nil; pcall(V.t.setCursorBlink, false) end
  return true
end
function T.newView(name, t, own, n)
  local V = { name = name, t = t, own = own }; local p = pref(V)
  V.page = p.page or (not own and n > 0 and "board") or "map"      -- the first monitor shows the map, the next ones the board
  p.page = V.page; G.palette(t, true); T.fitText(V); if T.resize(V) then T.views[#T.views + 1] = V; return V end
end
function T.scan()      -- which monitors are there now
  local have, old = {}, T.views; T.views = {}
  for _, V in ipairs(old) do if V.own or peripheral.getType(V.name) == "monitor" and V.t.getSize() then T.views[#T.views + 1] = V; have[V.name] = true end end
  if not have.own then T.newView("own", term.current(), true, 0) end
  local L = {}; for _, n in ipairs(peripheral.getNames()) do if not have[n] and peripheral.getType(n) == "monitor" then local t = peripheral.wrap(n); local w, h = t.getSize(); if w then L[#L + 1] = { n, t, w * h * (t.getTextScale() or 1) ^ 2 } end end end
  table.sort(L, function(a, b) if abs(a[3] - b[3]) > 1 then return a[3] > b[3] end; return a[1] < b[1] end)
  for _, q in ipairs(L) do local n = 0; for _, V in ipairs(T.views) do if not V.own and V.page == "map" then n = n + 1 end end; T.newView(q[1], q[2], false, n) end
  T.speaker = peripheral.find("speaker")
end
local function go(V, page, scr) V.page = page or V.page; V.scr = scr; V.pg = 0; V.arm, V.toast = nil, nil; if page then pref(V).page = page; save() end; T.fitText(V); T.resize(V) end
local function select(V, id) V.sel, V.apt, V.pick, V.spot, V.pg = id, nil, nil, nil, 0; if not id then V.follow = nil end end

-- ---------------------------------------------------------------- pieces of a page ---
local function pager(V, x2, y, n, per, x1)      -- -> first row to show
  local c = V.c; local pages = max(1, math.ceil(n / per)); V.pg = clamp(V.pg or 0, 0, pages - 1); if pages < 2 then return 0 end
  c:btn(x2 - 3, y, x2, y, "\31", K.blue, K.white, function() V.pg = (V.pg + 1) % pages end); c.hits[#c.hits][6] = "PAGE DOWN"
  c:btn(x2 - 8, y, x2 - 5, y, "\30", K.blue, K.white, function() V.pg = (V.pg - 1) % pages end); c.hits[#c.hits][6] = "PAGE UP"
  if x2 - (x1 or 1) >= 24 then c:right(x2 - 10, y, fmt("%d/%d", V.pg + 1, pages), K.lightGray) end; return V.pg * per
end
local function flying() local n, g = 0, 0; local now = G.now(); for _, a in pairs(fleet.ac) do if not G.lost(a, now) then if a.air then n = n + 1 else g = g + 1 end end end; return n, g end
function T.header(V)      -- -> first free row
  local c, w = V.c, V.c.w; local n = flying(); local tabs = { { "MAP", "map" }, { "BOARD", "board" }, { "SETUP", "setup" } }; if w < 50 then table.insert(tabs, 2, { "FLIGHTS", "list" }) end
  local cur = V.page; if cur == "list" and w >= 50 then cur = "map" end; local name = R and R.name or "TOWER"
  if c.h >= 30 and w >= 57 then      -- room enough: large, easy to hit from a distance
    c:fill(1, 1, w, 3, K.gray); c:big(3, 1, name, K.cyan, 2); local x = 5 + G.bigW(name); local cl = G.clock(); c:big(w - G.bigW(cl) - 1, 1, cl, K.white, 2)
    for _, q in ipairs(tabs) do local on = cur == q[2]; c:btn(x, 1, x + #q[1] + 3, 3, q[1], on and K.cyan or K.blue, K.white, function() select(V); go(V, q[2]) end); x = x + #q[1] + 5 end
    local tx = n == 0 and "NOBODY FLIES" or n .. " IN THE AIR"; if x + #tx + 12 < w then c:right(w - G.bigW(cl) - 4, 2, tx, n > 0 and K.lime or K.lightGray) end
    return 4
  end
  c:fill(1, 1, w, 1, K.gray); c:text(2, 1, "\4 " .. name, K.cyan); c:right(w - 1, 1, G.clock(), K.white)
  local tx = n == 0 and "nobody flies" or n .. " in the air"; if #name + #tx + 14 < w then c:right(w - 8, 1, tx, n > 0 and K.lime or K.lightGray) end
  local x = 2; for _, q in ipairs(tabs) do local on = cur == q[2]; c:btn(x, 2, x + #q[1] + 1, 2, q[1], on and K.cyan or K.gray, K.white, function() select(V); go(V, q[2]) end); x = x + #q[1] + 3 end
  return 3
end
local function trouble()      -- the radio does not work: this comes before everything else
  if not R then return end
  if not G.modem() then return "NO MODEM: PUT AN ENDER MODEM ON THE COMPUTER", "NO MODEM ON THE COMPUTER" end
  if not R.on then return "RADIO OFF: " .. tostring(R.why or "?"), "RADIO OFF" end
end
function T.foot(V, y)      -- the last row: an answer to a tap, a warning, or what goes on
  local c, w, now = V.c, V.c.w, G.now()
  if V.toast and now - V.toastT < 4 then c:fill(1, y, w, y, K.black); c:text(2, y, V.toast:sub(1, w - 2), V.toastC or K.orange); return end
  local t, t2 = trouble(); if t then c:fill(1, y, w, y, K.red); c:text(2, y, #t < w - 1 and t or t2, K.white); return end
  local W = fleet.warn; if #W > 0 then
    local top = 0; for _, q in ipairs(W) do if q.lv == W[1].lv then top = top + 1 end end; local q = W[floor(now / 3) % top + 1]      -- several of the same weight: in turn
    c:fill(1, y, w, y, q.lv == 3 and K.red or K.orange); c:text(2, y, ("! " .. q.tx):sub(1, w - (#W > 1 and 7 or 2)), q.lv == 3 and K.white or K.black); if #W > 1 then c:right(w - 1, y, "+" .. #W - 1, q.lv == 3 and K.white or K.black) end
    c:hit(1, y, w, y, function() if fleet.ac[q.id] then if V.page ~= "map" then go(V, "map") end; select(V, q.id) end end, "WARNING"); return
  end
  local n, g = flying(); c:fill(1, y, w, y, K.black)
  if n + g == 0 then c:text(2, y, next(fleet.ac) and "no aircraft on the radio now" or w < 50 and "no aircraft heard yet" or "no aircraft heard yet: same group code on them?", K.lightGray)
  else local m; for _, a in pairs(fleet.ac) do if a.msg and a.air and not G.silent(a, now) and (not m or a.t > m.t) then m = a end end
    local s = n .. " flying, " .. g .. " on the ground"; local l = fleet.log[#fleet.log]; if l and now - l.t < 300 then s = l.name .. (l.k == "arr" and " landed" .. (l.to and " at " .. l.to or "") or " took off" .. (l.from and " at " .. l.from or "")) .. (w >= 50 and ", " .. G.ago(now - l.t) .. " ago" or "") end
    c:text(2, y, s, K.lightGray); if m and w >= 57 then c:right(w - 1, y, (m.name .. ": " .. m.msg):sub(1, w - #s - 5), K.lightBlue) end end
end
local function arrow(a, now) if G.lost(a, now) then return "?" elseif not a.air then return "\7" end; return ({ "\30", "\16", "\31", "\17" })[floor((a.hdg + 45) / 90) % 4 + 1] end
local function tone(a, now) return (a.lv == 3 and K.red) or (a.lv == 2 and K.orange) or (G.lost(a, now) and K.lightGray) or (a.air and K.yellow) or K.white end
local function where(a) return (a.air and (a.to or a.dest)) or a.at or (not a.air and a.dest) or nil end
local function toGo(a, now)      -- how far to the landing
  if a.dtg and a.air then return max(0, a.dtg - a.spd * clamp(now - a.t, 0, 5)) end
  local A = a.to and fleet.apts[a.to]; return A and G.dist(a.x, a.z, A.x, A.z) or nil
end
function T.flights(V, x1, y1, x2, y2)      -- the list of aircraft, those that land first on top
  local c, now, n = V.c, G.now(), x2 - x1 + 1; local L = fleet:list(now); c:fill(x1, y1, x2, y2, K.panel); c:text(x1 + 1, y1, "FLIGHTS", K.cyan)
  if #L == 0 then for i, s in ipairs(G.wrap("Nobody here yet. An aircraft shows up as soon as its radio is on with the same group code: page RADIO LINK on the aircraft.", n - 2, y2 - y1 - 2)) do c:text(x1 + 1, y1 + 1 + i, s, K.lightGray) end; return end
  local rows = y2 - y1; local rh = (rows >= #L * 3 and n >= 24) and 3 or 2; local per = max(1, floor(rows / rh)); local from = pager(V, x2, y1, #L, per, x1)
  for i = 1, min(per, #L - from) do
    local a = L[from + i]; local y = y1 + 1 + (i - 1) * rh; local lost, bg = G.lost(a, now), i % 2 == 1 and K.gray or K.panel; c:fill(x1, y, x2, y + rh - 1, bg)
    local col = tone(a, now); c:text(x1 + 1, y, arrow(a, now), col); c:text(x1 + 3, y, a.name, col)
    local ph, pc = G.phase(a); if a.why then ph, pc = a.why, a.lv == 3 and K.red or K.orange elseif lost then ph, pc = "SEEN " .. G.ago(now - a.t) .. (n > 27 and " AGO" or ""), K.lightGray elseif G.silent(a, now) then ph, pc = "SILENT", K.orange end
    if a.air and a.etaT and not lost then c:right(x2 - 1, y, (a.etaGuess and "~" or "") .. G.mmss(a.etaT - now), K.white) elseif not lost then c:right(x2 - 1, y, a.air and fmt("Y %d", round(a.y)) or "", K.lightGray) end
    c:right(x2 - 1, y + 1, ph, pc); local s = where(a); local d = a.air and toGo(a, now)
    if s then s = (a.air and "\26 " or "at ") .. s; if d and #s + #km(d) + #ph + 6 < n then s = s .. " " .. km(d) end elseif a.air then s = fmt("%d m/s", round(a.spd)) else s = fmt("%d, %d", round(a.x), round(a.z)) end
    c:text(x1 + 3, y + 1, s:sub(1, max(0, n - 6 - #ph)), K.lightGray)
    c:hit(x1, y, x2, y + rh - 1, function() if V.page ~= "map" then go(V, "map") end; select(V, a.id) end, a.name)
  end
end

-- ---------------------------------------------------------------- orders ---
local ABORT = { TAKEOFF = true, WAIT = true, APPROACH = true, FLARE = true }
local function cannot(a, what)      -- why an order makes no sense now, or nil. (The aircraft looks at it once more by itself)
  local now = G.now(); local t = trouble(); if t then return t end
  if G.lost(a, now) then return a.name .. " IS NOT ON THE RADIO" end
  if a.rem == false then return a.name .. ": REMOTE IS OFF THERE (PAGE LINK)" end
  if what == "land" or what == "hold" then if not a.air then return a.name .. " IS NOT IN THE AIR" end
  elseif what == "takeoff" then if a.air then return a.name .. " IS IN THE AIR ALREADY" end
  elseif what == "abort" and not ABORT[a.ph] then return "ABORT: ONLY WHILE IT TAKES OFF OR LANDS" end
end
local ASKH = { land = "LAND %s NOW?", hold = "LET %s HOVER WHERE IT IS?", on = "LET %s FLY ON?" }      -- helicopters and the like
local ASK = { land = "LAND %s AT THE NEAREST RUNWAY?", hold = "LET %s CIRCLE WHERE IT IS?", on = "LET %s FLY ON AT THE END OF ITS CIRCLE?", takeoff = "TAKE OFF WITH %s?", abort = "%s: STOP THE TAKEOFF OR GO AROUND?" }
function T.order(V, a, what, args, label, ask)      -- the first tap asks, the second one sends
  local no = cannot(a, what); if no then V.arm = nil; return no end
  local k = what .. a.id .. (args and args.x and fmt(":%d:%d", args.x, args.z) or args and args.off and ":off" or "")
  if not arm(V, k) then return fmt(ask or a.kind == "hover" and ASKH[args and args.off and "on" or what] or ASK[args and args.off and "on" or what] or "%s?", a.name) .. " TAP AGAIN" end
  V.toast = nil; fleet:order(R, a.id, what, args, G.now(), label); V.pick, V.spot = nil, nil
end
local function ordBtn(V, a, x1, y1, x2, y2, what, label, bg, args)
  local on = armed(V, what .. a.id .. (args and args.off and ":off" or "")); local no = cannot(a, what)
  V.c:btn(x1, y1, x2, y2, on and "TAP AGAIN" or label, on and K.orange or no and K.gray or bg, no and K.lightGray or K.white, function() return T.order(V, a, what, args, label) end); V.c.hits[#V.c.hits][6] = label
end
function T.card(V, a, x1, y1, x2, y2)      -- one aircraft: everything about it, and the orders
  local c, now, n = V.c, G.now(), x2 - x1 + 1; c:fill(x1, y1, x2, y2, K.panel); c:fill(x1, y1, x2, y1, K.gray)
  local col = tone(a, now); c:text(x1 + 1, y1, arrow(a, now) .. " " .. a.name, col); c:text(x1 + 4 + #a.name, y1, a.kind == "hover" and "HELI" or "", K.lightGray)
  c:btn(x2 - 2, y1, x2, y1, "X", K.blue, K.white, function() select(V) end); c.hits[#c.hits][6] = "CLOSE"
  c:btn(x2 - 9, y1, x2 - 4, y1, "FOLLOW", V.follow == a.id and K.cyan or K.blue, K.white, function() if V.follow == a.id then V.follow = nil else V.follow = a.id; V.mc = nil end end)
  local y = y1 + 1; local ph, pc = G.phase(a); local lost = G.lost(a, now)
  if lost then ph, pc = "SEEN " .. G.ago(now - a.t) .. " AGO", K.orange elseif G.silent(a, now) then ph, pc = "NO SIGNAL FOR " .. G.ago(now - a.t), K.orange elseif a.ph == "MANUAL" or (a.air and not a.ap and a.ap ~= nil) then ph, pc = "FLOWN BY HAND", K.orange end
  if a.why and a.why ~= "NO SIGNAL" then c:right(x2 - 1, y, a.why, a.lv == 3 and K.red or K.orange) end; c:text(x1 + 1, y, ph, pc); y = y + 1
  -- buttons first: they always have their place at the bottom
  local cols = n >= 34 and 3 or 2; local lines = cols == 3 and 2 or 3; local room = y2 - y + 1; local bh = room >= 4 * lines + 9 and 3 or room >= 2 * lines + 5 and 2 or 1; local gap = bh == 3 and 1 or (room >= (bh + 1) * lines + 6 and 1 or 0)
  local by = y2 + 1 - lines * bh - (lines - 1) * gap; local bw = floor((n - cols + 1) / cols); local i = 0
  local function at() local q, r = i % cols, floor(i / cols); i = i + 1; local u, v = x1 + q * (bw + 1), by + r * (bh + gap); local wide = i == 5 and cols == 2; return u, v, (q == cols - 1 or wide) and x2 or u + bw - 1, v + bh - 1 end
  if lost then
    c:btn(x1, y2 - 1, x2, y2, armed(V, "drop") and "TAP AGAIN" or "FORGET IT", armed(V, "drop") and K.orange or K.brown, K.white, function() if not arm(V, "drop") then return "TAKE " .. a.name .. " OFF THE LIST? TAP AGAIN" end; fleet:drop(a.id); select(V) end); c.hits[#c.hits][6] = "FORGET IT"; by = y2 - 1
  else
    do local u, v, u2, v2 = at(); local no = cannot(a, "goto"); c:btn(u, v, u2, v2, "GO TO", no and K.gray or K.green, no and K.lightGray or K.white, function() local e = cannot(a, "goto"); if e then return e end; V.pick, V.pg = "goto", 0 end) end
    local u, v, u2, v2 = at(); ordBtn(V, a, u, v, u2, v2, "land", "LAND", K.blue)
    u, v, u2, v2 = at(); if a.ph == "HOLD" then ordBtn(V, a, u, v, u2, v2, "hold", "FLY ON", K.blue, { off = true }) else ordBtn(V, a, u, v, u2, v2, "hold", "HOLD", K.blue) end
    u, v, u2, v2 = at(); ordBtn(V, a, u, v, u2, v2, "takeoff", "TAKE OFF", K.green)
    u, v, u2, v2 = at(); ordBtn(V, a, u, v, u2, v2, "abort", "ABORT", K.brown)
  end
  -- the answer to the last order stands right above the buttons
  local ans, ac = G.answer(a.cmd); local L = ans and G.wrap(ans, n - 2, by - y > 7 and (by - y > 9 and 3 or 2) or 1) or {}; for q, s in ipairs(L) do c:text(x1 + 1, by - 1 - #L + q, s, ac) end
  local free = by - y - #L - ((by - y - #L) > 6 and 1 or 0); local I = {}
  local function info(l, v, vc) if v then I[#I + 1] = { l, v, vc or K.white } end end
  local d = toGo(a, now); local to = a.air and (a.to or a.dest) or a.dest
  if a.air then info("TO", to or "-", to and K.lime or K.lightGray); info("LANDS IN", a.etaT and (a.etaGuess and "~" or "") .. G.mmss(a.etaT - now) .. (d and n >= 24 and "  " .. km(d) or "")) else info("AT", a.at or fmt("%d, %d", round(a.x), round(a.z))); info("PLAN", to and "\26 " .. to) end
  if a.air or lost then info("ALT", fmt("Y %d", round(a.y)) .. (a.ty and abs(a.ty - a.y) > 8 and fmt(" \26 %d", round(a.ty)) or abs(a.vy) > 1 and (a.vy > 0 and " \24" or " \25") or "")) end
  if a.air then info("SPEED", fmt("%d m/s", round(a.spd))) end; if a.air or lost then info("HDG", fmt("%03d %s", round(a.hdg) % 360, G.dir(a.hdg))) end
  info("FUEL", a.fuel and fmt("%d min", floor(a.fuel)), G.low(a, now) and K.red or K.white); if a.air or lost then info("FROM", a.from); info("POS", fmt("%d, %d", round(a.x), round(a.z))) end
  if a.rem == false then info("REMOTE", "OFF THERE", K.orange) end
  local two = n >= 40; local iw = two and floor(n / 2) or n
  for q = 1, min(#I, two and free * 2 or free) do local r = two and floor((q - 1) / 2) or q - 1; local x = two and x1 + ((q - 1) % 2) * iw or x1; c:text(x + 1, y + r, I[q][1], K.lightGray); c:right(x + iw - 2, y + r, I[q][2]:sub(1, iw - 4 - #I[q][1]), I[q][3]) end
  y = y + min(two and math.ceil(#I / 2) or #I, free); local F, D = a.from and fleet.apts[a.from], a.to and fleet.apts[a.to]
  if a.air and F and D and F ~= D and by - y - #L >= 4 then local all = G.dist(F.x, F.z, D.x, D.z); local f = all > 0 and clamp(1 - G.dist(a.x, a.z, D.x, D.z) / all, 0, 1) or 0; local m = n - 4; local q = round(f * (m - 1)); y = y + 1
    c:text(x1 + 1, y, "\7", K.lime); c:rule(x1 + 2, x1 + 1 + m, y, K.line); if q > 0 then c:rule(x1 + 2, x1 + 1 + q, y, K.lime) end; c:text(x1 + 2 + q, y, "\16", K.yellow); c:text(x2 - 1, y, "\7", K.lightGray); c:text(x1 + 1, y + 1, F.key, K.lightGray); c:right(x2 - 1, y + 1, D.key, K.lightGray); y = y + 2 end
  if a.msg and by - y - #L >= 2 then for q, s in ipairs(G.wrap(a.msg, n - 2, min(3, by - y - #L - 1))) do c:text(x1 + 1, y + q - ((by - y - #L) > 3 and 0 or 1), s, K.lightBlue) end end
end
function T.goto_(V, a, x1, y1, x2, y2)      -- choose an airport for it
  fleet:ask(R, a.id, G.now()); local c, n = V.c, x2 - x1 + 1; local L = fleet:aptList(a.x, a.z); c:fill(x1, y1, x2, y2, K.panel); c:fill(x1, y1, x2, y1, K.gray); c:text(x1 + 1, y1, a.name .. " \26", K.yellow); c:text(x1 + #a.name + 4, y1, "WHERE TO?", K.cyan)
  c:btn(x1, y2 - 1, x2, y2, "BACK", K.blue, K.white, function() V.pick, V.spot, V.arm = nil, nil, nil end); local y = y1 + 1
  if V.spot then local ar = { x = round(V.spot.x), z = round(V.spot.z) }; local on = armed(V, fmt("goto%d:%d:%d", a.id, ar.x, ar.z)); c:btn(x1, y, x2, y + 1, on and "TAP AGAIN" or fmt("THIS SPOT\n%d, %d", ar.x, ar.z), on and K.orange or K.green, K.white, function() return T.order(V, a, "goto", ar, "GO TO THE SPOT", "SEND %s THERE?") end); c.hits[#c.hits][6] = "THIS SPOT"; y = y + 3
  elseif a.kind == "hover" then for _, s in ipairs(G.wrap("Tap any spot on the map, or:", n - 2, 2)) do c:text(x1 + 1, y, s, K.lightGray); y = y + 1 end end
  if #L == 0 then for i, s in ipairs(G.wrap("No airports known yet. They come from the aircraft (there: RADIO LINK, AIRPORTS, SHARE MINE), or type them in SETUP.", n - 2, y2 - y - 2)) do c:text(x1 + 1, y + i - 1, s, K.lightGray) end; return end
  local rows = y2 - 2 - y; local rh = rows >= #L * 2 and 2 or 1; local per = max(1, floor(rows / rh)); if #L > per then per = max(1, floor((rows - 1) / rh)) end; local from = 0; if #L > per then from = pager(V, x2, y, #L, per, x1); y = y + 1 end
  for i = 1, min(per, #L - from) do local A = L[from + i]; local yy = y + (i - 1) * rh; local on = V.key == A.key and armed(V, fmt("goto%d:%d:%d", a.id, round(A.x), round(A.z)))
    c:btn(x1, yy, x2, yy + rh - 1, "", on and K.orange or i % 2 == 1 and K.gray or K.panel, K.white, function() return T.pickApt(V, a, A) end); c.hits[#c.hits][6] = A.key
    if on then c:mid(x1, x2, yy + rh - 1, "TAP AGAIN", K.black); if rh == 2 then c:mid(x1, x2, yy, A.key, K.black) end
    else c:text(x1 + 1, yy, "\4 " .. A.key, A.key == a.to and K.lime or K.white); local s = km(A.d) .. " " .. G.dir(G.bearing(a.x, a.z, A.x, A.z)); if rh == 2 then c:text(x1 + 3, yy + 1, A.d < 300 and not a.air and "it is here" or s, K.lightGray) else c:right(x2 - 1, yy, s, K.lightGray) end end
  end
end
function T.pickApt(V, a, A) V.key = A.key; return T.order(V, a, "goto", G.aptArgs(A), "GO TO " .. A.key, "SEND %s TO " .. A.key .. "?") end
function T.aptCard(V, A, x1, y1, x2, y2)      -- one airport
  local c, n, now = V.c, x2 - x1 + 1, G.now(); c:fill(x1, y1, x2, y2, K.panel); c:fill(x1, y1, x2, y1, K.gray); c:text(x1 + 1, y1, "\4 " .. A.key, K.purple)
  c:btn(x2 - 2, y1, x2, y1, "X", K.blue, K.white, function() V.apt = nil end); c.hits[#c.hits][6] = "CLOSE"
  local y = y1 + 1; c:text(x1 + 1, y, fmt("X %d  Z %d", round(A.x), round(A.z)) .. (A.y and fmt("  Y %d", round(A.y)) or ""), K.lightGray); y = y + 1
  local rw = {}; for id, r in pairs(A.rw) do rw[#rw + 1] = { id, r } end; table.sort(rw, function(a, b) return a[1] < b[1] end)
  for i = 1, min(#rw, max(1, floor((y2 - y - 3) / 3))) do c:text(x1 + 1, y, "RUNWAY " .. rw[i][1], K.white); if rw[i][2].len then c:right(x2 - 1, y, fmt("%d m", round(rw[i][2].len)), K.lightGray) end; y = y + 1 end
  y = y + 1; for _, a in ipairs(fleet:list(now)) do if y < y2 - 3 and not G.lost(a, now) and ((a.air and a.to == A.key) or (not a.air and a.at == A.key)) then
    c:text(x1 + 1, y, arrow(a, now) .. " " .. a.name, tone(a, now)); c:right(x2 - 1, y, a.air and "in " .. G.mmss(a.etaT and a.etaT - now) or (G.phase(a)), K.lightGray); c:hit(x1, y, x2, y, function() select(V, a.id) end, a.name); y = y + 1 end end
  local h = floor(n / 2); c:btn(x1, y2 - 1, x1 + h - 1, y2, "BOARD", K.blue, K.white, function() pref(V).apt = A.key; V.apt = nil; go(V, "board") end)
  c:btn(x1 + h + 1, y2 - 1, x2, y2, armed(V, "rm") and "SURE?" or "REMOVE", armed(V, "rm") and K.orange or K.brown, K.white, function() if not arm(V, "rm") then return "REMOVE " .. A.key .. " FROM THIS TOWER? TAP AGAIN" end; fleet:forget(A.key); V.apt = nil end); c.hits[#c.hits][6] = "REMOVE"
end

-- ---------------------------------------------------------------- the map ---
local ZOOM = { 1, 2, 3, 5, 8, 12, 20, 30, 50, 80, 120, 200, 300, 500, 800, 1200, 2000, 3000, 5000, 8000 }      -- metres per dot
local function fitMap(V, W, H)      -- everything that counts is on the map. It stays as it is until something leaves it or becomes very small: a map that creeps cannot be read
  local P, now = {}, G.now(); local function put(x, z) P[#P + 1] = { x, z } end
  for _, a in pairs(fleet.ac) do if not G.lost(a, now) then put(a.x, a.z); local A = a.air and a.to and fleet.apts[a.to]; if A then put(A.x, A.z) end end end
  if #P == 0 then for _, A in pairs(fleet.apts) do put(A.x, A.z) end end; if #P == 0 then for _, a in pairs(fleet.ac) do put(a.x, a.z) end end
  if #P == 0 then return 0, 0, 30 end
  local x0, x1, z0, z1 = 1e9, -1e9, 1e9, -1e9; for _, p in ipairs(P) do x0, x1, z0, z1 = min(x0, p[1]), max(x1, p[1]), min(z0, p[2]), max(z1, p[2]) end
  local iw, ih = max(W * 0.74, 8), max(H * 0.78, 8); local need = max((x1 - x0) / iw, (z1 - z0) / ih, 8); local f = V.fit
  if f and f[4] == W and f[5] == H and need > f[3] / 2.2 and x0 > f[1] - W * 0.46 * f[3] and x1 < f[1] + W * 0.46 * f[3] and z0 > f[2] - H * 0.44 * f[3] and z1 < f[2] + H * 0.44 * f[3] then return f[1], f[2], f[3] end
  V.fit = { (x0 + x1) / 2, (z0 + z1) / 2, need * 1.08, W, H }; return V.fit[1], V.fit[2], V.fit[3]
end
function T.zoom(V, d, x, z)
  local mp = V.mv and V.mv.mp or 30; local i; if d > 0 then for k = #ZOOM, 1, -1 do if ZOOM[k] < mp * 0.99 then i = k; break end end else for k = 1, #ZOOM do if ZOOM[k] > mp * 1.01 then i = k; break end end end
  if not i then return d > 0 and "CLOSER IS NOT POSSIBLE" or "FURTHER OUT IS NOT POSSIBLE" end
  local m = V.mv; V.mz = ZOOM[i]; if not V.follow then local cx, cz = m and m.cx or 0, m and m.cz or 0; if x then local q = ZOOM[i] / mp; cx, cz = x + (cx - x) * q, z + (cz - z) * q end; V.mc = { cx, cz } end      -- (the wheel zooms towards the mouse)
end
local function plane(c, x, y, h, kind, big, col, pr) x, y = round(x), round(y); for _, q in ipairs(G.icon(kind, big, h)) do c:dot(x + q[1], y + q[2], col, pr) end end      -- turned the way it flies
function T.map(V, x1, y1, x2, y2)
  local c, now = V.c, G.now(); local W, H = (x2 - x1 + 1) * 2, (y2 - y1 + 1) * 3; local ox, oy = (x1 - 1) * 2 + W / 2 + 0.5, (y1 - 1) * 3 + H / 2 + 0.5
  local cx, cz, mp = fitMap(V, W, H); local fa = V.follow and fleet.ac[V.follow]; if fa then cx, cz = G.place(fa, now); mp = V.mz or min(mp, 20) elseif V.mc then cx, cz, mp = V.mc[1], V.mc[2], V.mz or mp end
  V.mv = { cx = cx, cz = cz, mp = mp, ox = ox, oy = oy, x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
  local function at(x, z) return ox + (x - cx) / mp, oy + (z - cz) / mp end
  c:clip(x1, y1, x2, y2); local big = W >= 110; local sel = fleet.ac[V.sel or -1]
  -- a grid: one square is a round number of metres
  local g = 100; for _, v in ipairs({ 200, 500, 1000, 2000, 5000, 10000, 20000, 50000, 100000, 200000, 500000 }) do if g / mp < 22 then g = v end end
  for k = math.ceil((cx - W / 2 * mp) / g), floor((cx + W / 2 * mp) / g) do local u = at(k * g, 0); for y = c.c2, c.c4, 4 do c:dot(u, y, K.line, 0) end end
  for k = math.ceil((cz - H / 2 * mp) / g), floor((cz + H / 2 * mp) / g) do local _, v = at(0, k * g); for x = c.c1, c.c3, 4 do c:dot(x, v, K.line, 0) end end
  -- runways, as long as they are (at least 3 dots, or nobody sees them)
  for _, A in pairs(fleet.apts) do for _, r in pairs(A.rw) do local a, b = at(r.x, r.z); local q = math.rad(r.crs or 0); local L = max((r.len or 0) / mp, 3); if a > c.c1 - L and a < c.c3 + L and b > c.c2 - L and b < c.c4 + L then
    c:line(a, b, a + math.sin(q) * L, b - math.cos(q) * L, sel and sel.to == A.key and K.lime or K.white, 4) end end end
  local L = fleet:list(now); table.sort(L, function(a, b) local u, v = (a.id == V.sel and 9 or a.lv or 0) + (a.air and 0.5 or 0), (b.id == V.sel and 9 or b.lv or 0) + (b.air and 0.5 or 0); if u ~= v then return u > v end; return a.id < b.id end)
  local P = {}
  for i, a in ipairs(L) do
    local x, z = G.place(a, now); local u, v = at(x, z); local me, lost = a.id == V.sel, G.lost(a, now); P[i] = { a = a, u = u, v = v }
    if a.air and not lost then
      local A = a.to and fleet.apts[a.to]; if A then local p, q = at(A.x, A.z); c:line(u, v, p, q, me and K.lime or K.blue, me and 3 or 1, me and 1 or 3) end
      local Q = a.trail or {}; local n = me and #Q or min(#Q, big and 9 or 5)      -- the way flown: all of it for the one that is selected, a few dots for the others
      if me then local p, q = u, v; for k = #Q, 1, -1 do local s, t = at(Q[k][1], Q[k][2]); c:line(p, q, s, t, K.lightGray, 2); p, q = s, t end
      else for k = #Q, #Q - n + 1, -1 do local s, t = at(Q[k][1], Q[k][2]); c:dot(s, t, K.lightGray, 2) end end
      plane(c, u, v, a.hdg, a.kind, big, me and K.yellow or a.lv == 3 and K.red or a.lv == 2 and K.orange or (sel and K.lightGray or K.yellow), me and 9 or 7)
    else local col = me and K.yellow or lost and K.lightGray or K.lightBlue; if me or not lost then for q = 0, 3 do c:dot(u + q % 2, v + floor(q / 2), col, 6) end else c:dot(u, v, col, 5) end end
  end
  for _, q in ipairs(fleet.warn) do if q.id2 and fleet.ac[q.id] and fleet.ac[q.id2] then local a, b = at(G.place(fleet.ac[q.id], now)); local p, r = at(G.place(fleet.ac[q.id2], now)); c:line(a, b, p, r, q.lv == 3 and K.red or K.orange, 5, 2) end end
  if V.spot then local a, b = at(V.spot.x, V.spot.z); c:line(a - 2, b - 2, a + 2, b + 2, K.orange, 8); c:line(a - 2, b + 2, a + 2, b - 2, K.orange, 8) end
  c:ink()
  -- names, each where there is room: first the aircraft that count most
  local used = {}; local function cell(u, v) return floor((u - 0.5) / 2) + 1, floor((v - 0.5) / 3) + 1 end
  local function take(a, b, n) for q = a, a + n - 1 do used[b * 512 + q] = true end end
  local function free(a, b, n) if b < y1 or b > y2 or a < x1 or a + n - 1 > x2 then return false end; for q = a, a + n - 1 do if used[b * 512 + q] then return false end end; return true end
  local bx = x2 - 4; local zh = (y2 - y1) >= 26 and 3 or 1; for q = 0, 3 * (zh + 1) - 1 do take(bx - 1, y1 + 1 + q, 6) end; take(x1, y2, 14); take(x1, y1, 4)
  for _, p in ipairs(P) do local a, b = cell(p.u, p.v); p.cx, p.cy = a, b; if p.a.air and a >= x1 and a <= x2 and b >= y1 and b <= y2 then take(a - 1, b, 3); if big then take(a, b - 1, 1); take(a, b + 1, 1) end end end
  local function label(p, S, col)      -- S = its lines; tried on both sides, above and below. Left of the aircraft the text ends beside it
    local n = 0; for _, s in ipairs(S) do n = max(n, #s) end; local o = big and 3 or 2; local m = #S
    for _, q in ipairs({ { o, 0 }, { -n - o + 1, 0 }, { o, -m + 1 }, { -n - o + 1, -m + 1 }, { o, 1 }, { -floor(n / 2), 2 }, { -floor(n / 2), -m - 1 }, { o + 1, -m }, { -n - o, 2 } }) do
      local a, b = p.cx + q[1], p.cy + q[2]; local ok = true; for k = 1, m do if not free(a, b + k - 1, n) then ok = false; break end end
      if ok then for k, s in ipairs(S) do local x = q[1] <= -n and a + n - #s or a; take(x, b + k - 1, #s); c:text(x, b + k - 1, s, k == 1 and col or K.lightGray, K.black) end; return true end
    end
  end
  local many = #P > (x2 - x1) * (y2 - y1) / 90
  local onMap = {}; for _, A in pairs(fleet.apts) do local a, b = cell(at(A.x, A.z)); if a >= x1 and a <= x2 and b >= y1 and b <= y2 then onMap[#onMap + 1] = { A, a, b }; take(a, b, 1) end end
  for _, p in ipairs(P) do local a = p.a; if a.air and p.cx >= x1 and p.cx <= x2 and p.cy >= y1 and p.cy <= y2 and not G.lost(a, now) then
    local me = a.id == V.sel; local ph = G.phase(a); if a.why then ph = a.why end; local col = me and K.yellow or a.lv == 3 and K.red or a.lv == 2 and K.orange or (sel and K.lightGray or K.white)
    local l2 = fmt("Y%d %d", round(a.y), round(a.spd)) .. (big and " m/s" or ""); if not ((me or not many) and label(p, { a.name, l2, ph }, col)) and not (big and not many and label(p, { a.name, ph }, col)) then p.no = not label(p, { a.name }, col) end end end
  table.sort(onMap, function(a, b) return a[1].key < b[1].key end)
  local stand = {}; for _, p in ipairs(P) do local a = p.a; if not a.air and not G.lost(a, now) and a.at then stand[a.at] = stand[a.at] or {}; table.insert(stand[a.at], a) end end
  for _, q in ipairs(onMap) do local A, a, b = q[1], q[2], q[3]; local S = stand[A.key]; local col = sel and (sel.to == A.key or (not sel.air and sel.at == A.key)) and K.lime or K.purple
    c:text(a, b, "\4", col, K.black); local nm = A.key .. (S and #S > 1 and " \7" .. #S or ""); local p = { cx = a, cy = b }; if S and #S == 1 and not many then if not label(p, { nm, "\7" .. S[1].name }, col) then label(p, { nm }, col) end else label(p, { nm }, col) end end
  for _, p in ipairs(P) do local a = p.a; if (not a.air or G.lost(a, now)) and (not a.at or a.id == V.sel or G.lost(a, now)) and p.cx >= x1 and p.cx <= x2 and p.cy >= y1 and p.cy <= y2 then label(p, { a.name }, a.id == V.sel and K.yellow or K.lightGray) end end
  -- how long is that, and the buttons
  local n = max(2, floor(g / mp / 2 + 0.5)); c:text(x1 + 1, y2, "\149" .. ("\140"):rep(n - 2) .. "\149", K.lightGray, K.black); c:text(x1 + 2 + n, y2, km(g), K.lightGray, K.black); c:text(x1 + 1, y1, "N \24", K.lightGray, K.black)
  c:hit(x1, y1, x2, y2, function(mx, my) return T.mapTap(V, mx, my) end, "MAP")
  local function b(i, l, bg, fg, name, fn) local y = y1 + 1 + (i - 1) * (zh + 1); c:btn(bx, y, x2 - 1, y + zh - 1, l, bg, fg, fn); c.hits[#c.hits][6] = name end
  b(1, "+", K.blue, K.white, "ZOOM IN", function() return T.zoom(V, 1) end); b(2, "-", K.blue, K.white, "ZOOM OUT", function() return T.zoom(V, -1) end)
  local moved = V.mc or V.mz or V.follow; b(3, "ALL", moved and K.blue or K.gray, moved and K.white or K.lightGray, "ALL", function() V.mc, V.mz, V.follow, V.fit = nil, nil, nil, nil end)
end
function T.mapTap(V, mx, my)      -- on the map: the nearest aircraft, else an airport, else the map moves there
  local m, now = V.mv, G.now(); if not m then return end; local u, v = mx * 2 - 0.5, my * 3 - 1; local x, z = m.cx + (u - m.ox) * m.mp, m.cz + (v - m.oy) * m.mp
  local r = 5 * m.mp; local sel = fleet.ac[V.sel or -1]; local best, bd
  for _, A in pairs(fleet.apts) do local d = G.dist(x, z, A.x, A.z); if d < r and (not bd or d < bd) then best, bd = A, d end end
  if V.pick == "goto" and sel then
    if best then return T.pickApt(V, sel, best) end
    if sel.kind == "hover" then V.spot = { x = x, z = z }; return "TAP THIS SPOT ON THE LIST TO SEND " .. sel.name .. " THERE" end; return "TAP AN AIRPORT, ON THE MAP OR ON THE LIST"
  end
  local ba, bb; for _, a in pairs(fleet.ac) do local px, pz = G.place(a, now); local d = G.dist(x, z, px, pz) - (a.air and 1.5 * m.mp or 0); if d < r and not (G.lost(a, now) and best) and (not bb or d < bb) then ba, bb = a, d end end
  if ba and (ba.air or not best or bb + m.mp < bd or ba.id ~= V.sel) and ba.id ~= V.sel and not (best and not ba.air and V.apt ~= best.key and bd <= bb) then select(V, ba.id); return end
  if best then select(V); V.apt = best.key; return end
  if ba then return end
  V.follow = nil; V.mc = { x, z }; V.mz = V.mz or m.mp
end
function T.pages.map(V)
  local c, w, h = V.c, V.c.w, V.c.h; local y = T.header(V); local sel = V.sel and fleet.ac[V.sel]; if V.sel and not sel then select(V) end; local A = V.apt and fleet.apts[V.apt]
  local function side(x1, y1, x2, y2) if sel and V.pick == "goto" then T.goto_(V, sel, x1, y1, x2, y2) elseif sel then T.card(V, sel, x1, y1, x2, y2) else T.aptCard(V, A, x1, y1, x2, y2) end end
  if w >= 50 then local pw = clamp(floor(w * 0.34), 21, 32); T.map(V, 1, y, w - pw, h - 1); if sel or A then side(w - pw + 1, y, w, h - 1) else T.flights(V, w - pw + 1, y, w, h - 1) end
  elseif sel or A then local ph = min(max(14, floor(h * 0.6)), h - y - 5); if h < 22 then side(1, y, w, h - 1) else T.map(V, 1, y, w, h - 1 - ph); side(1, h - ph, w, h - 1) end
  else T.map(V, 1, y, w, h - 1) end
  T.foot(V, h)
end
function T.pages.list(V) if V.c.w >= 50 then return T.pages.map(V) end; local y = T.header(V); T.flights(V, 1, y, V.c.w, V.c.h - 1); T.foot(V, V.c.h) end

-- ---------------------------------------------------------------- the board ---
local KEEP = 900      -- a landed or departed flight stays on the board so long (s)
function T.boardRows(kind, apt)      -- -> { { t = time, id, name, other = airport, rwy, d = metres, st = text, col, blink } }
  local now, L = G.now(), {}
  for _, a in pairs(fleet.ac) do if not G.lost(a, now) then local rw = a.rwy and a.rwy:match("/(.+)$")
    if kind == "arr" and a.air and (a.to or a.dest) and (not apt or a.to == apt) then
      local st, col, bl = "ON TIME", K.lime; local left = a.etaT and a.etaT - now
      if a.ph == "EMERG" then st, col, bl = "EMERGENCY", K.red, true elseif G.silent(a, now) then st, col = "NO SIGNAL", K.orange elseif a.ph == "FLARE" or (a.ph == "APPROACH" and left and left < 45) then st, col, bl = "LANDING", K.lime, true elseif a.ph == "APPROACH" then st = "FINAL"
      elseif a.ph == "HOLD" then st, col = "HOLDING", K.purple elseif a.etaT and a.eta0 and a.etaT - a.eta0 > 90 then st, col = "DELAYED", K.orange elseif a.ph == "TAKEOFF" then st, col = "DEPARTED", K.cyan end
      L[#L + 1] = { t = a.etaT, id = a.id, name = a.name, other = apt and (a.from or "-") or a.to or a.dest, rwy = rw, d = toGo(a, now), from = a.from, st = st, col = col, blink = bl }
    elseif kind == "dep" and not a.air and a.dest and (a.ph ~= "PARKED" or a.to ~= a.at) and a.ph ~= "ROLLOUT" and (not apt or a.at == apt) then
      local st, col, bl = "BOARDING", K.white; if a.ph == "TAKEOFF" then st, col, bl = "TAKEOFF", K.lime, true elseif a.ph == "TAXI" then st, col = "TAXI", K.lime elseif a.ph == "WAIT" then st, col = "WAITING", K.orange elseif a.ph == "CHECK" then st, col = "LAST CALL", K.orange end
      L[#L + 1] = { t = a.ph == "PARKED" and now + 1e6 or now, now = a.ph ~= "PARKED", id = a.id, name = a.name, other = a.to or a.dest, rwy = rw, from = a.at, st = st, col = col, blink = bl } end end end
  table.sort(L, function(a, b) local x, y = a.t or 1e13, b.t or 1e13; if x ~= y then return x < y end; return a.name < b.name end)
  for i = #fleet.log, 1, -1 do local l = fleet.log[i]; if l.k == kind and now - l.t < KEEP and (not apt or (kind == "arr" and l.to or kind == "dep" and l.from) == apt) then
    local back; if kind == "dep" then for _, q in ipairs(L) do if q.id == l.id then back = true end end end
    if not back then L[#L + 1] = { t = l.t, id = l.id, name = l.name, other = (kind == "arr" and not apt and l.to) or (kind == "arr" and l.from) or (kind == "dep" and l.to) or "-", rwy = l.rwy, from = l.from, st = kind == "arr" and "LANDED" or "DEPARTED", col = K.lightGray, old = true } end end end
  return L
end
function T.boardTable(V, kind, apt, y1, y2)
  local c, w, now = V.c, V.c.w, G.now(); local L = T.boardRows(kind, apt); local two = floor(now) % 2 == 0; local title = kind == "arr" and "ARRIVALS" or "DEPARTURES"; local y = y1
  if y2 - y1 >= 8 and w >= 38 then c:big(2, y, title, K.yellow); y = y + 2 else c:text(2, y, title, K.yellow); y = y + 1 end
  -- the columns: how wide, what in them; the ones that count less only where there is room
  local C = { { "TIME", 5, function(q) return q.t and q.t < now + 9e5 and G.clock(q.t) or "--:--", q.old and K.lightGray or K.white end }, { "FLIGHT", w >= 44 and 10 or 7, function(q) return q.name, q.old and K.lightGray or K.yellow end },
    { (kind == "arr" and apt) and "FROM" or "TO", w >= 57 and 10 or w >= 44 and 11 or 9, function(q) return q.other or "-", q.old and K.lightGray or K.white end } }
  if w >= 57 and not apt then table.insert(C, 3, { "FROM", 10, function(q) return q.from or "-", q.old and K.lightGray or K.white end }) end
  if w >= 50 then C[#C + 1] = { "RWY", 3, function(q) return q.rwy or "-", K.lightGray end } end
  if w >= 64 and kind == "arr" then C[#C + 1] = { "DIST", 7, function(q) return q.d and not q.old and km(q.d) or "", K.lightGray end }; C[#C + 1] = { "IN", 6, function(q) return q.t and not q.old and G.mmss(q.t - now) or "", K.white end } end
  C[#C + 1] = { "REMARKS", 9, function(q) return q.st, (q.blink and two) and K.white or q.col end }
  local sum = 0; for _, q in ipairs(C) do sum = sum + q[2] end; local gap = clamp(floor((w - 2 - sum) / (#C - 1)), 1, 6); local x = 2; for i, q in ipairs(C) do q.x = i == #C and w - 9 or x; x = x + q[2] + gap; c:text(q.x, y, q[1], K.lightBlue) end; y = y + 1
  local room = y2 - y + 1; local n = min(#L, room); if n == 0 then c:fill(1, y, w, y, K.gray); c:text(2, y, kind == "arr" and "NO ARRIVALS" or "NO DEPARTURES", K.lightGray); n = 1 end
  for i = 1, room do c:fill(1, y + i - 1, w, y + i - 1, i % 2 == 1 and K.gray or K.panel); local q = L[i]
    if q then for _, k in ipairs(C) do local s, col = k[3](q); c:text(k.x, y + i - 1, s:sub(1, k[2]), col) end; c:hit(1, y + i - 1, w, y + i - 1, function() if V.menu and now - V.menu < 10 and fleet.ac[q.id] then select(V, q.id); go(V, "map") else V.menu = G.now() end end, kind .. " " .. q.name)
    elseif #L == 0 and i == 1 then c:text(2, y, kind == "arr" and "NO ARRIVALS" or "NO DEPARTURES", K.lightGray) end end
  if #L > room and room > 0 then c:right(w - 1, y1, "+" .. #L - room .. " MORE", K.lightGray) end
end
function T.pages.board(V)
  local c, w, h, now = V.c, V.c.w, V.c.h, G.now(); local p = pref(V); local apt = p.apt and fleet.apts[p.apt] and p.apt or nil
  c:hit(1, 1, w, h, function() V.menu = G.now() end, "MENU")
  local y = 1; local cl = G.clock(); local ttl = apt or (R and R.name) or "TOWER"
  if h >= 22 and w >= 38 then c:fill(1, 1, w, 3, K.gray); if G.bigW(ttl) + G.bigW(cl) + 6 <= w then c:big(2, 1, ttl, K.cyan, 2) else c:text(2, 2, ttl, K.cyan) end; c:big(w - G.bigW(cl), 1, cl, K.white, 2); y = 4 else c:fill(1, 1, w, 1, K.gray); c:text(2, 1, "\4 " .. ttl, K.cyan); c:right(w - 1, 1, cl, K.white); y = 2 end
  local menu = V.menu and now - V.menu < 10; local b = h - (menu and 3 or 1)
  if b - y >= 13 then local L = T.boardRows("arr", apt); local D = T.boardRows("dep", apt); local all = b - y + 1; local head = (all / 2 >= 9 and w >= 38) and 3 or 2      -- both, the longer one gets more room
    local free = all - 2 * head; local d = clamp(#D + 1, 2, floor(free / 2)); if #L + 1 < free - d then d = min(free - #L - 1, max(d, floor(free / 2))) end; T.boardTable(V, "arr", apt, y, y + head + (free - d) - 1); T.boardTable(V, "dep", apt, y + head + free - d, b)
  else T.boardTable(V, floor(now / 8) % 2 == 0 and "arr" or "dep", apt, y, b) end      -- a small one shows them in turn
  if menu then
    local L = { { "MAP", K.blue, function() V.menu = nil; go(V, "map") end }, { "SETUP", K.blue, function() V.menu = nil; go(V, "setup") end }, { apt or "ALL", K.green, function() local q = fleet:aptList(); local i = 0; for k, A in ipairs(q) do if A.key == apt then i = k end end; p.apt = q[i + 1] and q[i + 1].key or nil; V.menu = G.now(); save(); return end } }
    local x, bw = 1, floor((w - 2) / 3); for i, q in ipairs(L) do local x2 = i == 3 and w or x + bw - 1; c:btn(x, h - 2, x2, h, i == 3 and "AIRPORT: " .. q[1] or q[1], q[2], K.white, q[3]); x = x2 + 2 end; c.hits[#c.hits][6] = "AIRPORT"
  else local t = trouble() or (fleet.warn[1] and fleet.warn[1].lv == 3 and fleet.warn[1].tx); if t then c:fill(1, h, w, h, K.red); c:text(2, h, t:sub(1, w - 2), K.white) else c:fill(1, h, w, h, K.black); c:text(2, h, apt and "" or "ALL AIRPORTS", K.lightGray); c:right(w - 1, h, w >= 30 and "TAP FOR MENU" or "", K.line) end end
end

-- ---------------------------------------------------------------- setup ---
local function openForm(V, F) T.form = G.form(F); F.view = V; if V then V.scr = "form"; T.fitText(V); T.resize(V) end end
local function closeForm(V) T.form = nil; for _, q in ipairs(T.views) do if q.scr == "form" or not V then q.scr = nil; q.pg = 0; T.fitText(q); T.resize(q) end end end
function T.start()      -- (again) with the settings as they are
  if R then R:close() end; R = radio.new({ code = T.st.code or "", name = T.st.name or "TOWER", kind = "tower" }); T.R = R
end
function T.newCode(V)      -- shown large, so that it can be copied to the aircraft
  T.st.code = radio.newCode(); T.st.name = T.st.name or "TOWER"; save(); T.start(); closeForm(V); T.show = T.last or true
end
function T.askCode(V, first)
  openForm(V, { title = first and "PROTOPILOT TOWER. Type the group code (aircraft: page RADIO LINK):" or "The group code: the same on all aircraft, towers and remotes.", ok = first and "START" or "SAVE",
    info = first and "No code yet? Tap NEW CODE. Whoever has the code sees your aircraft and can send them orders, nobody else can." or "With another code this tower hears another group.", extra = { "NEW CODE", function() T.newCode(V) end }, cancel = not first and function() closeForm(V) end or nil,
    list = { { key = "code", label = "GROUP CODE", value = first and "" or (V and V.own and T.st.code or ""), max = 12, check = function(s) return G.codeBad(radio, s, T.st.code) end }, first and { key = "name", label = "NAME", value = T.st.name or "TOWER", max = 10, hint = "ENTER = AS IT IS" } or nil },
    done = function(v) local e = G.codeBad(radio, v.code, T.st.code); if e then return e, 1 end; T.st.code = radio.clean(v.code); if v.name and v.name ~= "" then T.st.name = v.name end; save(); T.start(); closeForm(V) end })
end
function T.askName(V) openForm(V, { title = "The name of this tower, as the others see it", cancel = function() closeForm(V) end, list = { { key = "name", label = "NAME", value = T.st.name or "TOWER", max = 10 } },
  done = function(v) if v.name == "" then return "A NAME, PLEASE" end; T.st.name = v.name; save(); R:setup({ name = v.name }); closeForm(V) end }) end
function T.askApt(V)      -- by its two ends, as F3 shows them: an angle would be read wrong (F3 counts from south)
  local function nr(s) if not tonumber(s) then return "A NUMBER, PLEASE" end end; local function maybe(s) if s ~= "" and not tonumber(s) then return "A NUMBER, OR EMPTY" end end
  openForm(V, { title = "A new airport", cancel = function() closeForm(V) end, info = "Stand at each end of the runway and press F3: XYZ are the three numbers. A landing pad has no end: leave that empty.",
    list = { { key = "nm", label = "NAME", max = 6, check = function(s) if not s:find("%w") then return "A NAME, PLEASE" end end }, { key = "x", label = "START X", max = 9, num = true, check = nr }, { key = "y", label = "GROUND Y", max = 4, num = true, check = maybe }, { key = "z", label = "START Z", max = 9, num = true, check = nr },
      { key = "x2", label = "END X", max = 9, num = true, check = maybe }, { key = "z2", label = "END Z", max = 9, num = true, check = maybe } },
    done = function(v)
      v.nm = v.nm:gsub("[^%w]", ""); if v.nm == "" then return "A NAME, PLEASE", 1 end; if not v.x then return "START X IS MISSING", 2 end; if not v.z then return "START Z IS MISSING", 4 end; if not v.x2 ~= not v.z2 then return "END: BOTH X AND Z, OR BOTH EMPTY", v.x2 and 6 or 5 end
      local crs, len; if v.x2 then crs, len = G.bearing(v.x, v.z, v.x2, v.z2), G.dist(v.x, v.z, v.x2, v.z2); if len < 5 then return "START AND END ARE THE SAME PLACE", 5 end; if len > 20000 then return "THAT RUNWAY IS " .. km(len):upper() .. " LONG: CHECK THE NUMBERS", 5 end end
      local near = fleet:aptNear(v.x, v.z); if near and near.nm ~= v.nm then return near.key .. " IS THERE ALREADY", 1 end
      for i = #fleet.gone, 1, -1 do if G.dist(fleet.gone[i].x, fleet.gone[i].z, v.x, v.z) < 400 then table.remove(fleet.gone, i) end end
      if not fleet:learn(nil, v.nm, v.x, v.z, crs, len, v.y, "typed") then return "NO ROOM FOR MORE AIRPORTS, OR NOT A PLACE", 2 end; closeForm(V); if V then V.scr = "apts"; toast(V, "SAVED", K.lime) end
    end })
end
function T.share()      -- offers the known airports to the aircraft; they are taken over there only after a tap
  local L = fleet:offer(); if #L == 0 then return "NOTHING TO SEND: NEEDS BOTH ENDS AND THE HEIGHT" end; local n = 0
  for i = 1, #L, 12 do local q = {}; for k = i, min(i + 11, #L) do q[#q + 1] = L[k] end; local ok, why = R:send("apt", { list = q }); if not ok then return "NOT SENT: " .. tostring(why) end; n = n + #q end
  return n .. (n == 1 and " RUNWAY" or " RUNWAYS") .. " SENT: ACCEPT THEM ON THE AIRCRAFT"
end
function T.drive()      -- a pocket computer in a disk drive beside the tower -> its folder; or false, "why"
  local seen; for _, n in ipairs(peripheral.getNames()) do if peripheral.getType(n) == "drive" then seen = true; local d = peripheral.wrap(n)
    if d.isDiskPresent() then if d.getDiskID() then return false, "That is a floppy disk. It needs the pocket computer itself." end; local m = d.getMountPath(); if m then return m end; return false, "Switch that pocket computer on once, then put it in again." end end end
  return false, seen and "Now put the pocket computer into the disk drive." or "Put a disk drive next to this computer."
end
function T.makePocket()
  local m, why = T.drive(); if not m then return why:upper() end
  local ok, e = pcall(function()
    for _, f in ipairs({ "pp_radio.lua", "pp_ground.lua", "remote.lua" }) do local s = "/" .. fs.combine(HERE, f); if not fs.exists(s) then s = "/" .. f end; if not fs.exists(s) then error(f .. " IS MISSING HERE", 0) end; local d = fs.combine(m, f); if fs.exists(d) then fs.delete(d) end; fs.copy(s, d) end
    local st = fs.combine(m, "startup.lua"); if not fs.exists(st) then local f = assert(fs.open(st, "w")); f.write("-- Protopilot ground: starts by itself\nshell.run(\"/remote.lua\")\n"); f.close() end
    local s = G.load(fs.combine(m, "remote.json")) or {}; s.code = T.st.code; assert(G.save(fs.combine(m, "remote.json"), s))
  end)
  if not ok then return "DID NOT WORK: " .. tostring(e):upper() end; return "DONE. TAKE IT OUT AND SWITCH IT ON"
end
local function row(V, y, l, v, col, b)      -- a line of the setup page: name, value, up to three buttons at the right
  local c, w = V.c, V.c.w; c:text(2, y, l, K.lightGray); local x = w - 1; for i = #b, 1, -1 do local q = b[i]; c:btn(x - #q[1] - 1, y, x, y, q[1], q[2] or K.blue, K.white, q[3]); if q[4] then c.hits[#c.hits][6] = q[4] end; x = x - #q[1] - 3 end; if v then c:text(w >= 50 and 18 or 14, y, tostring(v):sub(1, max(0, x - (w >= 50 and 17 or 13))), col or K.white) end
end
local function screenBtns(V, q)      -- what a screen shows, how large, and if it can be touched
  local p = pref(q); local function put(pg) q.page = pg; p.page = pg; q.scr = nil; save(); T.fitText(q); T.resize(q) end
  local function text(d) p.text = clamp((tonumber(p.text) or 0) + d, -4, 4); save(); T.fitText(q); T.resize(q); return p.text == 0 and "TEXT SIZE: AUTOMATIC" or fmt("TEXT SIZE: %+d", p.text) end
  local L = { { "MAP", q.page ~= "board" and q ~= V and K.cyan or K.blue, function() put("map") end }, { "BOARD", q.page == "board" and K.cyan or K.blue, function() put("board") end } }
  if not q.own then L[#L + 1] = { "-", K.blue, function() return text(-1) end, "TEXT SMALLER" }; L[#L + 1] = { "+", K.blue, function() return text(1) end, "TEXT LARGER" }
    if V.own then L[#L + 1] = { "LOCK", p.lock and K.orange or K.gray, function() p.lock = not p.lock or nil; save(); return p.lock and q.name:upper() .. ": TOUCH DOES NOTHING THERE NOW" or q.name:upper() .. " CAN BE TOUCHED AGAIN" end } end end
  return L
end
function T.pages.setup(V)
  local c, w, h = V.c, V.c.w, V.c.h; local y = T.header(V); local st = h - y >= 18 and 2 or 1; if st == 2 then y = y + 1 end
  if V.scr == "apts" then
    local L = fleet:aptList(); c:text(2, y, "AIRPORTS", K.cyan); local from = pager(V, w - 1, y, #L, h - 5 - y); y = y + 1
    if #L == 0 then for i, s in ipairs(G.wrap("None yet. The tower learns them from the aircraft: the runway they stand on or fly to, and all of them when somebody taps RADIO LINK, AIRPORTS, SHARE MINE on an aircraft. Or type one with ADD.", w - 2, 7)) do c:text(2, y + i, s, K.lightGray) end end
    for i = 1, min(h - 5 - y + 1, #L - from) do local A = L[from + i]; local yy = y + i - 1; c:fill(1, yy, w, yy, i % 2 == 1 and K.gray or K.panel); c:text(2, yy, "\4 " .. A.key, K.purple); local n, len = 0, 0; for _, r in pairs(A.rw) do n = n + 1; len = max(len, r.len or 0) end
      c:right(w - 1, yy, fmt("%d, %d", round(A.x), round(A.z)), K.white); if w >= 50 then c:text(20, yy, len > 0 and fmt("%d m", round(len)) or "no runway known", K.lightGray) end; c:hit(1, yy, w, yy, function() go(V, "map"); V.apt = A.key; V.mc = { A.x, A.z }; V.mz = V.mz or 30 end, A.key) end
    local b = floor((w - 2) / 3); c:btn(1, h - 3, b, h - 1, "BACK", K.gray, K.white, function() V.scr = nil; V.pg = 0 end); c:btn(b + 2, h - 3, 2 * b + 1, h - 1, "ADD", K.green, K.white, function() T.askApt(V) end); c:btn(2 * b + 3, h - 3, w, h - 1, w < 40 and "SEND" or "SEND TO ALL", K.blue, K.white, T.share); c.hits[#c.hits][6] = "SEND TO ALL"; T.foot(V, h); return
  elseif V.scr == "screens" then
    c:text(2, y, "SCREENS", K.cyan); y = y + 1; local L = {}; for _, q in ipairs(T.views) do if not q.own then L[#L + 1] = q end end; local from = pager(V, w - 1, y - 1, #L, floor((h - 4 - y) / st))
    if #L == 0 then for i, s in ipairs(G.wrap("No monitor. Put advanced (golden) monitors next to this computer, or connect them with wired modems: 2 wide and 2 high is enough, the letters fit themselves.", w - 2, 6)) do c:text(2, y + i, s, K.lightGray) end end
    for i = 1, min(floor((h - 4 - y) / st), #L - from) do local q = L[from + i]; row(V, y + (i - 1) * st, (q.name:gsub("monitor_", "MONITOR ")):upper():sub(1, 12), q.blocks, K.white, screenBtns(V, q)) end
    c:btn(1, h - 3, w, h - 1, "BACK", K.gray, K.white, function() V.scr = nil; V.pg = 0 end); T.foot(V, h); return
  elseif V.scr == "pocket" then
    c:text(2, y, "MAKE A POCKET REMOTE", K.cyan); y = y + 1; local m, why = T.drive()
    for _, s in ipairs({ "1  Switch the advanced pocket computer on once.", "2  Craft it together with an ender modem.", "3  Put it into a disk drive next to the tower.", "4  Tap COPY, take it out, switch it on. Done!" }) do for i, l in ipairs(G.wrap(s:sub(4), w - 6)) do if i == 1 then c:text(2, y + 1, s:sub(1, 1), K.cyan) end; c:text(5, y + 1, l, K.white); y = y + 1 end end
    for i, l in ipairs(G.wrap(m and "The pocket computer is in the drive: ready." or why, w - 2, 2)) do c:text(2, y + 1 + i, l, m and K.lime or K.orange) end
    local b = floor((w - 1) / 2); c:btn(1, h - 3, b, h - 1, "BACK", K.gray, K.white, function() V.scr = nil end); c:btn(b + 2, h - 3, w, h - 1, "COPY", m and K.green or K.gray, m and K.white or K.lightGray, function() local s = T.makePocket(); toast(V, s, s:sub(1, 4) == "DONE" and K.lime or K.orange) end); T.foot(V, h); return
  end
  local code = V.own and G.showCode(T.st.code) or "hidden here"; row(V, y, "GROUP CODE", code, V.own and K.yellow or K.lightGray, { { "SHOW", K.blue, function() if not V.own then return "ONLY ON THE COMPUTER: OTHERS COULD READ IT HERE" end; T.show = true end }, { "CHANGE", K.blue, function() T.askCode(V) end } }); y = y + st
  row(V, y, "NAME", R.name, K.white, { { "CHANGE", K.blue, function() T.askName(V) end, "CHANGE NAME" } }); y = y + st
  local n = 0; for _ in pairs(fleet.apts) do n = n + 1 end; row(V, y, "AIRPORTS", n, K.white, { { "OPEN", K.blue, function() V.scr = "apts"; V.pg = 0 end, "OPEN AIRPORTS" } }); y = y + st
  row(V, y, "POCKET REMOTE", nil, nil, { { "MAKE ONE", K.blue, function() V.scr = "pocket" end } }); y = y + st
  if V.own then local m = 0; for _, q in ipairs(T.views) do if not q.own then m = m + 1 end end; row(V, y, "SCREENS", m, K.white, { { "OPEN", K.blue, function() V.scr = "screens"; V.pg = 0 end, "OPEN SCREENS" } }) else row(V, y, "THIS SCREEN", V.c.w >= 57 and V.blocks or nil, K.white, screenBtns(V, V)) end; y = y + st
  row(V, y, "SOUND", T.speaker and (T.st.mute and "off" or "on") or "no speaker", K.white, { { T.st.mute and "OFF" or "ON", T.st.mute and K.gray or K.green, function() T.st.mute = not T.st.mute or nil; save(); if not T.st.mute then T.sound(2) end; return T.speaker and (T.st.mute and "WARNINGS WITHOUT A SOUND" or "WARNINGS WITH A SOUND") or "PUT A SPEAKER NEXT TO THE COMPUTER" end, "SOUND" } }); y = y + st
  if R.n and h - y >= 3 then y = y + st - 1; local a = 0; for _ in pairs(R:peers()) do a = a + 1 end; c:rule(2, w - 1, y); y = y + 1
    c:text(2, y, "RADIO", K.lightGray); c:text(w >= 50 and 18 or 14, y, R.on and fmt("on, %d heard", a) or tostring(R.why), R.on and K.lime or K.red); y = y + 1
    if R.n.group > 0 and a == 0 and h - y >= 2 then for _, s in ipairs(G.wrap("Somebody sends with another group code. Is it yours? Then the codes differ.", w - 2, h - y - 1)) do c:text(2, y, s, K.orange); y = y + 1 end elseif T.other and h - y >= 2 then for _, s in ipairs(G.wrap("Does not start by itself: another program is in " .. T.other, w - 2, h - y - 1)) do c:text(2, y, s, K.orange); y = y + 1 end end end
  T.foot(V, h)
end
function T.codePage(V)      -- the new code, as large as it fits
  local c, w, h = V.c, V.c.w, V.c.h; local s = tostring(T.st.code or ""); c:text(2, 2, "YOUR GROUP CODE", K.cyan); local y = max(4, floor(h / 2) - 4)
  do local t = G.showCode(s); if G.bigW(t) <= w - 2 then c:big(floor((w - G.bigW(t)) / 2) + 1, y, t, K.yellow) else c:mid(1, w, y, t, K.yellow) end; y = y + 3; c:mid(1, w, y, t, K.white); y = y + 2
    for _, l in ipairs(G.wrap("Type it on every aircraft (page RADIO LINK) and on every pocket remote. Who has it can see your aircraft, so give it only to friends.", w - 4, h - y - 4)) do c:text(3, y, l, K.lightGray); y = y + 1 end end
  c:btn(1, h - 2, w, h, "OK", K.green, K.white, function() T.show = nil end)
end

-- ---------------------------------------------------------------- running ---
function T.sound(lv) if T.speaker and not T.st.mute then pcall(function() T.speaker.playNote(lv == 3 and "bit" or "pling", 1, lv == 3 and 18 or 12) end) end end
function T.draw(V)
  if not T.resize(V) then return end; local c = V.c; c:clear()
  if c.w < 26 or c.h < 10 then      -- one block, or one row of blocks
    for i, s in ipairs(G.wrap("TOO SMALL: AT LEAST 2 x 2 MONITORS", c.w, c.h)) do c:text(1, i, s, K.orange) end
  else
    local ok, e = pcall(function()
      if T.form and (T.form.view == V or not T.form.view) then G.formDraw(c, T.form, 2, not V.own) elseif T.show and (V.own or T.show == V) then T.codePage(V)
      elseif c.w < 34 or c.h < 16 then T.pages.board(V) else (T.pages[V.page] or T.pages.map)(V) end end)
    if not ok then c:clear(); c:text(2, 2, "THIS PAGE FAILED", K.red); for i, s in ipairs(G.wrap(tostring(e), c.w - 2, c.h - 6)) do c:text(2, 3 + i, s, K.lightGray) end; T.err = tostring(e); c:btn(1, c.h - 2, c.w, c.h, "BACK TO THE MAP", K.blue, K.white, function() select(V); go(V, "map") end) end
  end
  V.c:flush(V.t)
end
function T.touch(V, x, y)
  T.last = V
  if not V.own and pref(V).lock then return end
  local q = V.c:tap(x, y); if not q or not q[5] then return end
  local ok, s = pcall(q[5], x, y); if not ok then toast(V, "PROBLEM: " .. tostring(s):gsub("^.-:%d+: ", ""), K.red); T.err = tostring(s) elseif type(s) == "string" then toast(V, s) end
  T.draw(V)
end
local function view(name) for _, V in ipairs(T.views) do if V.name == name then return V end end end
function T.tick()
  local now = G.now()
  if R and (not R.on or now - (T.chk or 0) > 15) and now - (T.chk or 0) > 4 then T.chk = now; if R.code and R.code ~= "" then R:check() end end
  if R then fleet:tick(R, now) end
  local W = fleet:check(now); local new; local keep = {}; for _, q in ipairs(W) do keep[q.key] = T.said[q.key] or now; if not T.said[q.key] and (not new or q.lv > new) then new = q.lv end end; T.said = keep; if new then T.sound(new) end
  if (fleet.rev > 0 and now - (T.kept or 0) > 15) or now - (T.kept or now) > 300 then T.kept = now; fleet.rev = 0; G.save(FLEET, fleet:pack()) end; T.kept = T.kept or now
  if now - (T.heal or 0) > 60 then T.heal = now; for _, V in ipairs(T.views) do G.palette(V.t, true); if V.c then V.c:lost() end end end      -- (a rebuilt monitor, or another program that wrote on it)
  for _, V in ipairs(T.views) do T.draw(V) end
end
function T.event(ev)
  local e = ev[1]
  if e == "modem_message" then if R then local from, ty, d = R:receive(ev); if from then local r = fleet:hear(from, ty, d, R:peers()[from], G.now()); if r == "ack" then for _, V in ipairs(T.views) do if V.sel == from then T.draw(V) end end elseif r == "apt" then fleet.rev = fleet.rev + 1 end end end
  elseif e == "timer" then if ev[2] == T.timer then T.timer = os.startTimer(1); T.tick() end
  elseif e == "monitor_touch" then local V = view(ev[2]); if V then T.touch(V, ev[3], ev[4]) end
  elseif e == "mouse_click" then local V = view("own"); if V then V.drag = { ev[3], ev[4] }; local q = V.c:tap(ev[3], ev[4]); V.down = q and q[6] == "MAP"; if not V.down then T.touch(V, ev[3], ev[4]) end end      -- (on the map: when it is let go, for it may be pulled)
  elseif e == "mouse_up" then local V = view("own"); if V and V.down then V.down = nil; T.touch(V, ev[3], ev[4]) end
  elseif e == "mouse_drag" then local V = view("own"); local m = V and V.mv      -- the map is pulled along
    if V and V.drag and m and V.page == "map" and not V.scr and not T.form and V.drag[1] >= m.x1 and V.drag[1] <= m.x2 and V.drag[2] >= m.y1 and V.drag[2] <= m.y2 and (ev[3] ~= V.drag[1] or ev[4] ~= V.drag[2]) then V.follow = nil; V.mz = V.mz or m.mp; V.mc = { m.cx - (ev[3] - V.drag[1]) * 2 * m.mp, m.cz - (ev[4] - V.drag[2]) * 3 * m.mp }; V.drag = { ev[3], ev[4] }; V.down = nil; T.draw(V) end
  elseif e == "mouse_scroll" then local V = view("own"); local m = V and V.mv; if V and m and V.page == "map" and not V.scr and not T.form then if ev[3] <= m.x2 then T.zoom(V, -ev[2], m.cx + (ev[3] * 2 - 0.5 - m.ox) * m.mp, m.cz + (ev[4] * 3 - 1 - m.oy) * m.mp) else V.pg = max(0, (V.pg or 0) + ev[2]) end; T.draw(V) end
  elseif (e == "char" or e == "key" or e == "paste") and T.form then local F = T.form; if G.formKey(F, ev) then for _, V in ipairs(T.views) do if not F.view or F.view == V or T.form ~= F then T.draw(V) end end end
  elseif e == "monitor_resize" then local V = view(ev[2]); if V then G.palette(V.t, true); T.fitText(V); if T.resize(V) then V.c:lost(); T.draw(V) end else T.scan() end
  elseif e == "term_resize" then local V = view("own"); if V then T.draw(V) end
  elseif e == "peripheral" or e == "peripheral_detach" then T.scan(); if R and R.code and R.code ~= "" then R:check() end; for _, V in ipairs(T.views) do T.draw(V) end
  elseif e == "disk" or e == "disk_eject" then for _, V in ipairs(T.views) do if V.scr == "pocket" then T.draw(V) end end end
end
function T.run()
  T.start(); T.scan(); T.other = G.autostart("tower.lua")
  if not T.st.code or G.codeBad(radio, T.st.code, T.st.code) then T.askCode(nil, true) end
  for _, V in ipairs(T.views) do T.fitText(V); T.draw(V) end; T.timer = os.startTimer(1)
  while true do T.event({ os.pullEvent() }) end
end
if _G.PP_TEST then return T end
while true do
  local ok, e = pcall(T.run); e = tostring(e)
  for _, V in ipairs(T.views) do pcall(function() G.palette(V.t, false); V.t.setBackgroundColour(colours.black); V.t.setTextColour(colours.white); V.t.clear(); V.t.setCursorPos(1, 1) end) end
  T.views = {}; if R then R:close() end
  if e:find("Terminated") then break end
  printError("The tower stopped: " .. e); print("It starts again in 5 seconds. Hold Ctrl+T to stop it."); sleep(5)
end
print("Tower stopped. Type  tower  to start it again.")
