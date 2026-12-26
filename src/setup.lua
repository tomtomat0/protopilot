-- Protopilot setup: finds out how the aircraft it stands on is built and writes that down in /aircraft.txt for the autopilot.
-- setup = the whole way, for a player who knows nothing about flying or computers;  setup off = engines and flaps to zero;
-- setup check = for a file that the import program made: the parts are known, only the nose and the flaps are looked at, then the file is corrected;
-- setup test = the same with the real parts, but the profile goes to /aircraft.test and nothing else on the disk is touched (but /setup.log)
local ARG = ...
local abs, max, min, floor, sqrt = math.abs, math.max, math.min, math.floor, math.sqrt
local TEST = ARG == "test"
local CK      -- setup check: the file as it is
if ARG == "check" then local ok, t = pcall(function() local f = fs.open("/aircraft.txt", "r"); local s = f.readAll(); f.close(); return textutils.unserialize(s) end)
  CK = ok and type(t) == "table" and type(t.surfaces) == "table" and type(t.rrOff) == "table" and t or nil
  if not CK then print("There is no aircraft.txt to check. Type  setup"); return end end
local PR, RR                 -- peripheral router, redstone router
local ST = { step = 1 }      -- what is known about the aircraft so far

-- Switched off or stopped (Ctrl+T) in the middle, the engines kept running and the flaps stayed out. The places of the engines are
-- in /setup.run while that can happen;  setup off  (startup does it) sets them to zero.
local function stopAll()
  if RR then pcall(RR.clearAll) end
  local l = ST.engPos
  if not l and fs.exists("/setup.run") then local ok, t = pcall(function() local f = fs.open("/setup.run", "r"); local s = f.readAll(); f.close(); return textutils.unserialize(s) end); l = ok and t end
  if PR then for _, p in ipairs(type(l) == "table" and l or {}) do pcall(function() PR.wrap(p[1], p[2], p[3])[p.call or "setPower"](0) end) end end
  if not TEST and fs.exists("/setup.run") then fs.delete("/setup.run") end
end
local function clock() return os.epoch("utc") / 1000 end

-- ------------------------------------------------------------------------------------------------ waiting
-- While a part is read, the game throws away every key and click that comes in. So all of that goes through run(), which keeps them in EQ.
local EQ = {}
local function quit() stopAll(); error("Terminated", 0) end
local KEEP = { char = 1, key = 1, mouse_click = 1, monitor_touch = 1, monitor_resize = 1, term_resize = 1, peripheral = 1, peripheral_detach = 1 }
local function run(L)      -- does all functions of L at the same time, returns when the last one is ready
  local co = {}; local id, some
  for i = 1, #L do local c = coroutine.create(L[i]); coroutine.resume(c); if coroutine.status(c) ~= "dead" then co[#co + 1] = c end end
  while #co > 0 do
    id = id or os.startTimer(5); local e = table.pack(os.pullEventRaw())
    if e[1] == "terminate" then quit()
    elseif e[1] == "timer" and e[2] == id then if not some then break end; id, some = nil, nil      -- nothing for 5 s: an answer got lost (the game drops them when more than 256 wait)
    elseif KEEP[e[1]] then EQ[#EQ + 1] = e
    else
      -- the answers come in the order of the questions: the first one that still waits is nearly always meant
      -- (parallel.waitForAll offers each answer to all of them, 180 x 180 times in every game tick)
      local i = 1
      while i <= #co do coroutine.resume(co[i], table.unpack(e, 1, e.n)); if coroutine.status(co[i]) == "dead" then table.remove(co, i); some = true; break end; i = i + 1 end
    end
  end
  if id and os.cancelTimer then os.cancelTimer(id) end
end
local function get(f, ...)      -- one read: true and its values, or false and the error
  local a, r = table.pack(...), { false, "no answer", n = 2 }
  run({ function() r = table.pack(pcall(f, table.unpack(a, 1, a.n))) end })
  return table.unpack(r, 1, r.n)
end
local function pause(t)
  local id = os.startTimer(t)
  while true do local e = table.pack(os.pullEventRaw())
    if e[1] == "terminate" then quit() elseif e[1] == "timer" and e[2] == id then return elseif KEEP[e[1]] then EQ[#EQ + 1] = e end end
end
local function nextEvent(t)      -- the next key or click, or nothing after t seconds
  if #EQ > 0 then return table.remove(EQ, 1) end
  local id = os.startTimer(t)
  while true do local e = table.pack(os.pullEventRaw())
    if e[1] == "terminate" then quit() elseif e[1] == "timer" and e[2] == id then return nil
    elseif KEEP[e[1]] then if os.cancelTimer then os.cancelTimer(id) end return e end end
end

-- ------------------------------------------------------------------------------------------------ the screen
-- One picture of 51 x 19 letters, shown on the computer and on every big golden monitor that touches it.
local W, H = 51, 19
local SC = { t = {}, f = {}, b = {}, dev = {}, bt = {}, logN = 0 }
local function wipe() for y = 1, H do SC.t[y], SC.f[y], SC.b[y] = (" "):rep(W), ("0"):rep(W), ("f"):rep(W) end SC.bt = {} end
local function put(x, y, s, f, b)
  s = tostring(s); if y < 1 or y > H then return end
  if x < 1 then s = s:sub(2 - x); x = 1 end; s = s:sub(1, max(W - x + 1, 0)); local n = #s; if n == 0 then return end
  local function ins(l, v) return l:sub(1, x - 1) .. v .. l:sub(x + n) end
  SC.t[y] = ins(SC.t[y], s); SC.f[y] = ins(SC.f[y], (f or "0"):rep(n)); if b then SC.b[y] = ins(SC.b[y], b:rep(n)) end
end
local function btn(x, y, key, label, col)      -- the key stands on every button: a grey computer takes no clicks
  local s = " [" .. (key == "enter" and "Enter" or key:upper()) .. "] " .. label .. " "
  put(x, y, s, "0", col or "b"); SC.bt[#SC.bt + 1] = { x, x + #s - 1, y, key }
end
local function title(s)
  put(1, 1, (" "):rep(W), "0", "9"); put(2, 1, TEST and "PROTOPILOT SETUP (TEST)" or "PROTOPILOT SETUP", "0", "9")
  if ST.step > 1 then local n = ("step %d of 6"):format(ST.step); put(W - #n, 1, n, "0", "9") end
  put(2, 2, s, "4")
end
local function screens()
  -- blocks in front of a monitor (page MONITORS of the flight program): this page keeps out of that part too. A = its settings
  local A; pcall(function() local f = fs.open("/screens.txt", "r"); local s = f.readAll(); f.close(); A = textutils.unserialize(s) end)
  SC.dev = { { d = term, ox = 0, oy = 0, last = {} } }; term.setCursorBlink(false); term.setBackgroundColor(colors.black); term.clear(); SC.touch = false
  for _, s in ipairs({ "top", "front", "back", "bottom", "left", "right" }) do
    if peripheral.getType(s) == "monitor" then pcall(function()
      local m = peripheral.wrap(s); if not m.isColour() then return end
      local old = m.getTextScale()
      m.setTextScale(0.5); local w0, h0 = m.getSize(); local g = type(A) == "table" and A[s]
      if not (type(g) == "table" and g.W == floor(w0 * 0.046875 + 0.8125) and g.H == floor(h0 * 0.0703125 + 0.8125)) then g = {} end
      for k = 10, 1, -1 do m.setTextScale(k / 2); local w, h = m.getSize(); local a, b = k * 0.046875, k * 0.0703125
        local function cut(v, c) return (v or 0) > 0 and math.max(math.ceil((v - 0.15625) / c - 0.02), 0) or 0 end
        local x0, y0 = cut(g.l, a), cut(g.t, b); w, h = w - x0 - cut(g.r, a), h - y0 - cut(g.b, b)
        if w >= W and h >= H then m.setBackgroundColor(colors.black); m.clear(); SC.touch = true
          SC.dev[#SC.dev + 1] = { d = m, nm = s, ox = x0 + floor((w - W) / 2), oy = y0 + floor((h - H) / 2), last = {} }; return end end
      m.setTextScale(old)
    end) end
  end
end
local function flush()
  for _, v in ipairs(SC.dev) do
    for y = 1, H do local l = SC.t[y] .. SC.f[y] .. SC.b[y]
      if v.last[y] ~= l then v.last[y] = l; pcall(function() v.d.setCursorPos(1 + v.ox, y + v.oy); v.d.blit(SC.t[y], SC.f[y], SC.b[y]) end) end end
  end
end
local function log(s)
  if SC.logN > 400 then return end; SC.logN = SC.logN + 1
  pcall(function() local f = fs.open("/setup.log", SC.logN == 1 and "w" or "a"); f.write(s .. "\n"); f.close() end)
end
local function record()      -- every new page as text; what only counts on (seconds, blocks) is not a new page
  local s = SC.t[1] .. SC.t[2]; for _, b in ipairs(SC.bt) do s = s .. b[4] end
  local _, n = table.concat(SC.t, "\n"):gsub("%[OK%]", ""); s = s .. n; if s == SC.sig then return end
  SC.sig = s; local L = {}; for y = 1, H do L[y] = (SC.t[y]:gsub("%s+$", "")) end
  log(("-- %.0f s"):format(clock() - ST.t0) .. ("-"):rep(40) .. "\n" .. table.concat(L, "\n"))
end
-- Another program can answer: SETUP_ANSWERS = { { match = "text on the screen", key = "y" }, ... }. The first one that fits counts, as often as it
-- fits (once = true: one time); key may be a function that gets the text of the screen. The keys are those on the buttons.
local function scripted(t0)
  local L = _G.SETUP_ANSWERS; if type(L) ~= "table" or clock() - t0 < (L.wait or 1) then return end
  local s = table.concat(SC.t, "\n")
  for _, a in ipairs(L) do if not a.done and s:find(a.match, 1, true) then
    local k = a.key; if type(k) == "function" then k = k(s) end
    if k then a.n = (a.n or 0) + 1; if a.once then a.done = true end; if a.n > 300 then error("SETUP_ANSWERS goes round in circles at: " .. a.match, 0) end; return tostring(k) end
  end end
end
local function keyOf(e)      -- what a key or a click means on this page
  if e[1] == "char" then return tostring(e[2]):lower() end
  if e[1] == "key" then local K = keys
    return (e[2] == K.enter or K.numPadEnter and e[2] == K.numPadEnter) and "enter" or e[2] == K.up and "up" or e[2] == K.down and "down" or e[2] == K.left and "left" or e[2] == K.right and "right" or nil end
  local x, y = e[3], e[4]
  if e[1] == "monitor_touch" then local v; for _, d in ipairs(SC.dev) do if d.nm == e[2] then v = d end end; if not v then return end; x, y = x - v.ox, y - v.oy
  elseif e[1] ~= "mouse_click" then screens(); return end
  for _, b in ipairs(SC.bt) do if y == b[3] and x >= b[1] and x <= b[2] then return b[4] end end
end
-- shows a page until one of its buttons is chosen. draw() paints it again and again; idle() works meanwhile: it returns a key to leave by
-- itself, and true as second value while it has more to do
local function page(draw, idle, more)
  local t0, tD = clock(), 0
  while true do
    if clock() - tD > 0.2 or clock() < tD then tD = clock(); wipe(); draw(); flush(); record() end
    local k, busy = scripted(t0), false
    if not k and idle then k, busy = idle(clock() - t0) end
    if not k and (not busy or #EQ > 0) then local e = nextEvent(0.25); if e then k = keyOf(e); tD = 0 end end
    if k then
      if more and more[k] then more[k](); log("  -> " .. k) else for _, b in ipairs(SC.bt) do if b[4] == k then log("  -> " .. k); return k end end end
      if idle and k == "go" then return k end
    end
  end
end

-- ------------------------------------------------------------------------------------------------ 1. what must be there
local function line(y, ok, good, bad, x)
  put(x or 2, y, ok and "[OK]" or "[  ]", ok and "5" or "1"); put((x or 2) + 5, y, ok and good or bad, ok and "0" or "4")
end
local function ready()
  ST.step = 1; local c, tL, okT = {}, 0, nil
  local function look()
    PR, RR = peripheral.find("peripheral_router"), peripheral.find("redstone_router")
    local ok, m = false, nil; if sublevel then ok, m = get(function() return sublevel.getMass() end) end
    c.fly = ok and type(m) == "number" and m > 0
    local ok2, v = false, nil; if c.fly then ok2, v = get(function() return sublevel.getLinearVelocity() end) end
    c.still = ok2 and type(v) == "table" and sqrt(v.x ^ 2 + v.y ^ 2 + v.z ^ 2) < 0.5
    c.pr, c.rr = PR ~= nil, RR ~= nil; c.all = c.fly and c.pr and c.rr and c.still
    if not c.all then okT = nil elseif not okT then okT = clock() end
  end
  look()
  local k = page(function()
    title(CK and "Your plane is known. Now a look at its flaps." or "Welcome! This computer learns to fly your plane.")
    line(4, c.fly, "This computer is on an aircraft.", sublevel and "This computer is not on an aircraft yet." or "The mod CC: Sable is missing.")      -- (it brings the sublevel functions)
    if not c.fly then put(7, 5, sublevel and "Build the plane, then assemble it." or "It tells height and position. Install it.", "8") end
    line(6, c.pr, "Peripheral router found.", "Put a PERIPHERAL ROUTER next to the computer.")
    if not c.pr then put(7, 7, "Mod: CC: Relative Routing. Modem: red = on.", "8") end
    line(8, c.rr, "Redstone router found.", "Put a REDSTONE ROUTER next to the computer.")
    if not (c.pr and c.rr) then put(7, 9, c.rr and "Both routers must face the same way." or "By wired modem? Right-click it: red = on.", "8") end
    line(10, c.still, "The plane stands still.", c.fly and "Wait until the plane stands still." or "The plane stands still on flat ground.")
    if not SC.touch then put(2, 12, (term.isColour and term.isColour()) and "Tip: a golden monitor, 3 wide and 2 high, on" or "Tip: a golden computer takes mouse clicks. Here", "8")
      put(2, 13, (term.isColour and term.isColour()) and "the computer becomes a touch screen." or "use the keys in the [ ] brackets.", "8") end
    put(2, 15, c.all and ("All there. Goes on by itself in %d s."):format(max(0, 4 - floor(clock() - okT))) or "This list changes by itself while you build.", c.all and "5" or "0")
    if c.all then btn(2, 17, "enter", "START", "d") end; btn(34, 17, "q", "STOP", "7")
  end, function()
    if clock() - tL > 1 then tL = clock(); look() end
    if okT and clock() - okT > 4 then return "go" end
  end)
  return k == "q" and "stop" or "next"
end

-- ------------------------------------------------------------------------------------------------ 2. the parts
local AX3 = { "pitch", "roll", "yaw", "flap" }      -- flap = landing flaps
local BATCH = 180      -- reads in one game tick (the computer keeps no more than 256 answers at once)
local WANT = { thruster = "engine", wheel_mount = "wheel", redstone_router = "rr", linked_typewriter = "keys", throttle_lever = "lever", monitor = "mon",
  Create_RotationSpeedController = "ctl", Create_CreativeMotor = "ctl", electric_motor = "ctl",
  propeller_bearing = "prop", gyroscopic_propeller_bearing = "prop", wooden_propeller = "prop", andesite_propeller = "prop", smart_propeller = "prop" }
-- Without thrusters what sets the speed of the propellers is the engine; the propellers themselves only tell how they turn (with Create: Avionics). The call that sets the speed (-256 to 256):
local CALL = { Create_RotationSpeedController = "setTargetSpeed", Create_CreativeMotor = "setGeneratedSpeed", electric_motor = "setSpeed" }
local SR      -- the search. The router tells what stands in one place, 180 places in a game tick, so where to look first decides if it takes half a minute or
-- ten. An aircraft is a cross: its balance point and its weight say where the middle of it is and how long it is, so that cross comes first, then
-- everything around the parts that were found. What costs less in add() is looked at sooner; FAR and more is only to be sure that nothing was missed.
local FAR = 300
local function batch() local L = _G.SETUP_ANSWERS; return type(L) == "table" and tonumber(L.batch) or BATCH end      -- (fewer when another program runs beside it)
local function rate() return max(SR.cells / max(SR.busy, 0.5), 400) end
local function add(x, z, lo, hi, cost)      -- wanted: one column of blocks, from lo to hi. It may be wanted again at a lower cost; searchStep looks only once
  if abs(x) > SR.lim or abs(z) > SR.lim then return end
  lo, hi = max(lo, -SR.lim), min(hi, SR.lim); local k = x * 1000 + z; local w = SR.want[k]
  if w and w[1] <= lo and w[2] >= hi and w[3] <= cost then return end
  if w then SR.left = SR.left + max(0, w[1] - lo) + max(0, hi - w[2]); if lo <= w[1] and hi >= w[2] then w[3] = min(w[3], cost) else w[3] = max(w[3], cost) end; w[1], w[2] = min(w[1], lo), max(w[2], hi)
  else SR.left = SR.left + hi - lo + 1; SR.want[k] = { lo, hi, cost } end
  local B = SR.q[cost]; if not B then B = {}; SR.q[cost] = B end; B[#B + 1] = { x, z, lo, hi, k }; SR.c = min(SR.c, cost); SR.top = max(SR.top, cost)
  if cost < 150 then SR.near1[#SR.near1 + 1] = { cost, x, z, lo, hi, k } end
end
local function nearAgain()      -- the likely places once more, before everything else that waits: the player may just be building there
  for _, n in ipairs(SR.near1) do SR.seen[n[6]] = nil end
  for _, n in ipairs(SR.near1) do local B = SR.q[n[1]]; if not B then B = {}; SR.q[n[1]] = B end; B[#B + 1] = { n[2], n[3], n[4], n[5], n[6] }; SR.left = SR.left + n[5] - n[4] + 1 end
  SR.c, SR.top, SR.tN = 0, max(SR.top, 150), clock()
end
local function nextPlace()      -- the cheapest place that was not looked at yet
  while true do
    local c = SR.cur
    if c then local y = c[3]; if y <= c[4] then c[3] = y + 1; SR.left = SR.left - 1; return c[1], y, c[2] end; SR.cur = nil end
    while not SR.q[SR.c] or #SR.q[SR.c] == 0 do SR.q[SR.c] = nil; SR.c = SR.c + 1; if SR.c > SR.top then SR.c, SR.left = 1e9, 0; return end end
    c = table.remove(SR.q[SR.c]); local k, l, h = c[5], c[3], c[4]; local d = SR.seen[k]
    if not d then SR.seen[k] = { l, h }; SR.cur = c
    else      -- what was seen of a column is always one piece
      if h > d[2] then SR.cur = { c[1], c[2], d[2] + 1, h, k }; d[2] = h; if l < d[1] then table.insert(SR.q[SR.c], { c[1], c[2], l, d[1] - 1, k }) end
      elseif l < d[1] then SR.cur = { c[1], c[2], l, d[1] - 1, k }; d[1] = l end
    end
  end
end
local function around(p, m, v)      -- everything up to m blocks from this place: close by at all heights, further away first at its own height
  local lo, hi = min(-13, p[2] - 6) - v, max(13, p[2] + 6) + v
  for i = -m, m do for j = abs(i) - m, m - abs(i) do local a, b = abs(i), abs(j); local d = max(a, b) + 2 * min(a, b)
    if a + b <= (p == SR.mid and 16 or 10) then add(p[1] + i, p[3] + j, lo, hi, 20 + d) else add(p[1] + i, p[3] + j, p[2] - 5, p[2] + 6, FAR + d); add(p[1] + i, p[3] + j, lo, hi, FAR + 150 + d) end
  end end
end
local function straight(p)      -- as far as the router reaches, but only straight ahead, behind and to the sides: long wings with nothing on them
  local lo, hi = 0, 0; for _, q in ipairs(SR.P) do lo, hi = min(lo, q[2]), max(hi, q[2]) end; lo, hi = lo - 3, hi + 6      -- (the fin stands higher than everything else)
  for d = -2 * SR.lim, 2 * SR.lim do for j = -2, 2 do add(p[1] + d, p[3] + j, lo, hi, 150 + min(abs(d), 140)); add(p[1] + j, p[3] + d, lo, hi, 150 + min(abs(d), 140)) end end
end
local function turned(x, z, n) for _ = 1, n % 4 do x, z = -z, x end return x, z end      -- n quarter turns to the right, seen from above
local function middle()      -- where the balance point is, in the router's words, and how far the weight is spread
  local a, b, c = SR.b0, SR.b1, SR.com; if SR.J or not (a and b and c) then return end
  for n = 0, 3 do local x, z = turned(b.x - a.x, b.z - a.z, n); if abs(x - b.X + a.X) + abs(z - b.Z + a.Z) < 0.1 then SR.J = (4 - n) % 4; break end end
  if not SR.J then return end      -- (two places of the aircraft that the router knows as well tell how it is turned)
  local x, z = turned(c.x - 0.5 - a.x, c.z - 0.5 - a.z, 4 - SR.J); x, z = floor(x + a.X + 0.5), floor(z + a.Z + 0.5); local y = floor(c.y - a.y + a.Y)
  if abs(x) > SR.lim or abs(z) > SR.lim or abs(y) > 40 then return end
  local sx, sz = 11, 11; local I = SR.I      -- moments of inertia: Ixx = sum of m (y2 + z2) and so on
  if I and SR.mass and SR.mass > 0 then local u, v, w = I[1][1], I[2][2], I[3][3]
    sx, sz = sqrt(max(v + w - u, 0) / 2 / SR.mass), sqrt(max(u + v - w, 0) / 2 / SR.mass); if not (sx < 60 and sz < 60) then sx, sz = 11, 11 end; if SR.J % 2 == 1 then sx, sz = sz, sx end end
  local ex, ez = floor(max(40, 6 * sx + 10)), floor(max(40, 6 * sz + 10))      -- (wings weigh little: they reach out to 6 times the spread)
  SR.out = abs(x) + 1.6 * sx > SR.lim or abs(z) + 1.6 * sz > SR.lim      -- (half a beam is 1.7 times its spread) its end is too far from the computer
  SR.mid = { x, y, z }; SR.P[#SR.P + 1] = SR.mid
  for d = 0, max(ex, ez) do for j = 0, 8 do for _, n in ipairs({ -1, 1 }) do for _, m in ipairs({ -1, 1 }) do
    if d <= ex then add(x + n * d, z + m * j, y - 5, y + 6, d + j); if j <= 2 then add(x + n * d, z + m * j, -13, 20, 60 + d) end end
    if d <= ez then add(x + m * j, z + n * d, y - 5, y + 6, d + j); if j <= 2 then add(x + m * j, z + n * d, -13, 20, 60 + d) end end
  end end end end
  around(SR.mid, SR.m, 0)
end
local function newSearch()
  SR = { at = {}, want = {}, seen = {}, near1 = {}, q = {}, c = 1e9, top = 0, P = { { 0, 0, 0 } }, m = 30, v = 0, lim = 160, cells = 0, left = 0, busy = 0, t0 = clock() }
  local ok, e = get(PR.getType, 160, 0, 0)      -- how far the router reaches is a setting of the server (128 as it comes)
  if not ok then SR.lim = min(160, tonumber(tostring(e):match("range of (%d+)")) or 128) end
  local o1, c = get(sublevel.getCenterOfMass); if o1 and type(c) == "table" and tonumber(c.x) then SR.com = c end
  local o2, m = get(sublevel.getMass); SR.mass = o2 and tonumber(m) or nil
  if sublevel.getInertiaTensor then local o3, I = get(sublevel.getInertiaTensor); if o3 and pcall(function() return I[1][1] + I[2][2] + I[3][3] end) then SR.I = I end end
  around(SR.P[1], SR.m, 0)
end
local function known(x, y, z)      -- any block that has something to say tells where this place is on the aircraft
  if SR.J or not SR.com then return end; if SR.b0 and SR.b0.X == x and SR.b0.Z == z then return end
  local ok, w = get(PR.wrap, x, y, z); if not (ok and type(w) == "table" and w.__ccr_bx) then return end
  local b = { X = x, Y = y, Z = z, x = w.__ccr_bx, y = w.__ccr_by, z = w.__ccr_bz }
  if SR.b0 then SR.b1 = b; middle() else SR.b0 = b end
end
local function anchor(x, y, z)      -- a new part: look around it as well, and at the same place on the other side
  for _, p in ipairs(SR.P) do if p ~= SR.mid and abs(p[1] - x) + abs(p[2] - y) + abs(p[3] - z) <= 4 then return end end
  local p = { x, y, z }; SR.P[#SR.P + 1] = p; around(p, SR.m, SR.v); if SR.lined then straight(p) end
  local M = SR.mid; local y0, y1 = min(y, M and M[2] or y) - 4, max(y, M and M[2] or y) + 4      -- and straight on from it: wings that stand far back, a tail far behind
  for d = 0, 80 do for j = -2, 2 do for n = -1, 1, 2 do add(x + n * d, z + j, y0, y1, 65 + d); add(x + j, z + n * d, y0, y1, 65 + d) end end end
  if M then for i = -2, 2 do for j = -2, 2 do add(2 * M[1] - x + i, z + j, y - 2, y + 2, 0); add(x + i, 2 * M[3] - z + j, y - 2, y + 2, 0) end end end
end
local count
local function searchStep()      -- one game tick of searching
  local jobs, new, odd, t0 = {}, {}, {}, clock()
  local n = batch()
  while #jobs < n do
    local x, y, z = nextPlace(); if not x then break end
    jobs[#jobs + 1] = function()
      local ok, t = pcall(PR.getType, x, y, z); if not ok then t = nil end
      local kind = t and (WANT[t] or WANT[t:match("[^:]+$")] or (t:find("flap_bearing") and "surf") or (t:find("thruster") and "engine")) or nil
      local key = x .. "," .. y .. "," .. z; local was = SR.at[key]; if t and not SR.J then odd[#odd + 1] = { x, y, z } end
      if (was and was.kind) ~= kind and (ok or not was) then SR.at[key] = kind and { x, y, z, kind = kind, ty = t } or nil; SR.cnt = nil; if kind then new[#new + 1] = SR.at[key] end end
    end
  end
  run(jobs); SR.cells = SR.cells + #jobs; SR.busy = SR.busy + max(clock() - t0, 0)
  for _, p in ipairs(odd) do known(p[1], p[2], p[3]) end
  for i = #new, 1, -1 do if new[i].kind == "mon" then table.remove(new, i) end end      -- (a monitor says nothing about where the plane goes on)
  for _, p in ipairs(new) do anchor(p[1], p[2], p[3]) end
  if #new > 0 then local t, c = "", count(); for _, p in ipairs(new) do t = t .. " " .. p.kind .. " " .. p[1] .. "," .. p[2] .. "," .. p[3] end
    log(("   %.0f s: %d engines %d wheels %d flaps, new%s"):format(clock() - SR.t0, c.e, c.w, c.f, #t > 100 and t:sub(1, 100) .. " ..." or t)) end
  -- wings, tail, wheels and engines are there and nothing came for a while: the player may count them now, the search goes on meanwhile
  if #new > 0 then SR.tNew = clock() elseif not SR.near and not SR.wide and SR.tNew and clock() - SR.tNew > 15 and count().enough and count().f >= 5 then SR.near = true end
  -- the likely places are all seen: with everything there the player may go on, else straight ahead and to the sides as far as it goes
  if SR.c >= FAR or SR.left <= 0 then
    if count().enough then SR.near = not SR.wide or SR.left <= 0 elseif not SR.lined then SR.lined = true; for _, p in ipairs(SR.P) do straight(p) end end
  end
  if SR.m > 30 and #new > 0 and not SR.wide and count().enough then      -- now the plane is complete: again no further than 30 blocks around its parts
    for _, B in pairs(SR.q) do for _, c in ipairs(B) do SR.want[c[5]] = nil end end
    SR.q, SR.cur, SR.c, SR.top, SR.left, SR.m = {}, nil, 1e9, 0, 0, 30; for _, p in ipairs(SR.P) do around(p, 30, 0) end
  end
  if SR.left <= 0 then SR.done = true end
end
local function engineBlocks(L)      -- an engine may be a block of many thruster blocks: neighbours are one engine
  local out, seen = {}, {}
  for i in ipairs(L) do if not seen[i] then
    local st, cl = { i }, {}; seen[i] = true
    while #st > 0 do
      local q = L[table.remove(st)]; cl[#cl + 1] = q
      for j, r in ipairs(L) do if not seen[j] and abs(r[1] - q[1]) + abs(r[2] - q[2]) + abs(r[3] - q[3]) == 1 then seen[j] = true; st[#st + 1] = j end end
    end
    out[#out + 1] = cl
  end end
  return out
end
function count()
  if SR.cnt then return SR.cnt end
  local by = { engine = {}, wheel = {}, surf = {}, rr = {}, keys = {}, lever = {}, ctl = {}, prop = {}, mon = {} }
  for _, p in pairs(SR.at) do table.insert(by[p.kind], p) end
  for _, l in pairs(by) do table.sort(l, function(u, v) if u[1] ~= v[1] then return u[1] < v[1] elseif u[2] ~= v[2] then return u[2] < v[2] end return u[3] < v[3] end) end
  local c = { by = by, engines = engineBlocks(by.engine), ctl = #by.engine == 0 and #by.ctl > 0, e = 0, w = #by.wheel, f = #by.surf }; if c.ctl then for i, p in ipairs(by.ctl) do c.engines[i] = { p } end end; c.e = #c.engines; SR.cnt = c
  local a, b, u, v = 1e9, -1e9, 1e9, -1e9; for _, p in ipairs(by.surf) do a, b, u, v = min(a, p[1]), max(b, p[1]), min(u, p[3]), max(v, p[3]) end
  c.min = c.e >= 1 and c.w >= 3 and c.f >= 2
  c.enough = c.min and (max(b - a, v - u) >= 8 or c.f >= 5)      -- flaps in one small heap are only the tail: the wings are further out
  return c
end
-- The aircraft from above; the nose is up once it is known. mark(part) gives a letter and a colour for a flap.
local function topView(x0, y0, w, h, mark)
  local P, a0, a1, b0, b1 = {}, 0, 0, 0, 0
  local function add(p, ch, col, pr)
    local a, b = p[1], p[3]; if ST.F and p.f then a, b = p.r, -p.f end
    P[#P + 1] = { a, b, ch, col, pr }; a0, a1, b0, b1 = min(a0, a), max(a1, a), min(b0, b), max(b1, b)
  end
  local by = count().by
  for _, p in ipairs(by.wheel) do add(p, "o", "8", 1) end; for _, p in ipairs(count().ctl and by.ctl or by.engine) do add(p, "E", "1", 2) end
  for _, p in ipairs(by.rr) do add(p, "C", "9", 3) end
  for _, p in ipairs(by.surf) do local ch, col = "=", "5"; if mark then ch, col = mark(p) end; add(p, ch, col, ch == "=" and mark and 3 or 4) end
  if ST.F then put(x0 + floor(w / 2) - 2, y0, "NOSE", "5"); y0, h = y0 + 1, h - 1 end
  local s = max((b1 - b0) / (h - 1), (a1 - a0) * 1.5 / (w - 1), 0.5); local am, bm = (a0 + a1) / 2, (b0 + b1) / 2
  if ST.F then am = 0; s = max(s, max(a1, -a0) * 3 / (w - 1)); local c = x0 + floor(w / 2); for y = y0, y0 + h - 1 do put(c, y, ":", "7") end end
  table.sort(P, function(u, v) return u[5] < v[5] end); local used = {}
  for _, p in ipairs(P) do
    local x, y = x0 + floor((p[1] - am) * 1.5 / s + w / 2 + 0.5 - (ST.F and w % 2 == 1 and 0.5 or 0)), y0 + floor((p[2] - bm) / s + (h - 1) / 2 + 0.5)
    if p[5] == 4 then for _ = 1, 3 do if used[x .. "," .. y] then x = x + (p[1] < am and -1 or 1) end end; used[x .. "," .. y] = true end      -- two flaps in one place: side by side
    put(min(max(x, x0), x0 + w - 1), min(max(y, y0), y0 + h - 1), p[3], p[4])
  end
end
local function search()
  ST.step = 2; ST.F = nil; if not SR then newSearch() end
  local k = page(function()
    local c = count(); title((SR.done or SR.near) and c.enough and "Is this your whole plane, seen from above?" or "Looking for the parts of your plane ...")
    topView(2, 3, 26, 11)
    line(4, c.e >= 1, c.e .. (c.ctl and " speed control" or " engine") .. (c.e == 1 and "" or "s"), #c.by.prop > 0 and "no speed control" or "no engine yet", 30); line(5, c.w >= 3, c.w .. " wheels", c.w .. " of 3 wheels", 30)
    line(6, c.f >= 2, c.f .. " flap bearings", c.f == 1 and "1 flap, too few" or "no flaps yet", 30)
    put(30, 8, c.ctl and "E sets a propeller" or "E engine   o wheel", "8"); put(30, 9, "= flap     C computer", "8")
    if SR.out and (SR.looked or SR.lined or SR.near) then put(30, 11, ("I reach %d blocks."):format(SR.lim), "4"); put(30, 12, "Is a part missing? Put", "4"); put(30, 13, "the routers closer.", "4")
    elseif (SR.done or SR.near) and c.enough then put(30, 11, "Count them: a part", "4"); put(30, 12, "that is missing here", "4"); put(30, 13, "cannot be used.", "4")
    elseif SR.looked and not c.min then put(30, 11, "Not all there yet.", "4"); put(30, 12, "Build it now:", "4"); put(30, 13, "I keep looking.", "4") end
    local all = SR.cells + max(SR.left or 0, 0); local q = min(SR.cells / max(all, 1), 1); local s = max(SR.left or 0, 0) / rate()
    if SR.near and not SR.done then put(2, 15, "I look around a little more. No need to wait.", "8") elseif SR.done then put(2, 15, ("Looked %d blocks around every part."):format(SR.m), "8")
    else put(2, 15, ("#"):rep(floor(q * 28)) .. ("-"):rep(28 - floor(q * 28)), "5"); put(31, 15, SR.cells < 2000 and "..." or s > 99 and ("about %d min left"):format(floor(s / 60 + 0.8)) or ("about %d s left"):format(floor(s + 1)), "0") end
    if c.min then btn(2, 17, "y", "THAT IS ALL", "d") end
    if (SR.done or SR.near) and c.min then btn(22, 17, "m", "SOMETHING IS MISSING", "1") end
    btn(2, 19, "b", "BACK", "7")
  end, function()
    local c = count()
    if not c.min and SR.c >= FAR and clock() - (SR.tN or SR.t0) > 12 then SR.looked = true; nearAgain() end
    if SR.done then
      if c.enough or c.min and SR.m >= 120 then return nil, false end
      SR.out = SR.out or SR.m >= 120
      if SR.m < 120 then SR.m = SR.m + 30; for _, p in ipairs(SR.P) do around(p, SR.m, 6) end; SR.cells, SR.busy = 0, 0      -- nothing yet: further out
      elseif clock() - (SR.tN or 0) > 3 then nearAgain() else return nil, false end
      SR.done = SR.left <= 0; if SR.done then return nil, true end
    end
    searchStep(); return nil, true
  end)
  if k == "b" then SR = nil; return "back" end
  if k == "m" then      -- the player counted: once more, first straight ahead and to the sides, the next time further out everywhere
    SR.want, SR.seen, SR.near1, SR.done, SR.cells, SR.busy, SR.wide = {}, {}, {}, false, 0, 0, true
    if SR.lined then SR.m = min(SR.m + 30, 120); SR.v = SR.v + 8 end; SR.lined, SR.near = true, nil
    SR.q, SR.cur, SR.c, SR.top, SR.left = {}, nil, 1e9, 0, 0; for _, p in ipairs(SR.P) do around(p, SR.m, SR.v); straight(p) end; return "again"
  end
  return "next"
end
local message
local function flapAt(e) return { e[1] - CK.rrOff[1], e[2] - CK.rrOff[2], e[3] - CK.rrOff[3] } end      -- (flaps stand in the file as the redstone router counts)
local function ctlAt(c) return type(c.per) == "table" and (c.per.router or c.per) or nil end      -- where the control of a propeller stands
local function fromFile()      -- setup check: the parts stand in the file, only look if they are there
  ST.step = 2; SR = nil; newSearch(); local jobs, miss, seen = {}, {}, {}
  local function want(kind, nm, p) if type(p) ~= "table" then return end
    jobs[#jobs + 1] = function() local x, y, z = tonumber(p[1]), tonumber(p[2]), tonumber(p[3]); local ok, t = pcall(PR.getType, x, y, z); t = ok and t or ""
      local k = WANT[t] or WANT[t:match("[^:]+$") or ""] or (t:find("flap_bearing") and "surf") or (t:find("thruster") and "engine")
      if k == kind then SR.at[x .. "," .. y .. "," .. z] = { x, y, z, kind = kind, ty = t } else miss[#miss + 1] = ("%s at %s, %s, %s"):format(nm, tostring(p[1]), tostring(p[2]), tostring(p[3])) end end end
  want("rr", "the redstone router", { -CK.rrOff[1], -CK.rrOff[2], -CK.rrOff[3] })
  for _, p in ipairs(CK.engines or {}) do local c = type(p) == "table" and type(p.prop) == "table" and p.prop.ctl; if c then want("ctl", "a speed control", ctlAt(c)) else want("engine", "an engine", p) end end
  for _, L in ipairs({ CK.mainWheels or {}, CK.steerWheels or { CK.noseWheel } }) do for _, p in ipairs(L) do want("wheel", "a wheel", p) end end
  for _, ax in ipairs(AX3) do for _, e in ipairs(CK.surfaces[ax] or {}) do local p = flapAt(e); local k = table.concat(p, ","); if not seen[k] then seen[k] = true; want("surf", "a flap bearing", p) end end end
  if CK.typewriter then want("keys", "the typewriter", CK.typewriter) end
  for i = 1, #jobs, BATCH do run({ table.unpack(jobs, i, min(i + BATCH - 1, #jobs)) }) end
  SR.cnt = nil; local c = count()
  if #miss == 0 and c.e >= 1 and c.w >= 2 and c.f >= 2 then return "next" end
  log("CHECK, not found: " .. table.concat(miss, "; "))
  local T = { "Not there: " .. (miss[1] or "engines, wheels or flaps") .. "." }; for i = 2, min(#miss, 4) do T[#T + 1] = "           " .. miss[i] .. "." end; if #miss > 4 then T[#T + 1] = ("           and %d more."):format(#miss - 4) end
  T[#T + 1] = ""; T[#T + 1] = "Is this the plane you imported, not changed since,"; T[#T + 1] = "and the computer in the same place?"
  if message("The file does not fit this plane.", T, { { "enter", "TRY AGAIN" }, { "l", "LOOK MYSELF" } }) == "l" then CK = nil; SR = nil; return "search" end
  return "again"
end
-- everything the later steps need to know about the parts
local function readParts()
  local c = count(); ST.by, ST.parts = c.by, {}
  local ok, com = get(sublevel.getCenterOfMass); local _, mass = get(sublevel.getMass); if not ok then return "The plane cannot be weighed." end
  ST.com, ST.mass = com, mass; local jobs = {}
  for _, l in pairs(c.by) do for _, p in ipairs(l) do ST.parts[#ST.parts + 1] = p
    jobs[#jobs + 1] = function() local o, w = pcall(PR.wrap, p[1], p[2], p[3]); p.w = o and w or nil
      if p.kind == "engine" and p.w then local o2, f = pcall(function() return p.w.getFuelAmountMb() end); p.fuel = o2 and type(f) == "number" and f or nil end end
  end end
  for i = 1, #jobs, BATCH do run({ table.unpack(jobs, i, min(i + BATCH - 1, #jobs)) }) end
  for _, p in ipairs(ST.parts) do
    if not (p.w and p.w.__ccr_bx) then if p.kind == "engine" or p.kind == "wheel" or p.kind == "surf" then return "A part is gone since I looked. I look again." end
    else p.b = { p.w.__ccr_bx + 0.5 - com.x, p.w.__ccr_by + 0.5 - com.y, p.w.__ccr_bz + 0.5 - com.z } end
  end
  -- the block that holds the fuel speaks for its engine
  ST.engines, ST.engPos, ST.ctl = {}, {}, c.ctl
  for i, cl in ipairs(c.engines) do local best, bf = cl[1], -1; for _, q in ipairs(cl) do if q.fuel and q.fuel > bf + 0.5 then best, bf = q, q.fuel end end; ST.engines[i] = best; ST.engPos[i] = { best[1], best[2], best[3], call = c.ctl and CALL[(best.ty or ""):match("[^:]+$")] or nil }
    if c.ctl then best.call = ST.engPos[i].call or "setTargetSpeed"
      for _, q in ipairs(CK and CK.engines or {}) do local a = type(q.prop) == "table" and q.prop.ctl and ctlAt(q.prop.ctl); if a and a[1] == best[1] and a[2] == best[2] and a[3] == best[3] then best.ck = q end end end end
  ST.rr = c.by.rr[1]; if not ST.rr then return "The redstone router is gone. I look again." end
  -- How many quarter turns the router is turned against the aircraft's own axes: its words for the sides turn with it
  ST.J = nil
  for j = 0, 3 do local good = true
    for _, p in ipairs(ST.parts) do if p.b then local x, z = p[1] - ST.rr[1], p[3] - ST.rr[3]; for _ = 1, j do x, z = -z, x end
      if abs(p.b[1] - ST.rr.b[1] - x) + abs(p.b[3] - ST.rr.b[3] - z) > 0.6 then good = false end end end
    if good then ST.J = ST.J or j end
  end
  ST.fl = nil
end

-- ------------------------------------------------------------------------------------------------ 3. where the nose is
function message(t, L, B)      -- a page of text with buttons { key, label }
  return page(function() title(t); for i, s in ipairs(L) do put(2, 3 + i, s, "0") end
    local x = 2; for i, b in ipairs(B) do btn(x, 17, b[1], b[2], i == 1 and "d" or "7"); x = x + #b[2] + (b[1] == "enter" and 11 or 7) end end)
end
local function setAll(l) local J = {}; for i, e in ipairs(ST.engines) do J[i] = function() pcall(e.w.setPower, l) end end; run(J) end
local function q2v(o, v)       -- world vector into body axes (inverse rotation)
  local w, x, y, z = o.a, -o.v.x, -o.v.y, -o.v.z
  local cx, cy, cz = y * v.z - z * v.y, z * v.x - x * v.z, x * v.y - y * v.x
  return v.x + 2 * (w * cx + y * cz - z * cy), v.y + 2 * (w * cy + z * cx - x * cz), v.z + 2 * (w * cz + x * cy - y * cx)
end
local function vel()      -- how it moves along its own axes, and how fast
  local ok, v = get(sublevel.getLinearVelocity); if not (ok and type(v) == "table") then return 0, 0, 0 end
  local o2, p = get(sublevel.getLogicalPose); if not o2 then return 0, 0, 0 end; local bx, _, bz = q2v(p.orientation, v); return bx, bz, sqrt(v.x ^ 2 + v.z ^ 2)
end
-- One reading is not enough: a jolt right after the parts were put together was read once as "rolls 6.7 m/s backwards", and the nose was on the wrong
-- side. So the next three readings have to say the same way
local function sameWay(x, z)
  local a, b = 0, 0
  for _ = 1, 3 do pause(0.1); local u, w, v = vel(); if v < 0.6 or u * x + w * z < 0.8 * v * sqrt(x * x + z * z) then return end; a, b = a + u, b + w end
  return a / 3, b / 3
end
local function pushOnce()      -- a short push of the engines tells for certain where the nose is; the axes are those of the aircraft's own body
  if not TEST then local h = fs.open("/setup.run", "w"); h.write(textutils.serialize(ST.engPos)); h.close() end
  local fx, fz; ST.push = 0      -- the thrust all engines show, as if at full power
  for _, lvl in ipairs(TEST and { 1, 2, 3, 4, 4 } or { 1, 2, 4, 7, 11, 15 }) do
    setAll(lvl)
    for _ = 1, 12 do
      pause(0.1); local x, z, v = vel(); local kn, J = 0, {}
      for i, e in ipairs(ST.engines) do J[i] = function() local ok, t = pcall(function() return e.w.getDisplayedThrustKN() end); kn = kn + (ok and type(t) == "number" and abs(t) or 0) end end; run(J)
      ST.push = max(ST.push, kn * 15 / lvl)
      if v > 0.8 then fx, fz = sameWay(x, z); if fx then break end end
    end
    if fx then break end
  end
  setAll(0); return fx, fz
end
-- Propellers: each control turns its propellers for a moment, one after the other. Which way they push for which way round, no block tells, so it is seen
-- here; and as both ways are possible, the player says which end was in front. A control that does not move the plane drives something else.
local function propLook()      -- what the propellers say themselves: push, speed, sails. Nothing if they cannot be read
  local J = {}
  for _, p in ipairs(ST.by.prop) do local w = p.w; if type(w) == "table" and w.getThrust then
    local function rd(k, f) if w[f] then J[#J + 1] = function() local ok, v = pcall(w[f]); if ok then p[k] = type(v) == "number" and abs(v) or type(v) ~= "number" and v or nil else p[k] = nil end end end end
    rd("T", "getThrust"); rd("rot", "getRotationSpeed"); rd("sp", "getSpeed"); rd("air", "getAirflow"); rd("over", "isOverstressed"); rd("asm", "isAssembled"); rd("sail", "getSailPower") end end
  if #J > 0 then run(J) end
end
local function propTurns(p) return p.rot and p.rot > 0.3 or not p.rot and p.T and p.T > 1 end      -- (getRotationSpeed: degrees in a game tick, 0.3 for each rpm)
local function propRead(e)      -- the size of the propellers behind this control, as they say it: no need to ask then
  e.out, e.rd = nil, nil; local O, F, A, T, S, g = {}, 0, 0, 0, 0, 0
  for _, p in ipairs(ST.by.prop) do if p.e == e then
    local s = p.sail and p.sail > 0 and p.sail or (p.ty or ""):find("bearing") and 0 or 1; if s == 0 then return end
    local f0, a0, tau = s ^ 1.5 * 0.2, sqrt(s) * 0.05, 0.125 * sqrt(s); if not (p.ty or ""):find("bearing") then f0, a0, tau = 1, 0.1, 0.31 end
    local f, a = p.F, p.a; if not f or f < 0.1 * f0 or f > 10 * f0 then f = f0 end; if not a or a < 0.1 * a0 or a > 10 * a0 then a = a0 end      -- (a server can set them stronger or weaker)
    O[#O + 1] = p; F, A, T, S, g = F + f, A + f * a, T + f * tau, S + s, max(g, p.g or 1) end end
  if #O == 0 then return end
  e.out, e.rd, e.n, e.sails = O, { F = F, a = A / F, tau = T / F, g = g }, #O, floor(S / #O + 0.5)
  log(("   control %d,%d,%d: %d propellers with %d sails, push %.0f at 256 rpm, gear %.2f"):format(e[1], e[2], e[3], #O, e.sails, F * 256, g))
end
local function propPush()
  if ST.used and ST.used == ST.engines then ST.engines, ST.engPos = ST.allCtl, {}; for i, e in ipairs(ST.engines) do ST.engPos[i] = { e[1], e[2], e[3], call = e.call } end end      -- once more: all of them, also those that did not push the last time
  if not TEST then local h = fs.open("/setup.run", "w"); h.write(textutils.serialize(ST.engPos)); h.close() end
  local use, fx, fz = {}, nil, nil; ST.push = 0; ST.odd = {}
  for _, p in ipairs(ST.by.prop) do p.e, p.F, p.a, p.wrong = nil, nil, nil, nil end
  for _, e in ipairs(ST.engines) do
    for _ = 1, 60 do local _, _, v = vel(); if v < 0.15 then break end; pause(0.25) end
    for _ = 1, 48 do propLook(); local on; for _, p in ipairs(ST.by.prop) do on = on or not p.e0 and propTurns(p) end; if not on then break end; pause(0.25) end      -- (the one before has to run out first)
    for _, p in ipairs(ST.by.prop) do p.e0 = propTurns(p) end      -- (turns although nothing asks it to: not to be judged)
    local bx, bz
    for _, n in ipairs(TEST and { 16, 32, 48, 64 } or { 16, 32, 64, 96, 128, 192, 256 }) do
      run({ function() pcall(e.w[e.call], n) end })
      for _ = 1, 14 do pause(0.1); local x, z, v = vel(); propLook()
        for _, p in ipairs(ST.by.prop) do
          if p.over or p.asm == false and p.sp and p.sp > 0.5 then p.wrong = p.over and "is OVERSTRESSED" or "has no blades that turn"; p.e = p.e or p.over and e or nil end
          if not p.e0 and propTurns(p) and (not p.e or p.e == e) then p.e = e
            if p.rot and p.rot > 0.5 and p.T then p.F, p.a = p.T / p.rot * 0.3, p.air and p.air / p.rot * 0.3 end      -- push, and speed where nothing is left of it, for each rpm
            if p.sp and p.sp > 0.5 then p.g = p.sp / n end end end
        if v > 0.8 then bx, bz = sameWay(x, z); if bx then break end end end
      if bx then break end
    end
    run({ function() pcall(e.w[e.call], 0) end })
    log(("   control %d,%d,%d: %s"):format(e[1], e[2], e[3], bx and ("rolls %.1f %.1f"):format(bx, bz) or "moves nothing"))
    if bx then e.sg = 1
      if not fx then      -- asked at once: the next one may push the other way
        local k = page(function() title("Which way did it roll?"); put(2, 4, "The propellers pushed the plane a little.", "0"); put(2, 5, "Which end was in front?", "0")
          put(2, 7, "Not sure? BACK, and look once more.", "8"); btn(2, 16, "n", "NOSE IN FRONT", "d"); btn(24, 16, "t", "TAIL IN FRONT", "b"); btn(2, 19, "b", "BACK", "7") end)
        if k == "b" then return "back" end
        wipe(); title("The other propellers ..."); topView(2, 3, 26, 11); flush()
        if k == "t" then e.sg, bx, bz = -1, -bx, -bz end; fx, fz = bx, bz; use[1] = e
      else local d = (bx * fx + bz * fz) / sqrt((bx ^ 2 + bz ^ 2) * (fx ^ 2 + fz ^ 2)); if abs(d) > 0.6 then e.sg = d > 0 and 1 or -1; use[#use + 1] = e end end
    end
  end
  for _, p in ipairs(ST.by.prop) do if p.w and p.w.getThrust and not p.e0 and (p.wrong or not p.e) then ST.odd[#ST.odd + 1] = ("at %d, %d, %d %s."):format(p[1], p[2], p[3], p.wrong or "does not turn") end end
  for _, l in ipairs(ST.odd) do log("   propeller " .. l) end
  if not fx then return end
  for _, e in ipairs(use) do propRead(e) end
  ST.allCtl, ST.used = ST.engines, use
  ST.engines, ST.engPos = use, {}; for i, e in ipairs(use) do ST.engPos[i] = { e[1], e[2], e[3], call = e.call } end
  return fx, fz
end
local function propSize()      -- if they cannot be read: how hard they push follows from the number of sails
  local C, sel = {}, 1; ST.rpm = ST.rpm or 256
  for i, e in ipairs(ST.engines) do if i <= 7 then e.n, e.sails = e.n or 1, e.sails or 8; C[#C + 1] = { e, "n", 1, 99 }; C[#C + 1] = { e, "sails", 1, 200 } end end
  C[#C + 1] = { ST, "rpm", 16, 256, 16 }
  local function ch(i, d) sel = i; local c = C[i]; c[1][c[2]] = min(max(c[1][c[2]] + d * (c[5] or 1), c[3]), c[4]) end
  local more = { up = function() sel = (sel - 2) % #C + 1 end, down = function() sel = sel % #C + 1 end, left = function() ch(sel, -1) end, right = function() ch(sel, 1) end }
  more["-"], more["+"], more["="] = more.left, more.right, more.right
  for i = 1, #C do more["-" .. i], more["+" .. i] = function() ch(i, -1) end, function() ch(i, 1) end end
  local function val(i, x, y) local c = C[i]; put(x, y, i == sel and ">" or " ", "4"); put(x + 1, y, ("%3d"):format(c[1][c[2]]), "4"); put(x + 6, y, "[-]", "0", "b"); put(x + 10, y, "[+]", "0", "b")
    SC.bt[#SC.bt + 1] = { x + 6, x + 8, y, "-" .. i }; SC.bt[#SC.bt + 1] = { x + 10, x + 12, y, "+" .. i } end
  return page(function() title("How big are the propellers?"); put(2, 3, "For each speed control:", "0"); put(16, 4, "propellers", "8"); put(34, 4, "sails on EACH", "8")
    for i = 1, floor((#C - 1) / 2) do put(2, 5 + i, "Control " .. i, "0"); val(2 * i - 1, 15, 5 + i); val(2 * i, 33, 5 + i) end
    put(2, 13, "Fastest turning (rpm):", "0"); val(#C, 33, 13)
    put(2, 14, "A small propeller without sails counts as 1. The", "8"); put(2, 15, "rpm: as fast as your motor keeps it going.", "8")
    btn(2, 17, "y", "RIGHT", "d"); btn(2, 19, "b", "BACK", "7") end, nil, more)
end
local function propEntry(e)      -- one engine of the profile (how it is read: FR.propWrap in fms.lua)
  local d, out = e.rd, nil; if d then out = {}; for i, p in ipairs(e.out) do out[i] = { p[1], p[2], p[3], r = p.r and floor(p.r * 10 + 0.5) / 10 or nil } end end
  if d then      -- they told their size. (Geared up they must not turn faster than 256)
    local q, hi = e.ck, min(256, floor(256 / max(d.g, 0.01))); if q then hi = min(hi, abs(tonumber(q.prop.ctl.hi) or 256)) end
    local P = q and q.prop or { ctl = { per = { router = { e[1], e[2], e[3] } }, call = e.call, unit = "rpm", kind = e.ty } }; local r = hi * d.g
    P.ctl.hi = e.sg * hi; P.F, P.a, P.tau, P.n, P.sails, P.out = floor(d.F * r * 10 + 0.5) / 10, floor(d.a * r * 100 + 0.5) / 100, floor(d.tau * 1000 + 0.5) / 1000, e.n, e.sails, out
    return q or { e[1], e[2], e[3], prop = P } end
  if e.ck then local q = e.ck; q.prop.ctl.hi = e.sg * abs(tonumber(q.prop.ctl.hi) or 256); return q end      -- from the import program: only which way round was seen here
  local s, r = e.sails, ST.rpm; local F, a, tau = s ^ 1.5 * r * 0.2, sqrt(s) * r * 0.05, 0.125 * sqrt(s); if s <= 1 then F, a, tau = r, 0.1 * r, 0.31 end
  return { e[1], e[2], e[3], prop = { ctl = { per = { router = { e[1], e[2], e[3] } }, call = e.call, hi = e.sg * r, unit = "rpm", kind = e.ty }, F = F * e.n, a = a, tau = tau, n = e.n, sails = s } }
end
local function place(p) return p.b[1] * ST.F[1] + p.b[3] * ST.F[2], p.b[1] * ST.R[1] + p.b[3] * ST.R[2], p.b[2] end      -- ahead, right, up
local function push()
  ST.step = 3; ST.F = nil
  local k = page(function()
    title("Where is the nose? The engines show it."); topView(2, 3, 26, 11)
    for i, s in ipairs({ ST.ctl and "The propellers turn" or "The engines push for", ST.ctl and "for a moment. It" or "a moment. The plane", ST.ctl and "rolls: SEE WHICH WAY." or "rolls a little.", "", "Is the way in front", "of the plane free?" }) do put(30, 3 + i, s, "0") end
    btn(2, 16, "p", "PUSH", "d"); btn(2, 19, "b", "BACK", "7")
  end)
  if k == "b" then return "back" end
  wipe(); title("The engines push ..."); topView(2, 3, 26, 11); flush()
  local ok, v = get(sublevel.getLinearVelocity); local fx, fz
  if ok and sqrt(v.x ^ 2 + v.z ^ 2) > 0.5 then message("The plane rolls already.", { "Park it on flat ground and wait until it stands", "still. Then try again." }, { { "enter", "TRY AGAIN" } }); return "again" end
  if ST.ctl then fx, fz = propPush(); if fx == "back" then return "again" end else fx, fz = pushOnce() end
  if not fx then
    if ST.ctl and #ST.odd > 0 then return message("The plane did not move.", { "The propeller " .. ST.odd[1], ST.odd[2] and "The propeller " .. ST.odd[2] or "", "", "Overstressed: more engines, or fewer sails.", "Does not turn: is the shaft complete, is a clutch", "powered, does the bearing hold its sails?" }, { { "enter", "TRY AGAIN" }, { "b", "BACK" } }) == "b" and "back" or "again" end
    return message("The plane did not move.", { "Look at these things:", "", ST.ctl and "- Does the motor of the propellers run?" or "- Do the engines have fuel?", "- Is something in the way, or are brakes on?", "- Does the plane stand on its wheels?",
      ST.ctl and "- Is the speed control in the shaft between them?" or ST.push <= 0 and "- The engines show no thrust at all." or "" }, { { "enter", "TRY AGAIN" }, { "b", "BACK" } }) == "b" and "back" or "again"
  end
  local n0 = CK and tonumber(CK.frameK)
  local n = (abs(fx) > abs(fz)) and ((fx < 0) and 0 or 2) or ((fz > 0) and 1 or 3)
  if n0 and n0 ~= n then      -- the file has the nose somewhere else: nothing in it can be right
    message("The nose is not where the file says.", { "The engines push this plane another way than the", "file from the import program expects.", "", "I look at the whole plane myself now." }, { { "enter", "OK" } }); CK = nil; SR = nil; return "search" end
  ST.k = n; ST.F = ({ { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } })[n + 1]     -- forward in body axes (x, z)
  ST.R = { -ST.F[2], ST.F[1] }                                             -- right = forward turned clockwise seen from above
  for _, p in ipairs(ST.parts) do if p.b then p.f, p.r, p.u = place(p) end end
  if ST.ctl and #ST.odd > 0 then      -- plainly: this one will not help to fly
    local T = {}; for i = 1, min(#ST.odd, 4) do T[i] = "The propeller " .. ST.odd[i] end; if #ST.odd > 4 then T[#T + 1] = ("And %d more."):format(#ST.odd - 4) end
    local F, m = 0, 0; for _, e in ipairs(ST.engines) do for _, p in ipairs(e.out or {}) do if p.r and p.F then F, m = F + p.F, m + p.F * p.r end end end      -- where the rest of them pushes
    for _, l in ipairs({ "", "Overstressed: more engines, or fewer sails.", "Does not turn: is the shaft complete, is a clutch", "powered, does the bearing hold its sails?", "",
      F > 0 and abs(m / F) > 1 and "DO NOT FLY like this: the rest push from ONE SIDE" or "Without it the plane is weaker." }) do T[#T + 1] = l end
    if message("A propeller does not push.", T, { { "enter", "TRY AGAIN" }, { "g", "GO ON WITHOUT" } }) == "enter" then return "again" end end
  local ask; for _, e in ipairs(ST.engines) do ask = ask or not e.rd end
  if ST.ctl and not CK and ask and propSize() == "b" then return "again" end
  ST.fl = nil; return "next"
end

-- ------------------------------------------------------------------------------------------------ wheels
local function wheels()
  local L = {}; for i, w in ipairs(ST.by.wheel) do L[i] = w end
  table.sort(L, function(u, v) return u.f > v.f end)
  -- the biggest gap between wheel rows separates the steered end from the main wheels (nearest the centre of mass)
  local gap, gi = -1, 1
  for i = 1, #L - 1 do local g = L[i].f - L[i + 1].f; if g > gap then gap, gi = g, i end end
  local front, back = {}, {}
  for i, w in ipairs(L) do table.insert(i <= gi and front or back, w) end
  ST.tail = abs(front[1].f) < abs(back[1].f)      -- stands on a tail wheel
  ST.steer, ST.mains = ST.tail and back or front, ST.tail and front or back
  local w = ST.mains[1].w; ST.ext, ST.extOk, ST.rad = 1.2, false, 0.9
  local ok, v = get(function() return w.getExtension() end); if ok and type(v) == "number" then ST.ext, ST.extOk = v, true end
  local ok2, r = get(function() return w.getTireRadius() end); if ok2 and type(r) == "number" then ST.rad = r end
end

-- ------------------------------------------------------------------------------------------------ 4. flaps
-- A flap bearing reads its signal from one pair of opposite sides, at right angles to the way it faces; which of the two possible pairs, nobody can
-- read. It turns about its axis, to plus with the signal on its "left" side (compactflap, CompactFlapBearingBlock.getLeftDirection):
--   facing up or down: left = south or west;  facing sideways: left = the side counterclockwise of it, or above/below as in OVER
-- So for a flap that faces away from the middle both possible sides are known, and with a signal on both it moves the same way whichever it reads.
-- (Checked with the first aircraft: five flaps, two nose directions, all ten right.) What is worked out here is only shown, the player says if it is so.
local OPP = { up = "down", down = "up", north = "south", south = "north", east = "west", west = "east" }
local RING = { "north", "east", "south", "west" }
local CCW, OVER = { north = "west", west = "south", south = "east", east = "north" }, { west = "up", south = "up", north = "down", east = "down" }
local function dirOf(v) return v[1] > 0.5 and "east" or v[1] < -0.5 and "west" or v[2] > 0.5 and "south" or "north" end
local function toRouter(side) for i, n in ipairs(RING) do if n == side then return RING[(i - 1 - (ST.J or 0)) % 4 + 1] end end return side end      -- the router's word for a side of the aircraft
-- sides (aircraft's axes) that lift the rear edge of a flap at the side r: { ahead or behind, above or below }, and the third one, which a rudder would read
local function liftSides(r)
  local out = r >= 0 and ST.R or { -ST.R[1], -ST.R[2] }; local d = dirOf(out)
  local a, b = CCW[d], OVER[CCW[d]]
  local up = (abs(out[2]) > 0.5) and -ST.F[1] or ST.F[2]; if up < 0 then a, b = OPP[a], OPP[b] end
  local west = a == "west" or a == "south"      -- (these two turn the rear edge of a rudder to the right)
  local third = (a == "west" or a == "east") and (west and "south" or "north") or (west and "west" or "east")
  return a, b, third, west
end
local function guess()      -- what every flap is for, and how it moves
  local L = {}; for i, s in ipairs(ST.by.surf) do L[i] = s; s.kind, s.pair = nil, nil end; ST.fl = L; ST.ok = {}
  local far, wide = 0, 0; for _, s in ipairs(L) do far = max(far, abs(s.f)); wide = max(wide, abs(s.r)) end
  local function twin(s) for _, q in ipairs(L) do if q ~= s and abs(q.r + s.r) < 1.2 and abs(q.f - s.f) < 1.2 and abs(q.u - s.u) < 1.2 then return true end end end
  for _, s in ipairs(L) do
    s.kind = "lift"
    if abs(s.r) < 0.8 and not twin(s) then s.kind = "rudder"      -- alone in the middle
    elseif abs(s.f) > 0.5 * far and abs(s.r) < 0.6 * wide + 1 then      -- two fins: a pair at the tail that stands higher than another pair there
      for _, q in ipairs(L) do if abs(q.f - s.f) < 8 and abs(q.r) > 0.8 and s.u - q.u >= 1.5 and twin(s) and twin(q) then s.kind = "rudder" end end end
    if CK then for _, e in ipairs(CK.surfaces.yaw or {}) do local p = flapAt(e); if p[1] == s[1] and p[2] == s[2] and p[3] == s[3] then s.kind = "rudder" end end
      for _, ax in ipairs({ "pitch", "roll", "flap" }) do for _, e in ipairs(CK.surfaces[ax] or {}) do local p = flapAt(e); if p[1] == s[1] and p[2] == s[2] and p[3] == s[3] then s.kind = "lift" end end end end
    local a, b, c = liftSides(s.r)
    if s.kind == "rudder" then s.plus = { "south", "west" } else s.plus = { a, b } end      -- plus: rear edge up, rudder: to the right
  end
end
local AX = AX3
local function fileGroups()      -- setup check: which flap does what stands in the file, as long as the player did not say otherwise
  local G, used = { pitch = {}, roll = {}, yaw = {}, flap = {} }, {}
  for _, ax in ipairs(AX) do local seen = {}
    for _, e in ipairs(CK.surfaces[ax] or {}) do local k = table.concat(flapAt(e), ",")
      if not seen[k] then seen[k] = true
        for _, s in ipairs(ST.fl) do if s[1] .. "," .. s[2] .. "," .. s[3] == k then
          if s.kind ~= (ax == "yaw" and "rudder" or "lift") then return nil end; G[ax][#G[ax] + 1] = s; used[s] = true end end end end end
  for _, s in ipairs(ST.fl) do s.dir, s.spare = nil, nil; if not used[s] and s.kind ~= "none" then return nil end end
  ST.both = false; for _, s in ipairs(G.pitch) do for _, q in ipairs(G.roll) do if s == q then ST.both = true end end end
  return G
end
local function groups()
  if CK and ST.fl then local G = fileGroups(); if G then return G end end
  local G = { pitch = {}, roll = {}, yaw = {}, flap = {} }
  -- up/down flaps: those far out to the sides roll, those at the ends pitch; without separate ones they do both
  local wide, far, nR, nP = 0, 0, 0, 0
  for _, s in ipairs(ST.fl) do s.dir, s.spare = nil, nil; if s.kind == "lift" then wide = max(wide, abs(s.r)); far = max(far, abs(s.f)) end end
  local function isRoll(s) return abs(s.r) > 1.5 and abs(s.r) >= 0.45 * wide and abs(s.f) < 0.6 * far end
  -- a pair closer in than the outermost flaps of the wing, level with the balance point: landing flaps, not a second pair of ailerons
  local out; for _, s in ipairs(ST.fl) do if s.kind == "lift" and abs(s.f) < 0.6 * far and abs(s.r) >= 0.65 * wide then out = true end end
  local isRoll0 = isRoll; function isRoll(s) return isRoll0(s) and not (out and abs(s.r) < 0.65 * wide and abs(s.f) < 0.25 * far) end
  for _, s in ipairs(ST.fl) do if s.kind == "lift" then if isRoll(s) then nR = nR + 1 elseif abs(s.f) >= 0.25 * far then nP = nP + 1 end end end
  ST.both = nR == 0 or nP == 0
  for _, s in ipairs(ST.fl) do
    if s.kind == "rudder" then G.yaw[#G.yaw + 1] = s
    elseif s.kind == "lift" then
      if ST.both or not isRoll(s) then
        -- close to the middle and not far out: it would hardly move the nose. With a twin on the other wing: a landing flap; alone it stays shut
        if not ST.both and abs(s.f) < 0.25 * far then local tw; for _, q in ipairs(ST.fl) do if q ~= s and q.kind == "lift" and abs(q.r + s.r) < 1.2 and abs(q.f - s.f) < 1.2 and abs(s.r) > 0.8 then tw = true end end
          if tw then G.flap[#G.flap + 1] = s else s.spare = true end else G.pitch[#G.pitch + 1] = s end
      end
      if (ST.both or isRoll(s)) and abs(s.r) > 1.5 then G.roll[#G.roll + 1] = s end
    end
  end
  return G
end
local function want(ax, s)      -- which way the rear edge goes: 1 up (rudder: right), -1 down (left)
  if ax == "flap" then return -1 end
  if ax == "roll" then return s.r > 0 and 1 or -1 end
  return s.f < 0 and 1 or -1      -- ahead of the middle it works the other way round
end
local LV = {}      -- what the router was told: "x,y,z,side" -> 15
local function drive(L)      -- L = { { flap, sides (aircraft's axes) }, ... }: these get a signal, all others none
  local now, jobs = {}, {}
  for _, d in ipairs(L) do local s = d[1]; for _, n in ipairs(d[2]) do now[(s[1] - ST.rr[1]) .. "," .. (s[2] - ST.rr[2]) .. "," .. (s[3] - ST.rr[3]) .. "," .. toRouter(n)] = 15 end end
  local function tell(k, l) local x, y, z, n = k:match("^(%-?%d+),(%-?%d+),(%-?%d+),(%a+)$"); jobs[#jobs + 1] = function() pcall(RR.setRedstone, tonumber(x), tonumber(y), tonumber(z), n, l) end end
  for k in pairs(LV) do if not now[k] then tell(k, 0) end end; for k in pairs(now) do tell(k, 15) end; LV = now
  for i = 1, #jobs, BATCH do run({ table.unpack(jobs, i, min(i + BATCH - 1, #jobs)) }) end
end
local function sidesFor(s, d) if d > 0 then return s.plus end; local o = {}; for i, n in ipairs(s.plus) do o[i] = OPP[n] end return o end
local function driveGroup(ax, L) local D = {}; for i, s in ipairs(L) do D[i] = { s, sidesFor(s, want(ax, s)) } end; drive(D) end
local function again(f) local t = clock(); return function() if clock() - t > 1.5 then t = clock(); f() end end end      -- (once more now and then: a flap that is built or powered only now moves as well)
local function whereIs(s)
  local a = abs(s.r) < 1.5 and "in the middle" or floor(abs(s.r) + 0.5) .. (s.r > 0 and " to the right" or " to the left")
  return a, floor(abs(s.f) + 0.5) .. (s.f < 0 and " behind the middle" or " ahead of the middle")
end
local function powerHelp()
  return message("Nothing moved.", { "Look at these things:", "", "- Do the flap bearings get power? They need", "  turning shafts, like every Create machine.", "- Is the angle on the bearing more than 0?",
    "- Is a flap built onto each bearing?", "- Do both routers face the same way?" }, { { "enter", "TRY AGAIN" }, { "o", "ONE BY ONE" } })
end
local function oneByOne(L)
  local i = 1
  while L[i] do
    local s = L[i]; local a, b, c, west = liftSides(s.r); local on = { { s, { a, b, c } } }
    drive(on); local a1, a2 = whereIs(s); local re = again(function() drive(on) end)
    local k = page(function()
      title(("Flap %d of %d: look at the one that moved."):format(i, #L)); topView(2, 3, 26, 11, function(p) if p == s then return floor(clock() * 2.5) % 2 == 0 and "#" or "@", "4" end return "=", "7" end)
      put(30, 4, "It blinks here.", "4"); put(30, 5, "It is", "0"); put(30, 6, a1, "0"); put(30, 7, a2, "0"); put(30, 9, "Which way did its", "0"); put(30, 10, "REAR edge go?", "4"); put(30, 11, "Left and right: you", "8"); put(30, 12, "look to the nose.", "8")
      btn(2, 15, "u", "UP", "d"); btn(14, 15, "d", "DOWN", "d"); btn(27, 15, "l", "LEFT", "b"); btn(39, 15, "r", "RIGHT", "b")
      btn(2, 17, "n", "IT DID NOT MOVE", "1"); btn(27, 17, "x", "NOT A CONTROL", "7"); btn(2, 19, "b", "BACK", "7")
    end, re)
    drive({}); pause(0.4)
    if k == "b" then if i == 1 then return end; i = i - 1
    elseif k == "n" then
      if message("This flap did not move.", { "Does its bearing get power (a turning shaft)?", "Is the angle on it more than 0?", "", "Without it the plane may fly badly, or not at all." }, { { "enter", "TRY AGAIN" }, { "l", "LEAVE IT OUT" } }) == "l" then s.kind = "none"; i = i + 1 end
    else
      if k == "x" then s.kind = "none"
      elseif k == "u" or k == "d" then s.kind = "lift"; s.plus = { a, b }; if k == "d" then s.plus = { OPP[a], OPP[b] } end
      else s.kind = "rudder"; s.plus = { a, c }; if k == "l" then s.plus = { OPP[a], OPP[c] } end end
      i = i + 1
    end
  end
end
local ASK = {
  pitch = { "NOSE UP: is this right?", "These flaps lift", "the nose." },
  roll = { "ROLL RIGHT: is this right?", "These flaps lean the", "plane to the right." },
  yaw = { "NOSE RIGHT: is this right?", "The rudder turns the", "nose to the right." },
  flap = { "FLAPS DOWN: is this right?", "Landing flaps: more", "lift for slow flight." },
}
local function sig(ax, L) local t = { ax }; for _, s in ipairs(L) do t[#t + 1] = s[1] .. "," .. s[2] .. "," .. s[3] .. s.plus[1] .. s.plus[2] .. want(ax, s) end return table.concat(t, " ") end
local function askGroup(ax, L)      -- returns "ok", "back", or "again" when something was changed
  driveGroup(ax, L); local up, down, front = false, false, false
  for _, s in ipairs(L) do if want(ax, s) > 0 then up = true else down = true end; if ax == "pitch" and s.f > 0 then front = true end end
  local k = page(function()
    title(ASK[ax][1]); topView(2, 3, 26, 11, function(p) for _, s in ipairs(L) do if s == p then local w = want(ax, s) > 0; return ax == "yaw" and (w and ">" or "<") or w and "^" or "v", "4" end end return "=", "7" end)
    put(30, 3, ASK[ax][2], "0"); put(30, 4, ASK[ax][3], "0")
    if ax == "yaw" then
      put(30, 6, "Its REAR edge must", "4"); put(30, 7, up and "point to the RIGHT" or "point to the LEFT", "4"); put(30, 8, "(you look to the nose)", "8")
      put(30, 10, "from      |  nose", "8"); put(30, 11, "above:    |", "8"); put(30, 12, up and "           \\ rear" or "         /   rear", "4")
    elseif ax == "roll" then
      put(30, 6, "RIGHT wing (^): the", "4"); put(30, 7, "REAR edge is UP", "4"); put(30, 9, "LEFT wing (v): the", "4"); put(30, 10, "REAR edge is DOWN", "4"); put(30, 12, "(you look to the nose)", "8")
    elseif ax == "flap" then
      put(30, 6, "Marked with v : the", "4"); put(30, 7, "REAR edge is DOWN", "4"); put(30, 9, "On both wings alike.", "4"); put(30, 13, "nose ========\\  DOWN", "8")
    else
      put(30, 6, front and up and "at the tail (^):" or front and "flaps in front (v):" or "marked with ^ :", "4"); put(30, 7, up and "the REAR edge is UP" or "the REAR edge is DOWN", "4")
      if front and up then put(30, 9, "in front (v): the", "4"); put(30, 10, "REAR edge is DOWN", "4") end
      put(30, 12, up and "               /" or "", "8"); put(30, 13, up and "nose ========/  UP" or "nose ========\\  DOWN", "8")
    end
    btn(2, 15, "y", "ALL RIGHT", "d"); btn(27, 15, "w", "ALL THE WRONG WAY", "e")
    btn(2, 17, "s", "ONLY SOME ARE WRONG", "1"); btn(27, 17, "n", "NOTHING MOVED", "1"); btn(2, 19, "b", "BACK", "7"); put(14, 19, "A mistake here can crash the plane.", "e")
  end, again(function() driveGroup(ax, L) end))
  if k == "y" then return "ok" end
  drive({}); pause(0.4)
  if k == "b" then return "back" end
  if k == "w" then for _, s in ipairs(L) do s.plus = { OPP[s.plus[1]], OPP[s.plus[2]] } end      -- shown once more the other way round
  elseif k == "s" or powerHelp() == "o" then oneByOne(L) end
  return "again"
end
-- An older fms.lua keeps only one pair of sides for each flap, and would turn the flap round if it found two. Then one more question finds the pair.
local function twoPairs()
  local ok, t = pcall(function() local f = fs.open("/fms.lua", "r"); local s = f.readAll(); f.close(); return s end)
  return ok and type(t) == "string" and t:find("pairs2", 1, true) ~= nil
end
local function askPair(G)
  local L = {}; for _, ax in ipairs(AX) do for _, s in ipairs(G[ax]) do if not s.pair then s.pair = s.kind == "rudder" and 2 or 1; s.pairAx = ax; L[#L + 1] = s end end end
  if #L == 0 then return "ok" end
  local function show(M, who) local D = {}; for i, s in ipairs(M) do D[i] = { s, { sidesFor(s, want(s.pairAx, s))[s.pair] } } end; drive(D)
    return function(p) for _, s in ipairs(M) do if s == p then return who and (floor(clock() * 2.5) % 2 == 0 and "#" or "@") or "^", "4" end end return "=", "7" end end
  local mk = show(L); local re = again(function() show(L) end)
  local k = page(function()
    title("Which flaps stand out now?"); topView(2, 3, 26, 11, mk)
    for i, s in ipairs({ "Each flap gets half of", "the signal now.", "", "Which way they point", "does not matter here." }) do put(30, 3 + i, s, "0") end
    btn(2, 15, "a", "ALL STAND OUT", "d"); btn(27, 15, "n", "NONE, ALL ARE FLAT", "d"); btn(2, 17, "s", "ONLY SOME", "1"); btn(2, 19, "b", "BACK", "7")
  end, re)
  local function other(s) s.pair = 3 - s.pair end
  if k == "b" then for _, s in ipairs(L) do s.pair = nil end; drive({}); return "back" end
  if k == "n" then for _, s in ipairs(L) do other(s) end
  elseif k == "s" then
    for i, s in ipairs(L) do
      drive({}); pause(0.5); local m1 = show({ s }, true); local a1, a2 = whereIs(s); local re1 = again(function() show({ s }, true) end)
      if page(function() title(("Flap %d of %d: does it stand out?"):format(i, #L)); topView(2, 3, 26, 11, m1); put(30, 4, "The one that blinks:", "4"); put(30, 5, a1, "0"); put(30, 6, a2, "0")
        btn(2, 15, "y", "YES, IT STANDS OUT", "d"); btn(27, 15, "n", "NO, IT IS FLAT", "1") end, re1) == "n" then other(s) end
    end
  end
  drive({}); return "ok"
end
local function askUnused()      -- a flap that was left out by mistake would be missed by nobody until the plane rolls over
  local n, t = 0, ""; for _, s in ipairs(ST.fl) do if s.kind == "none" or s.spare then n = n + 1; t = t .. s[1] .. "," .. s[2] .. "," .. s[3] .. " " end end
  if n == 0 or ST.unused == t then return "ok" end
  drive({}); local k = page(function()
    title(n == 1 and "One flap will not be used." or n .. " flaps will not be used."); topView(2, 3, 26, 11, function(p) if p.kind == "none" or p.spare then return "X", "e" end return "=", "7" end)
    for i, s in ipairs({ "The ones marked X", "stay shut in flight.", "", "Right for landing", "flaps and air brakes.", "Wrong for flaps that", "steer the plane." }) do put(30, 3 + i, s, i < 3 and "4" or "0") end
    btn(2, 15, "y", "THAT IS RIGHT", "d"); btn(24, 15, "e", "ASK ME ABOUT EACH FLAP", "1")
  end)
  if k == "y" then ST.unused = t; return "ok" end
  oneByOne(ST.fl); return "again"
end
local function flaps()
  ST.step = 4; if not ST.fl then guess() end
  local i = 1
  while true do
    local G = groups()
    if #G.pitch == 0 or #G.roll == 0 then drive({})
      local k = message(#G.pitch == 0 and "No flap can lift the nose." or "No flap can lean the plane.", { "The plane needs flap bearings at the tail (up and", "down), and one on each wing.", "", "If they are there, tell me about each flap again.", "Or build them and look for the parts again." },
        { { "enter", "EACH FLAP AGAIN" }, { "l", "LOOK FOR PARTS" } })
      if k == "l" then SR = nil; return "search" end; oneByOne(ST.fl); i = 1
    else
      while AX[i] and (#G[AX[i]] == 0 or ST.ok[AX[i]] == sig(AX[i], G[AX[i]])) do i = i + 1 end
      local ax = AX[i]
      if not ax then drive({})
        if ST.two == nil then ST.two = twoPairs() end
        local r = askUnused(); if r == "ok" and not ST.two then r = askPair(G); if r == "back" then ST.ok = {} end end
        if r == "ok" then ST.G = G; return "next" end; i = 1
      else
        local r = askGroup(ax, G[ax])
        if r == "ok" then ST.ok[ax] = sig(ax, G[ax])
        elseif r == "back" then
          repeat i = i - 1 until i < 1 or #G[AX[i]] > 0
          if i < 1 then ST.ok = {}; return "back" end; ST.ok[AX[i]] = nil
        else for _, s in ipairs(ST.fl) do s.pair = nil end; i = 1 end
      end
    end
  end
end
local function surfaces()      -- as the autopilot reads them: pos = nose up, roll right, nose right
  local S = { pitch = {}, roll = {}, yaw = {}, flap = {} }
  for _, ax in ipairs(AX) do for _, s in ipairs(ST.G[ax]) do
    local q = sidesFor(s, want(ax, s))
    for j = 1, 2 do if ST.two or j == s.pair then      -- both pairs it could read: the wrong one does nothing
      local p = toRouter(q[j]); local e = { s[1] - ST.rr[1], s[2] - ST.rr[2], s[3] - ST.rr[3], pos = p, neg = OPP[p] }
      if ax == "roll" then e.flap = ST.both and 0 or ((s.r > 0) and -1 or 1) end
      table.insert(S[ax], e)
    end end
  end end
  if #S.flap == 0 then S.flap = nil end
  return S
end

-- ------------------------------------------------------------------------------------------------ 5. size and name
local function r1(v) return floor(v * 10 + 0.5) / 10 end
local function typeName(cur)
  local s, t0 = cur, clock()
  while true do
    wipe(); title("What is the name of your plane?"); put(2, 6, "> " .. s .. "_", "4"); put(2, 9, "Type it, then press Enter.", "0"); btn(2, 17, "enter", "DONE", "d"); flush(); record()
    local k = scripted(t0); if k then s = k:upper():sub(1, 20); return s end
    local e = nextEvent(0.5)
    if e then
      if e[1] == "char" then if #s < 20 then s = s .. tostring(e[2]):upper() end
      elseif e[1] == "key" and e[2] == keys.backspace then s = s:sub(1, -2)
      elseif keyOf(e) == "enter" then s = s:gsub("^%s+", ""):gsub("%s+$", ""); return s ~= "" and s or cur end
    end
  end
end
local function sizes()
  ST.step = 5
  if not ST.size or ST.size.of ~= ST.parts then
    local fmax, bmax, reach = 0, 0, 0
    for _, p in ipairs(ST.parts) do if p.b then fmax = max(fmax, p.f); bmax = max(bmax, -p.f); reach = max(reach, abs(p.r)) end end
    local gear = -(ST.mains[1].b[2]) + ST.ext + ST.rad - 0.4; ST.gear = gear
    ST.size = { of = ST.parts, floor(reach * 1.3 + 0.5), r1(gear), floor(bmax * 1.1 + 0.5), r1(max(gear - 1, 1)), floor(fmax * 1.1 + 0.5), r1(max(gear - 1, 1)) }
  end
  if not ST.name then local ok, n = false, nil; if sublevel.getName then ok, n = get(sublevel.getName) end
    ST.name = ok and type(n) == "string" and n:gsub("[^%w%s%-%._]", ""):gsub("^%s+", ""):gsub("%s+$", ""):upper():sub(1, 20) or ""; if ST.name == "" then ST.name = "AIRCRAFT" end end
  local Z, sel = ST.size, 1
  local T = { "Middle to a wing tip (sideways)", "Wing tip above the ground", "Middle to the end of the tail", "End of the tail above the ground", "Middle to the tip of the nose", "Tip of the nose above the ground" }
  local function ch(i, d) sel = i; local st = i % 2 == 0 and 0.5 or 1; Z[i] = max(i % 2 == 0 and 0.2 or 1, r1(Z[i] + d * st)) end
  local more = { up = function() sel = (sel - 2) % 6 + 1 end, down = function() sel = sel % 6 + 1 end, left = function() ch(sel, -1) end, right = function() ch(sel, 1) end }
  more["-"], more["+"], more["="] = more.left, more.right, more.right
  for i = 1, 6 do more["-" .. i], more["+" .. i] = function() ch(i, -1) end, function() ch(i, 1) end end
  local mid = floor(ST.rr.f + 0.5)
  while true do
    local k = page(function()
      title("Is this about right? Count the blocks."); put(2, 4, "Name: " .. ST.name, "0"); btn(32, 4, "n", "CHANGE NAME", "b")
      for i = 1, 6 do local y = 5 + i; put(2, y, (i == sel and ">" or " ") .. T[i], i == sel and "4" or "0"); put(37, y, ("%5s"):format(tostring(Z[i])), "4")
        put(43, y, "[-]", "0", "b"); put(47, y, "[+]", "0", "b"); SC.bt[#SC.bt + 1] = { 43, 45, y, "-" .. i }; SC.bt[#SC.bt + 1] = { 47, 49, y, "+" .. i } end
      put(2, 13, mid == 0 and "The middle (balance point) is at the computer." or ("The middle (balance point): %d blocks %s"):format(abs(mid), mid > 0 and "behind the" or "ahead of the"), "8")
      if mid ~= 0 then put(2, 14, "computer. A block more or less does not matter.", "8") end
      put(2, 15, "Keys: arrows up/down choose, left/right change.", "8")
      btn(2, 17, "y", "LOOKS RIGHT", "d"); btn(2, 19, "b", "BACK", "7")
    end, nil, more)
    if k == "n" then ST.name = typeName(ST.name) else return k == "b" and "back" or "next" end
  end
end

-- ------------------------------------------------------------------------------------------------ 6. the profile
local function cableScreen()      -- monitors on a cable are touch displays too, but whoever touches them can steer: only if the player wants it
  local ok, N = pcall(peripheral.getNames); N = ok and type(N) == "table" and N or {}; table.sort(N)
  local seen, use = {}, nil
  for _, s in ipairs({ "top", "front", "back", "bottom", "left", "right" }) do if peripheral.getType(s) == "monitor" then seen[#seen + 1] = peripheral.wrap(s) end end
  for _, nm in ipairs(N) do if nm:find("^monitor_%d") and use == nil then pcall(function()
    local m = peripheral.wrap(nm); local w, h = m.getSize(); local s = m.getTextScale()
    for _, q in ipairs(seen) do q.setCursorPos(37, 41); local x, y = m.getCursorPos(); if x == 37 and y == 41 then return end end      -- the same one, it has a modem as well
    if m.isColour() and floor(w * s * 0.09375 + 0.8125) >= 3 and floor(h * s * 0.140625 + 0.8125) >= 2 then use = nm end      -- (3x2 blocks: the same rule as FR.monAdd in fms.lua)
  end) end end
  if not use then return nil end
  return message("A big monitor hangs on a cable.", { "It can show the autopilot too.", "But everybody who touches it can steer the plane.", "", "Use it?" }, { { "y", "YES" }, { "n", "NO" } }) == "y"
end
local function farScreens(L)      -- monitors only the peripheral router reaches: they can show the instruments, but no touch comes from there
  local seen, new = {}, {}; local ok, N = pcall(peripheral.getNames)
  local function same(m) for _, q in ipairs(seen) do q.setCursorPos(39, 41); local x, y = m.getCursorPos(); if x == 39 and y == 41 then q.setCursorPos(1, 1); return true end end end
  for _, s in ipairs({ "top", "front", "back", "bottom", "left", "right" }) do if peripheral.getType(s) == "monitor" then seen[#seen + 1] = peripheral.wrap(s) end end
  for _, nm in ipairs(ok and type(N) == "table" and N or {}) do if nm:find("^monitor_%d") then seen[#seen + 1] = peripheral.wrap(nm) end end
  table.sort(L, function(a, b) return a[1] ^ 2 + a[2] ^ 2 + a[3] ^ 2 < b[1] ^ 2 + b[2] ^ 2 + b[3] ^ 2 end)
  for _, p in ipairs(L) do if #new >= 4 then break end
    local o1, m = pcall(PR.wrap, p[1], p[2], p[3]); if o1 and type(m) == "table" and m.getCursorPos then local o2, s = pcall(same, m); if o2 and not s then seen[#seen + 1] = m; new[#new + 1] = { p[1], p[2], p[3] } end end
  end
  if #new == 0 then return nil end
  return message(#new == 1 and "One more monitor is on this plane." or ("%d more monitors are on this plane."):format(#new), { "The peripheral router reaches " .. (#new == 1 and "it" or "them") .. ": good for showing", "the flight instruments, but not for touching.", "", "For a touch screen, let the monitor touch the", "computer or join both by wired modem.", "", "Show the instruments there?" }, { { "y", "YES" }, { "n", "NO" } }) == "y" and new or nil
end
local function engineList() local L = {}; for i, e in ipairs(ST.engines) do L[i] = ST.ctl and propEntry(e) or { e[1], e[2], e[3] } end return L end
local function profile(cable)
  local Z, S = ST.size, surfaces(); local span, tipH, tail, tailH, nose, noseH = Z[1], Z[2], Z[3], Z[4], Z[5], Z[6]
  -- how strongly the flaps should answer: bigger aircraft turn more slowly (about length^-1.5). Only a start value,
  -- good to a factor of two or three: the aircraft measures it in flight (TUNE)
  local elEff = 0.0738 * (30 / max(tail, 3)) ^ 1.5; local ailEff = 0.0289 * (39.5 / max(span, 3)) ^ 1.5
  local pitch0 = 0
  local okP, pose = get(sublevel.getLogicalPose)
  if okP then pcall(function() local o = pose.orientation
    local w, x, y, z = o.a, o.v.x, o.v.y, o.v.z; local vx, vz = ST.F[1], ST.F[2]
    local cx, cy, cz = y * vz, z * vx - x * vz, -y * vx
    pitch0 = math.deg(math.asin(max(-1, min(1, 2 * (w * cy + z * cx - x * cz))))) end) end
  local function xyz(L) local o = {}; for i, p in ipairs(L) do o[i] = { p[1], p[2], p[3] } end return o end
  local ky, st = ST.by.keys[1], ST.steer
  local P = {
    name = ST.name, made = "setup", mass = ST.mass, rrOff = { -ST.rr[1], -ST.rr[2], -ST.rr[3] }, engines = engineList(),
    noseWheel = { st[1][1], st[1][2], st[1][3] }, steerWheels = xyz(st), mainWheels = xyz(ST.mains), steerSign = ST.tail and -1 or 1,
    wheelPark = ST.extOk and ST.ext or nil, wheelBrakes = false,          -- how far the wheels hang free is measured on the first flight
    surfaces = S, typewriter = ky and { ky[1], ky[2], ky[3] } or nil,
    gearOffset = r1(ST.gear), parkPitch = r1(pitch0), halfSpan = span, tailArm = tail, tailSensBack = 0, noseLen = nose,
    geom = { nose = nose, tail = tail, tipBack = 0 }, distPark = { nose = noseH, tail = tailH, wr = tipH, wl = tipH },
    tailMargin = max(min(1.2, tailH * 0.4), 0.3), tipMargin = max(min(1.5, tipH * 0.3), 0.4),
    elEff = elEff, ailEff = ailEff, elMa = 0.00642 * (elEff / 0.0738), elC = 2.157 * (elEff / 0.0738), pDamp = 0.383 * max(ailEff / 0.0289, 0.3),
  }
  for _, sd in ipairs({ "front", "back", "left", "right", "top", "bottom" }) do if peripheral.getType(sd) == "throttle_lever" then P.throttleLever = sd end end
  local lv = ST.by.lever[1]; if lv and not P.throttleLever then P.throttleLever = { lv[1], lv[2], lv[3] } end      -- anywhere else: through the router
  P.frameK = ST.k; P.cableScreens = cable or nil
  return P
end
local function notes(P)      -- what works less well on this aircraft is said now, not found out in the air
  local L = {}
  local l, r = 0, 0; for _, e in ipairs(ST.engines) do if e.r > 1 then r = r + 1 elseif e.r < -1 then l = l + 1 end end
  -- (simulated with two engines 7 blocks right of the middle: it lifted off, turned and crashed after 3 seconds)
  if ST.ctl then L[#L + 1] = "- Propellers: if one stops, the computer cannot"; L[#L + 1] = "  see it. Watch them." end
  if l ~= r and min(l, r) == 0 and not ST.ctl then local s = l > r and "left" or "right"; L.bad = true
    L[1] = "DANGER: all engines sit on the " .. s .. " side."; L[2] = "It can turn and crash just after takeoff. Move"; L[3] = "them to the middle, or build the same on the"; L[4] = "other side. Then type  setup  again."
  elseif l ~= r and not ST.ctl then L[#L + 1] = "- More engines on one side: it pulls sideways." end
  if #ST.G.flap > 0 then L[#L + 1] = "- It has landing flaps. In its first flight they"; L[#L + 1] = "  are tried and measured, later they are used." end
  if #ST.G.yaw == 0 then L[#L + 1] = "- No rudder: it turns less well." end
  -- (100 made-up aircraft: the six that got stuck on their wheels for want of thrust had 14 to 19.5 for each unit of weight; 21 others below 20 had enough thrust)
  if ST.push > 0 and ST.push / ST.mass < 20 then L[#L + 1] = "- Weak engines: more engines or less weight,"; L[#L + 1] = "  if it does not get off the ground." end
  -- (11 of 33 made-up aircraft with a tail wheel could not hold their tail down, none of the 67 with a nose wheel had that trouble)
  if ST.tail then local f = 0; for _, w in ipairs(ST.mains) do f = f + w.f / #ST.mains end
    L[#L + 1] = "- Tail wheel. If a takeoff stops (TAIL CAME UP):"; L[#L + 1] = ("  put it under the nose, main wheels %d back."):format(math.ceil(f + 1.9)) end
  if #ST.engines == 1 then L[#L + 1] = "- Only one engine: if it stops, it must land." end
  -- (138 made-up aircraft, one engine stopped on the way: 67 of 68 with two engines could not stay up, 8 of 41 with three, 2 of 29 with four)
  if #ST.engines == 2 then L[#L + 1] = "- Two engines: if one stops, it must probably"; L[#L + 1] = "  land. With three or four it mostly flies on." end
  if not ST.by.keys[1] then L[#L + 1] = "- No typewriter: nobody can fly it by hand." end
  local sp = 0; for _, s in ipairs(ST.fl) do if s.spare then sp = sp + 1 end end
  if sp > 0 then L[#L + 1] = ("- %d flaps near the middle stay shut."):format(sp) end
  return L
end
-- The profile comes last: only with it does the autopilot start. (If the power went in the middle, the new aircraft flew with the values
-- learned on the old one, or with its nose pointing the wrong way.)
local function save(P)
  if fs.exists("/aircraft.txt") then if fs.exists("/aircraft.old") then fs.delete("/aircraft.old") end; fs.move("/aircraft.txt", "/aircraft.old") end
  for _, f in ipairs({ "/aircraft.txt", "/frame.txt", "/fms_learn.txt", "/lperf.txt", "/thrust.txt", "/fms_cfg.txt", "/fms_perf.txt", "/resume.txt" }) do
    for _, x in ipairs({ ".tmp", ".bak" }) do if fs.exists(f .. x) then fs.delete(f .. x) end end end
  for _, f in ipairs({ "/resume.txt", "/fms_learn.txt", "/lperf.txt", "/thrust.txt", "/fms_cfg.txt", "/fms_perf.txt" }) do if fs.exists(f) then if fs.exists(f .. ".old") then fs.delete(f .. ".old") end; fs.move(f, f .. ".old") end end
  local function putT(p, t) local h = fs.open(p .. ".tmp", "w"); h.write(textutils.serialize(t)); h.close(); if fs.exists(p) then fs.delete(p) end; fs.move(p .. ".tmp", p) end
  putT("/frame.txt", { k = P.frameK }); putT("/aircraft.txt", P)
end
local function compare(P)      -- setup test: what would be different from the autopilot that runs now
  local C = type(_G.FMS) == "table" and _G.FMS.CFG; if not C then return { "The autopilot is not loaded: nothing to compare." } end
  local L = {}
  local function s3(t) return t and (t[1] .. "," .. t[2] .. "," .. t[3]) or "none" end
  local function set(nm, a, b)      -- the same places, in any order?
    local h = {}; for _, t in ipairs(b or {}) do h[s3(t)] = 1 end
    for _, t in ipairs(a or {}) do if h[s3(t)] then h[s3(t)] = 2 else L[#L + 1] = nm .. " " .. s3(t) .. " only in the new one"; h[s3(t)] = 2 end end
    for k, v in pairs(h) do if v == 1 then L[#L + 1] = nm .. " " .. k .. " only in the running one" end end
  end
  local function eng(l) local o = {}      -- blocks of the same engine are the same engine
    for _, t in ipairs(l or {}) do local b = t; for _, cl in ipairs(count().engines) do for _, q in ipairs(cl) do if s3(q) == s3(t) then b = cl[1] end end end; o[#o + 1] = b end; return o end
  set("engine", eng(P.engines), eng(C.engines)); set("main wheel", P.mainWheels, C.mainWheels); set("steered wheel", P.steerWheels, C.steerWheels or { C.noseWheel })
  for _, ax in ipairs(AX) do local S = C.surfaces and C.surfaces[ax] or {}; set(ax .. " flap", P.surfaces[ax] or {}, S)
    for _, o in ipairs(S) do local same, any
      for _, n in ipairs(P.surfaces[ax] or {}) do if s3(n) == s3(o) then any = true; if n.pos == o.pos then same = true elseif n.pos == o.neg then L[#L + 1] = "WRONG WAY ROUND: " .. ax .. " " .. s3(o) .. " " .. n.pos; same = true end end end
      if any and not same then L[#L + 1] = ("OTHER SIDES: %s %s runs %s"):format(ax, s3(o), tostring(o.pos)) end end end
  if s3(P.rrOff) ~= s3(C.rrOff or { 0, 0, 2 }) then L[#L + 1] = "routers: " .. s3(P.rrOff) .. " / " .. s3(C.rrOff or { 0, 0, 2 }) end
  for _, k in ipairs({ "frameK", "steerSign", "halfSpan", "tailArm", "noseLen", "gearOffset", "parkPitch", "throttleLever" }) do
    local a, b = P[k], C[k]; if type(a) == "number" and type(b) == "number" and abs(a - b) > 0.05 or type(a) ~= type(b) and not (k == "steerSign" and b == nil and a == 1) then L[#L + 1] = ("%s: %s / %s"):format(k, tostring(a), tostring(b)) end end
  if #L == 0 then L[1] = "The same as the autopilot that runs now." end
  return L
end
local function checked()      -- setup check: the file stays as it was tuned, only what was seen here is put right
  ST.step = 6; local P, N = CK, {}
  P.check, P.checked = nil, true
  P.surfaces = surfaces()      -- the wiring that was seen to move the flaps, not the one in the file: a wrong side there would leave a flap dead
  if ST.extOk then local d = type(P.wheelPark) == "number" and ST.ext - P.wheelPark or 0; P.wheelPark = ST.ext      -- how far the wheels really stand out
    if abs(d) < 2 then if type(P.gearOffset) == "number" then P.gearOffset = floor((P.gearOffset + d) * 100 + 0.5) / 100 end
      if type(P.distPark) == "table" then for k, v in pairs(P.distPark) do if type(v) == "number" then P.distPark[k] = max(r1(v + d), 0.2) end end end end end
  P.engines = engineList(); P.frameK = ST.k
  -- What the autopilot had turned round by itself before (in flight, or in the controls check) was right for the flaps as they were then. They have just been seen
  -- to move: with the old corrections still there, everything confirmed here went the wrong way afterwards.
  local function readT(p) local ok, t = pcall(function() local f = fs.open(p, "r"); local s = f.readAll(); f.close(); return textutils.unserialize(s) end); return ok and type(t) == "table" and t or nil end
  local function fresh(p, t) for _, x in ipairs({ "", ".tmp", ".bak" }) do if fs.exists(p .. x) then fs.delete(p .. x) end end; if t and next(t) then local h = fs.open(p, "w"); h.write(textutils.serialize(t)); h.close() end end
  local c = readT("/fms_cfg.txt"); if c then c.sign = nil end; fresh("/fms_cfg.txt", c); fresh("/frame.txt", { k = ST.k })
  if type(P.mass) == "number" and type(ST.mass) == "number" and abs(ST.mass / P.mass - 1) > 0.03 then
    N[1] = ("It weighs %d now, the file says %d. Was it"):format(floor(ST.mass + 0.5), floor(P.mass + 0.5)); N[2] = "changed since the import? Then import it again." end
  P.mass = ST.mass or P.mass
  if P.cableScreens == nil then P.cableScreens = cableScreen() or nil end      -- (the desktop program cannot ask that)
  if P.monitors then P.monitors = farScreens(P.monitors) end
  local h = fs.open("/aircraft.txt.tmp", "w"); h.write(textutils.serialize(P)); h.close(); if fs.exists("/aircraft.old") then fs.delete("/aircraft.old") end
  fs.move("/aircraft.txt", "/aircraft.old"); fs.move("/aircraft.txt.tmp", "/aircraft.txt"); stopAll()
  log("CHECKED: " .. tostring(P.name)); local s = #N > 0 and 25 or 8
  page(function() title("Checked. " .. tostring(P.name) .. " is ready to fly."); for i, t in ipairs(N) do put(2, 3 + i, t, "4") end
    put(2, 12, "First flight: use the longest runway you have.", "0"); put(2, 13, "It learns there how fast it must be to fly.", "0")
    put(2, 15, ("The autopilot starts by itself in %d s."):format(max(0, floor(s - (clock() - ST.tEnd)))), "5"); btn(2, 17, "enter", "START IT NOW", "d") end, function(t) if t > s then return "go" end end)
  return P
end
local function finish()
  ST.step = 6; local P = profile(cableScreen()); P.monitors = farScreens(ST.by.mon or {}); local N = notes(P)
  if TEST then
    pcall(function() local h = fs.open("/aircraft.test", "w"); h.write(textutils.serialize(P)); h.close() end); stopAll()
    local L = compare(P); log("NEW / RUNNING AUTOPILOT:\n" .. table.concat(L, "\n") .. "\nNOTES:\n" .. table.concat(N, "\n"))
    page(function() title("Test done. Only /aircraft.test was written."); put(2, 3, "New / running autopilot (all in /setup.log):", "0"); for i = 1, min(#L, 12) do put(2, 3 + i, L[i], "4") end; btn(2, 17, "enter", "END", "d") end, function(t) if t > 60 then return "go" end end)
  else
    save(P); stopAll(); local s = N.bad and 60 or #N > 0 and 20 or 8
    page(function() title("Saved. " .. P.name .. " is ready for its autopilot."); for i = 1, min(#N, 8) do put(2, 3 + i, N[i], N.bad and "e" or "8") end
      put(2, 12, "First flight: use the longest runway you have.", "0"); put(2, 13, "It learns there how fast it must be to fly.", "0")
      put(2, 15, ("The autopilot starts by itself in %d s."):format(max(0, floor(s - (clock() - ST.tEnd)))), "5"); btn(2, 17, "enter", "START IT NOW", "d") end, function(t) if t > s then return "go" end end)
  end
  return P
end

-- ------------------------------------------------------------------------------------------------ all together
PR, RR = peripheral.find("peripheral_router"), peripheral.find("redstone_router"); ST.t0 = clock()
if ARG == "off" then stopAll(); return end
local result
local function main()
  stopAll(); screens()
  local at = "ready"
  local NEXT = { ready = "search", search = "push", push = "flaps", flaps = "sizes", sizes = "end" }
  local BACK = { search = "ready", push = "search", flaps = "push", sizes = "flaps" }
  while at ~= "end" do
    local r = ({ ready = ready, search = CK and fromFile or search, push = push, flaps = flaps, sizes = sizes })[at]()
    if r == "stop" then return end
    if at == "search" and r == "next" then
      local why = readParts(); if why then SR = nil; r = "again"; message(why, { "" }, { { "enter", "OK" } }) end
    elseif at == "push" and r == "next" then pause(1.5); wheels() end
    if CK and at == "flaps" and r == "next" then break end
    if at == "sizes" and r == "back" then ST.ok = {} end
    if r == "next" then at = NEXT[at] elseif r == "back" then at = BACK[at]; if at == "ready" then SR = nil end elseif r == "search" then at = "search" end
  end
  ST.tEnd = clock(); result = CK and checked() or finish()
end
local ok, err = pcall(main)
stopAll()
for i, v in ipairs(SC.dev) do if i > 1 then pcall(v.d.setBackgroundColor, colors.black); pcall(v.d.clear) end end
term.setBackgroundColor(colors.black); term.setTextColor(colors.white); term.clear(); term.setCursorPos(1, 1)
if not ok then log("STOPPED: " .. tostring(err)); error(err, 0) end
if not result then print("Setup stopped. Type  setup  to start it again."); return end
if TEST then print("Test done: /aircraft.test and /setup.log"); return result end
os.reboot(); return result
