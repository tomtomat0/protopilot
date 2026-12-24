-- Any other scenario (BASE=file, default scen_apt) with HUD glasses and a monitor for the add-on "hud" (PP=hud, or PP=voice,hud).
-- The glasses follow the classes of the mod "HUD Glasses CC" 0.1.4: colour letters that are no hex digit in blit, and setBackgroundColour(0), are see-through;
-- every game tick in which anything was drawn sends the WHOLE screen to everybody who wears them.
-- HUDS=80x28 | none; MON=57x24 | none; WORN=1 | 0; LAY=, SET="on=false"...  SHOTS="name:t;name:phase>t;name:ra<30" -> HOUT/name_glass.txt, name_mon.txt (work/voice/render.py)
-- HUDOFF=phase / HUDON=phase: modem taken away / put back; MONOFF=phase
local E = os.getenv
local base = E("BASE") or "tools/sim/scen_apt.lua"
local S = dofile(E("VOICE") and "tools/sim/scen_voice.lua" or base)
S.t0 = S.t0 or 1000
local st = { glass = {}, mon = {} }; local HX = "0123456789abcdef"
local function term_(w, h, isGlass)
  local o = { w = w, h = h, T = {}, F = {}, B = {}, x = 1, y = 1, fg = "0", bg = isGlass and "-" or "f", pal = {}, there = true, dirty = false, calls = 0, blits = 0, sends = 0, bytes = 0, bad = 0, max = 0, perS = {} }
  local function hex(c) for i = 0, 15 do if c == 2 ^ i then return HX:sub(i + 1, i + 1) end end o.bad = o.bad + 1; error("Expected color", 0) end
  function o.wipe() for y = 1, o.h do o.T[y], o.F[y], o.B[y] = {}, {}, {}; for x = 1, o.w do o.T[y][x], o.F[y][x], o.B[y][x] = " ", o.fg, o.bg end end end
  local M = {}; o.M = M
  local function put(s, f, b)
    for i = 1, #s do local x = o.x + i - 1; if o.T[o.y] and x >= 1 and x <= o.w then o.T[o.y][x] = s:sub(i, i); local c, d = f:sub(i, i), b:sub(i, i)
      if not HX:find(c, 1, true) then o.bad = o.bad + 1 end; o.F[o.y][x] = c; if not HX:find(d, 1, true) then if isGlass then d = "-" else o.bad = o.bad + 1; d = "f" end end; o.B[o.y][x] = d end end
    o.x = o.x + #s; o.dirty = true
  end
  function M.write(s) s = tostring(s); put(s, o.fg:rep(#s), o.bg:rep(#s)) end
  function M.blit(s, f, b) o.blits = o.blits + 1; if #s ~= #f or #s ~= #b then o.bad = o.bad + 1; error("Arguments must be the same length", 0) end; put(s, f, b) end
  function M.setCursorPos(x, y) o.x, o.y = math.floor(x), math.floor(y) end; function M.getCursorPos() return o.x, o.y end
  function M.getSize() return o.w, o.h end; function M.setCursorBlink() end; function M.getCursorBlink() return false end
  function M.clear() o.wipe(); o.dirty = true end; function M.clearLine() o.dirty = true end; function M.scroll() end
  function M.setTextColour(c) o.fg = hex(c) end; function M.setBackgroundColour(c) if isGlass and c == 0 then o.bg = "-" else o.bg = hex(c) end end
  M.setTextColor, M.setBackgroundColor = M.setTextColour, M.setBackgroundColour
  function M.setPaletteColour(c, r, g, b) local k = hex(c); if g then r = math.floor(r * 255 + 0.5) * 65536 + math.floor(g * 255 + 0.5) * 256 + math.floor(b * 255 + 0.5) end; o.pal[k] = r; o.dirty = true end; M.setPaletteColor = M.setPaletteColour
  function M.getIsColour() return true end; M.isColour, M.isColor = M.getIsColour, M.getIsColour
  if isGlass then function M.getOwnerCount() return tonumber(E("WORN") or 1) end; function M.getOwner() return "Pilot" end; function M.setSize(a, b) o.w, o.h = a, b; o.wipe() end; function M.resetSize() end; function M.setTextShadow(s) o.shadow = s end
  else local s0 = 1; function M.getTextScale() return s0 end; local W0, H0 = w, h; function M.setTextScale(s) s0 = s; o.w, o.h = math.max(1, math.floor(W0 * 0.5 / s + 0.5)), math.max(1, math.floor(H0 * 0.5 / s + 0.5)); o.wipe() end end
  -- like a side that is empty: a call gives nil; by cable it is an error
  o.P = setmetatable({}, { __index = function(_, k) local f = M[k]; if not f then return nil end return function(...) o.calls = o.calls + 1; if not o.there then if E("GONE") == "error" then error("No such peripheral", 0) end return nil end return f(...) end end })
  o.wipe(); return o
end
local function size(s, d) if s == "none" then return end local a, b = (s or d):match("(%d+)x(%d+)"); return tonumber(a), tonumber(b) end
local gw, gh = size(E("HUDS"), "80x28"); local mw, mh = size(E("MON"), "57x24")
local g = gw and term_(gw, gh, true); local mo = mw and term_(mw, mh, false)
local pf, pn, pt, pw = peripheral.find, peripheral.getNames, peripheral.getType, peripheral.wrap
peripheral.find = function(k, ...) if k == "hud_glasses" then return g and g.there and g.P or nil end return pf(k, ...) end
peripheral.getNames = function() local l = pn(); if mo and mo.there then l[#l + 1] = "monitor_7" end; if g and g.there then l[#l + 1] = "back" end return l end
peripheral.getType = function(n) if n == "monitor_7" then return mo and mo.there and "monitor" or nil elseif n == "back" then return g and g.there and "hud_glasses" or nil end return pt(n) end
peripheral.wrap = function(n) if n == "monitor_7" then return mo and mo.there and mo.P or nil elseif n == "back" then return g and g.there and g.P or nil end return pw(n) end
term.nativePaletteColour = function() return 0.5, 0.5, 0.5 end
local init, every, rep = S.init, S.every, S.report
function S.init(sim, P)
  sim.disk["/hud.txt"] = ("{ on = true, lay = %q, mon = %s }"):format(E("LAY") or "AUTO", mo and '"monitor_7"' or "nil"); if init then return init(sim, P) end
end
local shots = {}; for n, c in (E("SHOTS") or ""):gmatch("([^:;,]+):([^;,]+)") do shots[#shots + 1] = { n, c } end
local ph0, phT, evs = nil, 0, {}; for t, c in (E("HCMD") or ""):gmatch("([%d%.]+)=([^;]+)") do evs[#evs + 1] = { tonumber(t), c } end
local function dump(o, name, F)
  local f = io.open((E("HOUT") or "work/voice/out") .. "/" .. name .. ".txt", "wb"); f:write(("%d %d %s\n"):format(o.w, o.h, o.shadow or "-")); for k, v in pairs(o.pal) do f:write(k .. ("%06x "):format(v)) end; f:write("\n")
  for y = 1, o.h do f:write((table.concat(o.T[y]):gsub(".", function(c) return ("%02x"):format(c:byte()) end)), " ", table.concat(o.F[y]), " ", table.concat(o.B[y]), "\n") end
  f:write(("pitch %.2f roll %.2f V %.0f ra %.0f y %.0f %s\n"):format(F.S.pitch, F.S.roll, F.S.V, F.S.ra, F.S.y, F.M.phase)); f:close()
end
function S.every(F, sim, P, el)
  if F.M.phase ~= ph0 then ph0 = F.M.phase; phT = el
    if g and E("HUDOFF") == ph0 then g.there = false elseif g and E("HUDON") == ph0 then g.there = true end; if mo and E("MONOFF") == ph0 then mo.there = false end end
  for _, e in ipairs(evs) do if not e.d and el >= e[1] then e.d = true; F.cmd(e[2]); print(("HCMD %s -> %s"):format(e[2], tostring(F.M.msg))) end end
  for _, o in pairs({ g or nil, mo or nil }) do local k = math.floor(el); o.life = (o.life or 0) + 1; if o.dirty then o.dirty = false; o.sends = o.sends + 1; o.perS[k] = (o.perS[k] or 0) + 1; o.max = math.max(o.max, o.perS[k]) end end
  for _, s in ipairs(shots) do
    if not s.d then
      local p, dt = s[2]:match("^(%u+)>([%d%.]+)$"); local a = s[2]:match("^ra<([%d%.]+)$"); local r = s[2]:match("^bank>([%d%.]+)$")
      if tonumber(s[2]) and el >= tonumber(s[2]) or p and F.M.phase == p and el - phT >= tonumber(dt) or a and (F.M.phase == "APPROACH" or F.M.phase == "FLARE") and F.S.ra < tonumber(a) or r and math.abs(F.S.roll) > tonumber(r) then
        s.d = true; if g then dump(g, s[1] .. "_glass", F) end; if mo then dump(mo, s[1] .. "_mon", F) end end
    end
  end
  if every then return every(F, sim, P, el) end
end
function S.report(F, sim, P)
  local r = rep and rep(F, sim, P) or ""; local t = sim.t - S.t0
  for n, o in pairs({ glasses = g or nil, monitor = mo or nil }) do print(("HUD %s: screens sent %d in %.0f s = %.1f a second, most in one second %d, lines %d, wrong calls %d"):format(n, o.sends, t, o.sends / t, o.max, o.blits, o.bad)) end
  local V = F.api.FR.ao.mods.hud; print(("HUD errs=%s status=%s frames=%d changed=%d"):format(tostring(F.api.FR.ao.bad.hud or 0), V and V.status() or "-", V and V.st.frames or 0, V and V.st.sent or 0)); return r
end
return S
