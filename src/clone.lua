-- clone.lua : the settings of one aircraft for another one that is built the same, on a floppy disk. For planes (Protopilot) and hovering craft (Protopilot hover).
-- On the tuned aircraft: disk drive with a floppy disk beside the computer, hold Ctrl+T, type  clone . Then the disk into the drive of the second aircraft, on which Protopilot is installed already,
-- and  clone  there. It compares both: engines and flaps must stand in the same places. What belongs to one aircraft only (its nose, its parts, its name on the radio, its logbook) stays there.
local FILE = "protopilot_clone.txt"
local HOVER = fs.exists("/craft.txt")
local TUNE = { "/apset.txt", "/fms_perf.txt", "/fms_learn.txt", "/lperf.txt", "/thrust.txt", "/tail.txt", "/mcdu_cfg.txt", "/voice.txt", "/hud.txt" }      -- (not frame.txt and fms_cfg.txt: how it was assembled)
local PLACES = { "/airports.txt", "/wpdb.txt", "/routes.txt", "/zones.txt" }
local abs, max = math.abs, math.max

local function load(p)
  if not fs.exists(p) then return nil end
  local f = fs.open(p, "r"); if not f then return nil end; local s = f.readAll(); f.close()
  local t = textutils.unserialize(s or ""); return type(t) == "table" and t or nil
end
local function save(p, t)      -- (the old one stays until the new one is written)
  local s = textutils.serialize(t); local f = fs.open(p .. ".tmp", "w"); if not f then error("Cannot write " .. p, 0) end
  local ok = pcall(function() f.write(s) end); pcall(f.close); if not ok or not load(p .. ".tmp") then pcall(fs.delete, p .. ".tmp"); error("No room for " .. p, 0) end
  if fs.exists(p) then fs.delete(p) end; fs.move(p .. ".tmp", p)
end
local function yes(q) write(q .. " (y/n) "); while true do local a = tostring(read() or "n"):lower():sub(1, 1); if a == "y" then return true elseif a == "n" then return false end; write("Type y or n: ") end end
local function copy(t) local o = {}; for k, v in pairs(t) do o[k] = type(v) == "table" and copy(v) or v end return o end      -- (serialize allows no table twice)

-- ===== what is this aircraft? =====
local function shape()      -- { E = engines, F = flaps or rotors }: places as the routers count them, whichever way the aircraft stands
  local E, F = {}, {}
  if HOVER then
    local c = load("/craft.txt") or {}; for _, a in ipairs(c.act or {}) do local p = a.pos or {}; F[#F + 1] = { p.f or p[1] or 0, p.r or p[2] or 0, p.u or p[3] or 0, id = tostring(a.id) } end
    return { E = E, F = F, name = c.name }
  end
  local ac = load("/aircraft.txt")
  if ac and ac.engines then
    for _, o in ipairs(ac.engines) do
      local c = type(o.prop) == "table" and o.prop.ctl; local p = c and type(c.per) == "table" and (c.per.router or c.per) or o; if tonumber(p[1]) then E[#E + 1] = { p[1], p[2], p[3] } end
    end
    local r, seen = ac.rrOff or { 0, 0, 2 }, {}
    for _, m in ipairs(ac.mixer or {}) do local k = m[1] .. "," .. m[2] .. "," .. m[3]; if not seen[k] then seen[k] = true; F[#F + 1] = { m[1] - r[1], m[2] - r[2], m[3] - r[3] } end end
  else      -- the first aircraft of all has no file of its own: its self-test has noted the parts
    for n, p in pairs((load("/parts.txt") or {}).p or {}) do if n:find("^ENGINE") then E[#E + 1] = { p[1], p[2], p[3] } elseif n:find("FLAP") or n:find("^RUDDER") then F[#F + 1] = { p[1], p[2], p[3] } end end
  end
  return { E = E, F = F, name = ac and ac.name }
end
local function same(a, b, far)      -- every part has one of the other aircraft within `far` blocks (an engine of several blocks may be called by another one of them)
  if #a ~= #b then return false end; local used = {}
  for _, p in ipairs(a) do local n, d = nil, far + 0.01
    for i, q in ipairs(b) do local e = max(abs(p[1] - q[1]), abs(p[2] - q[2]), abs(p[3] - q[3])); if not used[i] and p.id == q.id and e < d then n, d = i, e end end
    if not n then return false end; used[n] = true end
  return true
end
local function mass() local ok, m = pcall(function() return sublevel.getMass() end); return ok and tonumber(m) or nil end

local function find()      -- the floppy disk
  for _, d in ipairs({ peripheral.find("drive") }) do if d.isDiskPresent() and d.hasData() then return d, "/" .. d.getMountPath() end end
end

-- ===== onto the disk =====
local function store(d, dir)
  local A = shape(); local T = { v = 1, hover = HOVER, name = A.name or os.getComputerLabel() or "AIRCRAFT", E = A.E, F = A.F, kg = mass(), set = {}, places = {} }
  if #A.E + #A.F == 0 then print("I do not know this aircraft yet. Fly it once, or run its setup."); return end
  if HOVER then T.set.tune = load("/hover_tune.txt"); local c = load("/hover_cfg.txt"); if c then T.places.pads = c.pads; if c.pads then c.pads.HOME = nil end; c.pads = nil; T.set.cfg = c end; T.places.zones = load("/zones.txt")
  else
    for _, p in ipairs(TUNE) do T.set[p] = load(p) end; for _, p in ipairs(PLACES) do T.places[p] = load(p) end
    for k, r in pairs(T.places["/airports.txt"] or {}) do if type(r) == "table" and r.tmp then T.places["/airports.txt"][k] = nil end end
  end
  save(dir .. "/" .. FILE, copy(T)); pcall(d.setDiskLabel, "Protopilot: " .. tostring(T.name)); if term.isColor() then term.setTextColor(colors.lime) end
  print("Saved: the settings of " .. tostring(T.name) .. "."); term.setTextColor(colors.white)
  print("Now put the disk into the drive of the other aircraft and type  clone  there. Protopilot must be installed on it already.")
end

-- ===== from the disk =====
local function merge(old, new)      -- places: what this aircraft knows stays, the rest is added
  if type(new) ~= "table" then return nil, 0 end; old = old or {}; local n = 0
  if #new > 0 then local seen = {}; for _, q in ipairs(old) do seen[textutils.serialize(q)] = true end; for _, q in ipairs(new) do if not seen[textutils.serialize(q)] then old[#old + 1] = q; n = n + 1 end end
  else for k, q in pairs(new) do if old[k] == nil then old[k] = q; n = n + 1 end end end
  return old, n
end
local function fetch(T)
  local A = shape(); print("On the disk: " .. tostring(T.name))
  if T.hover ~= HOVER then print("That is " .. (T.hover and "a hovering craft" or "a plane") .. ", this is not. Its settings do not fit."); return end
  if #A.E + #A.F == 0 then print("Install Protopilot on this aircraft first."); return end
  local ok, v = pcall(function() return sublevel.getLinearVelocity() end)
  if ok and type(v) == "table" and abs(v.x or 0) + abs(v.y or 0) + abs(v.z or 0) > 1 then print("Not while it moves: park first."); return end
  local fits, did = same(T.E, A.E, 2) and same(T.F, A.F, HOVER and 0.6 or 1), false
  if not fits then
    print("This aircraft is built differently: its engines or flaps are in other places, or the computer or a router is. What the other one learned would be wrong here, so I leave it out.")
  else
    local m = mass(); if m and T.kg and abs(m - T.kg) > 0.05 * T.kg then print(("It weighs %.0f, the other one %.0f. If only cargo or fuel is different, that is fine."):format(m, T.kg)) end
    if yes("Take over its speeds, settings and everything it learned?") then did = true
      if HOVER then
        if T.set.tune then local c = load("/craft.txt"); local at = fs.exists("/hover.lua") and "/hover.lua" or "/hover/hover.lua"; local t = T.set.tune; t.sig = dofile(at).craftSig(c); save("/hover_tune.txt", t) end      -- (sig: it learned that on this build)
        if T.set.cfg then local c = T.set.cfg; c.pads = (load("/hover_cfg.txt") or {}).pads; save("/hover_cfg.txt", c) end
      else for _, p in ipairs(TUNE) do if T.set[p] then if p == "/fms_learn.txt" or p == "/lperf.txt" then pcall(fs.delete, p .. ".bak") end; save(p, T.set[p]) end end end
    end
  end
  if next(T.places) and yes("Also add its runways, waypoints and no-fly zones? (same world only)") then local n = 0; did = true
    if HOVER then local c = load("/hover_cfg.txt") or {}; local p, a = merge(c.pads, T.places.pads); if p then c.pads = p; save("/hover_cfg.txt", c); n = a end; local z, b = merge(load("/zones.txt"), T.places.zones); if z then save("/zones.txt", z); n = n + b end
    else for _, p in ipairs(PLACES) do local t, a = merge(load(p), T.places[p]); if t and a > 0 then save(p, t); n = n + a end end end
    print(n .. " places added.")
  end
  if did then print("Done. I restart the computer."); sleep(3); os.reboot() else print("Nothing changed.") end
end

local d, dir = find()
if not d then
  print("Copies the settings of this aircraft to another one that is built the same."); print("Put a disk drive beside the computer, a floppy disk into it, and type  clone  again."); return
end
local T = load(dir .. "/" .. FILE)
if T and T.v == 1 then
  print("On the disk are the settings of " .. tostring(T.name) .. "."); print("1  Load them into this aircraft"); print("2  Save this aircraft's settings on the disk instead"); write("1 or 2? ")
  local a = tostring(read() or ""); if a == "1" then fetch(T) elseif a == "2" then store(d, dir) else print("Nothing changed.") end
elseif yes("Save the settings of this aircraft on the disk?") then store(d, dir) end
