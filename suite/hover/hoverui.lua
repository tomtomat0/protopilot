-- Protopilot hover: touch screen (monitor and the computer's own screen). Look and words like the Easy mode of the plane version.
-- local U = dofile("hoverui.lua"); H.run(function() U.run(H) end)
local U = { tab = "fly", scr = nil, pg = 0, hits = {}, zoom = 3, sel = nil, ent = nil }
local H, S, M, C, K, X
local floor, abs, min, max, sqrt, fmt = math.floor, math.abs, math.min, math.max, math.sqrt, string.format
local PAL = { black = 0x060a14, gray = 0x14213a, lightGray = 0x7f93b3, white = 0xe8f2ff, cyan = 0x22d3ee, blue = 0x1d3f8f, lime = 0x34d399, green = 0x0f6b4f,
  orange = 0xfbbf24, red = 0xf43f5e, purple = 0xa78bfa, lightBlue = 0x7dd3fc, brown = 0x7a1d33 }
local W, HGT = 51, 19
local function round(v) return floor((v or 0) + 0.5) end
local function clamp(v, a, b) return v < a and a or v > b and b or v end
local function now() return os.epoch("utc") / 1000 end
local function toast(s, bad) U.toast = tostring(s); U.toastT = now(); U.toastBad = bad end
local function arm(k) if U.armK == k and now() - U.armT < 4 then U.armK = nil; return true end; U.armK = k; U.armT = now(); return false end      -- important buttons need a second tap
local function armed(k) return U.armK == k and now() - U.armT < 4 end
local function cmd(s) local e = H.cmd(s); if e then toast(e, true) end; return e end
local function dist(x, z) return sqrt((x - S.x) ^ 2 + (z - S.z) ^ 2) end
local function dirTo(x, z) return math.deg(math.atan2 and math.atan2(x - S.x, S.z - z) or math.atan(x - S.x, S.z - z)) % 360 end
local DIR = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
local function compass(d) return DIR[floor(((d or 0) + 22.5) / 45) % 8 + 1] end
local function km(d) return d >= 10000 and fmt("%.0f km", d / 1000) or d >= 1000 and fmt("%.1f km", d / 1000) or fmt("%d m", round(d)) end
local function clock(s) if not s or s ~= s or s > 35999 then return "--" end; return s >= 3600 and fmt("%d:%02d h", floor(s / 3600), floor(s / 60) % 60) or fmt("%d:%02d", floor(s / 60), floor(s) % 60) end

-- ---------------------------------------------------------------- drawing ---
local function tx(t, x, y, s, fg, bg) t.setCursorPos(x, y); t.setTextColor(fg or colors.white); t.setBackgroundColor(bg or colors.black); t.write(tostring(s):sub(1, max(0, W + 1 - x))) end
local function fill(t, x1, y1, x2, y2, bg) t.setBackgroundColor(bg); local s = (" "):rep(x2 - x1 + 1); for y = y1, y2 do t.setCursorPos(x1, y); t.write(s) end end
local function btn(t, x1, y1, x2, y2, label, bg, fg, fn)
  if bg == colors.orange or bg == colors.purple or bg == colors.lime or bg == colors.cyan then fg = colors.black end
  fill(t, x1, y1, x2, y2, bg); local w = x2 - x1 + 1; label = label:sub(1, w); tx(t, x1 + floor((w - #label) / 2), floor((y1 + y2) / 2), label, fg or colors.white, bg)
  U.hits[#U.hits + 1] = { x1, y1, x2, y2, fn, label }
end
local function bar(t, x, y, w, f, on) local n = round(w * clamp(f or 0, 0, 1)); t.setCursorPos(x, y); t.setBackgroundColor(on); t.write((" "):rep(n)); t.setBackgroundColor(colors.gray); t.write((" "):rep(w - n)) end
local function bottom(t, L0)
  local L = {}; for i = 1, 5 do if L0[i] then L[#L + 1] = L0[i] end end
  local n = #L; local w = floor((W - (n - 1)) / n); local x = 1
  for i, b in ipairs(L) do local x2 = i == n and W or x + w - 1; btn(t, x, 17, x2, 19, b[1], b[2] or colors.blue, colors.white, b[3]); x = x2 + 2 end
end
local function important(k, label, bg, fn) return { armed(k) and "TAP AGAIN" or label, armed(k) and colors.orange or bg, function() if arm(k) then fn() end end } end
local function back(to) return { "BACK", colors.gray, function() U.scr = to; U.pg = 0; U.ent = nil end } end
local function wrap(s, w, n)      -- a long sentence on n lines
  local L, l = {}, ""; for x in tostring(s):gmatch("%S+") do if #l + #x + 1 > w and l ~= "" then L[#L + 1] = l; l = x else l = l == "" and x or l .. " " .. x end end; L[#L + 1] = l
  if n and #L > n then L[n] = L[n]:sub(1, w - 2) .. ".."; for i = n + 1, #L do L[i] = nil end end; return L
end
local function pager(t, n, per, y) local pages = max(1, math.ceil(n / per)); U.pg = clamp(U.pg, 0, pages - 1); if pages > 1 then
  tx(t, 40, y, fmt("%d/%d", U.pg + 1, pages), colors.lightGray); btn(t, 44, y, 46, y, "\30", colors.gray, nil, function() U.pg = max(0, U.pg - 1) end); btn(t, 48, y, 50, y, "\31", colors.gray, nil, function() U.pg = U.pg + 1 end) end end

-- ---------------------------------------------------------------- what is it doing ---
local function flying() return M.phase ~= "PARKED" end
function U.status()
  local ph = M.phase
  if not M.booted then return "STARTING", colors.lightGray end
  if ph == "PARKED" then if M.stay then return "STOP: FLIES ON SOON", colors.cyan end; if M.refused then return "NOT READY", colors.red end; return "PARKED", colors.lightGray end
  if ph == "EMERG" then return "FORCED LANDING", colors.red end
  if ph == "TAKEOFF" then return X.lift and "LIFT-OFF" or "RUN-UP", colors.cyan end
  if ph == "TUNE" then return "FIRST FLIGHT: TEST MOVEMENTS", colors.purple end
  if ph == "TAXI" then return "TAXIING", colors.cyan end
  if ph == "SETTLE" then return M.done and "STOPPING" or "TOUCHDOWN", colors.lime end
  if M.mode == "STICK" then return "STICK: YOU FLY", colors.orange end
  if M.mode == "MAN" and M.phase == "AIR" then return "MANUAL: YOU FLY", colors.orange end
  if M.mode == "RWY" and M.phase == "AIR" then return ({ OUT = "CLIMBING OUT", JOIN = "TO THE FINAL", ROLL = "ROLLING OUT" })[M.leg] or "LANDING ON THE RUNWAY", colors.cyan end
  local q = H.link and H.link.Q; if q and (q.why or q.stop) and M.mode == "GOTO" then return "WAITING FOR TRAFFIC", colors.orange end
  if M.mode == "CIRCLE" then return "CIRCLING", colors.purple end
  if M.mode == "VEL" then return "HEADING MODE", colors.cyan end
  if M.mode == "GOTO" then local n = M.tname and M.tname ~= "HERE" and " " .. M.tname or ""
    if M.leg == "DESCEND" then return "LANDING" .. (M.tname == "HERE" and " HERE" or n), colors.lime end
    if M.leg == "CLIMB" then return "CLIMBING, THEN" .. (n ~= "" and n or " ON THE WAY"), colors.cyan end
    return "EN ROUTE" .. (n ~= "" and " TO" .. n or ""), colors.cyan end
  return "HOVERING", colors.lime
end
function U.alert()      -- what stays wrong is said as long as it is wrong
  if H.bad then return "NOT CONNECTED: " .. table.concat(H.bad, ", ") end
  if H.deadList and #H.deadList > 0 then return "ENGINE FAILED: " .. table.concat(H.deadList, ", ") end
  if X.fadeOn and flying() then return "POWER IS FADING: LANDING" end
  local f = S.fuel; if f and f.endur and f.endur < 300 then return fmt("FUEL FOR %d MIN ONLY", floor(H.rt(f.endur) / 60)) end
  if flying() and (S.short or 0) > 0.08 * S.grav then return "FULL POWER: NOT ENOUGH LIFT" end
  local l = H.lineY(); if l and M.phase == "AIR" and S.y < l - 1 and M.mode ~= "GOTO" and not (H.HM and H.HM.map and not H.HM.sU) then return "BELOW THE TERRAIN LINE" end
  if H.HM and H.HM.zNow and M.phase == "AIR" then return "IN NO-FLY ZONE " .. H.HM.zNow end
  if H.HM and H.HM.hill then return H.HM.hillZ and "NO-FLY ZONE AHEAD: TURN OR STOP" or "HILL AHEAD: CLIMB OR STOP" end
  if H.link and H.link.Q.alert then return H.link.Q.alert end
end
local function maxPower() local m = 0; for _, o in ipairs(H.A) do m = max(m, abs(o.f or 0)) end; for _, o in ipairs(H.SLOW) do m = max(m, abs(o.f or 0)) end; return m end
local function preflight() if not U.chkT or now() - U.chkT > 5 then U.chkT = now(); local ok, r = pcall(H.check); U.chk = ok and r or { ok = false, why = tostring(r), warn = {} } end; return U.chk end

-- ---------------------------------------------------------------- type something in (name, numbers) ---
-- list of fields { label, "num" | "name", value }, then done(values)
function U.ask(title, F, done) U.back = U.scr; U.ent = { title = title, F = F, i = 1, done = done }; U.scr = "entry" end
function U.key(c)
  local e = U.ent; local f = e and e.F[e.i]; if not f then return end; f.v = f.v or ""
  if c == "DEL" then f.v = f.v:sub(1, -2) elseif c == "-" and f.kind == "num" then f.v = f.v:sub(1, 1) == "-" and f.v:sub(2) or "-" .. f.v
  elseif #f.v < (f.max or f.kind == "num" and 8 or 10) and (f.kind == "num" and c:match("^%d$") or f.kind == "name" and c:match("^[%w_]$")) then f.v = f.v .. c:upper() end
end
function U.enter()
  local e = U.ent; if not e then return end; local f = e.F[e.i]
  if not f.opt and ((f.v or "") == "" or f.kind == "num" and not tonumber(f.v)) then return toast("TYPE " .. f.label .. " FIRST", true) end
  if e.i < #e.F then e.i = e.i + 1; return end
  for i, q in ipairs(e.F) do if not q.opt and ((q.v or "") == "" or q.kind == "num" and not tonumber(q.v)) then e.i = i; return toast("TYPE " .. q.label .. " FIRST", true) end end
  local v = {}; for i, q in ipairs(e.F) do v[i] = q.kind == "num" and tonumber(q.v) or q.kind ~= "num" and q.v or nil end
  U.ent = nil; U.scr = U.back; e.done(v)
end
local SC = {}
function SC.entry(t)
  local e = U.ent; if not e then U.scr = nil; return end
  tx(t, 2, 3, e.title, colors.cyan)
  for i, f in ipairs(e.F) do local y = 3 + i; local on = i == e.i; tx(t, 2, y, f.label .. (f.opt and " (or empty)" or ""), colors.lightGray); tx(t, 24, y, ((f.v or "") .. (on and "_" or "") .. (" "):rep(12)):sub(1, 12), colors.white, on and colors.blue or colors.gray)
    U.hits[#U.hits + 1] = { 2, y, 36, y, function() e.i = i end, f.label } end
  local num = e.F[e.i].kind == "num"
  local rows = num and { "123", "456", "789", "-0" } or { "1234567890", "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM_" }
  for r, s in ipairs(rows) do for c = 1, #s do local ch = s:sub(c, c); local w = num and 6 or 4; local x = 2 + (c - 1) * (w + 1); local y = 6 + r * 2; btn(t, x, y, x + w - 1, y, ch, colors.gray, nil, function() U.key(ch) end) end end
  bottom(t, { { "CANCEL", colors.gray, function() U.scr = U.back; U.ent = nil end }, { "DELETE", colors.blue, function() U.key("DEL") end }, { e.i < #e.F and "NEXT" or "DONE", colors.green, U.enter } })
end

-- ---------------------------------------------------------------- FLY ---
local function mapLine() local h = H.HM; if not h then return nil end; local ok, l, bad = pcall(h.say); if ok then return l, bad end end      -- what the terrain map says, nil without one
local function goFree(x, z, name) if flying() then cmd(fmt("goto %.1f %.1f", x, z)) else cmd(fmt("goto %.1f %.1f", x, z)) end; if name then toast("GOING TO " .. name) end; U.tab = "fly"; U.scr = nil end
function U.adjust(what, d)
  if what == "alt" then
    local y = round(M.mode == "GOTO" and M.cy or M.hy or S.y) + d; if M.phase ~= "AIR" then return toast("NOT FLYING", true) end; if not H.ground() and M.y0 and y < M.y0 + 4 then if arm("low") then cmd("alt " .. y .. " force"); arm("low") else toast("AS LOW AS THE START. GROUND HERE UNKNOWN: TAP AGAIN", true) end else cmd("alt " .. y) end
  elseif what == "spd" then local top = X.lim.speed; local v = clamp((M.vsel or top) + d, 1, top); if v >= top then cmd("spd") else cmd("spd " .. v) end
  else if M.phase ~= "AIR" then return toast("NOT FLYING", true) end; cmd("hdg " .. (round((M.mode == "VEL" and M.vh or M.hh or S.hdg) / 5) * 5 + d) % 360) end
end
function U.row(t, y, label, val, a, b, what)
  tx(t, 27, y, label, colors.lightGray); btn(t, 32, y, 34, y, "--", colors.blue, nil, function() U.adjust(what, -b) end); btn(t, 36, y, 37, y, "-", colors.blue, nil, function() U.adjust(what, -a) end)
  tx(t, 38, y, ((" "):rep(floor((7 - #val) / 2)) .. val .. "       "):sub(1, 7), colors.cyan, colors.gray); btn(t, 45, y, 46, y, "+", colors.blue, nil, function() U.adjust(what, a) end); btn(t, 48, y, 50, y, "++", colors.blue, nil, function() U.adjust(what, b) end)
end
function U.gauges(t)
  local function g(y, l, v, c) tx(t, 2, y, l, colors.lightGray); tx(t, 11, y, v, c or colors.white) end
  g(5, "ALTITUDE", fmt("Y %d", round(S.y - X.gear))); g(6, "V/S", fmt("%+.1f m/s", S.vy), S.vy < -3 and colors.orange or nil)
  g(7, "SPEED", fmt("%.1f m/s", S.gs)); g(8, "HEADING", fmt("%03d %s", round(S.hdg) % 360, compass(S.hdg)))
  local p = maxPower(); g(9, "POWER", ""); bar(t, 11, 9, 10, p, p > 0.92 and colors.red or p > 0.8 and colors.orange or colors.lime); tx(t, 22, 9, fmt("%d%%", round(p * 100)), colors.white)
  local f = S.fuel; if f and f.frac then g(10, "FUEL", ""); bar(t, 11, 10, 10, f.frac, f.frac < 0.15 and colors.red or colors.lime); tx(t, 22, 10, f.endur and clock(H.rt(f.endur)) or fmt("%d%%", round(f.frac * 100))) end
  if M.mode == "GOTO" and M.tx and flying() then local d = dist(M.tx, M.tz); g(11, "TO GO", km(d) .. (S.gs > 1 and d > 15 and ", " .. clock(H.rt(d / S.gs)) or ""), colors.cyan)
  elseif H.pads.HOME then g(11, "HOME", dist(H.pads.HOME.x, H.pads.HOME.z) < 3 and "HERE" or km(dist(H.pads.HOME.x, H.pads.HOME.z)) .. " " .. compass(dirTo(H.pads.HOME.x, H.pads.HOME.z))) end
  if S.tilt > 12 then g(12, "TILT", fmt("%d deg", round(S.tilt)), S.tilt > 30 and colors.red or colors.orange) end
  local l, bad = mapLine(); if l then tx(t, 2, 13, l:sub(1, 24), bad and colors.orange or colors.lime) end
end
function U.kit()      -- the pages of the voice and of the head-up display are made for the plane's screen
  local function b(t, x1, y1, x2, y2, l, bg, fg, fn) btn(t, x1, y1, x2, y2, l, bg, fg, function() local s = fn(); if type(s) == "string" then toast(s) end end) end
  return { tx = tx, btn = b, EZ = {}, bottom = function(t, L) local o = {}; for i, q in ipairs(L) do o[i] = q[1] == "BACK" and { "BACK", colors.gray, function() U.scr = "more" end } or { q[1], q[2], function() local s = q[4](); if type(s) == "string" then toast(s) end end } end; bottom(t, o) end }
end
function SC.voice(t) local v = H.parts and H.parts.parts.voice; if not v then U.scr = "more"; return SC.more(t) end; v.page(t, U.kit()) end
function SC.hud(t) local v = H.parts and H.parts.parts.hud; if not v then U.scr = "more"; return SC.more(t) end; v.page(t, U.kit()) end
function SC.more(t)
  local p = H.parts and H.parts.parts or {}; tx(t, 2, 3, "MORE", colors.cyan)
  local function row(y, l, s, to, on) btn(t, 2, y, 22, y + 1, l, on and colors.blue or colors.gray, nil, function() if on then U.scr = to; U.pg = 0 else toast(l .. " IS NOT INSTALLED", true) end end); tx(t, 25, y, s, colors.lightGray) end
  row(5, "VOICE", p.voice and p.voice.status() or "NOT INSTALLED", "voice", p.voice); row(8, "HEAD-UP DISPLAY", p.hud and p.hud.status() or "NOT INSTALLED", "hud", p.hud)
  row(11, "LOGBOOK", H.parts and fmt(#H.parts.log() == 1 and "%d FLIGHT" or "%d FLIGHTS", #H.parts.log()) or "NOT INSTALLED", "book", H.parts); local n = 0; for _, q in ipairs(H.OV) do if H.ov(q[1]) then n = n + 1 end end; row(14, "OVERRIDE", C.ov and C.ov.on and fmt("ON: %d OF %d FREE", n, #H.OV) or "OFF", "over", true)
  bottom(t, { back() })
end
function SC.book(t)      -- the last flights, newest first
  local L = H.parts.log(); tx(t, 2, 3, "LOGBOOK", colors.cyan); pager(t, #L, 5, 3); if #L == 0 then tx(t, 2, 5, "No flights yet.", colors.lightGray) end
  for i = 1, 5 do local e = L[#L - U.pg * 5 - i + 1]; if e then local y = 3 + i * 2; tx(t, 2, y, fmt("%s > %s", tostring(e.from), tostring(e.to)):sub(1, 32), colors.white); tx(t, 35, y, e.bad and "FAULT" or e.v and fmt("DOWN %.1f m/s", e.v) or "", (e.bad or e.v and e.v > 2.5) and colors.orange or colors.lime)
    tx(t, 4, y + 1, fmt("%s in %s, up to %d m/s", km(e.d or 0), clock(C.gt and e.t or e.r), e.top or 0), colors.lightGray) end end
  bottom(t, { back("more") })
end
function SC.over(t)      -- the switch, and what it may change: red = free, green = stays safe
  local on = C.ov and C.ov.on; tx(t, 2, 3, "OVERRIDE", colors.cyan)
  btn(t, 14, 3, 50, 4, on and "ON: YOU ARE RESPONSIBLE" or armed("ov") and "IT CAN CRASH. TAP AGAIN" or "OFF", on and colors.red or armed("ov") and colors.orange or colors.gray, nil, function() if on then cmd("override off") elseif arm("ov") then cmd("override on") end end); U.hits[#U.hits][6] = "OVERRIDE SWITCH"
  for i, q in ipairs(H.OV) do local x, y = i > 4 and 27 or 2, 4 + ((i - 1) % 4 + 1) * 2; local safe = C.ov and C.ov.safe and C.ov.safe[q[1]]
    btn(t, x, y, x + 23, y, q[2] .. (safe and ": SAFE" or ": FREE"), safe and colors.green or on and colors.red or colors.gray, nil, function() cmd("override " .. q[1] .. (safe and " on" or " off")) end); U.hits[#U.hits][6] = q[2] end
  btn(t, 27, 12, 37, 12, "ALL FREE", colors.blue, nil, function() cmd("override all") end); btn(t, 39, 12, 50, 12, "ALL SAFE", colors.blue, nil, function() cmd("override none") end)
  for i, l in ipairs(wrap("On and FREE: a refusal becomes a warning, the same order again does it. Values may leave the safe range. SAFE: stays as it is.", 48)) do tx(t, 2, 13 + i, l, colors.lightGray) end
  bottom(t, { back("more") })
end
function SC.fly(t)
  U.gauges(t)
  if M.phase == "TAXI" then local g = M.tx1 or {}; tx(t, 27, 5, "TAXIING", colors.cyan); tx(t, 27, 6, g.name and ("TO " .. g.name):sub(1, 24) or "", colors.white); if g.x then tx(t, 27, 7, km(dist(g.x, g.z)) .. " TO GO") end
    for i, s in ipairs(wrap("Look ahead: it rolls in a straight line and sees no houses.", 24)) do tx(t, 27, 8 + i, s, colors.orange) end; bottom(t, { { "STOP", colors.red, function() cmd("abort") end } }); return end
  if M.stay then local w = M.route[M.stay.i] or {}; tx(t, 27, 5, "NEXT: " .. tostring(w.name or "WAYPOINT"):sub(1, 18), colors.cyan); tx(t, 27, 6, "TAKES OFF IN " .. clock(H.rt(max(0, M.stay.t - S.t))), colors.white)
    for i, s in ipairs(wrap("Keep away from the engines.", 24)) do tx(t, 27, 7 + i, s, colors.orange) end; bottom(t, { { "DON'T GO", colors.red, function() cmd("stay off") end }, important("sgo", "GO NOW", colors.green, function() cmd("stay go") end) }); return end
  if not flying() then
    local r = preflight(); tx(t, 27, 4, "PREFLIGHT CHECK", colors.lightGray)
    local L = wrap(M.refused or r.why or r.warn[1] or "ALL GOOD. READY FOR TAKEOFF.", 24, 8); local c = (M.refused or r.why) and colors.red or r.warn[1] and colors.orange or colors.lime
    for i, s in ipairs(L) do tx(t, 27, 4 + i, s, c) end
    if r.TW then tx(t, 27, 13, fmt("LIFT %d%% OF ITS WEIGHT", round(r.TW * 100)), r.TW < 1.15 and colors.orange or colors.lightGray) end
    if (not K.tuned or H.old()) and r.ok then tx(t, 2, 14, K.tuned and "NEW VERSION: SMALL TEST" or "FIRST FLIGHT: SMALL TEST", colors.purple); tx(t, 2, 15, "MOVEMENTS AFTER LIFT-OFF", colors.purple) end
    bottom(t, { important("to", "TAKE OFF", r.ok and colors.green or colors.gray, function() M.manG = nil; cmd("takeoff"); U.chkT = nil end), not X.ship and K.tuned and { M.manG and "MANUAL ON" or "MANUAL", M.manG and colors.green or colors.gray, function() cmd(M.manG and "man off" or "man on"); toast(M.manG and "HOLD S TO TAKE OFF" or "MANUAL OFF") end } or nil, { "GO TO..", colors.blue, function() U.tab = "places"; U.scr = nil end } }); return
  end
  U.row(t, 5, "ALT", fmt("Y%d", round((M.mode == "GOTO" and M.cy or M.hy or S.y) - X.gear)), 1, 10, "alt"); U.row(t, 7, "SPD", M.vsel and fmt("%g", M.vsel) or "AUTO", 1, 4, "spd")
  if X.noYaw then tx(t, 27, 9, "HDG  CANNOT TURN", colors.lightGray) else U.row(t, 9, "HDG", fmt("%03d", round(M.mode == "VEL" and M.vh or M.hh or S.hdg) % 360), 5, 45, "hdg") end
  local air = M.phase == "AIR"
  if air then btn(t, 27, 11, 38, 11, "FLY HEADING", M.mode == "VEL" and colors.cyan or colors.blue, nil, function() cmd(fmt("spd %g go", M.vsel or max(2, floor(X.lim.speed / 2)))) end)
    btn(t, 40, 11, 50, 11, "CIRCLE", M.mode == "CIRCLE" and colors.cyan or colors.blue, nil, function() cmd("circle 30") end)
    if not X.ship then btn(t, 27, 15, 38, 15, "MANUAL", colors.blue, nil, function() if not cmd("man on") then U.scr = "man" end end) end
    btn(t, 27, 13, 38, 13, "STICK", M.mode == "STICK" and colors.cyan or colors.blue, nil, function() if not cmd("stick on") then U.scr = "stick" end end)
    btn(t, 40, 13, 50, 13, "GO TO..", colors.blue, nil, function() U.tab = "places" end) end
  if M.phase == "TUNE" then tx(t, 27, 12, "ABOUT 30 SECONDS.", colors.purple); tx(t, 27, 13, "HOVER STOPS THEM.", colors.purple) end
  if M.phase == "EMERG" or M.phase == "SETTLE" then return end
  if M.phase == "TAKEOFF" then bottom(t, { X.lift and { "WAIT: LIFTING OFF", colors.gray, function() toast("THE BUTTONS COME AFTER LIFT-OFF") end } or { "STOP TAKEOFF", colors.red, function() cmd("abort") end } }); return end
  if M.mode == "GOTO" and M.leg == "DESCEND" then bottom(t, { { "GO AROUND", colors.orange, function() cmd("abort") end }, { "HOVER", colors.blue, function() cmd("hover") end } }); return end
  bottom(t, { { "HOVER", M.mode == "HOLD" and air and colors.green or colors.blue, function() cmd("hover") end }, important("land", "LAND HERE", colors.blue, function() cmd("land") end), { "HOME", colors.blue, function() cmd("home") end } })
end
-- stick: every tap adds half; the opposite button takes it away. Nobody touches it for 20 s: it hovers. Keyboard W A S D, SPACE / SHIFT, Q / E: held down
function U.push(k, d) if M.mode ~= "STICK" then return end; local s = M.stick; local v = clamp((s[k] or 0) + d, -1, 1); if s[k] * d < 0 then v = 0 end; U.stk = U.stk or {}; U.stk[k] = v; U.stkT = now(); U.sendStick() end
function U.sendStick() local s = U.stk or {}; H.cmd(fmt("stick %.2f %.2f %.2f %.2f", s.f or 0, s.r or 0, s.u or 0, s.y or 0)) end
function SC.stick(t)
  if M.mode ~= "STICK" then U.scr = nil; U.stk = nil; return SC.fly(t) end
  local s = M.stick; local function b(x, y, l, k, d) local v = (s[k] or 0) * d; btn(t, x, y, x + 9, y + 2, l .. (v > 0 and fmt(" %d", round(v * 100)) or ""), v > 0 and colors.cyan or colors.blue, nil, function() U.push(k, d * 0.5) end) end
  b(8, 3, "AHEAD", "f", 1); b(2, 7, "LEFT", "r", -1); b(14, 7, "RIGHT", "r", 1); b(8, 11, "BACK", "f", -1)
  b(29, 3, "UP", "u", 1); b(29, 11, "DOWN", "u", -1); if not X.noYaw then b(27, 7, "TURN L", "y", 1); b(39, 7, "TURN R", "y", -1) end
  tx(t, 41, 3, fmt("Y %d", round(S.y - X.gear))); tx(t, 41, 4, fmt("%.1f m/s", S.gs)); tx(t, 41, 5, fmt("%03d %s", round(S.hdg) % 360, compass(S.hdg)))
  tx(t, 2, 15, "KEYS: W A S D, SPACE, SHIFT, Q E", colors.lightGray)
  bottom(t, { { "STOP", colors.red, function() U.stk = {}; U.sendStick() end }, important("land", "LAND HERE", colors.blue, function() cmd("stick off"); cmd("land"); U.scr = nil end), { "STICK OFF", colors.green, function() cmd("stick off"); U.scr = nil end } })
end

-- MANUAL: the keys do the flying; the buttons change what is set by a step
function SC.man(t)
  if M.mode ~= "MAN" then U.scr = nil; return SC.fly(t) end; local s = M.man
  tx(t, 2, 4, "SPEED", colors.lightGray); tx(t, 9, 4, fmt("%.0f m/s", S.gs), colors.white); tx(t, 18, 4, fmt("set %.0f", s.sp), colors.cyan)
  tx(t, 2, 6, "HEIGHT", colors.lightGray); tx(t, 9, 6, fmt("Y %d", round(S.y - X.gear)), colors.white); tx(t, 18, 6, M.hy and "holds" or fmt("%+.1f m/s", S.vy), colors.cyan)
  tx(t, 2, 8, "NOSE", colors.lightGray); tx(t, 9, 8, fmt("%03d %s", round(S.hdg) % 360, compass(S.hdg)), colors.white); tx(t, 18, 8, fmt("set %03d", round(s.hd) % 360), colors.cyan)
  if X.wing then local w = S.wb or 0; tx(t, 2, 10, w > 0.9 and "THE WINGS CARRY IT" or w > 0.05 and fmt("WINGS CARRY %d%%", round(w * 100)) or "HOVERS ON ITS ENGINES", w > 0.9 and colors.lime or colors.yellow) end
  for i, q in ipairs({ { "S / W", "up / down" }, { "A / D", "turn left / right" }, { "R / F", "faster / slower" }, { "SPACE", "stop" } }) do tx(t, 2, 11 + i, q[1], colors.orange); tx(t, 9, 11 + i, q[2], colors.white) end
  local function b(x, y, l, c) btn(t, x, y, x + 10, y + 2, l, colors.blue, nil, function() cmd(c) end) end
  b(28, 3, "FASTER", "man spd 2"); b(40, 3, "SLOWER", "man spd -2"); if not X.noYaw then b(28, 7, "LEFT 10", "man turn -10"); b(40, 7, "RIGHT 10", "man turn 10") end; b(28, 11, "UP 5", "man up 5"); b(40, 11, "DOWN 5", "man up -5")
  bottom(t, { { "MANUAL ON", colors.green, function() cmd("man off"); U.scr = nil end }, { "HOVER", colors.blue, function() M.man.sp = 0; M.mtrip = nil end }, important("land", "LAND HERE", colors.blue, function() M.mtrip = nil; cmd("land"); U.scr = nil end) })
end

-- ---------------------------------------------------------------- MAP ---
local ZOOM = { 1, 2, 4, 8, 16, 32, 64, 128 }      -- metres per column (a row is 1.5 columns high)
-- which squares of the map lie in a zone: worked out once for each place, zoom and list
local function zoneCells(m, ox, oz)
  local HM = H.HM; local L = HM and HM.zL0 or {}; if #L == 0 then U.zc = nil; return {} end; local i0, k0 = floor(ox / m + 0.5), floor(oz / (m * 1.5) + 0.5); local key = m .. "," .. i0 .. "," .. k0 .. "," .. tostring(HM.zA); if U.zc and U.zc.key == key then return U.zc end
  local o = { key = key }; local function on(q, x, z) if q.r then return (x - q.x) ^ 2 + (z - q.z) ^ 2 <= q.r * q.r end; local P, i = q.p, false; local a = P[#P]; for _, w in ipairs(P) do if (w[2] > z) ~= (a[2] > z) and x < (a[1] - w[1]) * (z - w[2]) / (a[2] - w[2]) + w[1] then i = not i end; a = w end; return i end
  for _, q in ipairs(L) do local ax, bx, az, bz = 1e9, -1e9, 1e9, -1e9; if q.r then ax, bx, az, bz = q.x - q.r, q.x + q.r, q.z - q.r, q.z + q.r else for _, w in ipairs(q.p) do ax, bx, az, bz = min(ax, w[1]), max(bx, w[1]), min(az, w[2]), max(bz, w[2]) end end
    local c = q.off and colors.lightGray or colors.red; local any
    for y = 4, 15 do local z = (k0 + y - 9) * m * 1.5; if z >= az - m * 0.75 and z <= bz + m * 0.75 then for x = 1, W do local X1 = (i0 + x - 26) * m; if X1 >= ax - m and X1 <= bx + m and on(q, X1, z) then any = true; local k = y * 64 + x; if o[k] ~= colors.red then o[k] = c end end end end end
    local cx, cz = (ax + bx) / 2, (az + bz) / 2; local x, y = 26 + round(cx / m) - i0, 9 + round(cz / (m * 1.5)) - k0; if x >= 1 and x <= W and y >= 4 and y <= 15 then if not any then o[y * 64 + x] = c end; o[#o + 1] = { x, y, q.n, c } end end
  U.zc = o; return o end
function SC.map(t)
  local m = ZOOM[U.zoom]; local x0, x1, y0, y1 = 1, W, 3, 15; local cx, cy = 26, 9; local ox, oz = U.mx or S.x, U.mz or S.z
  local function at(x, z) return cx + round((x - ox) / m), cy + round((z - oz) / (m * 1.5)) end
  local function put(x, y, s, c) if y >= y0 and y <= y1 and x >= x0 and x <= x1 then tx(t, x, y, s, c) end end
  local function line(ax, az, bx, bz, ch, c) local d = sqrt((bx - ax) ^ 2 + (bz - az) ^ 2); local n = clamp(floor(d / (m * 2)), 1, 60); for i = 0, n do local x, y = at(ax + (bx - ax) * i / n, az + (bz - az) * i / n); put(x, y, ch, c) end end
  for gx = -2, 2 do for gy = -1, 1 do put(cx + gx * 10, cy + gy * 5, "+", colors.gray) end end
  local Zc = zoneCells(m, ox, oz); for y = 4, 15 do local x = 1; while x <= W do local c = Zc[y * 64 + x]; if c then local n = 1; while x + n <= W and Zc[y * 64 + x + n] == c do n = n + 1 end; put(x, y, ("\127"):rep(n), c); x = x + n else x = x + 1 end end end
  for _, q in ipairs(Zc) do put(clamp(q[1] - floor(#q[3] / 2), 1, max(1, W - #q[3])), q[2], q[3], q[4]) end
  local D = U.zd; if D then for i, w in ipairs(D) do local a = D[i - 1] or #D > 2 and D[#D]; if a then line(a[1], a[2], w[1], w[2], "\183", colors.yellow) end end; for i, w in ipairs(D) do local x, y = at(w[1], w[2]); put(x, y, tostring(i), colors.yellow) end end
  if flying() and M.mode == "GOTO" and M.tx then local x, z = S.x, S.z; for _, q in ipairs(M.via or {}) do line(x, z, q.x, q.z, "\183", colors.cyan); x, z = q.x, q.z end; line(x, z, M.tx, M.tz, "\183", colors.cyan) end
  local R = M.route; for i = 1, #R do if i > 1 then line(R[i - 1].x, R[i - 1].z, R[i].x, R[i].z, "\183", colors.lightGray) end end
  if M.mode == "CIRCLE" and M.R then for i = 0, 23 do local a = i * math.pi / 12; local x, y = at(M.tx + M.R * math.cos(a), M.tz + M.R * math.sin(a)); put(x, y, "\183", colors.purple) end end
  for i, w in ipairs(R) do local x, y = at(w.x, w.z); put(x, y, tostring(i), colors.lightBlue) end
  for n, p in pairs(H.pads) do local x, y = at(p.x, p.z); put(x, y, "H", colors.lime); put(x + 1, y, n:sub(1, 8), colors.lightGray) end
  if U.sel then local x, y = at(U.sel.x, U.sel.z); put(x, y, "X", colors.orange) end
  local function arrow(h) return ({ "\24", "\24", "\26", "\25", "\25", "\25", "\27", "\24" })[floor(((h or 0) + 22.5) / 45) % 8 + 1] end
  if H.link then for _, o in ipairs(H.link.others()) do if o.x and o.on then local x, y = at(o.x, o.z); put(x, y, o.gnd and "\7" or arrow(o.hdg), colors.orange); put(x + 1, y, o.name:sub(1, 8), o.gnd and colors.lightGray or colors.orange) end end end
  local x, y = at(S.x, S.z); put(x, y, arrow(S.hdg), colors.yellow)
  U.hits[#U.hits + 1] = { x0, y0, x1, y1, function(px, py) local q = { x = round(ox + (px - cx) * m), z = round(oz + (py - cy) * m * 1.5) }; if not D then U.sel = q; return end; if #D >= 40 then return toast("40 CORNERS ARE THE MOST", true) end; if not U.mx then U.mx, U.mz = ox, oz end; D[#D + 1] = { q.x, q.z } end, "map" }
  tx(t, 1, 3, "N\24", colors.white); btn(t, 5, 3, 7, 3, "-", colors.blue, nil, function() U.zoom = min(#ZOOM, U.zoom + 1) end); btn(t, 9, 3, 11, 3, "+", colors.blue, nil, function() U.zoom = max(1, U.zoom - 1) end); tx(t, 13, 3, km(m * 10) .. " = +..+", colors.lightGray)
  if D then local n = #D; tx(t, 1, 16, n == 0 and "TAP THE CORNERS OF THE ZONE, ONE AFTER ANOTHER" or n < 3 and fmt("CORNER %d. %d MORE AT LEAST", n, 3 - n) or fmt("%d CORNERS. MORE, OR SAVE", n), colors.yellow)
    bottom(t, { { "CANCEL", colors.gray, function() U.zd = nil; U.scr = "zones" end }, { "UNDO", n > 0 and colors.blue or colors.gray, function() D[#D] = nil end }, { "MOVE MAP", n > 0 and colors.blue or colors.gray, function() if D[#D] then U.mx, U.mz = D[#D][1], D[#D][2] end end }, { "SAVE", n > 2 and colors.green or colors.gray, function() if #D < 3 then return toast("A ZONE NEEDS 3 CORNERS OR MORE", true) end; U.saveZone({ p = D }) end } }); return end
  if H.HM then btn(t, 30, 3, 41, 3, "NO-FLY ZONES", colors.blue, nil, function() U.scr = "zones"; U.pg = 0 end) end
  if U.mx or U.sel then btn(t, 43, 3, 50, 3, "CENTRE", colors.blue, nil, function() U.mx, U.mz, U.sel = nil, nil, nil end) end
  local s = U.sel; if s then tx(t, 1, 16, fmt("X %d  Z %d  %s %s ", s.x, s.z, km(dist(s.x, s.z)), compass(dirTo(s.x, s.z))), colors.orange)
    bottom(t, { important("go", "FLY THERE", colors.green, function() goFree(s.x, s.z) end), { "+ WAYPOINT", colors.blue, function() cmd(fmt("wp add %d %d", s.x, s.z)); toast("WAYPOINT " .. #M.route .. " ADDED"); U.sel = nil end },
      { "SAVE PLACE", colors.blue, function() U.ask("SAVE THIS PLACE", { { label = "NAME", kind = "name" } }, function(v) cmd(fmt("pad save %s %d %d", v[1], s.x, s.z)) end) end }, { "MOVE MAP", colors.gray, function() U.mx, U.mz = s.x, s.z end } })
  else bottom(t, { { #R > 0 and fmt("ROUTE (%d)", #R) or "TAP THE MAP TO PICK A SPOT", #R > 0 and colors.blue or colors.gray, function() if #R > 0 then U.scr = "route" end end } }) end
end

-- ---------------------------------------------------------------- NO-FLY ZONES ---
local function putZone(q, old) local s, ok = H.HM.zPut(q, old); toast(s, not ok or s:find("CROSS", 1, true) ~= nil); return ok end
function U.saveZone(q)      -- its name and how high it reaches, then into the list
  U.ask("THIS NO-FLY ZONE (NO Y: ANY HEIGHT)", { { label = "NAME", kind = "name", max = 8, opt = true }, { label = "UP TO Y", kind = "num", opt = true } }, function(v) q.n, q.top = v[1], v[2]; if putZone(q) then U.zd = nil; U.scr = "zones" end end) end
function SC.zones(t)
  local HM = H.HM; local L = HM.zL0; tx(t, 2, 3, #L == 0 and "NO NO-FLY ZONES" or fmt("NO-FLY ZONES (%d)", #L), colors.cyan); local all = #L; L = U.find(t, "zones", L); pager(t, #L, 5, 3)
  if all == 0 then for i, s in ipairs(wrap("Places it must not fly into, turrets for example. It goes round them by itself and stops in front of them. A circle, or an area whose corners you tap on the map.", 48)) do tx(t, 2, 4 + i, s, colors.lightGray) end end
  for i = 1, 5 do local q = L[U.pg * 5 + i]; if q then local y = 3 + i * 2; local x, z = q.x, q.z; if q.p then x, z = 0, 0; for _, w in ipairs(q.p) do x, z = x + w[1] / #q.p, z + w[2] / #q.p end end; local k = "z" .. q.n
    btn(t, 2, y, 29, y, "", colors.gray, nil, function() U.mx, U.mz = round(x), round(z); U.sel = nil; U.zd = nil; U.scr = nil; U.tab = "map"; local r = q.r or 0; for _, w in ipairs(q.p or {}) do r = max(r, sqrt((w[1] - x) ^ 2 + (w[2] - z) ^ 2)) end; for j, m in ipairs(ZOOM) do U.zoom = j; if r < m * 9 then break end end end); U.hits[#U.hits][6] = "zone " .. q.n
    tx(t, 3, y, q.n, q.off and colors.lightGray or colors.red, colors.gray); tx(t, 12, y, (km(dist(x, z)) .. " " .. compass(dirTo(x, z)) .. (q.top and " <Y" .. q.top or "")):sub(1, 17), colors.white, colors.gray)
    btn(t, 31, y, 34, y, q.off and "OFF" or "ON", q.off and colors.gray or colors.green, nil, function() cmd("zone " .. q.n .. (q.off and " on" or " off")) end); U.hits[#U.hits][6] = k .. " on"
    btn(t, 36, y, 41, y, "CHANGE", colors.blue, nil, function() local F = { { label = "NAME", kind = "name", max = 8, v = q.n }, { label = "UP TO Y", kind = "num", opt = true, v = q.top and tostring(q.top) or "" } }; if q.r then F[3] = { label = "RADIUS", kind = "num", v = tostring(q.r) } end; U.ask("ZONE " .. q.n .. " (NO Y: ANY HEIGHT)", F, function(v) putZone({ n = v[1], top = v[2], x = q.x, z = q.z, r = v[3] or q.r, p = q.p, off = q.off }, q.n) end) end); U.hits[#U.hits][6] = k .. " change"
    btn(t, 43, y, 50, y, armed(k) and "AGAIN" or "DELETE", armed(k) and colors.orange or colors.brown, nil, function() if arm(k) then cmd("zone " .. q.n .. " del") end end); U.hits[#U.hits][6] = armed(k) and "TAP AGAIN" or k .. " del" end end
  bottom(t, { { "MAP", colors.gray, function() U.scr = nil; U.tab = "map" end }, { "+ CIRCLE", colors.blue, function() local s = U.sel or { x = round(U.mx or S.x), z = round(U.mz or S.z) }
    U.ask("A ROUND NO-FLY ZONE (NO Y: ANY HEIGHT)", { { label = "MIDDLE X", kind = "num", v = tostring(s.x) }, { label = "MIDDLE Z", kind = "num", v = tostring(s.z) }, { label = "RADIUS", kind = "num" }, { label = "UP TO Y", kind = "num", opt = true } }, function(v) U.sel = nil; putZone({ x = v[1], z = v[2], r = v[3], top = v[4] }) end) end },
    { "+ CORNERS", colors.blue, function() U.zd = {}; U.sel = nil; U.scr = nil; U.tab = "map" end } })
end

-- ---------------------------------------------------------------- PLACES ---
-- the search bar of a list, in row 4: gives back what contains the typed letters, names that begin with them first. A tap opens the keys, on a
-- real keyboard one just types
function U.find(t, id, L)
  if U.fq and U.fq.id ~= id then U.fq = nil end
  local q = U.fq and U.fq.q or ""; U.fS = nil
  if #L < 2 and q == "" then return L end
  U.fS = id; local a, b = {}, {}
  for _, v in ipairs(L) do local i = tostring(v.n):upper():find(q, 1, true); if i == 1 then a[#a + 1] = v elseif i then b[#b + 1] = v end end
  if q == "" then a = L else for _, v in ipairs(b) do a[#a + 1] = v end end
  btn(t, 2, 4, 34, 4, "", colors.lightGray, nil, function() U.ask("SEARCH (EMPTY = SHOW ALL)", { { label = "NAME", kind = "name", opt = true, v = q } }, function(v) U.setFind(id, v[1] or "") end) end); U.hits[#U.hits][6] = "SEARCH"
  tx(t, 3, 4, q == "" and "SEARCH" or q .. "_", colors.black, colors.lightGray)
  if q ~= "" then local n = fmt("%d of %d", #a, #L); tx(t, 34 - #n, 4, n, #a == 0 and colors.red or colors.gray, colors.lightGray); btn(t, 36, 4, 41, 4, "X", colors.brown, nil, function() U.setFind(id, "") end); U.hits[#U.hits][6] = "END SEARCH"
    if #a == 0 then tx(t, 2, 6, "Nothing with " .. q .. ".", colors.lightGray) end end
  return a
end
function U.setFind(id, q) U.fq = q ~= "" and { id = id, q = q:upper():sub(1, 10) } or nil; U.pg = 0 end
function U.findKey(c)      -- a key while a list with a search bar is on the screen
  local q = U.fq and U.fq.id == U.fS and U.fq.q or ""
  if c == "DEL" then q = q:sub(1, -2) elseif c:match("^[%w_]$") then q = q .. c else return end
  U.setFind(U.fS, q)
end
local function rwLab(n) local r = tostring(n):match("/(.+)$") or n; local o = H.pads[n] and H.pads[n].len and H.opp(r); return o and r .. "/" .. o or r end      -- 09/27
function SC.places(t)
  local G, L = {}, {}; for n, p in pairs(H.pads) do local a = H.apt(n); if a then G[a] = true end end; for a in pairs(G) do G[a] = { n = a, d = 1e12, c = 0 }; L[#L + 1] = G[a] end      -- an airport is one line
  for n, p in pairs(H.pads) do local d = dist(p.x, p.z); local g = G[H.apt(n) or n]; if g then g.c = g.c + 1; if d < g.d then g.d, g.p = d, p end else L[#L + 1] = { n = n, p = p, d = d } end end
  table.sort(L, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.n < b.n end)
  tx(t, 2, 3, #L == 0 and "NO PLACES YET" or "PLACES AND AIRPORTS", colors.lightGray); local all = #L; L = U.find(t, "places", L); pager(t, #L, 5, 3)
  if all == 0 then for i, s in ipairs(wrap("Stand on the pad and tap SAVE SPOT, or type coordinates. HOME is saved by itself at the first takeoff.", 48)) do tx(t, 2, 5 + i, s, colors.lightGray) end end
  for i = 1, 5 do local q = L[U.pg * 5 + i]; if q then local y = 3 + i * 2; local on = (M.tname == q.n or M.apt == q.n) and M.mode == "GOTO" and flying(); local bg = on and colors.blue or colors.gray
    btn(t, 2, y, 34, y, "", bg, nil, function() if q.c then U.apt = q.n; U.pg = 0; U.scr = "apt" else U.place = q.n; U.plB = nil; U.scr = "place" end end); U.hits[#U.hits][6] = q.n
    tx(t, 3, y, (q.c and "\15 " or "\4 ") .. q.n, q.c and colors.cyan or colors.lime, bg); tx(t, 17, y, km(q.d) .. " " .. compass(dirTo(q.p.x, q.p.z)), colors.white, bg); if q.c then tx(t, 29, y, fmt("%d \16", q.c), colors.lightGray, bg) end
    if armed("p" .. q.n) then btn(t, 36, y, 50, y, "TAP AGAIN", colors.orange, nil, function() if arm("p" .. q.n) then U.landAt(q.n) end end) else btn(t, 36, y, 50, y, "FLY & LAND", colors.green, nil, function() arm("p" .. q.n) end) end end end
  bottom(t, { { "SAVE SPOT", colors.blue, function() local L = { { label = "NAME", kind = "name" } }; if H.rolls() and not flying() then L[2] = { label = "RUNWAY: LENGTH", kind = "num", opt = true } end      -- (at its beginning, nose along it)
      U.ask("SAVE WHERE IT STANDS NOW", L, function(v) cmd(v[2] and fmt("rwy %s save %g", v[1], v[2]) or "pad save " .. v[1]) end) end },
    { "TYPE X Z", colors.blue, function() U.ask("A NEW PLACE", { { label = "NAME", kind = "name" }, { label = "X", kind = "num" }, { label = "Z", kind = "num" }, { label = "GROUND Y", kind = "num", opt = true } }, function(v) cmd(fmt("pad save %s %g %g %s", v[1], v[2], v[3], v[4] and tostring(v[4]) or "")) end) end },
    { "+ AIRPORT", colors.blue, function() U.ask("A NEW AIRPORT", { { label = "NAME", kind = "name", max = 8 } }, function(v) U.apt = v[1]; U.pg = 0; U.scr = "apt" end) end },
    { #M.route > 0 and fmt("ROUTE (%d)", #M.route) or "ROUTE", colors.blue, function() U.scr = "route"; U.pg = 0 end } })
end
function U.landAt(n) if not cmd("land " .. n) then toast((flying() and "GOING TO " or "TAKEOFF, THEN ") .. n) end; U.tab = "fly"; U.scr = nil end
-- one airport: its runways and pads
function SC.apt(t)
  local a = U.apt; if not a then U.scr = nil; return end; local L = H.aptL(a); local rolls = H.rolls()
  tx(t, 2, 3, a, colors.cyan); tx(t, 12, 3, #L == 0 and "EMPTY" or fmt(#L == 1 and "%d PLACE" or "%d PLACES", #L), colors.lightGray); pager(t, #L, 5, 3)
  if #L == 0 then for i, s in ipairs(wrap("Stand on a pad and tap + PAD. For a runway: stand at its beginning, nose along it, and tap + RUNWAY. The names come by themselves.", 48)) do tx(t, 2, 4 + i, s, colors.lightGray) end end
  for i = 1, 5 do local n = L[U.pg * 5 + i]; local p = n and H.pads[n]; if p then local y = 3 + i * 2
    btn(t, 2, y, 50, y, "", colors.gray, nil, function() U.place = n; U.plB = "apt"; U.scr = "place" end); U.hits[#U.hits][6] = rwLab(n)
    tx(t, 3, y, (p.len and "= " or "\4 ") .. rwLab(n), p.len and colors.cyan or colors.lime, colors.gray); tx(t, 15, y, p.len and fmt("RUNWAY %d M", round(p.len)) or "PAD", colors.lightGray, colors.gray); tx(t, 30, y, km(dist(p.x, p.z)) .. " " .. compass(dirTo(p.x, p.z)), colors.white, colors.gray)
    local w = H.taken(p); if w and not p.len then tx(t, 42, y, "TAKEN", colors.orange, colors.gray) end end end
  if #L > 0 then btn(t, 2, 15, 17, 15, "+ ROUTE: LAND", colors.blue, nil, function() cmd("wp land " .. a); toast(a .. " IS STOP " .. #M.route .. " OF THE ROUTE") end)
    if rolls and #H.aptL(a, true) > 0 then btn(t, 19, 15, 34, 15, "+ ROUTE: ROLL", colors.blue, nil, function() cmd("wp roll " .. a); toast(a .. " IS STOP " .. #M.route .. " OF THE ROUTE") end) end
    btn(t, 36, 15, 50, 15, armed("dall") and "TAP AGAIN" or "DELETE ALL", armed("dall") and colors.red or colors.brown, nil, function() if arm("dall") then cmd("pad all " .. a); U.scr = nil end end) end
  local go; if flying() and M.phase == "AIR" and rolls and #H.aptL(a, true) > 0 then go = important("arl", "LAND ON WHEELS", colors.green, function() if not cmd("rwy " .. a .. " land") then U.tab = "fly"; U.scr = nil end end) end
  bottom(t, { back(), not flying() and { "+ PAD", colors.blue, function() cmd("pad add " .. a); toast(M.msg) end } or nil,
    not flying() and rolls and { "+ RUNWAY", colors.blue, function() U.ask("RUNWAY FROM HERE, ALONG THE NOSE", { { label = "LENGTH (M)", kind = "num" } }, function(v) if not cmd(fmt("rwy %s add %g", a, v[1])) then toast(M.msg) end end) end } or nil,
    go, #L > 0 and important("alnd", "FLY & LAND", colors.green, function() U.landAt(a) end) or nil })
end
function SC.place(t)
  local n = U.place; local p = H.pads[n]; if not p then U.scr = U.plB; return end; local rw = p.len and H.rolls(); local up = flying()
  tx(t, 2, 3, p.len and H.apt(n) and H.apt(n) .. " " .. rwLab(n) or n, colors.lime); tx(t, 2, 5, fmt("X %d   Z %d", round(p.x), round(p.z))); tx(t, 2, 6, p.y and fmt("GROUND Y %d", round(p.y)) or "GROUND HEIGHT NOT KNOWN: IT FEELS ITS WAY DOWN", p.y and colors.white or colors.orange)
  tx(t, 2, 7, km(dist(p.x, p.z)) .. " " .. compass(dirTo(p.x, p.z)), colors.lightGray)
  if p.len then tx(t, 24, 3, fmt("RUNWAY %d M, %03d", round(p.len), round(p.hdg) % 360), colors.cyan) end
  btn(t, 2, 9, 24, 10, "HOVER ABOVE IT", colors.blue, nil, function() goFree(p.x, p.z, n) end)
  btn(t, 27, 9, 50, 10, "ADD TO ROUTE", colors.blue, nil, function() cmd((rw and "wp roll " or "wp land ") .. n); toast(n .. " IS STOP " .. #M.route .. " OF THE ROUTE") end)
  btn(t, 2, 12, 24, 13, "TYPE GROUND Y", colors.blue, nil, function() U.ask("GROUND HEIGHT OF " .. n, { { label = "GROUND Y", kind = "num" } }, function(v) p.y = v[1]; H.saveCfg(); toast("SAVED") end) end)
  btn(t, 27, 12, 50, 13, armed("del") and "TAP AGAIN: DELETE" or "DELETE", armed("del") and colors.red or colors.brown, nil, function() if arm("del") then cmd("pad del " .. n); U.scr = U.plB end end)
  if rw then local g, top = p.gs or 6, H.rwGmax(); local function put(d) return function() cmd(fmt("rwy %s slope %g", n, g + d)) end end
    tx(t, 2, 15, "GLIDESLOPE", colors.lightGray); btn(t, 13, 15, 15, 15, "-", colors.blue, nil, put(-1)); tx(t, 17, 15, fmt("%g deg", g), g > top and colors.red or colors.white); if H.ov("glide") then tx(t, 13, 14, fmt("safe 2-%d", top), colors.lime) end; btn(t, 24, 15, 26, 15, "+", colors.blue, nil, put(1))
    local e1, e2 = H.rwEnd(n, 1), H.rwEnd(n, 2); local function lb(q) return q.name:match("/(.+)$") or fmt("%02d", H.num(q.hdg)) end
    btn(t, 28, 15, 50, 15, p.one and "ONLY WAY " .. lb(p.one == 1 and e1 or e2) or "BOTH WAYS", p.one and colors.purple or colors.blue, nil, function() cmd(fmt("rwy %s way %s", n, p.one == 1 and lb(e2) or p.one == 2 and "both" or lb(e1))) end) end
  local roll, tax; if rw then      -- on the wheels
    if not up and dist(p.x, p.z) < 2000 then roll = important("rto", "ROLL + TAKE OFF", colors.green, function() if not cmd("taxi " .. n .. " takeoff") then U.tab = "fly"; U.scr = nil end end)
    elseif M.phase == "AIR" then roll = important("rld", "LAND ON WHEELS", colors.green, function() if not cmd("rwy " .. n .. " land") then U.tab = "fly"; U.scr = nil end end) end end
  if not up and H.rolls() and dist(p.x, p.z) < 2000 and dist(p.x, p.z) > 3 then tax = important("txi", "TAXI THERE", colors.blue, function() if not cmd("taxi " .. n) then U.tab = "fly"; U.scr = nil end end) end
  bottom(t, { back(U.plB), tax, roll, important("lnd", "FLY & LAND", colors.green, function() U.landAt(n) end) })
end
function SC.route(t)
  local R = M.route; tx(t, 2, 3, "ROUTE", colors.cyan); pager(t, #R, 6, 3)
  if #R == 0 then for i, s in ipairs(wrap("Empty. Add spots with + WAYPOINT on the MAP, or places with ADD TO ROUTE. It lands at every place on it, waits, and flies on to the next.", 48)) do tx(t, 2, 5 + i, s, colors.lightGray) end end
  for i = 1, 6 do local k = U.pg * 6 + i; local w = R[k]; if w then local y = 3 + i * 2 - (i > 1 and i - 1 or 0) + 1; local on = R.on and M.idx == k
    tx(t, 2, y, fmt("%2d %s", k, w.name or fmt("X %d Z %d", round(w.x), round(w.z))) .. (w.land and "  LAND" or w.roll and "  LAND ON WHEELS" or ""), on and colors.cyan or colors.white); if not R.on then btn(t, 47, y, 49, y, "X", colors.red, nil, function() table.remove(R, k) end) end end end
  if #R > 1 then local v = C.wait or 30; tx(t, 2, 14, "WAIT AT EACH STOP", colors.lightGray); btn(t, 21, 14, 23, 14, "-", colors.blue, nil, function() cmd("stay " .. (v > 60 and v - 30 or v - 10)) end); tx(t, 25, 14, fmt("%d s", v), colors.white); btn(t, 32, 14, 34, 14, "+", colors.blue, nil, function() cmd("stay " .. (v >= 60 and v + 30 or v + 10)) end) end
  bottom(t, { back(), { armed("clr") and "TAP AGAIN" or "CLEAR", armed("clr") and colors.orange or colors.brown, function() if arm("clr") then if R.on then cmd("hover") end; cmd("wp clear") end end }, important("rt", R.on and "START AGAIN" or "FLY ROUTE", #R > 0 and colors.green or colors.gray, function() if not cmd("route") then U.tab = "fly"; U.scr = nil end end) })
end

-- ---------------------------------------------------------------- TUNE ---
function SC.tune(t)
  tx(t, 2, 3, "LIMITS", colors.lightGray); tx(t, 30, 3, "LEARNED IN FLIGHT", colors.lightGray)
  local L = X.lim
  local function r(y, l, k, v, u, a) local o = H.ov(H.ovOf(k)); local lo, hi = (o and H.LIM or H.SAFE)[k][1], (o and H.LIM or H.SAFE)[k][2]; tx(t, 2, y, l, colors.lightGray); if o then tx(t, 16, y + 1, fmt("safe %g-%g", H.SAFE[k][1], H.SAFE[k][2]), colors.lime) end; btn(t, 12, y, 14, y, "-", colors.blue, nil, function() cmd(fmt("limit %s %g", k, clamp(v - a, lo, hi))) end); local q = H.SAFE[k]; tx(t, 16, y, fmt("%g %s", v, u), (v < q[1] or v > q[2]) and colors.red or colors.white); btn(t, 24, y, 26, y, "+", colors.blue, nil, function() cmd(fmt("limit %s %g", k, clamp(v + a, lo, hi))) end) end
  r(5, "SPEED", "speed", L.speed, "m/s", 1); r(7, "CLIMB", "climb", L.climb, "m/s", 0.5); r(9, "SINK", "sink", L.sink, "m/s", 0.5)
  if not X.ship then r(11, "MAX TILT", "tilt", round(math.deg(L.tilt)), "deg", 1) end
  if K.tuned then local function g(y, l, v) tx(t, 30, y, l, colors.lightGray); tx(t, 43, y, v) end
    g(5, "LIFT", fmt("%d %%", round(K.kF * 100))); g(6, "TURNING", fmt("%d %%", round((K.eta[1] + K.eta[2]) / 2 * 100))); g(7, "RESPONSE", fmt("%.2f s", (C.delay or 0) + 0.05)); tx(t, 30, 8, "OF WHAT THE FILE SAYS", colors.lightGray)
  else for i, s in ipairs(wrap("Not flown yet. After the first lift-off it makes small movements at 3 m and learns the real numbers.", 21)) do tx(t, 30, 4 + i, s, colors.purple) end end
  if not flying() then btn(t, 30, 11, 50, 11, armed("tn") and "TAP AGAIN" or "REPEAT TEST FLIGHT", armed("tn") and colors.orange or colors.blue, nil, function() if arm("tn") then cmd("forget"); cmd("tune") end end) end
  tx(t, 2, 13, "TERRAIN LINE", colors.lightGray); btn(t, 16, 13, 26, 13, C.terr and fmt("Y %d", C.terr) or "OFF", colors.blue, nil, function() U.scr = "line" end)
  tx(t, 30, 13, "CRUISE ALT", colors.lightGray); btn(t, 43, 13, 50, 13, C.cruise and fmt("Y %d", round(C.cruise)) or "AUTO", colors.blue, nil, function() U.ask("CRUISE ALTITUDE", { { label = "Y (EMPTY = AUTO)", kind = "num", opt = true } }, function(v) cmd("alt " .. (v[1] and tostring(v[1]) or "")) end) end)
  tx(t, 2, 15, "TIMES SHOWN", colors.lightGray); btn(t, 16, 15, 26, 15, C.gt and "GAME TIME" or "REAL TIME", colors.blue, nil, function() cmd("times " .. (C.gt and "real" or "game")) end)
  tx(t, 30, 15, armed("eng") and "STOPS NOT SEEN" or "ENGINE CHECK", armed("eng") and colors.orange or colors.lightGray)      -- (off: a stopped engine is not noticed)
  btn(t, 45, 15, 50, 15, armed("eng") and "SURE?" or C.noEng and "OFF" or "ON", armed("eng") and colors.orange or C.noEng and colors.gray or colors.green, nil, function() if C.noEng then cmd("engcheck on") elseif arm("eng") then cmd("engcheck off") end end)
end
function SC.line(t)
  tx(t, 2, 3, "TERRAIN LINE", colors.cyan); for i, s in ipairs(wrap("How high is the highest mountain on this server? It never flies lower than this + " .. C.terrMargin .. " m, except to take off and to land. It climbs straight up first and comes straight down at the end.", 48)) do tx(t, 2, 4 + i, s, colors.lightGray) end
  for i, v in ipairs({ "OFF", 100, 150, 200, 256, 320, 350, 400, 500 }) do local x = 2 + ((i - 1) % 5) * 10; local y = i > 5 and 12 or 10; local on = v == "OFF" and not C.terr or C.terr == v; btn(t, x, y, x + 7, y, tostring(v), on and colors.green or colors.blue, nil, function() cmd("terr " .. tostring(v):lower()) end) end
  btn(t, 42, 12, 49, 12, "TYPE", colors.blue, nil, function() U.ask("HIGHEST MOUNTAIN", { { label = "Y", kind = "num" } }, function(v) cmd("terr " .. v[1]) end) end)
  local h = H.HM; if h and (h.map or h.loading) then for i, s in ipairs(wrap("The terrain map is loaded: known land is flown by the map, other land by this line.", 48, 2)) do tx(t, 2, 13 + i, s, colors.lime) end
  elseif h then tx(t, 2, 14, "Easier: drag heights.dat (the terrain map from the", colors.lightGray); tx(t, 2, 15, "desktop program) onto this computer's screen.", colors.lightGray) end
  bottom(t, { back(), h and (h.map or h.bad) and not flying() and important("fm", "FORGET THE MAP", colors.brown, function() cmd("map off") end) or nil })
end

-- ---------------------------------------------------------------- PLANE ---
function SC.plane(t)
  local r = preflight(); local c = H.craft
  tx(t, 2, 3, tostring(c.name or "NO NAME"):upper():sub(1, 24), colors.cyan); tx(t, 28, 3, fmt("%s  %d kpg", tostring(c.kind or ""):upper(), round(S.mass)), colors.lightGray)
  local L = {}; for _, o in ipairs(H.A) do L[#L + 1] = o end; for _, o in ipairs(H.SLOW) do L[#L + 1] = o end; pager(t, #L, 7, 4)
  for i = 1, 7 do local o = L[U.pg * 7 + i]; if o then local y = 4 + i; local dead = (o.health or 1) == 0; local spare = false; for _, q in ipairs(X.spare or {}) do if q == o then spare = true end end
    tx(t, 2, y, tostring(o.id):sub(1, 12), dead and not spare and colors.red or colors.white); bar(t, 15, y, 14, abs(o.f or 0), abs(o.f or 0) > 0.9 and colors.orange or colors.lime); tx(t, 30, y, spare and "SPARE, OFF" or dead and "FAILED" or fmt("%d%%%s", round(abs(o.f or 0) * 100), (o.f or 0) < -0.01 and " REV" or ""), dead and not spare and colors.red or colors.lightGray) end end
  local s = M.refused or r.why or r.warn[1] or "PREFLIGHT CHECK: ALL GOOD"; for i, l in ipairs(wrap(s, 49, 3)) do tx(t, 2, 12 + i, l, (M.refused or r.why) and colors.red or r.warn[1] and colors.orange or colors.lime) end
  bottom(t, { { "CHECK AGAIN", colors.blue, function() U.chkT = nil; if not flying() then M.refused = nil end; cmd("check") end }, { "MESSAGES", colors.blue, function() U.scr = "log"; U.pg = 0 end }, H.link and { "RADIO LINK", H.link.ready() and colors.green or colors.blue, function() U.scr = "link"; U.pg = 0 end } or nil })
  btn(t, 28, 13, 44, 13, "FUEL + MONITORS", colors.blue, nil, function() U.scr = "extra" end); btn(t, 46, 13, W, 13, "MORE", colors.blue, nil, function() U.scr = "more" end)
end
-- who tells the fuel (nobody: it assumes enough), and how much of a monitor is covered by blocks
function SC.extra(t)
  local k, f = H.fuelKey(), S.fuel or {}; tx(t, 2, 3, "FUEL", colors.cyan); tx(t, 28, 3, "MONITORS", colors.cyan)
  tx(t, 2, 5, "Told by", colors.lightGray); local q = H.fuelTold(); tx(t, 11, 5, q and ({ FILE = "pp_fuel.lua", EVENT = "a program", WIRE = "a computer" })[H.fuelW] or k and "own reading" or "nobody", k and colors.lime or colors.white)
  if k then tx(t, 2, 6, "Tanks", colors.lightGray); tx(t, 11, 6, f.frac and fmt("%d%%", round(f.frac * 100)) or "-"); tx(t, 2, 7, "Lasts", colors.lightGray); tx(t, 11, 7, f.endur and f.endur < 6e5 and fmt("%d min", floor(H.rt(f.endur) / 60)) or "not known")
  else tx(t, 2, 6, "It assumes there is", colors.lightGray); tx(t, 2, 7, "enough and never warns.", colors.lightGray) end
  btn(t, 2, 9, 24, 10, C.tank and "READ TANKS: ON" or "READ TANKS: OFF", C.tank and colors.green or colors.gray, nil, function() cmd("fuel own " .. (C.tank and "off" or "on")) end)
  tx(t, 2, 12, "Any program can tell it:", colors.lightGray); tx(t, 2, 13, "see FUEL in the manual.", colors.lightGray)
  local L = {}; for _, s in ipairs(U.L or {}) do if s.name ~= "term" then L[#L + 1] = s end end; U.mn = L[U.mn or 1] and U.mn or 1; local r = L[U.mn]
  if not r then tx(t, 28, 5, "No monitor shows this.", colors.lightGray) else
    local s = fmt("%s %dx%d", r.name:upper():sub(1, 14), r.W, r.H); if #L > 1 then btn(t, 28, 5, W, 5, s .. " \16", colors.blue, nil, function() U.mn = U.mn % #L + 1 end) else tx(t, 28, 5, s, colors.white) end
    tx(t, 28, 6, "Blocks that cover it:", colors.lightGray); local g = U.edge(r.name, r.W, r.H) or {}
    for i, q2 in ipairs({ { "l", "Left" }, { "r", "Right" }, { "t", "Top" }, { "b", "Bottom" } }) do local v, y = g[q2[1]] or 0, 6 + i
      local function put(d) return function() local n = { W = r.W, H = r.H }; for _, e in ipairs({ "l", "r", "t", "b" }) do n[e] = g[e] or 0 end; n[q2[1]] = max(v + d, 0)
        if not U.scale(r.W, r.H, n) then toast("NOT ENOUGH ROOM LEFT FOR THE PAGE", true); return end
        C.mon = C.mon or {}; C.mon[r.name] = n.l + n.r + n.t + n.b > 0 and n or nil; if not next(C.mon) then C.mon = nil end; H.saveCfg(); U.again = true end end
      tx(t, 28, y, q2[2], colors.lightGray); btn(t, 37, y, 39, y, "-", colors.gray, nil, put(-0.25)); tx(t, 41, y, fmt("%.2f", v), v > 0 and colors.yellow or colors.white); btn(t, 47, y, 49, y, "+", colors.gray, nil, put(0.25)) end
    tx(t, 28, 12, "Raise it until the whole", colors.lightGray); tx(t, 28, 13, "page can be seen. The", colors.lightGray); tx(t, 28, 14, "computer shows it too.", colors.lightGray) end
  bottom(t, { back() })
end
function SC.log(t)
  local L = H.msgs; tx(t, 2, 3, "MESSAGES (NEWEST FIRST)", colors.lightGray); pager(t, #L, 11, 3)
  for i = 1, 11 do local m = L[#L - U.pg * 11 - i + 1]; if m then tx(t, 2, 4 + i, fmt("%5s ", clock(H.rt(max(0, S.t - m.t)))), colors.lightGray); tx(t, 9, 4 + i, m.s:sub(1, 42)) end end
  local kb = H.logSize and math.ceil(H.logSize() / 1000) or 0      -- the recording of the flights: on, off, delete
  bottom(t, { back(), { C.log and "RECORD ON" or "RECORD OFF", C.log and colors.green or colors.gray, function() cmd("flightlog " .. (C.log and "off" or "on")) end },
    kb > 0 and { armed("lgd") and "TAP AGAIN" or "DELETE " .. kb .. " KB", armed("lgd") and colors.orange or colors.brown, function() if arm("lgd") then cmd("flightlog delete") end end } or nil })
end

-- ---------------------------------------------------------------- RADIO LINK (only with hoverlink.lua and pp_radio.lua) ---
local FONT = "EHVHHUHUHUFGGGFUHHHUVGUGVVGUGGFGJHEHHVHHE444E722ICHISIHGGGGVHRLHHHPLJHEHHHEUHUGGEHLIDUHUIHFGE1UV4444HHHHEHHHA4HHLRHHA4AHHA444V248VEJLPE4C44EU1EGVU1E1UIIV22VGU1UEGUHEV1244EHEHEEHF1E"
local function big(t, s, x, y)      -- letters of 5 by 5, to be read from afar
  for i = 1, #s do local n = ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):find(s:sub(i, i), 1, true); local c = i <= 4 and colors.white or colors.cyan
    for r = 1, 5 do local v = tonumber(FONT:sub(n * 5 - 5 + r, n * 5 - 5 + r), 32); for k = 0, 4 do if floor(v / 2 ^ (4 - k)) % 2 == 1 then tx(t, x + (i - 1) * 6 + k, y + r - 1, " ", c, c) end end end end
end
local function typeCode() U.ask("GROUP CODE (8 TO 12 LETTERS AND DIGITS)", { { label = "CODE", kind = "name", max = 12 } }, function(v) local e = H.link.setCode(v[1]); toast(e or "GROUP CODE SAVED", e ~= nil) end) end
local function newCode() H.link.newCode(); U.scr = "code"; toast("TYPE THIS CODE INTO ALL THE OTHERS") end
function SC.link(t)
  local L = H.link; if not L then U.scr = nil; return end; local C = L.C
  local st = L.status(); tx(t, 2, 3, "RADIO LINK", colors.cyan); local function say(y, s, c) for i, l in ipairs(wrap(s, 24)) do tx(t, 27, y + i - 1, l, c or colors.lightGray) end end
  if C.code == "" then
    say(5, "Aircraft with the same group code see each other and keep apart by themselves."); say(10, "The tower and the pocket remote use the same code. Nobody else can listen.")
    btn(t, 2, 5, 24, 8, "NEW CODE", colors.green, nil, newCode); btn(t, 2, 10, 24, 13, "TYPE THE GROUP'S CODE", colors.blue, nil, typeCode); bottom(t, { back() }); return
  end
  tx(t, 14, 3, st, L.ready() and colors.lime or C.on and colors.orange or colors.lightGray)
  btn(t, 2, 5, 24, 7, C.on and "RADIO ON" or "RADIO OFF", C.on and colors.green or colors.gray, nil, function() L.switch(not C.on)
    if L.ready() then toast("RADIO ON") elseif C.on then toast(C.on and L.status() == "NO MODEM" and "PUT AN ENDER MODEM ON THIS COMPUTER" or L.status(), true) else toast("RADIO OFF: NOTHING IS SENT") end end)
  btn(t, 2, 9, 24, 11, "CODE " .. C.code, colors.blue, nil, function() U.scr = "code" end)
  btn(t, 2, 13, 24, 15, armed("rem") and "TAP AGAIN" or C.rem and "REMOTE ALLOWED" or "REMOTE NOT ALLOWED", armed("rem") and colors.orange or C.rem and colors.green or colors.gray, nil, function()
    if C.rem then L.allow(false); toast("ONLY YOU DECIDE") elseif arm("rem") then L.allow(true); toast("TOWER AND REMOTE MAY SEND THIS AIRCRAFT") else toast("THE GROUP COULD SEND IT AWAY. TAP AGAIN", true) end end)
  local O = L.others(); pager(t, #O, 5, 3)
  if #O == 0 then say(5, L.ready() and "Nobody heard yet." or st == "NO MODEM" and "Put an ENDER MODEM on this computer: any side is fine." or "The radio is off: nobody sees you, you see nobody.") end
  for i = 1, 5 do local o = O[U.pg * 5 + i]; if o then local y = 3 + i * 2
    tx(t, 27, y, o.name:sub(1, 10), not o.on and colors.lightGray or o.gnd and colors.white or colors.cyan); tx(t, 38, y, o.w:sub(1, 13), o.w == "EMERGENCY" and colors.red or colors.lightGray)
    if o.d then tx(t, 28, y + 1, km(o.d) .. " " .. compass(dirTo(o.x, o.z)) .. (o.dy and fmt(", %d m %s", abs(o.dy), o.dy >= 0 and "higher" or "lower") or ""), colors.lightGray) end end end
  bottom(t, { back(), { "NAME " .. L.name(), colors.blue, function() U.ask("HOW THE OTHERS SEE YOU", { { label = "NAME", kind = "name", max = 8 } }, function(v) L.setName(v[1]) end) end },
    { C.rules and "KEEPS APART" or "YOU KEEP APART", C.rules and colors.green or colors.gray, function() L.keepApart(not C.rules); toast(C.rules and "IT KEEPS APART FROM THE OTHERS BY ITSELF" or "THE OTHERS ARE ONLY SHOWN: YOU KEEP APART", not C.rules) end } })
end
function SC.code(t)
  local c = H.link.C.code; if c == "" then U.scr = "link"; return end; tx(t, 2, 3, "GROUP CODE", colors.cyan); tx(t, 2, 5, "Type it into the others, the tower, the remote:", colors.lightGray)
  if #c <= 8 then big(t, c, 2 + floor((49 - #c * 6) / 2), 7) end; local s = c:sub(1, 4) .. " " .. c:sub(5, 8) .. " " .. c:sub(9); tx(t, floor((W - #s) / 2) + 1, #c <= 8 and 13 or 9, s, colors.yellow)
  bottom(t, { back("link"), important("nc", "NEW CODE", colors.brown, newCode), { "TYPE A CODE", colors.blue, typeCode } })
end

-- ---------------------------------------------------------------- frame, touch, loop ---
local TABS = { { "fly", "FLY" }, { "map", "MAP" }, { "places", "PLACES" }, { "tune", "TUNE" }, { "plane", "PLANE" } }
function U.draw(t)
  t.setBackgroundColor(colors.black); t.clear(); U.hits = {}
  if not M.booted then tx(t, 2, 3, "PROTOPILOT HOVER", colors.cyan); tx(t, 2, 5, "STARTING"); for i, s in ipairs(wrap(M.msg or "", 48, 6)) do tx(t, 2, 6 + i, s, colors.orange) end; return end
  for i, b in ipairs(TABS) do local x = 1 + (i - 1) * 10; local on = U.tab == b[1]; btn(t, x, 1, i == 5 and W or x + 8, 1, b[2], on and colors.cyan or colors.gray, nil, function() U.tab = b[1]; U.scr = nil; U.pg = 0; U.ent = nil; U.zd = nil end) end
  local s, c = U.status(); local a = U.alert(); tx(t, 2, 2, s, c); if a then local x = max(#s + 4, W - #a); tx(t, x, 2, a, colors.red) end
  if M.mode == "STICK" and U.tab == "fly" and not U.scr then U.scr = "stick" elseif M.mode == "MAN" and M.phase == "AIR" and U.tab == "fly" and not U.scr then U.scr = "man" end
  U.fS = nil; SC[U.scr or U.tab](t); if not U.fS and U.scr ~= "entry" and U.scr ~= "place" then U.fq = nil end
  if U.toast and now() - U.toastT < 6 then tx(t, 1, 16, (" " .. U.toast .. (" "):rep(W)):sub(1, W), U.toastBad and colors.white or colors.black, U.toastBad and colors.red or colors.lime)
  elseif not (U.tab == "map" and (U.sel or U.zd)) and not U.scr and M.msg ~= "" and S.t - (M.msgT or -1e9) < 25 then tx(t, 2, 16, M.msg, colors.lightBlue) end
end
function U.touch(x, y)
  for i = #U.hits, 1, -1 do local h = U.hits[i]; if x >= h[1] and x <= h[3] and y >= h[2] and y <= h[4] then
    local ok, e = pcall(h[5], x, y); if not ok then toast(e, true) end; return h[6] end end
end
function U.area(BW, BH, s, g)      -- what blocks in front of the monitor leave free (as FR.monArea in fms.lua): first column and row, how many
  local a, b = s * 0.09375, s * 0.140625; local w, h = floor((BW - 0.3125) / a + 0.5), floor((BH - 0.3125) / b + 0.5); g = g or {}
  local function cut(v, c) return (v or 0) > 0 and max(math.ceil((v - 0.15625) / c - 0.02), 0) or 0 end
  local x, y = cut(g.l, a), cut(g.t, b); return x, y, w - x - cut(g.r, a), h - y - cut(g.b, b)
end
function U.scale(BW, BH, g) for s = 5, 0.5, -0.5 do local _, _, w, h = U.area(BW, BH, s, g); if w >= W and h >= HGT then return s end end end
function U.edge(n, BW, BH) local g = (C.mon or {})[n]; return type(g) == "table" and g.W == BW and g.H == BH and U.scale(BW, BH, g) and g or nil end
function U.screens()      -- own screen and every monitor big enough (3 x 2 blocks)
  local L, small = {}, nil
  local function add(dev, name, BW, BH, sc) local w, h = dev.getSize(); local x0, y0 = 0, 0; local g = BW and U.edge(name, BW, BH); if g then x0, y0, w, h = U.area(BW, BH, sc, g) end; if w < W or h < HGT then return false end
    for n, v in pairs(PAL) do pcall(dev.setPaletteColour or dev.setPaletteColor, colors[n], v) end
    dev.setBackgroundColor(colors.black); dev.clear(); local ox, oy = x0 + floor((w - W) / 2), y0 + floor((h - HGT) / 2)
    L[#L + 1] = { name = name, W = BW, H = BH, ox = ox, oy = oy, win = window.create(dev, ox + 1, oy + 1, W, HGT, true) }; return true end
  add(term.current(), "term")
  local function fit(m, name) m.setTextScale(0.5); local w, h = m.getSize(); local BW, BH = floor(w * 0.046875 + 0.8125), floor(h * 0.0703125 + 0.8125); local s = U.scale(BW, BH, U.edge(name, BW, BH)); if not s then return false end; m.setTextScale(s); return add(m, name, BW, BH, s) end
  local fr = H.parts and H.parts.F and H.parts.F.api.FR; local hm = fr and fr.monHud and fr.monHud.nm      -- (that one shows the flight display)
  for _, n in ipairs(peripheral.getNames()) do if peripheral.getType(n) == "monitor" and n ~= hm then local m = peripheral.wrap(n); local ok = fit(m, n)
    if not ok then small = n; m.setBackgroundColor(colors.black); m.clear(); m.setCursorPos(1, 1); m.write("3x2 monitor needed") end end end
  -- none that can be touched: one that only the peripheral router reaches shows the page too (the router passes no touches on)
  if #L == 1 and H.PR and H.craft and type(H.craft.monitors) == "table" then for i, p in ipairs(H.craft.monitors) do pcall(function()
    local m = H.PR.getType(p[1], p[2], p[3]) == "monitor" and H.PR.wrap(p[1], p[2], p[3]); if not m then return end
    fit(m, "router " .. i) end) if i > 3 then break end end end
  U.L = L; if fr then fr.mons = {}; for i = 2, 2 do if L[i] then fr.mons[1] = { nm = L[i].name, touch = true } end end end      -- (the first one stays for touching)
  if small then toast("MONITOR TOO SMALL: 3 X 2 BLOCKS NEEDED", true) end
end
function U.redraw() for _, s in ipairs(U.L) do s.win.setVisible(false); local ok, e = pcall(U.draw, s.win); if not ok then U.err = e; tx(s.win, 1, 16, "SCREEN: " .. tostring(e), colors.white, colors.red) end; s.win.setVisible(true) end end
local KEYS = { w = { "f", 1 }, s = { "f", -1 }, a = { "r", -1 }, d = { "r", 1 }, space = { "u", 1 }, leftShift = { "u", -1 }, q = { "y", 1 }, e = { "y", -1 } }
local HANDS = { mouse_click = true, monitor_touch = true, char = true, key = true }
function U.event(ev, a, b, c)
  if HANDS[ev] then H.touchT = now() end      -- (somebody is on board: orders by radio have to wait)
  if ev == "mouse_click" then for _, s in ipairs(U.L) do if s.name == "term" then U.touch(b - s.ox, c - s.oy) end end
  elseif ev == "monitor_touch" then for _, s in ipairs(U.L) do if s.name == a then U.touch(b - s.ox, c - s.oy) end end
  elseif ev == "file_transfer" then local ok, e = pcall(function() local e; for _, f in ipairs(a.getFiles()) do local s = f.readAll(); f.close(); e = H.newMap(s or ""); if not e then return nil end end; return e end); if e then toast(e, true) else toast("READING THE TERRAIN MAP") end      -- heights.dat, dragged onto the screen
  elseif ev == "monitor_resize" or ev == "peripheral" or ev == "peripheral_detach" then U.screens()
  elseif ev == "char" and U.scr == "entry" then U.key(a)
  elseif ev == "char" and U.fS then U.findKey(a)
  elseif ev == "key" or ev == "key_up" then local n = keys.getName(a)
    if U.fS and ev == "key" and n == "backspace" then U.findKey("DEL")
    elseif U.scr == "entry" then if ev == "key" then if n == "backspace" then U.key("DEL") elseif n == "enter" or n == "numPadEnter" then U.enter() end end
    elseif (M.mode == "MAN" and M.phase == "AIR" or M.phase == "PARKED" and M.manG) and H.MKEY[n] and not (ev == "key" and b) then H.held[n] = ev == "key" or nil
      if ev == "key" and n == "s" and M.phase == "PARKED" then local e = cmd("man 1 0 0"); if e then toast(e, true) end end
    elseif H.held[n] and ev == "key_up" then H.held[n] = nil
    elseif M.mode == "STICK" and KEYS[n] and not (ev == "key" and b) then local k = KEYS[n]; U.stk = U.stk or {}; U.held = U.held or {}; U.held[n] = ev == "key" or nil
      if ev == "key" then U.stk[k[1]] = k[2] elseif (U.stk[k[1]] or 0) * k[2] > 0 then U.stk[k[1]] = 0 end; U.stkT = now(); U.sendStick() end
  else return false end
  return true
end
function U.tick()
  if M.mode == "STICK" and U.stk and not next(U.held or {}) and now() - (U.stkT or 0) > 20 then local any = false; for _, v in pairs(U.stk) do if v ~= 0 then any = true end end; if any then U.stk = {}; U.sendStick(); toast("NO TOUCH FOR 20 S: HOVERING") end end
  if M.mode ~= "STICK" then U.stk = nil; U.held = nil end
end
function U.init(h) H = h; S, M, C, K, X = H.S, H.M, H.C, H.K, H._X end
function U.run(h)
  U.init(h); U.screens(); local tm = os.startTimer(0.05)
  while true do local ev = { os.pullEvent() }
    local fr = H.parts and H.parts.F and H.parts.F.api.FR; if fr and fr.monNew then fr.monNew = nil; U.screens() end
    if ev[1] == "timer" and ev[2] == tm then U.tick(); U.redraw(); tm = os.startTimer(0.25)
    elseif U.event(ev[1], ev[2], ev[3], ev[4]) then if U.again then U.again = nil; U.screens() end; U.redraw() end end
end
return U
