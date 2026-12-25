-- Protopilot radio: encrypted messages between aircraft, tower and pocket computer. Everybody with the same group code hears each other, nobody else.
--   local radio = assert(loadfile("/pp_radio.lua", nil, _ENV))()
--   local R = radio.new{ code = "GROUP CODE", name = "PP-12", id = os.getComputerID(), kind = "plane" }      -- kind: plane | hover | tower | remote; modem = a wrapped one, or nil = finds all wireless ones
--   R:send(type, table) -> true, or false and why             (type: at most 12 letters; table: becomes JSON, at most 2 KB)
--   local from, type, table, dist, ms = R:receive(ev)         ev = { os.pullEvent() }; nil = not for us. from = id of the sender, ms = when it was sent (epoch utc)
--   R:peers() -> { [id] = { id, name, kind, t = heard at (epoch seconds), dist = metres (nil: other dimension), last = { [type] = table }, at = { [type] = sent at, epoch s } } }
--   R.on = false without a modem or a code; R.why says which. R:setup{ code =, name =, kind = } changes them. R:check() looks for the modem again (every few seconds while R.on is false)
-- A packet: { v = 1, g = group (8 hex digits), n = nonce (28 hex digits, begins with the time), b = encrypted JSON, m = MAC (32 hex digits) } on channel 7447.
-- Order of the checks, cheapest first: form and size, group, age (10 s, and not from before this radio started: it does not know which of those it had), nonce seen before, MAC, and only then it is decrypted and read as JSON. Nothing
-- received is ever run. Without a match it is dropped without a word (R.n counts them).
local radio = { CH = 7447, MAX = 2048, AGE = 10, RATE = 80, MIN = 8 }      -- MIN: shortest code the pages accept: whoever listens can try out short ones at home (6 letters: minutes, 8: hours to days, 12: hopeless). A shorter one saved earlier goes on working
local bit32 = assert(bit32, "pp_radio needs bit32")
local bxor, band, rrot, rsh = bit32.bxor, bit32.band, bit32.rrotate, bit32.rshift
local floor, byte, char, fmt, concat = math.floor, string.byte, string.char, string.format, table.concat
local T32 = 4294967296

-- ---------------------------------------------------------------- SHA-256 ---
local K, H0 = {}, {}
do      -- the constants: first 32 bits of the fractions of the cube (square) roots of the first primes, worked out exactly in whole numbers
  local function frac(p, e)      -- floor(p^(1/e) * 2^32) mod 2^32 by halving, multiplied in parts of 16 bits so that no digit is lost
    local function mul(a, b) local r = {}; for i = 1, #a + #b do r[i] = 0 end
      for i = 1, #a do local c = 0; for j = 1, #b do local v = r[i + j - 1] + a[i] * b[j] + c; r[i + j - 1] = v % 65536; c = floor(v / 65536) end; r[i + #b] = r[i + #b] + c end; return r end
    local function split(v) return { v % 65536, floor(v / 65536) % 65536, floor(v / T32) } end
    local lo, hi = 0, 8 * T32 * 4
    while hi - lo > 1 do local m = floor((lo + hi) / 2); local q = mul(split(m), split(m)); if e == 3 then q = mul(q, split(m)) end
      local big, s = false, 2 * e; local top = 0      -- m^e against p * 2^(32 e): the parts above place 2e are the whole number
      for i = #q, s + 1, -1 do top = top * 65536 + q[i] end; big = top >= p; if big then hi = m else lo = m end end
    return lo % T32
  end
  local n, p = 0, 2
  while n < 64 do local prime = true; for d = 2, floor(p ^ 0.5) do if p % d == 0 then prime = false; break end end
    if prime then n = n + 1; K[n] = frac(p, 3); if n <= 8 then H0[n] = frac(p, 2) end end; p = p + 1 end
end
local W = {}
local function block(h)      -- one round over W[1..16]; h = the state (8 numbers), changed in place
  local W, K, bxor, band, rrot = W, K, bxor, band, rrot
  for i = 17, 64 do local x, y = W[i - 15], W[i - 2]
    W[i] = (W[i - 16] + bxor(rrot(x, 7), rrot(x, 18), rsh(x, 3)) + W[i - 7] + bxor(rrot(y, 17), rrot(y, 19), rsh(y, 10))) % T32 end
  local a, b, c, d, e, f, g, q = h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8]
  for i = 1, 64 do
    local t = q + bxor(rrot(e, 6), rrot(e, 11), rrot(e, 25)) + bxor(g, band(e, bxor(f, g))) + K[i] + W[i]
    local u = bxor(rrot(a, 2), rrot(a, 13), rrot(a, 22)) + band(a, b) + band(c, bxor(a, b))
    q, g, f, e, d, c, b, a = g, f, e, (d + t) % T32, c, b, a, (t + u) % T32
  end
  h[1], h[2], h[3], h[4] = (h[1] + a) % T32, (h[2] + b) % T32, (h[3] + c) % T32, (h[4] + d) % T32
  h[5], h[6], h[7], h[8] = (h[5] + e) % T32, (h[6] + f) % T32, (h[7] + g) % T32, (h[8] + q) % T32
end
local function feed(h, s, before)      -- the whole text s, closed with the length (before = bytes that went into h earlier, a multiple of 64)
  local n = #s; s = s .. "\128" .. ("\0"):rep((55 - n) % 64)
  for p = 1, #s, 64 do
    for i = 1, 16 do local o = p + i * 4 - 4; local a, b, c, d = byte(s, o, o + 3); W[i] = a and ((a * 256 + b) * 256 + c) * 256 + d or 0 end
    if p + 64 > #s then local l = (n + (before or 0)) * 8; W[15], W[16] = floor(l / T32), l % T32 end
    block(h)
  end
  return h
end
local function copy(h) return { h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8] } end
local function raw(h) local o = {}; for i = 1, 8 do local v = h[i]; o[i] = char(floor(v / 16777216), floor(v / 65536) % 256, floor(v / 256) % 256, v % 256) end; return concat(o) end
local function hex(h, n) local o = {}; for i = 1, n or 8 do o[i] = fmt("%04x%04x", floor(h[i] / 65536), h[i] % 65536) end; return concat(o) end
function radio.sha256(s) return hex(feed(copy(H0), s)) end
local function mkKey(k)      -- HMAC: the two halves of the key worked in once, so every message saves two rounds
  if #k > 64 then k = raw(feed(copy(H0), k)) end; k = k .. ("\0"):rep(64 - #k); local r = {}
  for j, x in ipairs({ 0x36363636, 0x5c5c5c5c }) do local h = copy(H0)
    for i = 1, 16 do local a, b, c, d = byte(k, i * 4 - 3, i * 4); W[i] = bxor(((a * 256 + b) * 256 + c) * 256 + d, x) end; block(h); r[j] = h end
  return r
end
local function mac(k, s) return feed(copy(k[2]), raw(feed(copy(k[1]), s, 64)), 64) end
function radio.hmac(k, s) return hex(mac(mkKey(k), s)) end

-- The stream: block i = the inner half of HMAC-SHA256(key, nonce .. i). The text has always the same length, so the inner half alone is as good a source of
-- random numbers as the whole, for half the work
local function crypt(k, nonce, s)
  local N, o, h = {}, {}, {}; local n = #s
  for i = 1, 7 do local a, b, c, d = byte(nonce, i * 4 - 3, i * 4); N[i] = ((a * 256 + b) * 256 + c) * 256 + d end
  local k1 = k[1]
  for p = 1, n, 32 do
    for i = 1, 7 do W[i] = N[i] end; W[8] = (p - 1) / 32; W[9] = 2147483648; for i = 10, 15 do W[i] = 0 end; W[16] = 768      -- (64 + 32 bytes = 768 bits)
    for i = 1, 8 do h[i] = k1[i] end; block(h)
    for i = 0, 7 do local q = p + i * 4; if q > n then break end
      local a, b, c, d = byte(s, q, q + 3); local v = bxor(((a * 256 + (b or 0)) * 256 + (c or 0)) * 256 + (d or 0), h[i + 1])
      local w = char(floor(v / 16777216), floor(v / 65536) % 256, floor(v / 256) % 256, v % 256); o[#o + 1] = d and w or w:sub(1, n - q + 1) end
  end
  return concat(o)
end

-- ---------------------------------------------------------------- the link ---
local R = {}; R.__index = R
local function ms() return floor(os.epoch("utc")) end
local function enc(t) return (textutils.serialiseJSON or textutils.serializeJSON)(t) end
local function dec(s) return (textutils.unserialiseJSON or textutils.unserializeJSON)(s) end
function radio.clean(c) return (tostring(c or ""):upper():gsub("[^A-Z0-9]", "")) end      -- a code: capital letters and digits, so that it is typed the same way everywhere
function radio.newCode()      -- 12 letters and digits by chance, none that look alike (no 0 O 1 I)
  local s = {}; for i = 1, 16 do s[i] = tostring(math.random()) end; s[17] = tostring({}) .. os.epoch("utc") .. "/" .. os.clock() .. "/" .. os.getComputerID()
  local h, A, o = feed(copy(H0), concat(s, " ")), "ABCDEFGHJKLMNPQRSTUVWXYZ23456789", ""
  for i = 1, 12 do local n = floor(h[(i - 1) % 8 + 1] / (i > 8 and 4096 or 1)) % 32 + 1; o = o .. A:sub(n, n) end; return o
end
local function word(s, n) s = tostring(s or ""):upper():gsub("[^A-Z0-9%-]", ""):sub(1, n); return s end
function radio.new(o)
  local r = setmetatable({ id = o.id or os.getComputerID(), own = o.modem, name = "?", kind = "plane", mods = {}, seen = {}, L = {}, c = 0, on = false, t0 = ms(),
    n = { tx = 0, ok = 0, form = 0, group = 0, old = 0, again = 0, mac = 0, json = 0, busy = 0 } }, R)
  r:setup(o); return r
end
function R:setup(o)
  if o.name then self.name = word(o.name, 10) end; if o.kind then self.kind = word(o.kind, 8):lower() end
  if o.code then local c = radio.clean(o.code)
    if c == "" then self.ke, self.km, self.g = nil, nil, nil
    elseif c ~= self.code or not self.g then      -- 60 rounds more: trying out codes takes longer, starting takes no noticeable time
      local h = raw(feed(copy(H0), "Protopilot radio 1 " .. c)); for i = 1, 60 do h = raw(mac(mkKey(h), i .. c)) end
      local k = mkKey(h); self.ke, self.km, self.g = mkKey(raw(mac(k, "encrypt"))), mkKey(raw(mac(k, "mac"))), hex(mac(k, "group"), 1); self.L = {} end
    self.code = c end
  self:check()
end
function R:check()
  self.mods = {}
  if self.own then self.mods[1] = self.own
  elseif peripheral and peripheral.find then local ok, l = pcall(function() return { peripheral.find("modem", function(_, m) return m.isWireless() end) } end); if ok then self.mods = l end end
  for _, m in ipairs(self.mods) do pcall(function() if not m.isOpen(radio.CH) then m.open(radio.CH) end end) end
  self.on = #self.mods > 0 and self.g ~= nil; self.why = #self.mods == 0 and "NO MODEM" or not self.g and "NO CODE" or nil
  return self.on
end
function R:close() for _, m in ipairs(self.mods) do pcall(m.close, radio.CH) end; self.on = false; self.why = "OFF" end
function R:send(ty, t)
  if not self.on then return false, self.why or "OFF" end
  local ok, s = pcall(enc, { i = self.id, n = self.name, k = self.kind, t = ty, d = t or {} })
  if not ok or type(s) ~= "string" then return false, "NOT SENDABLE" end
  if #s > radio.MAX then return false, "TOO LONG" end
  local e = ms(); self.c = (self.c + 1) % 65536
  local n = fmt("%06x%06x%06x%04x%06x", floor(e / 16777216) % 16777216, e % 16777216, self.id % 16777216, self.c, math.random(0, 16777215))
  local b = crypt(self.ke, n, s); local p = { v = 1, g = self.g, n = n, b = b, m = hex(mac(self.km, "1" .. self.g .. n .. b), 4) }
  local sent; for _, m in ipairs(self.mods) do if pcall(m.transmit, radio.CH, radio.CH, p) then sent = true end end      -- (two modems: heard twice, the second copy counts as seen before)
  if not sent then self.on = false; self.why = "NO MODEM"; return false, self.why end
  self.n.tx = self.n.tx + 1; return true
end
function R:receive(ev)
  if type(ev) ~= "table" or ev[1] ~= "modem_message" or ev[3] ~= radio.CH then return end
  local p, N = ev[5], self.n; if not self.g or not self.on then return end
  if type(p) ~= "table" or p.v ~= 1 or type(p.g) ~= "string" or type(p.n) ~= "string" or type(p.b) ~= "string" or type(p.m) ~= "string"
    or #p.n ~= 28 or #p.m ~= 32 or #p.b < 2 or #p.b > radio.MAX or not p.n:find("^%x+$") then N.form = N.form + 1; return end
  if p.g ~= self.g then N.group = N.group + 1; return end
  local now = ms(); local at = tonumber(p.n:sub(1, 6), 16) * 16777216 + tonumber(p.n:sub(7, 12), 16)
  if math.abs(now - at) > radio.AGE * 1000 or at < self.t0 then N.old = N.old + 1; return end
  if self.seen[p.n] then N.again = N.again + 1; return end
  -- somebody floods the channel: no more than RATE of them are worked on each second
  if math.abs(now - (self.rt or 0)) >= 1000 then self.rt, self.rn = now, 0
    for k, v in pairs(self.seen) do if now - v > radio.AGE * 1000 then self.seen[k] = nil end end end
  self.rn = self.rn + 1; if self.rn > radio.RATE then N.busy = N.busy + 1; return end
  local m, d = hex(mac(self.km, "1" .. p.g .. p.n .. p.b), 4), 0; for i = 1, 32 do d = d + bxor(byte(m, i), byte(p.m, i)) end
  if d ~= 0 then N.mac = N.mac + 1; return end
  self.seen[p.n] = at
  local ok, t = pcall(dec, crypt(self.ke, p.n, p.b))
  if not ok or type(t) ~= "table" or type(t.i) ~= "number" or t.i % 1 ~= 0 or type(t.t) ~= "string" or #t.t > 12 or type(t.d) ~= "table" then N.json = N.json + 1; return end
  if t.i == self.id then return end
  local q = self.L[t.i]
  if not q then local c, old = 0, nil; for k, v in pairs(self.L) do c = c + 1; if not old or v.t < self.L[old].t then old = k end end
    if c >= 60 then self.L[old] = nil end; q = { id = t.i, last = {}, at = {} }; self.L[t.i] = q end
  q.name, q.kind, q.t, q.dist = word(t.n, 10), word(t.k, 8):lower(), now / 1000, type(ev[6]) == "number" and ev[6] or nil
  if q.name == "" then q.name = "ID" .. t.i end
  if at / 1000 >= (q.at[t.t] or 0) then q.last[t.t], q.at[t.t] = t.d, at / 1000 end      -- (one that overtook another on the way does not bring the old place back)
  N.ok = N.ok + 1; return t.i, t.t, t.d, q.dist, at
end
function R:peers()      -- everybody heard in the last 15 minutes
  local now = ms() / 1000; for k, v in pairs(self.L) do if now - v.t > 900 then self.L[k] = nil end end; return self.L
end
return radio
