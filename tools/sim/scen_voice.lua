-- Any other scenario (BASE=file, default scen_apt) with a speaker that behaves like the one of the game, for the add-on "voice" (PP=voice).
-- It has room for one waiting buffer; that goes to the players when less than 0.5 s are left there; stop() also forgets what came in the same tick.
-- SPKR=none: no speaker.  SPKOFF=ph / SPKON=ph: taken away / put back when that phase begins (SPKHOW=error: by cable, a call fails instead of giving nil)
-- VWAV=file: what a player hears, as a WAV file.  VCMD="t=cmd;t=cmd": commands typed at a time.  VLOG=1: print the log.  Checks: see report
local S = dofile(os.getenv("BASE") or "tools/sim/scen_apt.lua")
local E = os.getenv
local log, seg, st = {}, {}, { full = 0, calls = 0, same = 0, bad = 0, gap = 0, maxT = 0 }
local word, inWord = 0, 0      -- which one is being said, which one the last buffer belonged to
local there, pend, stop, cEnd, inTick, open = E("SPKR") ~= "none", nil, false, 0, 0, 0
local function L(s) log[#log + 1] = s end
local clock = os.clock
local spk = {
  playAudio = function(b, v)
    if not there then if E("SPKHOW") == "error" then error("No such peripheral", 0) end return nil end
    st.calls = st.calls + 1; inTick = inTick + 1; if inTick > 1 then st.same = st.same + 1 end
    if type(b) ~= "table" or #b < 1 or #b > 131072 or type(v) ~= "number" or v < 0 or v > 3 then st.bad = st.bad + 1 end
    for i = 1, #b do local x = b[i]; if x % 1 ~= 0 or x < -128 or x > 127 then st.bad = st.bad + 1 end end
    if pend or stop then st.full = st.full + 1; return false end
    if st.used then st.gap = st.gap + 1 end; st.used = true; pend = b; return true      -- (a second piece on a speaker not cleared: on a moving aircraft the rest is lost. Counted with the gaps)
  end, stop = function() if there then stop = true; st.used = false end end,
  playNote = function(i, v, n) if there then L(("%.2f TONE %s %s"):format(SIM.t - (S.t0 or 1000), i, n)) end return true end }
S.t0 = S.t0 or 1000
local pf, pn = peripheral.find, peripheral.getName
local far = E("SPKR") == "router"      -- not wired: two of them, 3 and 13 blocks behind the router; the nearer one is the real one
peripheral.find = function(k, ...) if k == "speaker" then if there and not far then return spk end return nil end return pf(k, ...) end
if far then
  local R = pf("peripheral_router"); local gt, wr = R.getType, R.wrap; local other = { playAudio = function() error("the wrong speaker") end, playNote = spk.playNote, stop = spk.stop }
  R.getType = function(x, y, z) st.asked = (st.asked or 0) + 1; if y == -1 and z == -1 and there and (x == 3 or x == 13) then return "speaker" end return gt(x, y, z) end
  R.wrap = function(x, y, z) if y == -1 and z == -1 and (x == 3 or x == 13) then return x == 3 and spk or other end return wr(x, y, z) end
end
peripheral.getName = function(p) if p == spk then return "top" end return pn and pn(p) end
local function disk(p, s) SIM.disk[p] = s end
local init = S.init
function S.init(sim, P)
  local f = io.open(E("VDAT") or "src/pp_voice.dat", "rb"); if f and E("VDAT") ~= "none" then disk("/pp_voice.dat", f:read("a")); f:close() end
  if init then return init(sim, P) end
end
local evs = {}; for t, c in (E("VCMD") or ""):gmatch("([%d%.]+)=([^;]+)") do evs[#evs + 1] = { tonumber(t), c } end
local every, ph0, hooked, sec = S.every, nil, false, {}
function S.every(F, sim, P, el)
  local V = F.api.FR.ao.mods.voice; local t = sim.t
  if V and not hooked then hooked = true; V.log = function(w, k) if w == "say" then word = word + 1 end; L(("%.2f %-4s %-9s ra %.1f vs %+.1f V %.0f roll %.0f %s"):format(sim.t - S.t0, w, k or "", F.S.ra, F.S.vs, F.S.V, F.S.roll, F.M.phase)) end end
  if F.M.phase ~= ph0 then
    ph0 = F.M.phase; L(("%.2f ---- %s"):format(t - S.t0, ph0))
    if E("SPKOFF") == ph0 then there = false; pend = nil; L("       speaker taken away") elseif E("SPKON") == ph0 then there = true; L("       speaker put back") end
  end
  for _, e in ipairs(evs) do if not e.d and el >= e[1] then e.d = true; F.cmd(e[2]); L(("%.2f CMD %s -> %s"):format(t - S.t0, e[2], tostring(F.M.msg))) end end
  -- the speaker's own tick
  if inTick > st.maxT then st.maxT = inTick end; inTick = 0
  if stop then stop = false; pend = nil; if cEnd > t then local s = seg[#seg]; for i = #seg, 1, -1 do if seg[i].t >= t then seg[i].cut = 0 elseif seg[i].t + #seg[i].b / 48000 > t then seg[i].cut = math.floor((t - seg[i].t) * 48000) end end end; cEnd = 0; SIM.event("speaker_audio_empty", "top")
  elseif pend and there and t >= cEnd - 0.5 then
    local at = math.max(t, cEnd); if at > cEnd + 1e-6 and word == inWord then st.gap = st.gap + 1 end; inWord = word
    seg[#seg + 1] = { t = at, b = pend }; cEnd = at + #pend / 48000; pend = nil; SIM.event("speaker_audio_empty", "top")
  end
  if every then return every(F, sim, P, el) end
end
local rep = S.report
function S.report(F, sim, P)
  local r = rep and rep(F, sim, P) or ""
  if E("VLOG") then print(table.concat(log, "\n")) end
  if E("VWAV") then
    local n = math.floor((sim.t - S.t0) * 48000 + 24000); local T0 = S.t0; local by, z = {}, ("\128"):rep(4800); local cu = 0
    table.sort(seg, function(a, b) return a.t < b.t end)
    local f = io.open(E("VWAV"), "wb"); f:write("RIFF" .. ("<I4"):pack(36 + n) .. "WAVEfmt " .. ("<I4I2I2I4I4I2I2"):pack(16, 1, 1, 48000, 48000, 1, 8) .. "data" .. ("<I4"):pack(n))
    for _, s in ipairs(seg) do
      local a, m = math.floor((s.t - T0) * 48000 + 0.5), s.cut or #s.b; while a - cu > 4800 do f:write(z); cu = cu + 4800 end; if a > cu then f:write(("\128"):rep(a - cu)); cu = a end
      local o = {}; for i = 1, m do o[i] = string.char(s.b[i] + 128) end; f:write(table.concat(o)); cu = cu + m
    end
    while n - cu > 4800 do f:write(z); cu = cu + 4800 end; f:write(("\128"):rep(math.max(n - cu, 0))); f:close()
  end
  local said, tone = {}, 0; for _, l in ipairs(log) do local k = l:match("^%S+ say +(%S+)"); if k then said[#said + 1] = k end; if l:find(" TONE ", 1, true) then tone = tone + 1 end end
  local V = F.api.FR.ao.mods.voice; print(("VOICE said: %s"):format(table.concat(said, " ")))
  print(("VOICE n=%d tones=%d calls=%d full=%d inonetick=%d badbuf=%d gaps=%d errs=%s status=%s"):format(#said, tone, st.calls, st.full, st.maxT, st.bad, st.gap, tostring(F.api.FR.ao.bad.voice or 0), V and V.status() or "-"))
  return r
end
return S
