-- Protopilot ground: what the tower (tower.lua) and the pocket remote (remote.lua) share: drawing without flicker, typing, settings, and the
-- picture of all aircraft and airports that is made from the radio messages (pp_radio.lua). Nothing here controls anything.
local G = { VERSION = "1.0", FILES = { "pp_radio.lua", "pp_ground.lua", "tower.lua", "remote.lua", "startup.lua" } }
local floor, max, min, abs, sqrt, fmt = math.floor, math.max, math.min, math.abs, math.sqrt, string.format
local concat, char = table.concat, string.char
local function round(v) return floor((v or 0) + 0.5) end
local function clamp(v, a, b) return v < a and a or v > b and b or v end
G.round, G.clamp = round, clamp
function G.now() return os.epoch("utc") / 1000 end

-- ---------------------------------------------------------------- colours ---
-- The same dark "glass cockpit" as on the aircraft, and two more shades of blue: K.line (grid, borders) and K.panel (behind lists)
G.PAL = { [0] = 0xe8f2ff, 0xfbbf24, 0x2a4170, 0x7dd3fc, 0xfde047, 0x34d399, 0x0b1326, 0x14213a, 0x7f93b3, 0x22d3ee, 0xa78bfa, 0x1d3f8f, 0x7a1d33, 0x0f6b4f, 0xf43f5e, 0x060a14 }
local K = { white = "0", orange = "1", line = "2", lightBlue = "3", yellow = "4", lime = "5", panel = "6", gray = "7", lightGray = "8", cyan = "9", purple = "a",
  blue = "b", brown = "c", green = "d", red = "e", black = "f" }
G.K = K
function G.palette(t, on)
  if not t.setPaletteColour then return end
  for i = 0, 15 do
    if on then t.setPaletteColour(2 ^ i, G.PAL[i]) elseif term.nativePaletteColour then t.setPaletteColour(2 ^ i, term.nativePaletteColour(2 ^ i)) end
  end
end
local BRIGHT = { ["1"] = true, ["3"] = true, ["4"] = true, ["5"] = true, ["9"] = true, a = true, ["0"] = true, ["8"] = true }      -- white cannot be read on these

-- ---------------------------------------------------------------- canvas ---
-- Everything is drawn into tables first; flush() sends only the rows that have changed. So nothing flickers and a quiet screen costs nothing.
local Cv = {}; Cv.__index = Cv
function G.canvas(w, h)
  local c = setmetatable({ w = w, h = h, T = {}, F = {}, B = {}, sent = {}, hits = {}, D = {}, DC = {}, DP = {} }, Cv)
  for y = 1, h do c.T[y], c.F[y], c.B[y] = {}, {}, {} end
  c:clear(); return c
end
function Cv:clear(bg)
  bg = bg or K.black; local w = self.w
  for y = 1, self.h do local t, f, b = self.T[y], self.F[y], self.B[y]; for x = 1, w do t[x], f[x], b[x] = " ", "0", bg end end
  self.hits = {}
end
function Cv:fill(x1, y1, x2, y2, bg)
  x1, x2 = max(x1, 1), min(x2, self.w)
  for y = max(y1, 1), min(y2, self.h) do local t, f, b = self.T[y], self.F[y], self.B[y]; for x = x1, x2 do t[x], f[x], b[x] = " ", "0", bg end end
end
function Cv:text(x, y, s, fg, bg)      -- bg = nil: what is there already
  local t = self.T[y]; if not t then return x end
  s = tostring(s); local f, b, w = self.F[y], self.B[y], self.w; fg = fg or K.white
  for i = 1, #s do local q = x + i - 1; if q >= 1 and q <= w then t[q], f[q] = s:sub(i, i), fg; if bg then b[q] = bg end end end
  return x + #s
end
function Cv:right(x, y, s, fg, bg) s = tostring(s); return self:text(x - #s + 1, y, s, fg, bg) end
function Cv:mid(x1, x2, y, s, fg, bg) s = tostring(s):sub(1, x2 - x1 + 1); return self:text(x1 + floor((x2 - x1 + 1 - #s) / 2), y, s, fg, bg) end
function Cv:hit(x1, y1, x2, y2, fn, label) self.hits[#self.hits + 1] = { x1, y1, x2, y2, fn, label } end
function Cv:btn(x1, y1, x2, y2, label, bg, fg, fn)
  if BRIGHT[bg] then fg = K.black end
  self:fill(x1, y1, x2, y2, bg); local a, b = label:match("^(.-)\n(.*)$")
  if a and y2 > y1 then local y = floor((y1 + y2) / 2); self:mid(x1, x2, y, a, fg); self:mid(x1, x2, y + 1, b, fg)
  else self:mid(x1, x2, floor((y1 + y2) / 2), (label:gsub("\n", " ")), fg) end
  self:hit(x1, y1, x2, y2, fn, (label:gsub("\n", " ")))
end
function Cv:tap(x, y)      -- what lies on top counts
  for i = #self.hits, 1, -1 do local q = self.hits[i]; if x >= q[1] and x <= q[3] and y >= q[2] and y <= q[4] then return q end end
end
function Cv:bar(x, y, w, f, on, off) local n = round(w * clamp(f or 0, 0, 1)); if n > 0 then self:fill(x, y, x + n - 1, y, on) end; if n < w then self:fill(x + n, y, x + w - 1, y, off or K.gray) end end
-- a thin line made of the block characters: does not take a whole row of colour
function Cv:rule(x1, x2, y, col) self:text(x1, y, ("\140"):rep(x2 - x1 + 1), col or K.line) end
function Cv:flush(t)
  local n = 0
  for y = 1, self.h do
    local a, b, c = concat(self.T[y], "", 1, self.w), concat(self.F[y], "", 1, self.w), concat(self.B[y], "", 1, self.w); local s = self.sent[y]
    if not s or s[1] ~= a or s[2] ~= b or s[3] ~= c then t.setCursorPos(1, y); t.blit(a, b, c); self.sent[y] = { a, b, c }; n = n + 1 end
  end
  return n
end
function Cv:lost() self.sent = {} end      -- somebody else has drawn on the screen: all of it again

-- dots: every character cell is 2 x 3 square dots (characters 128 to 159). A cell can show one colour besides the background: the more important one stays.
local BIT = { [0] = 1, 2, 4, 8, 16, 32 }
function Cv:clip(x1, y1, x2, y2) self.c1, self.c2, self.c3, self.c4 = (x1 - 1) * 2 + 1, (y1 - 1) * 3 + 1, x2 * 2, y2 * 3 end
function Cv:dot(x, y, col, pr)
  x, y = floor(x + 0.5), floor(y + 0.5); if x < self.c1 or x > self.c3 or y < self.c2 or y > self.c4 then return end
  local k = floor((y - 1) / 3) * 512 + floor((x - 1) / 2); local b = BIT[(y - 1) % 3 * 2 + (x - 1) % 2]; local p = self.DP[k]
  if not p then self.D[k], self.DC[k], self.DP[k] = b, col, pr
  elseif self.DC[k] == col then if self.D[k] % (2 * b) < b then self.D[k] = self.D[k] + b end; if pr > p then self.DP[k] = pr end
  elseif pr > p then self.D[k], self.DC[k], self.DP[k] = b, col, pr end
end
function Cv:line(x1, y1, x2, y2, col, pr, step)      -- step = only every so many dots
  -- cut to the screen first: a line of 100 km is thousands of dots long when zoomed in
  local dx, dy = x2 - x1, y2 - y1; local a, b = 0, 1
  for i = 1, 4 do
    local p, q; if i == 1 then p, q = -dx, x1 - self.c1 + 1 elseif i == 2 then p, q = dx, self.c3 + 1 - x1 elseif i == 3 then p, q = -dy, y1 - self.c2 + 1 else p, q = dy, self.c4 + 1 - y1 end
    if p == 0 then if q < 0 then return end elseif p < 0 then a = max(a, q / p) else b = min(b, q / p) end
  end
  if a > b then return end
  local n = max(abs(dx), abs(dy)); if n < 1 then self:dot(x1, y1, col, pr); return end
  step = step or 1; for i = math.ceil(a * n / step) * step, floor(b * n), step do self:dot(x1 + dx * i / n, y1 + dy * i / n, col, pr) end
end
function Cv:ink()      -- the dots become characters
  for k, v in pairs(self.D) do
    local y, x = floor(k / 512) + 1, k % 512 + 1; local t = self.T[y]
    if t and x <= self.w then
      if v >= 32 then t[x], self.F[y][x], self.B[y][x] = char(191 - v), self.B[y][x], self.DC[k] else t[x], self.F[y][x] = char(128 + v), self.DC[k] end
    end
  end
  self.D, self.DC, self.DP = {}, {}, {}
end
-- big letters, 5 dots high (two rows of the screen): width, then one number for each row of dots
local BIG = { A = { 3, 2, 5, 7, 5, 5 }, B = { 3, 6, 5, 6, 5, 6 }, C = { 3, 3, 4, 4, 4, 3 }, D = { 3, 6, 5, 5, 5, 6 }, E = { 3, 7, 4, 6, 4, 7 }, F = { 3, 7, 4, 6, 4, 4 },
  G = { 3, 3, 4, 5, 5, 3 }, H = { 3, 5, 5, 7, 5, 5 }, I = { 1, 1, 1, 1, 1, 1 }, J = { 3, 1, 1, 1, 5, 2 }, K = { 3, 5, 5, 6, 5, 5 }, L = { 3, 4, 4, 4, 4, 7 },
  M = { 5, 17, 27, 21, 17, 17 }, N = { 4, 9, 13, 11, 9, 9 }, O = { 3, 7, 5, 5, 5, 7 }, P = { 3, 7, 5, 7, 4, 4 }, Q = { 4, 14, 10, 10, 14, 1 }, R = { 3, 6, 5, 6, 5, 5 },
  S = { 3, 7, 4, 7, 1, 7 }, T = { 3, 7, 2, 2, 2, 2 }, U = { 3, 5, 5, 5, 5, 7 }, V = { 3, 5, 5, 5, 5, 2 }, W = { 5, 17, 17, 21, 27, 17 }, X = { 3, 5, 5, 2, 5, 5 },
  Y = { 3, 5, 5, 2, 2, 2 }, Z = { 3, 7, 1, 2, 4, 7 }, ["0"] = { 3, 7, 5, 5, 5, 7 }, ["1"] = { 3, 2, 6, 2, 2, 7 }, ["2"] = { 3, 7, 1, 7, 4, 7 }, ["3"] = { 3, 7, 1, 7, 1, 7 },
  ["4"] = { 3, 5, 5, 7, 1, 1 }, ["5"] = { 3, 7, 4, 7, 1, 7 }, ["6"] = { 3, 7, 4, 7, 5, 7 }, ["7"] = { 3, 7, 1, 1, 1, 1 }, ["8"] = { 3, 7, 5, 7, 5, 7 }, ["9"] = { 3, 7, 5, 7, 1, 7 },
  ["."] = { 1, 0, 0, 0, 0, 1 }, [":"] = { 1, 0, 1, 0, 1, 0 }, ["-"] = { 2, 0, 0, 3, 0, 0 }, [" "] = { 2, 0, 0, 0, 0, 0 } }
function G.bigW(s) local n = 0; for i = 1, #s do n = n + (BIG[s:sub(i, i)] or BIG[" "])[1] + 1 end; return math.ceil(max(n - 1, 0) / 2) end      -- in characters
function Cv:big(x, y, s, col, dy)      -- x, y = the character cell of the left upper corner, dy = so many dots lower
  self:clip(1, 1, self.w, self.h); local px, py = (x - 1) * 2 + 1, (y - 1) * 3 + 1 + (dy or 0)
  for i = 1, #s do local g = BIG[s:sub(i, i)] or BIG[" "]
    for r = 1, 5 do local v = g[r + 1]; for q = 0, g[1] - 1 do if floor(v / 2 ^ (g[1] - 1 - q)) % 2 == 1 then self:dot(px + q, py + r - 1, col, 9) end end end
    px = px + g[1] + 1 end
  self:ink()
end

-- small pictures of aircraft in dots, for eight directions: drawn once for north and once for north-east, turned for the others
local PIC = { plane = { [true] = { "...#......#.....###....#####..#..#..#...#.....###..", "......#.....#..####.....##...#.#..##..#...#....." }, [false] = { "..#...###.#.#.#..#...###.", "....#.###...##..#.#.#...." } },
  hover = { [true] = { "#.....#.#...#...###....###...#.#.#.#..#..#..###..", "...#......#.....###..#######.####....##.#..##..#.." }, [false] = { "#...#.###..###.#.#.#.###.", "..#...###.#####.###.#.#.." } } }
local pics = {}
function G.icon(kind, big, deg)      -- -> { { x, y }, ... } from the middle
  big = big and true or false; local d = floor((deg + 22.5) / 45) % 8; local k = kind .. (big and "L" or "S") .. d; if pics[k] then return pics[k] end
  local n, o = big and 7 or 5, {}; local s = PIC[kind][big][d % 2 + 1]; local m = (n - 1) / 2
  for i = 1, n * n do if s:sub(i, i) == "#" then local x, y = (i - 1) % n - m, floor((i - 1) / n) - m; for _ = 1, floor(d / 2) do x, y = -y, x end; o[#o + 1] = { x, y } end end
  pics[k] = o; return o
end

-- ---------------------------------------------------------------- words and numbers ---
local DIR = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
local LONG = { "NORTH", "NORTH-EAST", "EAST", "SOUTH-EAST", "SOUTH", "SOUTH-WEST", "WEST", "NORTH-WEST" }
local atan2 = math.atan2 or math.atan
function G.bearing(x1, z1, x2, z2) return math.deg(atan2(x2 - x1, z1 - z2)) % 360 end
function G.dir(d) return DIR[floor(((d or 0) + 22.5) / 45) % 8 + 1] end
function G.dirLong(d) return LONG[floor(((d or 0) + 22.5) / 45) % 8 + 1] end
function G.km(d) return d >= 9950 and fmt("%d km", round(d / 1000)) or d >= 1000 and fmt("%.1f km", d / 1000) or fmt("%d m", round(d)) end
function G.mmss(s) if not s or s ~= s or s > 359999 then return "--" end; s = max(0, floor(s)); return s >= 3600 and fmt("%d:%02d h", floor(s / 3600), floor(s / 60) % 60) or fmt("%d:%02d", floor(s / 60), s % 60) end
function G.ago(s) s = max(0, s); return s < 90 and fmt("%d s", floor(s)) or s < 5400 and fmt("%d min", floor(s / 60)) or s < 172800 and fmt("%d h", floor(s / 3600)) or fmt("%d days", floor(s / 86400)) end
function G.clock(t)      -- the time of day of a moment, by the clock of the server
  local o = os.epoch("local") / 1000 - os.epoch("utc") / 1000; local s = floor(((t or G.now()) + o) % 86400); return fmt("%02d:%02d", floor(s / 3600), floor(s / 60) % 60)
end
function G.wrap(s, w, n)      -- a sentence on lines of w letters, at most n
  local L, l = {}, ""
  for v in tostring(s):gmatch("%S+") do local x = v
    while #x > w do if l ~= "" then L[#L + 1] = l; l = "" end; L[#L + 1] = x:sub(1, w); x = x:sub(w + 1) end
    if l == "" then l = x elseif #l + #x + 1 > w then L[#L + 1] = l; l = x else l = l .. " " .. x end
  end
  if l ~= "" then L[#L + 1] = l end
  if n and #L > n then for i = #L, n + 1, -1 do L[i] = nil end; L[n] = L[n]:sub(1, max(w - 2, 1)) .. ".." end
  return L
end

-- ---------------------------------------------------------------- files ---
function G.load(p) local ok, t = pcall(function() local f = fs.open(p, "r"); if not f then return nil end; local s = f.readAll(); f.close(); return textutils.unserialiseJSON(s) end); return ok and type(t) == "table" and t or nil end
function G.save(p, t)      -- first beside it, then in its place: a computer that goes off in between loses nothing
  return pcall(function() local s = textutils.serialiseJSON(t); local f = assert(fs.open(p .. ".tmp", "w")); f.write(s); f.close(); if fs.exists(p) then fs.delete(p) end; fs.move(p .. ".tmp", p) end)
end
function G.settings(p)
  if not fs.exists(p) and fs.exists(p .. ".tmp") then pcall(fs.move, p .. ".tmp", p) end
  return G.load(p) or {}
end
function G.autostart(prog)      -- runs again after every start of the computer. A startup file of somebody else stays as it is. -> what is in the way, or nil
  local ok, r = pcall(function()
    if fs.exists("/startup") and not fs.isDir("/startup") then return "startup" end
    if fs.exists("/startup.lua") then local f = fs.open("/startup.lua", "r"); local s = f.readAll() or ""; f.close(); if s:find("Protopilot", 1, true) then return nil end; return "startup.lua" end
    local f = assert(fs.open("/startup.lua", "w")); f.write("-- Protopilot ground: starts by itself\nshell.run(\"/" .. prog .. "\")\n"); f.close()
  end)
  return ok and r or not ok and "disk full" or nil
end
function G.modem() local ok, m = pcall(peripheral.find, "modem", function(_, m) return m.isWireless() end); return ok and m ~= nil end

-- ---------------------------------------------------------------- the group code ---
function G.codeBad(radio, s, old)      -- a short code can be tried out at home by anybody who listens. old = the one in use: it goes on working, even with 6 or 7
  local n, m = #radio.clean(s), radio.MIN or 8; if n >= 6 and old and radio.clean(s) == radio.clean(old) then return end; if n == 0 then return "TYPE THE CODE FIRST" elseif n < m then return "TOO SHORT: AT LEAST " .. m .. " LETTERS OR DIGITS" end
end
function G.showCode(s) s = tostring(s or ""); return (#s == 8 or #s == 12) and (s:gsub("....", "%0 "):gsub(" $", "")) or s end      -- in fours it is easier to copy

-- ---------------------------------------------------------------- typing ---
-- F = { title, list = { { key, label, value, max = letters, num = true, hint } }, at = field, done = fn(values) -> error text, cancel = fn, extra = { label, fn }, info }
function G.form(F) F.at = 1; for _, q in ipairs(F.list) do q.value = tostring(q.value or ""); q.new = true end; return F end
function G.put(F, ch)
  local q = F.list[F.at]; ch = ch:upper(); if not ch:match(q.num and "[%d%-]" or "[A-Z0-9%- ]") then return end
  if q.new then q.value = ""; q.new = false end      -- the first letter replaces what stood there
  if #q.value < (q.max or 10) then q.value = q.value .. ch end; F.err = nil
end
function G.back(F) local q = F.list[F.at]; q.new = false; q.value = q.value:sub(1, -2); F.err = nil end
function G.enter(F)
  local q = F.list[F.at]; if q.check then local e = q.check(q.value); if e then F.err = e; return end end; F.err = nil
  if F.at < #F.list then F.at = F.at + 1; F.list[F.at].new = true; return end
  local v = {}; for _, p in ipairs(F.list) do if p.num then v[p.key] = tonumber(p.value) else v[p.key] = p.value:gsub("^%s+", ""):gsub("%s+$", "") end end
  local e, at = F.done(v); if e then F.err = e; F.at = at or F.at end
end
function G.formKey(F, ev)      -- the real keyboard. true = it was for the form
  if ev[1] == "char" then G.put(F, ev[2]); return true
  elseif ev[1] == "paste" then for i = 1, min(#ev[2], 40) do G.put(F, ev[2]:sub(i, i)) end; return true
  elseif ev[1] == "key" then
    if ev[2] == keys.enter or ev[2] == keys.numPadEnter then G.enter(F) elseif ev[2] == keys.backspace then G.back(F)
    elseif ev[2] == keys.tab or ev[2] == keys.down then F.at = F.at % #F.list + 1; F.list[F.at].new = true
    elseif ev[2] == keys.up then F.at = (F.at - 2) % #F.list + 1; F.list[F.at].new = true end
    return true
  end
end
local ROWS = { "1234567890", "QWERTYUIOP", "ASDFGHJKL-", "ZXCVBNM" }
function G.formDraw(c, F, y, touch)      -- touch = also with letters to tap (a monitor has no keyboard)
  local w, h = c.w, c.h; local lw = 0; for _, q in ipairs(F.list) do lw = max(lw, #q.label) end
  local tight = touch and h < 30; local wide = w >= 40; local fx = wide and lw + 4 or 2
  for _, s in ipairs(G.wrap(F.title, w - 2, tight and 2 or 4)) do c:text(2, y, s, K.cyan); y = y + 1 end; if not tight then y = y + 1 end
  for i, q in ipairs(F.list) do
    c:text(2, y, q.label, i == F.at and K.white or K.lightGray); if not wide and not (tight and #F.list > 2) then y = y + 1 elseif not wide then fx = lw + 3 end
    local n = min((q.max or 10) + 2, w - fx); c:fill(fx, y, fx + n - 1, y, i == F.at and K.blue or K.gray)
    c:text(fx + 1, y, (q.value .. ((i == F.at and floor(G.now() * 2) % 2 == 0) and "_" or "")):sub(-(n - 1)), (q.new and i == F.at) and K.lightBlue or K.white)
    if q.hint and fx + n + #q.hint < w then c:text(fx + n + 1, y, q.hint, K.lightGray) end
    c:hit(fx, y, fx + n - 1, y, function() F.at = i; q.new = true end, "FIELD " .. q.label); y = y + ((tight or #F.list > 3) and 1 or 2)
  end
  local by = h - 2; local kb = touch and w >= 30 and h >= 18
  local n = 1 + (F.cancel and 1 or 0) + (F.extra and 1 or 0); local bw, x = floor((w - n + 1) / n), 1
  local function b(l, bg, fn) local x2 = n == 1 and w or x + bw - 1; n = n - 1; c:btn(x, by, x2, h, l, bg, K.white, fn); x = x2 + 2 end
  if F.cancel then b("CANCEL", K.gray, F.cancel) end; if F.extra then b(F.extra[1], K.blue, F.extra[2]) end
  b(F.at == #F.list and (F.ok or "SAVE") or "NEXT", K.green, function() G.enter(F) end)
  local rh, ky = 1, by - 1
  if kb then local room = by - y - (F.err and 1 or 0); rh = room >= 14 and 3 or room >= 10 and 2 or 1; ky = by - 1 - 4 * rh end
  for _, s in ipairs(G.wrap(F.err or F.info or "", w - 2, max(0, min(6, ky - y)))) do c:text(2, y, s, F.err and K.orange or K.lightGray); y = y + 1 end
  if kb then
    local kw = clamp(floor(w / 10), 3, 6); local x0 = floor((w - kw * 10) / 2) + 1
    for r, s in ipairs(ROWS) do for i = 1, #s do local ch = s:sub(i, i); local u = x0 + (i - 1) * kw
      c:btn(u, ky + (r - 1) * rh, u + kw - (kw > 3 and 2 or 1), ky + r * rh - 1, ch, (kw > 3 and rh == 1 or (r + i) % 2 == 0) and K.gray or K.panel, K.white, function() G.put(F, ch) end) end end
    c:btn(x0 + 7 * kw, ky + 3 * rh, x0 + 10 * kw - 1, ky + 4 * rh - 1, "\27 DEL", K.brown, K.white, function() G.back(F) end)
  end
end

-- ---------------------------------------------------------------- the picture of the fleet ---
local Fl = {}; Fl.__index = Fl; G.Fleet = Fl
local BIGN = 3.2e7
local function num(v, lo, hi) return type(v) == "number" and v == v and v >= lo and v <= hi and v or nil end
local function word(v, n) if type(v) ~= "string" then return nil end; v = v:sub(1, 400):upper():gsub("[^%w%-%+%.,:;/%%!%?%(%)' ]", " "):gsub("%s+", " "):gsub("^ ", ""):sub(1, n):gsub(" $", ""); return v ~= "" and v or nil end
G.word, G.num = word, num
function G.fleet(saved)
  local f = setmetatable({ ac = {}, apts = {}, log = {}, gone = {}, warn = {}, rev = 0 }, Fl)
  if type(saved) == "table" then
    for _, a in pairs(type(saved.apts) == "table" and saved.apts or {}) do if type(a) == "table" then
      local nm, x, z = word(a.nm, 12), num(a.x, -BIGN, BIGN), num(a.z, -BIGN, BIGN)
      if nm and x and z then local A = f:addApt(nm, x, z, a.src == "typed" and "typed" or "saved", num(a.y, -512, 4096))
        for id, r in pairs(type(a.rw) == "table" and a.rw or {}) do if type(r) == "table" and num(r.x, -BIGN, BIGN) and num(r.z, -BIGN, BIGN) then f:addRwy(A, tostring(id), r.x, r.z, num(r.crs, -360, 720), num(r.len, 0, 20000)) end end end end end
    for _, a in pairs(type(saved.ac) == "table" and saved.ac or {}) do if type(a) == "table" and num(a.id, 0, 1e9) and num(a.x, -BIGN, BIGN) and num(a.z, -BIGN, BIGN) and num(a.t, 0, 1e12) then
      f.ac[a.id] = { id = a.id, name = word(a.name, 10) or "ID" .. a.id, kind = a.kind == "hover" and "hover" or "plane", x = a.x, y = num(a.y, -512, 1e5) or 64, z = a.z, vx = 0, vy = 0, vz = 0, spd = 0,
        hdg = num(a.hdg, 0, 360) or 0, ph = word(a.ph, 10) or "?", t = a.t, trail = {}, air = a.air == true, at = word(a.at, 14), from = word(a.from, 14), dest = word(a.dest, 14), old = true } end end
    for _, l in ipairs(type(saved.log) == "table" and saved.log or {}) do if type(l) == "table" and num(l.t, 0, 1e12) and word(l.name, 10) then
      f.log[#f.log + 1] = { k = l.k == "arr" and "arr" or "dep", id = num(l.id, 0, 1e9), name = word(l.name, 10), from = word(l.from, 14), to = word(l.to, 14), rwy = word(l.rwy, 4), t = l.t } end end
    for _, g in pairs(type(saved.gone) == "table" and saved.gone or {}) do if type(g) == "table" and num(g.x, -BIGN, BIGN) and num(g.z, -BIGN, BIGN) then f.gone[#f.gone + 1] = { x = g.x, z = g.z } end end
  end
  f.rev = 0; return f
end
function Fl:pack()      -- for the disk
  local o = { apts = {}, ac = {}, log = self.log, gone = self.gone }
  for _, a in pairs(self.apts) do o.apts[#o.apts + 1] = { nm = a.nm, x = a.x, z = a.z, y = a.y, src = a.src, rw = a.rw } end
  for _, a in pairs(self.ac) do o.ac[#o.ac + 1] = { id = a.id, name = a.name, kind = a.kind, x = round(a.x), y = round(a.y), z = round(a.z), hdg = round(a.hdg) % 360, ph = a.ph, t = floor(a.t), air = a.air, at = a.at, from = a.from, dest = a.dest } end
  return o
end
local function d2(x1, z1, x2, z2) return (x1 - x2) ^ 2 + (z1 - z2) ^ 2 end
function G.dist(x1, z1, x2, z2) return sqrt(d2(x1, z1, x2, z2)) end
local function farEnd(r) local c = math.rad(r.crs or 0); return r.x + math.sin(c) * (r.len or 0), r.z - math.cos(c) * (r.len or 0) end
G.farEnd = farEnd
function Fl:aptNear(x, z, nm)      -- the airport at this place: two players may call it differently, and "HOME" of one is not "HOME" of the other
  local best, bd
  for _, a in pairs(self.apts) do
    local d = d2(x, z, a.x, a.z)
    for _, r in pairs(a.rw) do d = min(d, d2(x, z, r.x, r.z)); if r.len then      -- (anywhere along the runway: it may be long, and an aircraft stops somewhere on it)
      local u, v = farEnd(r); local ex, ez = u - r.x, v - r.z; local k = max(0, min(1, ((x - r.x) * ex + (z - r.z) * ez) / max(1, ex * ex + ez * ez))); d = min(d, d2(x, z, r.x + ex * k, r.z + ez * k)) end end
    if d < ((nm and a.nm == nm) and 3000 or 400) ^ 2 and (not bd or d < bd) then best, bd = a, d end
  end
  return best, bd and sqrt(bd)
end
function Fl:addApt(nm, x, z, src, y)
  local a = self:aptNear(x, z, nm)
  if a then if src == "typed" then a.src = "typed" end; if y and not a.y then a.y = y end; return a end
  local n = 0; for _ in pairs(self.apts) do n = n + 1 end; if n >= 150 then return nil end
  local key, i = nm, 1; while self.apts[key] do i = i + 1; key = nm .. "-" .. i end
  a = { key = key, nm = nm, x = x, z = z, y = y, src = src, rw = {} }; self.apts[key] = a; self.rev = self.rev + 1; return a
end
function Fl:addRwy(a, id, x, z, crs, len)
  if not a then return end; id = id:upper():gsub("[^A-Z0-9]", ""):sub(1, 3); if id == "" then local n = round((crs or 0) / 10) % 36; id = fmt("%02d", n == 0 and 36 or n)
    local b, i = id, 0; while a.rw[id] and i < 8 and d2(x, z, a.rw[id].x, a.rw[id].z) > 60 ^ 2 do i = i + 1; id = b .. ("BDEFGHJK"):sub(i, i) end end      -- (one beside it, and nobody said a name)
  for k, q in pairs(a.rw) do if k ~= id and crs and q.crs and d2(x, z, q.x, q.z) < 9 and abs((q.crs - crs + 180) % 360 - 180) < 3 then      -- the same runway under another name: a second one was built beside it
    if #k > #id then id = k else a.rw[k] = nil; self.rev = self.rev + 1 end; break end end
  local r = a.rw[id]; crs = crs and crs % 360
  if not r then local n = 0; for _ in pairs(a.rw) do n = n + 1 end; if n >= 36 then return end; r = {}; a.rw[id] = r; self.rev = self.rev + 1 end
  if r.x ~= x or r.z ~= z or (crs and r.crs ~= crs) or (len and r.len ~= len) then r.x, r.z, r.crs, r.len = x, z, crs or r.crs, len or r.len; self.rev = self.rev + 1 end
  return r
end
function Fl:ignored(x, z) for _, g in ipairs(self.gone) do if d2(x, z, g.x, g.z) < 400 ^ 2 then return true end end end
function Fl:learn(id, apt, x, z, crs, len, y, src)      -- a runway from the radio -> its airport
  id = word(id, 16); x, z = num(x, -BIGN, BIGN), num(z, -BIGN, BIGN); if not x or not z then return end
  local nm = word(apt, 12) or id and word(id:match("^[^/]+"), 12); if not nm then return end
  if src ~= "typed" and self:ignored(x, z) then return end
  local a = self:addApt(nm, x, z, src or "radio", num(y, -512, 4096)); crs, len = num(crs, -360, 720), num(len, 0, 20000)
  if a and crs then self:addRwy(a, id and id:match("/(.+)$") or "", x, z, crs, len) end
  return a
end
function Fl:forget(key) local a = self.apts[key]; if a then self.apts[key] = nil; self.gone[#self.gone + 1] = { x = round(a.x), z = round(a.z) }; if #self.gone > 60 then table.remove(self.gone, 1) end; self.rev = self.rev + 1 end end
function Fl:drop(id) if self.ac[id] then self.ac[id] = nil; self.rev = self.rev + 1 end end
local GROUND = { PARKED = true, TAXI = true, CHECK = true, ROLLOUT = true, SETTLE = true, WAIT = true }
function Fl:addLog(k, a, now, from, to, rwy)
  self.log[#self.log + 1] = { k = k, id = a.id, name = a.name, from = from, to = to, rwy = rwy, t = floor(now) }; while #self.log > 60 do table.remove(self.log, 1) end; self.rev = self.rev + 1
end
function Fl:hear(from, ty, d, peer, now)      -- a message that passed the radio's checks. Its content is still looked at field by field: another version may send anything
  if type(d) ~= "table" then return end
  if ty == "pos" then return self:pos(from, d, peer or {}, now)
  elseif ty == "ack" then
    local a = self.ac[from]; local c = a and a.cmd; if not c or c.ref ~= d.ref or c.state == "FAIL" then return end
    c.state = d.ok == true and "OK" or "NO"; c.text = word(d.text, 80) or (d.ok == true and "DONE" or "REFUSED"); c.ansT = now; if #c.text > 44 then c.text = c.text:match("^(..............-):") or c.text end      -- (what counts stands before the colon)
    return "ack", c
  elseif ty == "apt" and type(d.list) == "table" then      -- { n = name, x1, z1, x2, z2 = the two ends of the runway, y = height }
    local n = 0; for i = 1, min(#d.list, 40) do local v = d.list[i]; if type(v) == "table" then
      local a, b, c, e = num(v.x1, -BIGN, BIGN), num(v.z1, -BIGN, BIGN), num(v.x2, -BIGN, BIGN), num(v.z2, -BIGN, BIGN)
      if a and b then local ok; if c and e and (a ~= c or b ~= e) then local i, j = word(v.i, 3), word(v.j, 3); local nm = word(v.n, 12) or ""; ok = self:learn(i and nm .. "/" .. i, v.n, a, b, G.bearing(a, b, c, e), G.dist(a, b, c, e), v.y); if ok and j then self:learn(nm .. "/" .. j, v.n, c, e, G.bearing(c, e, a, b), G.dist(a, b, c, e), v.y) end else ok = self:learn(nil, v.n, a, b, nil, nil, v.y) end
        if ok then n = n + 1 end end end end
    return "apt", n
  end
end
function Fl:ask(R, id, now)      -- "where can you go?": asked when its destinations are opened, answered with its runways
  local a = self.ac[id]; if not a or not R or not R.on or now - (a.askT or -99) < 30 then return end; a.askT = now; R:send("ask", { to = id })
end
function Fl:pos(id, d, peer, now)
  local a = self.ac[id]; local x, z = num(d.x, -BIGN, BIGN), num(d.z, -BIGN, BIGN)
  if not a then if not x or not z then return end
    local n, old = 0, nil; for k, v in pairs(self.ac) do n = n + 1; if not old or v.t < self.ac[old].t then old = k end end; if n >= 60 then self.ac[old] = nil end
    a = { id = id, trail = {}, x = x, y = 64, z = z, hdg = 0 }; self.ac[id] = a; self.rev = self.rev + 1 end
  local was, wasT = a.air, a.t
  a.name = word(peer.name, 10) or a.name or "ID" .. id; a.kind = peer.kind == "hover" and "hover" or "plane"
  a.x, a.y, a.z = x or a.x, num(d.y, -512, 1e5) or a.y, z or a.z
  a.vx, a.vy, a.vz = num(d.vx, -2000, 2000) or 0, num(d.vy, -2000, 2000) or 0, num(d.vz, -2000, 2000) or 0; a.spd = sqrt(a.vx ^ 2 + a.vz ^ 2)
  a.hdg = num(d.hdg, -720, 720) or a.spd > 2 and G.bearing(0, 0, a.vx, a.vz) or a.hdg; a.hdg = a.hdg % 360
  a.ph = word(d.ph, 10) or "?"; a.dest = word(d.dest, 16); a.dtg = num(d.dtg, 0, BIGN); a.ty = num(d.ty, -512, 1e5); a.rem = d.rem == true; a.no = word(d.no, 80); a.hx, a.hz = num(d.hx, -3.2e7, 3.2e7), num(d.hz, -3.2e7, 3.2e7); local rt = num(d.rt, 0.05, 50) or 1; a.eta = num(d.eta, 0, 86400); a.eta = a.eta and a.eta * rt; a.etaT = a.eta and now + a.eta or nil
  a.on = d.on == true; a.ap = d.ap == true; a.msg = word(d.msg, 80); a.t, a.old = now, nil
  a.fuel = num(d.fuel, 0, 1e6); a.fuel = a.fuel and a.fuel * rt
  a.rwy = word(d.rwy, 16); a.rx, a.rz, a.rcrs, a.rlen = num(d.rx, -BIGN, BIGN), num(d.rz, -BIGN, BIGN), num(d.rcrs, -360, 720), num(d.rlen, 0, 20000)
  -- where does it stand or go to
  local A = a.rwy and a.rx and a.rz and self:learn(a.rwy, nil, a.rx, a.rz, a.rcrs, a.rlen, d.re) or nil
  if type(d.gnd) == "boolean" then a.air = not d.gnd elseif GROUND[a.ph] then a.air = false elseif a.ph == "TAKEOFF" then a.air = not a.on and (a.vy > 1 or was == true) elseif a.ph == "MANUAL" or a.ph == "?" then a.air = a.spd > 15 and not a.on or a.spd > 45 else a.air = true end
  local dn = a.dest and word(a.dest:match("^[^/]+"), 12); a.to = nil
  if dn then if A and (a.air or A.nm == dn) and a.ph ~= "TAKEOFF" then a.to = A.key
    else local best; for _, q in pairs(self.apts) do if q.nm == dn and (not best or d2(a.x, a.z, q.x, q.z) < d2(a.x, a.z, best.x, best.z)) then best = q end end; a.to = best and best.key or dn end end
  if not a.air then local q = self:aptNear(a.x, a.z); a.at = q and q.key or nil end
  if not a.etaT and a.air and a.to and self.apts[a.to] and a.spd > 15 then a.etaT = now + G.dist(a.x, a.z, self.apts[a.to].x, self.apts[a.to].z) / a.spd * 1.15 * rt; a.etaGuess = true else a.etaGuess = nil end
  -- it has left the ground, or is back on it
  if was == false and a.air then a.from = a.at; a.eta0, a.eto = nil, nil; a.trail = {}; self:addLog("dep", a, now, a.from, a.to, a.rwy and a.rwy:match("/(.+)$"))
  elseif was == true and not a.air and now - wasT < 600 then self:addLog("arr", a, now, a.from, a.at or a.to, a.rwy and a.rwy:match("/(.+)$")); a.eta0, a.eto = nil, nil end
  if a.air and a.etaT and a.to ~= a.eto then a.eto = a.to; a.eta0 = a.etaT end      -- the time that was promised first: DELAYED is counted from it
  -- the way flown: a point every so many metres, thinned out when it gets long
  if a.air then local T = a.trail; local l = T[#T]; if not l or d2(l[1], l[2], a.x, a.z) > (a.trD or 60) ^ 2 then
    if #T == 0 then a.trD = 60 end; T[#T + 1] = { a.x, a.z }; if #T > 80 then local n = {}; for i = 1, #T, 2 do n[#n + 1] = T[i] end; a.trail = n; a.trD = a.trD * 2 end end end
  return "pos", a
end
function G.place(a, now) local dt = a.air and clamp(now - a.t, 0, 3) or 0; return a.x + a.vx * dt, a.z + a.vz * dt, a.y + a.vy * dt end      -- between two messages it flies on
function G.silent(a, now) return now - a.t > (a.air and 6 or 16) end
function G.lost(a, now) return now - a.t > 600 end      -- only its last place is known
-- what it does, in one or two words -> text, colour
local PH = { PARKED = { "PARKED", K.lightGray }, TAXI = { "TAXI", K.white }, CHECK = { "CHECKS", K.white }, TAKEOFF = { "TAKEOFF", K.lime }, APPROACH = { "FINAL", K.lime }, FLARE = { "LANDING", K.lime },
  ROLLOUT = { "LANDED", K.lime }, SETTLE = { "TOUCHDOWN", K.lime }, MANUAL = { "MANUAL", K.orange }, EMERG = { "EMERGENCY", K.red }, TUNE = { "TEST FLIGHT", K.purple }, HOLD = { "HOLDING", K.purple }, WAIT = { "WAITING", K.orange } }
function G.phase(a)
  local p = PH[a.ph]; if p then return p[1], p[2] end
  if a.air and (a.ph == "AIR" or a.ph == "?") then return a.vy > 3 and "CLIMB" or a.vy < -3 and "DESCENT" or "CRUISE", K.cyan end
  return a.ph, K.white
end
function Fl:list(now)      -- all aircraft: those in the air by their landing time, then those that move on the ground, then the parked ones, last the lost ones
  local L = {}; for _, a in pairs(self.ac) do L[#L + 1] = a; a.rank = G.lost(a, now) and 4 or a.air and 1 or (a.ph ~= "PARKED" and 2) or 3 end
  table.sort(L, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end; if a.rank == 1 then local x, y = a.etaT or 1e12, b.etaT or 1e12; if x ~= y then return x < y end end
    if a.name ~= b.name then return a.name < b.name end; return a.id < b.id end); return L
end
function Fl:aptList(x, z)
  local L = {}; for _, a in pairs(self.apts) do L[#L + 1] = a; a.d = x and G.dist(x, z, a.x, a.z) or nil end
  table.sort(L, function(a, b) if x and a.d ~= b.d then return a.d < b.d end; return a.key < b.key end); return L
end
local function sameRwy(a, b)
  if not (a.rx and a.rz and b.rx and b.rz and a.rcrs and b.rcrs) then return false end
  local u, v = farEnd({ x = a.rx, z = a.rz, crs = a.rcrs, len = a.rlen }); local p, q = farEnd({ x = b.rx, z = b.rz, crs = b.rcrs, len = b.rlen })
  return d2((a.rx + u) / 2, (a.rz + v) / 2, (b.rx + p) / 2, (b.rz + q) / 2) < 150 ^ 2
end
function G.low(a, now)      -- fuel = minutes that are left: under 5, or not enough for the way and 2 minutes more
  if not a.fuel or not a.air then return false end; return a.fuel < 5 or (a.etaT ~= nil and not a.etaGuess and a.fuel < (a.etaT - now) / 60 + 2)
end
function Fl:check(now)      -- once a second -> list of { lv = 3 red | 2 orange, id, id2, tx = text, key }
  local W, L = {}, {}
  for _, a in pairs(self.ac) do a.lv, a.why = 0, nil; if not G.lost(a, now) then L[#L + 1] = a end end
  table.sort(L, function(a, b) return a.id < b.id end)
  local function add(lv, a, b, tx, why, key)
    W[#W + 1] = { lv = lv, id = a.id, id2 = b and b.id, tx = tx, key = key .. a.id .. (b and "+" .. b.id or "") }
    if lv > a.lv then a.lv, a.why = lv, why end; if b and lv > b.lv then b.lv, b.why = lv, why end
  end
  for i, a in ipairs(L) do
    local age = now - a.t
    if a.ph == "EMERG" then add(3, a, nil, a.name .. ": EMERGENCY LANDING", "EMERGENCY", "em") end
    if a.air and age > 6 then add(2, a, nil, fmt("%s: NO SIGNAL SINCE %s", a.name, G.ago(age)), "NO SIGNAL", "sig") end
    if G.low(a, now) then add(a.fuel < 5 and 3 or 2, a, nil, fmt("%s: LOW FUEL, %d min LEFT", a.name, floor(a.fuel)), "LOW FUEL", "fuel") end
    if age <= 10 and not a.old then
      local ax, az, ay = G.place(a, now)
      for j = i + 1, #L do local b = L[j]
        if now - b.t <= 10 and not b.old then
          if a.air and b.air then
            local bx, bz, by = G.place(b, now); local dx, dz, dy = bx - ax, bz - az, by - ay
            if abs(dx) < 8000 and abs(dz) < 8000 then
              local h, v = sqrt(dx * dx + dz * dz), abs(dy)
              if h < 300 and v < 40 then add(3, a, b, fmt("%s AND %s: TOO CLOSE, %d m", a.name, b.name, round(sqrt(h * h + v * v))), "TOO CLOSE", "near")
              else      -- where they will be: the moment they are closest to each other
                local wx, wz, wy = b.vx - a.vx, b.vz - a.vz, b.vy - a.vy; local w2 = wx * wx + wz * wz; local t = w2 > 1 and -(dx * wx + dz * wz) / w2 or -1
                if t > 0 and t < 30 then local hx, hz = dx + wx * t, dz + wz * t; if hx * hx + hz * hz < 250 ^ 2 and abs(dy + wy * t) < 40 then
                  add(t < 15 and 3 or 2, a, b, fmt("%s AND %s MEET IN %d s", a.name, b.name, round(t)), "TRAFFIC", "meet") end end
              end
            end
          elseif a.air ~= b.air then      -- somebody stands on the runway of the one that lands
            local s, f = a.air and b or a, a.air and a or b
            if s.on and (f.ph == "APPROACH" or f.ph == "FLARE" or (f.ph ~= "TAKEOFF" and f.etaT and f.etaT - now < 60)) and sameRwy(s, f) then
              add(3, f, s, fmt("%s LANDS IN %s, %s IS ON THE RUNWAY", f.name, G.mmss(f.etaT and f.etaT - now), s.name), "RUNWAY", "rwy") end
          end
        end
      end
    end
  end
  table.sort(W, function(a, b) if a.lv ~= b.lv then return a.lv > b.lv end; return a.key < b.key end)
  self.warn = W; return W
end

-- ---------------------------------------------------------------- orders ---
G.AGAIN, G.TRIES = 2, 3      -- the same order once more after 2 s, three times in all (the aircraft carries it out only once), then NO ANSWER
function Fl:order(R, id, what, args, now, label)
  local a = self.ac[id]; if not a then return end
  self.seq = ((self.seq or math.random(1, 99999)) + 1) % 100000
  local c = { ref = floor(now) % 10000 * 100000 + self.seq, id = id, what = what, a = args, label = label or what:upper(), t = now, state = "SENT", n = 0 }; a.cmd = c; self:post(R, c, now); return c
end
function Fl:post(R, c, now)
  c.n, c.at = c.n + 1, now; local ok, why = R:send("cmd", { to = c.id, ["do"] = c.what, a = c.a, ref = c.ref })
  if not ok and c.n == 1 then c.state = "FAIL"; c.ansT = now; c.text = "NOT SENT: " .. tostring(why or "?") end
end
function Fl:tick(R, now)
  for _, a in pairs(self.ac) do local c = a.cmd; if c then
    if c.state == "SENT" then if now - c.at >= G.AGAIN then if c.n < G.TRIES then self:post(R, c, now) else c.state = "SILENT"; c.ansT = now end end
    elseif now - (c.ansT or c.t) > 25 then a.cmd = nil end end end
end
function G.answer(c)      -- -> text, colour
  if not c then return end
  if c.state == "SENT" then return c.label .. " ...", K.lightBlue end
  if c.state == "SILENT" then return "NO ANSWER TO " .. c.label, K.orange end
  if c.state == "FAIL" then return c.text, K.red end
  return (c.state == "OK" and "\4 " or "NO: ") .. c.text, c.state == "OK" and K.lime or K.orange
end
-- the airport of an order goes out as a place, never as a name: "HOME" of one player is not "HOME" of another. The aircraft takes its own runway there
function G.aptArgs(A) return { x = round(A.x), z = round(A.z) } end
function Fl:offer()      -- the known runways as a list for the aircraft: only those whose height is known
  local L = {}
  for _, a in ipairs(self:aptList()) do local had = {}
    for _, r in pairs(a.rw) do if a.y and r.len and r.len > 30 then
      local u, v = farEnd(r); local mx, mz = round((r.x + u) / 2), round((r.z + v) / 2); local dup; for _, q in ipairs(had) do if d2(mx, mz, q[1], q[2]) < 15 ^ 2 then dup = true end end
      if not dup then had[#had + 1] = { mx, mz }; L[#L + 1] = { n = a.nm, x1 = round(r.x), z1 = round(r.z), x2 = round(u), z2 = round(v), y = a.y } end end end end
  return L
end
return G
