-- Protopilot add-on: the cockpit voice. It says what the crew of an airliner hears: heights before the landing, V1 / rotate / positive rate, warnings.
-- Needs a speaker next to the computer, on a wired modem, or anywhere within 12 blocks (reached through the peripheral router), and the sounds /pp_voice.dat. Without them the tones of the flight computer stay.
-- Sounds: 2 bits a sample, see suite/voice/codec.py. Decoded in small steps ahead of time, and every callout is given to the speaker in ONE piece: on a moving
-- aircraft the game starts a new sound for every piece and throws away what waits when the first one ends (heard as words cut off, 2026-12-24).
local m = { title = "VOICE" }
local F, S, M, FR, CFG
local floor, abs, max, min, byte = math.floor, math.abs, math.max, math.min, string.byte
local set = { on = true, vol = 3, hgt = true, to = true, warn = true, sys = true, at = "" }      -- at: where the speaker without a cable stands, seen from the router
local VOL = { 0.3, 0.6, 1, 2, 3 }      -- above 1 it is not louder but heard further away
local spk, spkN, P, err, lost
local via, looked, want, busy, notes = nil, nil, nil, nil, {}      -- via: the speaker is reached through the router; its calls take a tick each
local function now() return os.epoch("utc") / 1000 end

-- ------------------------------------------------------------- the sounds ---
local S1, S3 = {}, {}; for i = 0, 47 do local s = floor(4 * 1.1 ^ i + 0.5); S1[i], S3[i] = floor(s / 2), floor(s * 1.5) end
function m.pack(s)
  local h, p = (s or ""):match("^PPVOICE1\n(.-)\n\n()"); if not h then return nil, "BAD FILE" end
  local R = { a = {}, c = {}, names = {}, s = s }; local l1, rest = h:match("^([^\n]+)(.*)$")
  for v in l1:gmatch("%S+") do R.a[#R.a + 1] = tonumber(v) end
  for n, f, b in rest:gmatch("\n(%S+) (%d+) (%d+)") do R.c[n] = { tonumber(f), p, tonumber(b) }; R.names[#R.names + 1] = n; p = p + tonumber(b) end
  if #R.a ~= 32 or p ~= #s + 1 then return nil, "FILE CUT OFF" end
  return R
end
function m.decoder(R, name)      -- gives a function: the next n pieces (7.5 or 10 ms each) as 48 kHz samples, nil at the end
  local c, s, A = R.c[name], R.s, R.a; local f, p, e = c[1], c[2], c[2] + c[3]
  local y1, y2, ix, q = 0, 0, 0, f * 16
  return function(n, o)      -- o: put behind what is in there
    if p >= e then return end
    o = o or {}; local k = #o
    while n > 0 and p < e do
      local fl = byte(s, p)
      for h = 0, 1 do
        local i = (h == 0 and fl % 16 or floor(fl / 16)) * 2; local a1, a2 = A[i + 1], A[i + 2]
        for j = p + 1 + h * 15, p + 15 + h * 15 do
          local b = byte(s, j)
          for _ = 1, 4 do
            local v, d = b % 4; b = (b - v) / 4
            if v % 2 == 1 then d = S3[ix]; ix = ix + 2; if ix > 47 then ix = 47 end else d = S1[ix]; if ix > 0 then ix = ix - 1 end end
            v = floor((a1 * y1 + a2 * y2) / 64) + (v > 1 and -d or d); if v > 2047 then v = 2047 elseif v < -2047 then v = -2047 end
            local x, g = y1 * f, v - y1
            for t = 1, f do o[k + t] = floor((x + g * t) / q) end
            k = k + f; y2, y1 = y1, v
          end
        end
      end
      p = p + 31; n = n - 1
    end
    return o
  end
end

-- ------------------------------------------------------- what can be said ---
-- words (a number = pause in s); how urgent; which switch; how long it may wait (s); how soon it may come again (s, from start to start)
local PH = {
  pull = { { "terrain", 0.06, "terrain", 0.1, "pullup" }, 9, "warn", 1, 3.5 }, peak = { { "terrain", 0.06, "terrain" }, 9, "warn", 1, 8 }, low = { { "toolow" }, 8, "warn", 1.5, 8 },
  sink = { { "sink" }, 7, "warn", 0.6, 3 }, bank = { { "bank" }, 7, "warn", 0.6, 3.5 }, speed = { { "speed", 0.08, "speed" }, 7, "warn", 0.6, 5 },
  traffic = { { "traffic", 0.08, "traffic" }, 7, "warn", 2, 8 }, climb = { { "climb", 0.08, "climb" }, 7, "warn", 4, 5 }, descend = { { "descend", 0.08, "descend" }, 7, "warn", 4, 5 }, clear = { { "clear" }, 5, "warn", 4, 5 }, engine = { { "engine" }, 6, "sys", 4, 4 },
  goaround = { { "goaround" }, 6, "sys", 2, 5 }, apoff = { { "apoff" }, 6, "sys", 4, 3 },
  v1 = { { "v1" }, 4, "to", 0.3, 9 }, rotate = { { "rotate" }, 4, "to", 1.0, 9 }, positive = { { "positive" }, 3, "to", 1.5, 9 },
  minimums = { { "minimums" }, 3, "hgt", 0.35, 5 }, retard = { { "retard" }, 3, "hgt", 0.5, 5 },
  h1000 = { { "1000" }, 3, "hgt", 1.5, 5 }, h500 = { { "500" }, 3, "hgt", 1.5, 5 }, h100 = { { "100" }, 3, "hgt", 0.35, 5 },
}
local H = { 1000, 500, 100, 50, 40, 30, 20, 10 }
for i = 4, 8 do PH["h" .. H[i]] = { { tostring(H[i]) }, 3, "hgt", 0.35, 5 } end
local ORDER = { "h1000", "h500", "h100", "minimums", "h50", "h40", "h30", "h20", "h10", "retard", "v1", "rotate", "positive", "goaround", "apoff", "engine", "clear", "traffic", "climb", "descend", "speed", "bank", "sink", "low", "pull" }
local SAY = { h1000 = "ONE THOUSAND", h500 = "FIVE HUNDRED", h100 = "ONE HUNDRED", h50 = "FIFTY", h40 = "FORTY", h30 = "THIRTY", h20 = "TWENTY", h10 = "TEN", v1 = "V1", positive = "POSITIVE RATE",
  goaround = "GO AROUND", apoff = "AUTOPILOT OFF", engine = "ENGINE FAILURE", traffic = "TRAFFIC, TRAFFIC", climb = "CLIMB, CLIMB", descend = "DESCEND, DESCEND", clear = "CLEAR OF CONFLICT", speed = "SPEED, SPEED", bank = "BANK ANGLE", sink = "SINK RATE", low = "TOO LOW, TERRAIN", pull = "TERRAIN, PULL UP", peak = "TERRAIN, TERRAIN" }
-- messages of the flight computer that are spoken
local MSG = { { "^PULL UP", "pull" }, { "^MOUNTAIN AHEAD", "pull" }, { "^PEAK AHEAD", "peak" }, { "^GROUND! AUTO", "low" }, { "^BELOW MSA", "low" }, { "^SPEED LOW", "speed" }, { "^ALPHA PROT", "speed" }, { "^TRAFFIC RULES" }, { "^TRAFFIC .*: CLIMBING TO", "traffic", "climb" }, { "^TRAFFIC .*: DESCENDING TO", "traffic", "descend" }, { "^TRAFFIC", "traffic" }, { "^CLEAR OF TRAFFIC", "clear" },
  { "^ENGINES? ?%d* OUT", "engine" }, { "^PROPELLER .*LAND SOON", "engine" }, { "^A PROPELLER STOPPED", "engine" }, { "^RTO: ENGINE", "engine" }, { "^RTO: A? ?PROPELLER", "engine" }, { "^DRILL: ENGINE %d+ OFF", "engine" },
  { "^GO AROUND", "goaround" }, { "^AUTOPILOT OFF", "apoff" }, { "^APPROACH LEFT", "apoff" }, { "^YOU ARE FLYING", "apoff" } }
local function ofMsg(s) s = tostring(s); for _, q in ipairs(MSG) do if s:find(q[1]) then return q[2], q[3] end end end

-- ----------------------------------------------------------------- player ---
local cur, wait, last, free = nil, {}, {}, 0      -- what is said now; what waits; when each was said; until when the speaker still sounds
local ready4, used = {}, false      -- callouts already decoded; whether the speaker has to be cleared before it gets the next one
local function build(k, n)      -- decodes up to n more pieces of a callout; gives its samples when it is complete
  local c = ready4[k]; if not c then c = { b = {}, i = 1 }; ready4[k] = c end
  while not c.done do
    local w, b = PH[k][1][c.i], c.b
    if not w then c.done = true
    elseif type(w) == "number" then local l = #b; for i = l + 1, l + floor(w * 48000) do b[i] = 0 end; c.i = c.i + 1
    else c.d = c.d or m.decoder(P, w); if n <= 0 then return end; if c.d(n, b) then n = n - 25 else c.d = nil; c.i = c.i + 1 end end
  end
  return c.b
end
m.log = nil      -- (tests put a function here)
local function ready() return spk and P and set.on and FR.set.sound ~= false end
local function say(k, test)
  local q = PH[k]; if not q or FR.noSay and FR.noSay[k] and not test or not (spk and P) or not test and not (ready() and set[q[3]]) or k == "speed" and not test and FR.syOn then return false end      -- (a steep approach is flown slowly on purpose)
  local t = now(); if not test and t - (last[k] or -99) < q[5] then return true end
  last[k] = t; if test then wait = {} end
  wait[#wait + 1] = { k = k, q = q, t = t, pri = test and 3 or q[2], test = test }; return true
end
m.say = say
local function feed(t)      -- at most one call to the speaker a tick
  for i = #wait, 1, -1 do local w = wait[i]; if t - w.t > w.q[4] + (w.pri == 3 and w.test and 3 or w.dec and 0.6 or 0) then table.remove(wait, i); if m.log then m.log("late", w.k) end end end
  local b; for i, w in ipairs(wait) do if not b or w.pri > wait[b].pri then b = i end end
  if cur and t >= free then cur = nil end
  if cur and not (b and wait[b].pri > cur.pri and wait[b].pri >= 6) then return end      -- a warning does not wait for a callout
  if cur or used and t >= free + (b and 0.1 or 0.3) then      -- (the players hear it a little later than it was sent)
    pcall(spk.stop); if cur and m.log then m.log("cut", cur.k) end; cur, used, free = nil, false, min(free, t); return end      -- (the speaker forgets what comes in the same tick)
  if used or not b then return end
  local w = wait[b]; local s = build(w.k, 50); if not s then w.dec = true; return end
  local ok, r = pcall(spk.playAudio, s, VOL[set.vol] or 1); if via then t = now() end
  if not ok or r == nil then spk, cur, wait, lost, used = nil, nil, {}, t, false; if via then via, FR.spk = nil, nil end; if m.log then m.log("lost") end; return end      -- the speaker is gone
  used = true; if not r then return end      -- (still busy with something else: cleared, then once more)
  table.remove(wait, b); cur, free = w, t + #s / 48000; m.last, m.lastT = w.k, t; if m.log then m.log("say", w.k) end
end
local AHEAD = { "pull", "v1", "rotate", "positive" }; for _, k in ipairs(ORDER) do AHEAD[#AHEAD + 1] = k end
local function ahead()      -- decodes what may be needed on this flight, a little at a time
  if M.phase == "PARKED" then if next(ready4) then ready4 = {} end; return end
  for _, k in ipairs(AHEAD) do local c = ready4[k]; if not (c and c.done) and set[PH[k][3]] then build(k, 16); return end end
end

-- ------------------------------------------------------- what it looks at ---
local W = {}
local function height(t)      -- radio heights on the way down
  local r = S.ra + min(S.vs, 0) * 0.15; local o, dt = W.ra, t - (W.raT or t); W.ra, W.raT = r, t      -- 0.15 s ahead: so long takes the sound to come
  if not o or abs(o - r) > max(4, abs(S.vs) * dt * 3) or FR.em then return end      -- (a jump: the height counts from the runway now)
  local land = M.phase == "APPROACH" or M.phase == "FLARE" or FR.mlOn and FR.mlOn() and FR.ml and FR.ml.ldg
  for _, h in ipairs(H) do if o > h and r <= h and (land or h >= 500) then for i = #wait, 1, -1 do if wait[i].pri == 3 then table.remove(wait, i) end end; say("h" .. h) end end
  if M.phase == "APPROACH" and o > 60 and r <= 60 then say("minimums") end
  if land and not W.ret and r <= 6 then W.ret = true; say("retard") end
end
local function look(t)
  local ph = M.phase; local fly = ph == "AIR" or ph == "APPROACH" or ph == "FLARE"; local v = S.V
  if ph == "TAKEOFF" then
    local a = (v - (W.v or v)) / max(t - (W.vT or t), 0.05); W.a = (W.a or 0) * 0.8 + a * 0.2; W.v, W.vT, W.up = v, t, true
    local vr = CFG.Vr * FR.vk()
    if not FR.first then
      if not W.v1 and (v + W.a * 0.75 >= vr or v > vr * 0.5 and not FR.canStop()) then W.v1 = true; say("v1") end
      if not W.rot and M.rotate then W.rot = true; say("rotate") end
    end
  else W.v, W.v1, W.rot, W.a = nil, nil, nil, 0 end
  if FR.mlR then W.up = true; if FR.mlR.said and not W.rot then W.rot = true; say("rotate") end; return end      -- taking off by hand
  if not fly then W = { up = W.up and ph == "TAKEOFF", v = W.v, vT = W.vT, a = W.a, v1 = W.v1, rot = W.rot, ret = ph == "ROLLOUT" and W.ret or nil }; return end
  if W.up and S.ra > 4 and S.vs > (FR.vsPos or 1.5) then W.up = nil; say("positive") end
  if S.vs < -0.3 then height(t) else W.ra = nil; if S.ra > 30 then W.ret = nil end end
  if S.onGround then return end
  if M.pullUp or FR.mtn and S.clk - FR.mtn < 1 then say("pull"); return end
  -- sinks too fast for this height; on the way in: much faster than it means to
  local sink, plan = -S.vs, FR.vsPlan or v * math.sin(math.rad(max(-(F.T.fpa or 0), 0))); local bad
  if ph == "AIR" then bad = sink > 6 and S.ra < 150 and S.ra < sink * 9 and M.vert ~= "GS" else bad = S.ra < 100 and S.ra > 2 and sink > plan + 3 + S.ra * 0.05 and sink > 4 and not FR.syOn and not FR.syW end
  W.sk = bad and (W.sk or t) or nil; if W.sk and t - W.sk > 0.3 then say("sink") end
  if abs(S.roll) > max(36, abs(F.T.bank or 0) + 8, (CFG.maxBank or 25) + 8) then say("bank") end
  W.sl = (S.ra > 10 and ph ~= "FLARE" and (S.alphaM or 0) > (CFG.alphaProt or 15) - 1.5) and (W.sl or t) or nil; if W.sl and t - W.sl > 0.5 then say("speed") end      -- close to the stall protection
  if W.ap and not M.ap and ph == "AIR" and t - (last.goaround or 0) > 1 then say("apoff") end; W.ap = M.ap
end

-- --------------------------------------------------------------- the slot ---
local function save()      -- (written beside it first: on a full disk the old settings stay)
  local p = "/voice.txt"; if not pcall(function() local f = fs.open(p .. ".tmp", "w"); f.write(textutils.serialize(set)); f.close(); if fs.exists(p) then fs.delete(p) end; fs.move(p .. ".tmp", p) end) then pcall(fs.delete, p .. ".tmp") end
end
function m.init(f)
  F = f; S, M, FR, CFG = F.S, F.M, F.api.FR, F.CFG
  pcall(function() local h = fs.open("/voice.txt", "r"); local t = textutils.unserialize(h.readAll()); h.close(); for k, v in pairs(t) do if type(v) == type(set[k]) then set[k] = v end end end)
  set.vol = max(1, min(5, floor(set.vol)))
  local ok, s = pcall(function() local h = fs.open("/pp_voice.dat", "rb"); local s = h.readAll(); h.close(); return s end)
  if ok then P, err = m.pack(s) else err = "NO SOUND FILE" end
  F.say = function(k) local ok, r = pcall(say, k); return ok and r end      -- for the other add-ons: F.say("traffic")
  if not FR.toneHook then local old = FR.play      -- what the voice says needs no tone
    FR.play = function(k, s) local ok, r = pcall(m.tone, k, s or M.msg); if ok and r and (FR.ao.bad.voice or 0) < 5 then return end; return old(k, s) end end
end
function m.tone(k, s)      -- true = the voice says that
  if not ready() then return end
  if tostring(k):find("^h%d") then return set.hgt end
  local w = (k == "warn" or k == "off") and ofMsg(s); return w and set[PH[w][3]] or nil
end
function m.note(s)
  local k, k2 = ofMsg(s); if not k then return end
  if k2 then last[k2 == "climb" and "descend" or "climb"] = nil end      -- (the other way was said a moment ago: turning back once more has to be said too)
  if k == "clear" or k2 or tostring(s):find(": LEVEL AT ", 1, true) then for i = #wait, 1, -1 do local w = wait[i].k; if w == "climb" or w == "descend" or w == "clear" or k == "clear" and w == "traffic" then table.remove(wait, i); last[w] = nil end end end      -- (what no longer holds is not said any more)
  say(k); if k2 then say(k2) end
end
-- a speaker without a cable: the nearest one within 12 blocks of the router, 120 places a tick, only while parked
local function there(o)
  local R = peripheral.find("peripheral_router"); local x, y, z = o:match("^(%-?%d+) (%-?%d+) (%-?%d+)$"); if not R or not z then return end
  x, y, z = tonumber(x), tonumber(y), tonumber(z); local ok, ty = pcall(R.getType, x, y, z); if not ok or ty ~= "speaker" then return end
  local ok2, w = pcall(R.wrap, x, y, z); if ok2 and type(w) == "table" and w.playAudio then return w, floor(math.sqrt(x * x + y * y + z * z) + 0.5) .. " blocks away" end
end
local function search()      -- -> place | nil, true = broken off
  local R = peripheral.find("peripheral_router"); if not R or not R.getType then return end
  local best, bd, J = nil, nil, {}
  local function go() if #J > 0 then parallel.waitForAll(table.unpack(J)); J = {} end return M.phase == "PARKED" end
  for r = 0, 12 do
    for x = -r, r do for z = -r, r do if max(abs(x), abs(z)) == r then for y = -6, 6 do
      J[#J + 1] = function() local ok, ty = pcall(R.getType, x, y, z); if ok and ty == "speaker" then local d = x * x + y * y + z * z; if not bd or d < bd then best, bd = ("%d %d %d"):format(x, y, z), d end end end
      if #J >= 120 and not go() then return nil, true end
    end end end end
    if not go() then return nil, true end; if best then return best end
  end
end
-- the tones of the flight computer for such a speaker: it only leaves them here, so that the control of the aircraft never waits for a sound
local tones = { playNote = function(...) if #notes < 12 then notes[#notes + 1] = { ... } end return true end }
local function find()
  local ok, p = pcall(peripheral.find, "speaker"); p = ok and p or nil; if p and not p.playAudio then p = nil end
  if p then
    if via then via, FR.spk = nil, nil end
    if not spk or not spkN then local o, n = pcall(peripheral.getName, p); spkN = o and n or "FOUND" end
    spk = p; return end
  if not (via and spk) then
    local name; p, name = there(set.at)
    if not p and (want or not looked) and M.phase == "PARKED" and not FR.radarBusy then
      local asked = want; busy = true; local ok2, a, off = pcall(search); busy, want = nil, nil; looked = not (ok2 and off)
      if ok2 and a then set.at = a; save(); p, name = there(a) end
      if asked and p and P then say("h100", true) elseif asked and not p then F.api.msg("NO SPEAKER: PUT ONE NEAR THE COMPUTER") end
    end
    spk, via = p, p and true or nil; spkN = name
  end
  if via then FR.spk = tones end
end
function m.loop()
  local scan = -9
  while true do
    local t = now(); if t < scan then scan, wait, cur, free, used = -9, {}, nil, 0, true end
    if not cur and (t - scan > 4 or want and not spk) then scan = t; find() end
    if ready() then look(t) else W = {} end
    if notes[1] then local J = {}; for i, n in ipairs(notes) do J[i] = function() if spk then pcall(spk.playNote, table.unpack(n)) end end end; notes = {}; parallel.waitForAll(table.unpack(J)) end
    if spk and P then feed(t); if not cur and #wait == 0 and ready() then ahead() end end
    sleep((cur or used or #wait > 0 or want or S.ra < 120 and M.phase ~= "PARKED") and 0.05 or not spk and 1 or FR.idling and 1 or M.phase == "PARKED" and 0.3 or 0.1)
  end
end
function m.status() return (busy and "LOOKING") or (not spk and "NO SPEAKER") or (not P and "NO FILE") or (set.on and "ON" or "OFF") end
function m.cmd(c, a)
  if c ~= "voice" then return end
  local w = a[2]
  if w == "on" or w == "off" then set.on = w == "on" elseif w == "vol" and tonumber(a[3]) then set.vol = max(1, min(5, floor(tonumber(a[3]))))
  elseif w == "test" then m.test(a[3]); return true elseif w and type(set[w]) == "boolean" then set[w] = a[3] ~= "off" end
  save(); F.api.msg("VOICE: " .. m.status()); return true
end
function m.test(k)      -- one after the other, or the one named
  if not spk then
    if M.phase ~= "PARKED" then return "NO SPEAKER" end
    want = true; return "LOOKING FOR A SPEAKER"
  elseif not P then return err end
  if not PH[k] then m.ti = (m.ti or 0) % #ORDER + 1; k = ORDER[m.ti] end
  say(k, true); return SAY[k] or k:upper()
end
function m.page(t, kit)
  local tx, btn, C = kit.tx, kit.btn, colors
  tx(t, 2, 3, "COCKPIT VOICE", C.cyan, C.black)
  tx(t, 2, 4, (busy and "LOOKING FOR A SPEAKER" or not spk and "NO SPEAKER WITHIN 12 M" or not P and err or "Speaker: " .. tostring(spkN)):sub(1, 24), (spk and P) and C.lightGray or C.orange, C.black)
  if FR.set.sound == false then tx(t, 2, 5, "SOUND IS OFF (SYSTEMS)", C.orange, C.black) end
  local function sw(x1, y, x2, k, label) btn(t, x1, y, x2, y + 1, label, set[k] and C.green or C.gray, C.white, function() set[k] = not set[k]; save() end) end
  sw(2, 6, 9, "on", set.on and "ON" or "OFF")
  tx(t, 11, 6, "VOLUME " .. set.vol, C.white, C.black)
  btn(t, 11, 7, 17, 7, "-", C.blue, C.white, function() set.vol = max(1, set.vol - 1); save(); if spk and P then m.test("h100") end end)
  btn(t, 19, 7, 25, 7, "+", C.blue, C.white, function() set.vol = min(5, set.vol + 1); save(); if spk and P then m.test("h100") end end)
  sw(2, 9, 12, "hgt", "HEIGHTS"); sw(14, 9, 25, "to", "TAKEOFF"); sw(2, 12, 12, "warn", "WARNINGS"); sw(14, 12, 25, "sys", "AUTOPILOT")
  if m.last then tx(t, 2, 15, ('"' .. (SAY[m.last] or m.last:upper()) .. '"'):sub(1, 24), now() - m.lastT < 2 and C.lime or C.lightGray, C.black) end
  kit.bottom(t, { { "BACK", C.gray, nil, function() kit.EZ.scr = "ext" end }, { "TEST", C.blue, nil, function() return m.test() end } })
end
return m
