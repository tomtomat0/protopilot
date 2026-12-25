-- Protopilot remote: your aircraft in your pocket. For an advanced pocket computer with an ender modem. Shows where it is and calls it to you.
-- Type  remote  to start it; it starts by itself when the pocket computer is switched on.
-- It only asks: the aircraft checks every order itself, and whoever sits at the controls always wins.
local HERE = shell and fs.getDir(shell.getRunningProgram()) or ""
local function part(f)
  for _, d in ipairs({ HERE, "" }) do local p = "/" .. fs.combine(d, f); if fs.exists(p) then return assert(loadfile(p, nil, _ENV))() end end
  error(f .. " is missing: copy all files of the remote", 0)
end
local radio, G = part("pp_radio.lua"), part("pp_ground.lua")
local K, round, clamp, km = G.K, G.round, G.clamp, G.km
local floor, max, min, fmt = math.floor, math.max, math.min, string.format
local SET, FLEET = "/remote.json", "/remote-fleet.json"
local P = { st = G.settings(SET), pages = {}, scr = nil, pg = 0 }
local fleet = G.fleet(G.load(FLEET)); P.fleet = fleet
local R, c
local function save() if not G.save(SET, P.st) then return "NOT SAVED: THE DISK IS FULL" end end
local function toast(s, col) P.toast, P.toastT, P.toastC = s, G.now(), col end
local function arm(k) if P.arm == k and G.now() - P.armT < 4 then P.arm = nil; return true end; P.arm = k; P.armT = G.now(); return false end      -- every order needs a second tap
local function armed(k) return P.arm == k and G.now() - P.armT < 4 end
local function go(scr) P.scr = scr; P.pg = 0; P.arm = nil end

-- ---------------------------------------------------------------- who and where ---
local function mine()      -- the chosen aircraft; with only one there is nothing to choose
  local a = P.st.mine and fleet.ac[P.st.mine]; if a then return a end
  local one, n = nil, 0; for _, q in pairs(fleet.ac) do one, n = q, n + 1 end; if n == 1 then return one end
end
P.mine = mine
local function me()      -- where the player is: by GPS, else as told ({ x, z, y or nil, how })
  if P.gps and G.now() - P.gps.t < 30 then return P.gps end
  local s = P.st.at; if type(s) == "table" and G.num(s.x, -3.2e7, 3.2e7) and G.num(s.z, -3.2e7, 3.2e7) then return s end
end
local function meTx() local m = me(); if not m then return "unknown" end; if m.gps then return fmt("%d, %d", round(m.x), round(m.z)) end; return m.name and "at " .. m.name or fmt("%d, %d", round(m.x), round(m.z)) end
local function cannot(a, what)      -- why an order makes no sense now, or nil. (The aircraft looks at it once more by itself)
  if not G.modem() then return "NO MODEM: CRAFT AN ENDER MODEM ONTO THIS POCKET COMPUTER" end; if not R.on then return "RADIO OFF: " .. tostring(R.why or "?") end
  if G.lost(a, G.now()) then return a.name .. " IS NOT HEARD. IS SOMEBODY NEAR IT?" end
  if a.rem == false then return "REMOTE IS OFF ON " .. a.name .. " (ITS PAGE LINK)" end
  if what == "goto" and a.no then return a.no end
  if (what == "land" or what == "hold") and not a.air then return a.name .. " IS NOT IN THE AIR" elseif what == "takeoff" and a.air then return a.name .. " IS IN THE AIR ALREADY" end
end
local function order(a, what, args, label, ask)      -- the first tap asks, the second one sends
  local no = cannot(a, what); if no then P.arm = nil; return no end
  if not arm(what .. (args and args.x and fmt("%d:%d", args.x, args.z) or "")) then return ask .. " TAP AGAIN" end
  P.toast = nil; fleet:order(R, a.id, what, args, G.now(), label); go(nil)
end
local function spotOf(m) return { x = round(m.x), z = round(m.z), y = m.y and round(m.y) or nil } end
function P.come() local e = P.come1(); P.comeArm = P.arm; return e end
function P.come1()
  local a = mine(); if not a then go("list"); return end; local no = cannot(a, "goto"); if no then return no end
  local m = me(); if not m then go("where"); P.then_ = true; return end
  if a.kind == "hover" then go("come"); return end      -- (a helicopter can also come to the very spot)
  local A = fleet:aptList(m.x, m.z)[1]; if not A then return "NO AIRPORT KNOWN YET. ON THE AIRCRAFT: RADIO LINK, AIRPORTS, SHARE MINE" end
  if not a.air and a.at == A.key and a.ph == "PARKED" then return a.name .. " IS THERE ALREADY: " .. A.key .. ", " .. km(G.dist(m.x, m.z, a.x, a.z)) .. " " .. G.dirLong(G.bearing(m.x, m.z, a.x, a.z)) end
  return order(a, "goto", G.aptArgs(A), "COME TO " .. A.key, A.d < 150 and "LANDS AT " .. A.key .. ", WHERE YOU ARE." or fmt("LANDS AT %s, %s FROM YOU.", A.key, km(A.d)))
end

-- ---------------------------------------------------------------- pieces of a page ---
local function say(y1, y2, extra)      -- answers, questions and what the aircraft says
  local now, w = G.now(), c.w; local a = mine(); local s, col
  if P.toast and now - P.toastT < 5 then s, col = P.toast, P.toastC or K.orange elseif a and a.cmd then s, col = G.answer(a.cmd)
  elseif a and a.lv == 3 and not G.lost(a, now) then for _, q in ipairs(fleet.warn) do if q.id == a.id or q.id2 == a.id then s, col = "! " .. q.tx, K.red; break end end elseif extra then s, col = extra, K.lightGray elseif a and a.msg and not G.silent(a, now) then s, col = a.msg, K.lightBlue end
  if s then if y1 == 10 and #G.wrap(s, w - 2, 9) > 2 then y1 = 9; c:fill(1, 9, w, 9, K.black) end      -- (a long answer counts more than height and speed)
    for i, l in ipairs(G.wrap(s, w - 2, y2 - y1 + 1)) do c:text(2, y1 + i - 1, l, col) end end
end
local function title(s, col) c:fill(1, 1, c.w, 1, K.gray); c:text(2, 1, s, col or K.cyan) end
local function list(L, y1, y2, draw)      -- rows of two lines to tap, with pages
  local per = max(1, floor((y2 - y1 + 1) / 2)); local pages = max(1, math.ceil(#L / per)); P.pg = clamp(P.pg, 0, pages - 1)
  if pages > 1 then c:btn(c.w - 7, 1, c.w - 4, 1, "\30", K.blue, K.white, function() P.pg = (P.pg - 1) % pages end); c.hits[#c.hits][6] = "PAGE UP"; c:btn(c.w - 2, 1, c.w, 1, "\31", K.blue, K.white, function() P.pg = (P.pg + 1) % pages end); c.hits[#c.hits][6] = "PAGE DOWN" end
  for i = 1, min(per, #L - P.pg * per) do local q = L[P.pg * per + i]; local y = y1 + (i - 1) * 2; local l1, l2, col, fn, name, on = draw(q); c:btn(1, y, c.w, y + 1, "", on and K.orange or i % 2 == 1 and K.gray or K.panel, K.white, fn); c.hits[#c.hits][6] = name
    if on then c:mid(1, c.w, y, l1, K.black); c:mid(1, c.w, y + 1, "TAP AGAIN", K.black) else c:text(2, y, l1, col or K.white); c:text(4, y + 1, l2:sub(1, c.w - 4), K.lightGray) end end
end
local function back(to) c:btn(1, c.h - 2, c.w, c.h, "BACK", K.blue, K.white, function() P.then_ = nil; go(to) end) end
function P.compass(x, y, deg, col)      -- a dial of 8 x 6 characters, north is up; the arrow points to the aircraft
  c:clip(x, y, x + 7, y + 5); local mx, my = (x - 1) * 2 + 8.5, (y - 1) * 3 + 9.5
  for i = 0, 47 do local q = i * math.pi / 24; c:dot(mx + 7.6 * math.sin(q), my - 7.6 * math.cos(q), i % 12 == 0 and K.lightGray or K.line, i % 12 == 0 and 3 or 1) end
  if deg then local r = math.rad(deg); local sx, sy = math.sin(r), -math.cos(r)      -- a needle like in a car: pointed in front, notched behind
    for i = 1, 16 do for k = 1, 18 do local u, v = i - 8.5, k - 9.5; local al, pe = u * sx + v * sy, math.abs(u * sy - v * sx)
      if al <= 6.8 and al >= -5.5 and pe <= (6.8 - al) * 0.36 + 0.3 and (al > -2 or pe >= (-2 - al) * 0.9) then c:dot((x - 1) * 2 + i, (y - 1) * 3 + k, col, 6) end end end end
  c:ink(); c:text(x + 3, y, "N", K.white, K.black)
end

-- ---------------------------------------------------------------- the main page ---
local ABORT = { TAKEOFF = true, WAIT = true, APPROACH = true, FLARE = true }
function P.pages.main()
  local w, h, now = c.w, c.h, G.now(); local a = mine()
  if not a and next(fleet.ac) then return P.pages.list(true) end      -- several, and none chosen yet: which one is it?
  if not a then
    title("\4 PROTOPILOT REMOTE"); local bad = not G.modem() and "This pocket computer has no modem. Craft it together with an ENDER MODEM." or not R.on and "The radio is off: " .. tostring(R.why) or nil
    for i, s in ipairs(G.wrap(bad or "Looking for your aircraft ...", w - 2)) do c:text(2, 3 + i, s, bad and K.orange or K.white) end
    if not bad then for i, s in ipairs(G.wrap("It is heard when its radio is on with the same group code (page RADIO LINK on the aircraft) and a player is near it.", w - 2)) do c:text(2, 6 + i, s, K.lightGray) end end
    c:btn(1, h - 2, w, h, "SETTINGS", K.blue, K.white, function() go("more") end); return
  end
  local lost, silent = G.lost(a, now), G.silent(a, now); local many = 0; for _ in pairs(fleet.ac) do many = many + 1 end
  -- 1: its name, and if it is heard
  c:fill(1, 1, w, 1, K.gray); c:text(2, 1, a.name, K.yellow); if many > 1 then c:text(3 + #a.name, 1, "\31", K.lightGray) end; c:right(w - 1, 1, (lost or silent) and G.ago(now - a.t) .. " ago" or "LIVE", (lost or silent) and K.orange or K.lime)
  c:hit(1, 1, w, 1, function() go("list") end, "AIRCRAFT")
  -- 2: what it does
  local ph, pc = G.phase(a); local to = a.air and (a.to or a.dest); local at = not a.air and a.at
  if lost then ph, pc = "LAST SEEN" .. (a.at and " AT " .. a.at or ""), K.orange elseif a.why and a.lv >= 2 and not (a.why == "NO SIGNAL") then ph, pc = a.why, a.lv == 3 and K.red or K.orange end
  c:text(2, 2, ph, pc); if not lost and to and #ph + #to + 6 <= w then c:text(3 + #ph, 2, "\26 " .. to, K.white) elseif not lost and at and #ph + #at + 6 <= w then c:text(3 + #ph, 2, "at " .. at, K.white) end
  -- 3 to 8: which way, how far
  local m = me(); local x, z = G.place(a, now)
  if m then local d, b = G.dist(m.x, m.z, x, z), G.bearing(m.x, m.z, x, z); P.compass(2, 3, d > 8 and b or nil, (lost or silent) and K.lightGray or K.lime)
    local n, u = km(d):match("^(%S+) (%S+)$"); c:big(12, 4, n, K.white); c:text(13 + G.bigW(n), 5, u, K.lightGray); c:text(12, 7, G.dirLong(b), K.lightBlue); c:text(12, 8, m.gps and "of you" or m.name and ("of " .. m.name):sub(1, w - 12) or "of your place", K.lightGray); c:hit(11, 3, w, 8, function() go("where") end, "MY PLACE")
  else P.compass(2, 3, nil); c:text(12, 4, "WHERE ARE YOU?", K.lightBlue); c:btn(12, 6, w - 1, 7, "TELL ME", K.blue, K.white, function() go("where") end) end
  -- 9: height and speed, or where it stands
  if a.air and not lost then local s = fmt("Y %d  %d m/s", round(a.y), round(a.spd)); c:text(2, 9, s, K.white); if a.etaT then c:right(w - 1, 9, "in " .. G.mmss(a.etaT - now), K.lightGray) end
  else c:text(2, 9, fmt("X %d Y %d Z %d", round(a.x), round(a.y), round(a.z)):sub(1, w - 2), K.white) end
  say(10, 11, not a.air and a.no and not lost and a.rem ~= false and a.no or not a.air and a.fuel and not lost and fmt("fuel %d min", floor(a.fuel)) or nil)
  -- the big one
  local no = cannot(a, "goto"); local on = P.arm and P.armT and now - P.armT < 4 and P.comeArm == P.arm; local bg = on and K.orange or no and K.gray or K.green
  c:fill(1, 12, w, 15, bg); local s = on and "TAP AGAIN" or "COME HERE"; c:big(floor((w - G.bigW(s)) / 2) + 1, 12, s, on and K.black or no and K.lightGray or K.white, 3); c:hit(1, 12, w, 15, P.come, "COME HERE")
  local bw = floor((w - 2) / 3)
  local function b(i, l, bg2, key, e, fn, name) local u = 1 + (i - 1) * (bw + 1); local q = key and armed(key); c:btn(u, 17, i == 3 and w or u + bw - 1, 19, q and "TAP\nAGAIN" or l, q and K.orange or e and K.gray or bg2, e and K.lightGray or K.white, fn); c.hits[#c.hits][6] = name or l end
  b(1, "GO TO", K.blue, nil, no, function() local e = cannot(a, "goto"); if e then return e end; go("goto") end)
  if a.air then b(2, "LAND", K.blue, "land", cannot(a, "land"), function() return order(a, "land", nil, "LAND", a.kind == "hover" and "LANDS AT ITS NEAREST PLACE." or "LANDS AT THE NEAREST RUNWAY.") end) else b(2, "TAKE OFF", K.blue, "takeoff", cannot(a, "takeoff"), function() return order(a, "takeoff", nil, "TAKE OFF", "TAKES OFF" .. (a.dest and " TO " .. a.dest or "") .. ".") end) end
  if ABORT[a.ph] then local ga = a.air and a.ph ~= "TAKEOFF"; b(3, ga and "GO\nAROUND" or "ABORT", K.brown, "abort", cannot(a, "abort"), function() return order(a, "abort", nil, ga and "GO AROUND" or "ABORT", ga and "BREAKS OFF THE LANDING." or "STOPS THE TAKEOFF.") end, "ABORT")
  elseif a.ph == "HOLD" then b(3, "FLY ON", K.blue, "hold", cannot(a, "hold"), function() return order(a, "hold", { off = true }, "FLY ON", a.kind == "hover" and "FLIES ON." or "FLIES ON AFTER THIS CIRCLE.") end) else b(3, "HOLD", K.blue, "hold", cannot(a, "hold"), function() return order(a, "hold", nil, "HOLD", a.kind == "hover" and "HOVERS WHERE IT IS." or "CIRCLES WHERE IT IS.") end) end
  c:btn(1, h, w, h, "MORE", K.panel, K.lightGray, function() go("more") end)
end

-- ---------------------------------------------------------------- the other pages ---
function P.pages.goto_()
  local a = mine(); if not a then go(nil); return P.pages.main() end; fleet:ask(R, a.id, G.now()); title(a.name .. " \26 WHERE?"); local m = me(); local L = fleet:aptList(a.x, a.z)
  if a.hx and a.hz then local at; for _, q in ipairs(L) do at = at or G.dist(a.hx, a.hz, q.x, q.z) < 100 end      -- its own pad, where it started from
    if not at then table.insert(L, 1, { key = "ITS PAD (HOME)", x = a.hx, z = a.hz, d = G.dist(a.x, a.z, a.hx, a.hz) }) end end
  if #L == 0 then for i, s in ipairs(G.wrap("No airports known yet. On the aircraft tap RADIO LINK, AIRPORTS, SHARE MINE. The tower can send them too.", c.w - 2)) do c:text(2, 2 + i, s, K.lightGray) end end
  list(L, 2, c.h - 5, function(A) local s = km(A.d) .. " " .. G.dir(G.bearing(a.x, a.z, A.x, A.z)); if A.d < (a.kind == "hover" and 25 or 300) and not a.air then s = "it is here" end; if m then s = s .. (m.gps and ", you " or ", ") .. (m.gps and km(G.dist(m.x, m.z, A.x, A.z)) or "") end
    return "\4 " .. A.key, (s:gsub(", $", "")), A.key == a.to and K.lime or K.white, function() return order(a, "goto", G.aptArgs(A), "GO TO " .. A.key, "FLIES TO " .. A.key .. " AND LANDS.") end, A.key, armed(fmt("goto%d:%d", round(A.x), round(A.z))) end)
  say(c.h - 4, c.h - 3); back(nil)
end
P.pages["goto"] = P.pages.goto_
function P.pages.come()      -- for one that can land anywhere
  local a, m = mine(), me(); if not a or not m then go(nil); return P.pages.main() end; title(a.name .. ": COME HERE"); local w = c.w; local s = spotOf(m); local on = armed(fmt("goto%d:%d", s.x, s.z))
  c:btn(1, 3, w, 6, on and "TAP AGAIN" or "RIGHT TO ME\n" .. s.x .. ", " .. s.z, on and K.orange or K.green, K.white, function() return order(a, "goto", spotOf(m), "COME TO YOU", "IT LANDS SOME METRES BESIDE YOU.") end); c.hits[#c.hits][6] = "RIGHT TO ME"
  local A = fleet:aptList(m.x, m.z)[1]
  if A then local o2 = armed(fmt("goto%d:%d", round(A.x), round(A.z))); c:btn(1, 8, w, 11, o2 and "TAP AGAIN" or A.key .. "\n" .. km(A.d) .. " " .. G.dir(G.bearing(m.x, m.z, A.x, A.z)) .. " of you", o2 and K.orange or K.blue, K.white, function() return order(a, "goto", G.aptArgs(A), "COME TO " .. A.key, "LANDS AT " .. A.key .. ".") end); c.hits[#c.hits][6] = A.key end
  say(13, 15, "Your place " .. (m.gps and "comes from GPS." or "was set by you: " .. meTx() .. ".")); back(nil)
end
function P.pages.where()
  title("WHERE ARE YOU?"); local w = c.w; local L = fleet:aptList(); local g = P.gps and G.now() - P.gps.t < 30
  if g then for i, s in ipairs(G.wrap("GPS knows it: " .. meTx() .. ". Nothing to do.", w - 2)) do c:text(2, 2 + i, s, K.lime) end; back(nil); return end
  c:text(2, 2, "No GPS here. Tap the", K.lightGray); c:text(2, 3, "airport you are at, or", K.lightGray); c:btn(1, 4, w, 5, "TYPE X AND Z (F3)", K.blue, K.white, function() P.askPlace() end)
  list(L, 6, c.h - 3, function(A) return "\4 " .. A.key, fmt("%d, %d", round(A.x), round(A.z)), me() and me().name == A.key and K.lime or K.white, function() P.st.at = { x = A.x, z = A.z, name = A.key }; save(); go(nil); if P.then_ then P.then_ = nil; return P.come() end; return "YOU ARE AT " .. A.key end, A.key end)
  back(nil)
end
function P.pages.list(first)
  title("WHICH IS YOURS?"); local now = G.now(); local L = fleet:list(now); local my = mine()
  if #L == 0 then for i, s in ipairs(G.wrap("None heard yet. Radio on, same group code, page RADIO LINK on the aircraft.", c.w - 2)) do c:text(2, 2 + i, s, K.lightGray) end end
  list(L, 2, c.h - 3, function(a) local s = G.lost(a, now) and "seen " .. G.ago(now - a.t) .. " ago" or G.phase(a) .. ((a.air and a.to and " \26 " .. a.to) or (a.at and " at " .. a.at) or ""); return a.name .. (a.kind == "hover" and "  HELI" or ""), s, my == a and K.yellow or K.white, function() P.st.mine = a.id; save(); go(nil) end, a.name end)
  if first then c:btn(1, c.h - 2, c.w, c.h, "SETTINGS", K.blue, K.white, function() go("more") end) else back(nil) end
end
function P.pages.more()
  title("MORE"); local w = c.w; local y = 3; local function b(l, v, fn) c:btn(1, y, w, y + 1, "", K.gray, K.white, fn); c.hits[#c.hits][6] = l; c:text(2, y, l, K.white); c:text(4, y + 1, v, K.lightGray); y = y + 3 end
  local a = mine(); b("AIRCRAFT", a and a.name or "none chosen", function() go("list") end); b("MY PLACE", (me() and me().gps and "GPS: " or "") .. meTx(), function() go("where") end); b("GROUP CODE", R.on and "radio on" or "radio off: " .. tostring(R.why), function() P.askCode() end); b("NAME", R.name, function() P.askName() end)
  say(y, c.h - 3, P.other and "Does not start by itself: another program is in " .. P.other or nil); if G.lost(a or { t = 0 }, G.now()) and a then c:btn(1, c.h - 4, w, c.h - 4, armed("drop") and "TAP AGAIN" or "FORGET " .. a.name, armed("drop") and K.orange or K.brown, K.white, function() if not arm("drop") then return end; fleet:drop(a.id); P.st.mine = nil; save(); go(nil) end); c.hits[#c.hits][6] = "FORGET" end
  back(nil)
end

-- ---------------------------------------------------------------- setup ---
local function close() P.form = nil end
function P.start() if R then R:close() end; R = radio.new({ code = P.st.code or "", name = P.st.name or "REMOTE", kind = "remote" }); P.R = R end
function P.askCode(first)
  P.form = G.form({ title = first and "PROTOPILOT REMOTE. Type the group code that the aircraft shows on its page RADIO LINK:" or "The group code, as on your aircraft:", ok = first and "START" or "SAVE", cancel = not first and close or nil,
    list = { { key = "code", label = "GROUP CODE", max = 12, check = function(s) return G.codeBad(radio, s, P.st.code) end }, first and { key = "name", label = "YOUR NAME", value = P.st.name or "REMOTE", max = 10 } or nil },
    info = first and "Easier: the tower can set this up for you. SETUP, POCKET REMOTE." or nil,
    done = function(v) local e = G.codeBad(radio, v.code, P.st.code); if e then return e, 1 end; P.st.code = radio.clean(v.code); if v.name and v.name ~= "" then P.st.name = v.name end; save(); P.start(); close(); go(nil) end })
end
function P.askName() P.form = G.form({ title = "Your name, as the others see it", cancel = close, list = { { key = "name", label = "NAME", value = P.st.name or "REMOTE", max = 10 } }, done = function(v) if v.name == "" then return "A NAME, PLEASE" end; P.st.name = v.name; save(); R:setup({ name = v.name }); close() end }) end
function P.askPlace() local function nr(s) if not tonumber(s) then return "A NUMBER, PLEASE" end end
  P.form = G.form({ title = "Your place. Press F3 and look for XYZ:", cancel = close, list = { { key = "x", label = "X", num = true, max = 9, check = nr }, { key = "z", label = "Z (the third number)", num = true, max = 9, check = nr } }, done = function(v) if not v.x then return "X IS MISSING", 1 end; if not v.z then return "Z IS MISSING", 2 end; P.st.at = { x = v.x, z = v.z }; save(); close(); go(nil); if P.then_ then P.then_ = nil; local e = P.come(); if type(e) == "string" then toast(e) end end end }) end

-- ---------------------------------------------------------------- running ---
function P.draw()
  local w, h = term.getSize(); if not c or c.w ~= w or c.h ~= h then c = G.canvas(w, h) end; c:clear()
  local ok, e = pcall(function() if P.form then G.formDraw(c, P.form, 2, false) else (P.pages[P.scr or "main"] or P.pages.main)() end end)
  if not ok then P.err = tostring(e); P.form = nil; c:clear(); c:text(2, 2, "THIS PAGE FAILED", K.red); for i, s in ipairs(G.wrap(P.err, w - 2, h - 6)) do c:text(2, 3 + i, s, K.lightGray) end; c:btn(1, h - 2, w, h, "BACK", K.blue, K.white, function() go(nil) end) end
  P.c = c; c:flush(term)
end
function P.touch(x, y)
  local q = c and c:tap(x, y); if not q or not q[5] then return end
  local ok, s = pcall(q[5], x, y); if not ok then P.err = tostring(s); toast("PROBLEM: " .. tostring(s):gsub("^.-:%d+: ", ""), K.red) elseif type(s) == "string" then toast(s) end; P.draw()
end
function P.tick()
  local now = G.now(); if now - (P.chk or 0) > (R.on and 15 or 4) then P.chk = now; if R.code and R.code ~= "" then R:check() end end
  fleet:tick(R, now); fleet:check(now); if (fleet.rev > 0 and now - (P.kept or 0) > 15) or now - (P.kept or now) > 120 then P.kept = now; fleet.rev = 0; G.save(FLEET, fleet:pack()) end; P.kept = P.kept or now; P.draw()
end
function P.event(ev)
  local e = ev[1]
  if e == "modem_message" then local from, ty, d = R:receive(ev); if from then local r = fleet:hear(from, ty, d, R:peers()[from], G.now()); if r == "ack" then P.draw() elseif r == "apt" then fleet.rev = fleet.rev + 1 end end
  elseif e == "timer" then if ev[2] == P.timer then P.timer = os.startTimer(1); P.tick() end
  elseif e == "mouse_click" then P.touch(ev[3], ev[4])
  elseif e == "mouse_scroll" then P.pg = max(0, P.pg + ev[2]); P.draw()
  elseif (e == "char" or e == "key" or e == "paste") and P.form then G.formKey(P.form, ev); P.draw()
  elseif e == "peripheral" or e == "peripheral_detach" then if R.code and R.code ~= "" then R:check() end; P.draw()
  elseif e == "term_resize" then P.draw() end
end
function P.run()
  G.palette(term, true); pcall(term.setCursorBlink, false); P.start(); P.other = G.autostart("remote.lua"); if G.codeBad(radio, P.st.code, P.st.code) then P.askCode(true) end
  P.draw(); P.timer = os.startTimer(1); while true do P.event({ os.pullEvent() }) end
end
function P.locate()      -- asks the GPS now and then; without one it asks less often
  while true do
    local ok, x, y, z = pcall(function() if R and R.on then return gps.locate(1) end end)
    if ok and G.num(x, -3.2e7, 3.2e7) and G.num(z, -3.2e7, 3.2e7) then P.gps = { x = x, y = G.num(y, -512, 4096), z = z, t = G.now(), gps = true }; sleep(2) else sleep(P.gps and 4 or 10) end
  end
end
if _G.PP_TEST then return P end
while true do
  local ok, e = pcall(parallel.waitForAny, P.run, P.locate); e = tostring(e)
  G.palette(term, false); term.setBackgroundColour(colours.black); term.setTextColour(colours.white); term.clear(); term.setCursorPos(1, 1); if R then R:close() end; P.form = nil
  if e:find("Terminated") then break end
  printError("The remote stopped: " .. e); print("It starts again in 5 seconds. Hold Ctrl+T to stop it."); sleep(5)
end
print("Remote stopped. Type  remote  to start it again.")
