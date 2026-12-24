-- several simulated hover aircraft in one world with the real radio (pp_radio.lua) between them; for testlink.lua and uitest.lua. local N = dofile("mocklink.lua")(Sim, { seed = 1 })
local HERE = MOCKDIR or (arg and arg[0] or ""):match("^(.*/)") or "./"
local sqrt, floor = math.sqrt, math.floor
local B32 = bit32 or bit and { band = function(a, b) return bit.band(a, b) % 4294967296 end, bxor = function(...) return bit.bxor(...) % 4294967296 end, rrotate = function(v, n) return bit.ror(v, n) % 4294967296 end, rshift = function(v, n) return bit.rshift(v, n) % 4294967296 end }
  or load("return { band = function(a, b) return a & b end, bxor = function(a, b, c) return c and a ~ b ~ c or a ~ b end, rrotate = function(v, n) return ((v >> n) | (v << (32 - n))) & 0xffffffff end, rshift = function(v, n) return v >> n end }")()
local function js(v)      -- JSON as strict as the game's
  local t = type(v)
  if t == "table" then if next(v) == nil then return "{}" end; local o = {}
    if #v > 0 then for i = 1, #v do o[i] = js(v[i]) end; return "[" .. table.concat(o, ",") .. "]" end
    for k, x in pairs(v) do assert(type(k) == "string", "key"); o[#o + 1] = js(k) .. ":" .. js(x) end; return "{" .. table.concat(o, ",") .. "}"
  elseif t == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return ("\\u%04x"):format(c:byte()) end) .. '"'
  elseif t == "number" then if v ~= v or v == math.huge or v == -math.huge then error("number") end; return v % 1 == 0 and ("%.0f"):format(v) or ("%.14g"):format(v)
  elseif t == "boolean" then return tostring(v) end; error("cannot write " .. t)
end
local function unjs(s) local p = 1; local val; local function ws() p = s:find("[^ \n\r\t]", p) or #s + 1 end
  local function str() local o = {}; p = p + 1; while true do local c = s:sub(p, p); if c == "" then error("open") elseif c == '"' then p = p + 1; return table.concat(o)
    elseif c == "\\" then local d = s:sub(p + 1, p + 1); if d == "u" then o[#o + 1] = string.char(tonumber(s:sub(p + 2, p + 5), 16) % 256); p = p + 6 else o[#o + 1] = d; p = p + 2 end else o[#o + 1] = c; p = p + 1 end end end
  function val() ws(); local c = s:sub(p, p)
    if c == "{" or c == "[" then local t = {}; p = p + 1; ws(); if s:sub(p, p) == (c == "{" and "}" or "]") then p = p + 1; return t end
      while true do local k = #t + 1; if c == "{" then ws(); if s:sub(p, p) ~= '"' then error("key") end; k = str(); ws(); if s:sub(p, p) ~= ":" then error("colon") end; p = p + 1 end
        t[k] = val(); ws(); local d = s:sub(p, p); p = p + 1; if d == (c == "{" and "}" or "]") then return t elseif d ~= "," then error("comma") end end
    elseif c == '"' then return str() elseif s:sub(p, p + 3) == "true" then p = p + 4; return true elseif s:sub(p, p + 4) == "false" then p = p + 5; return false elseif s:sub(p, p + 3) == "null" then p = p + 4; return nil end
    local n = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", p); if not n then error("value") end; p = p + #n; return tonumber(n) end
  local ok, v = pcall(val); if ok then return v end; return nil, v end
local SRC = {}
local function code(p) if not SRC[p] then local f = assert(io.open(p, "r")); SRC[p] = f:read("*a"); f:close() end; return SRC[p] end
local function has(p) local f = io.open(p); if f then f:close(); return true end end
local function into(p, env, name) local s = code(p); if setfenv then local f = assert(loadstring(s, "@" .. name)); setfenv(f, env); return f end; return assert(load(s, "@" .. name, "t", env)) end
local function copy(v) if type(v) ~= "table" then return v end; local r = {}; for k, x in pairs(v) do r[k] = copy(x) end; return r end
local TUNED = {}      -- what the first flight of each craft taught (flown once, then used by all)

return function(Sim, o)
  o = o or {}; local N = { wall = o.wall or 1000, t = 0, W = {}, G = {}, air = {}, R = Sim.rng(o.seed or 1), sent = 0, loss = o.loss or 0, link = o.link or os.getenv("HOVERLINK") or HERE .. "hoverlink.lua", into = into, js = js }
  N.radio = o.radio or has(HERE .. "pp_radio.lua") and HERE .. "pp_radio.lua" or HERE .. "../../src/pp_radio.lua"
  local function dress(E, id, C)      -- what the game has and the simulator's environment has not
    E.bit32 = B32; E.textutils = setmetatable({ serialiseJSON = js, unserialiseJSON = unjs }, { __index = E.textutils }); local os0 = E.os or os
    E.os = setmetatable({ epoch = function() return N.wall * 1000 end, getComputerID = function() return id end, startTimer = function(s) C.tid = (C.tid or 0) + 1; C.tm = C.tm or {}; C.tm[C.tid] = N.wall + s; return C.tid end, pullEvent = function() return coroutine.yield() end }, { __index = os0 })
    C.modem = { isWireless = function() return true end, open = function() C.open = true end, close = function() C.open = false end, isOpen = function() return C.open == true end,
      transmit = function(ch, re, p) if C.noModem then error("no such peripheral") end; N.sent = N.sent + 1; C.sent = (C.sent or 0) + 1; N.air[#N.air + 1] = { C, copy(p) }; if N.onair then N.onair(C, p) end end }
    local pf = E.peripheral and E.peripheral.find; E.peripheral = setmetatable({ find = function(k, f) if k == "modem" then if C.noModem then return nil end; if not f or f("top", C.modem) then return C.modem end; return nil end; return pf and pf(k, f) end }, { __index = E.peripheral })
  end
  local function radio(E) return into(N.radio, E, "pp_radio.lua")() end
  -- a disk with a limit, as the game counts it (500 bytes for a small file); W.files stays the content. other = bytes that programs and other files take
  function N.disk(W, cap, other) local fl, F = W.files, W.env.fs; W.used = function() local n = other(); for _, s in pairs(fl) do n = n + math.max(500, #s) end; return n end; W.lost = 0; W.minFree = 1e9
    F.getFreeSpace = function() return math.max(0, cap - W.used()) end; F.getSize = function(p) return #assert(fl[p], "no such file") end; local op = F.open
    F.open = function(p, m) if m == "r" then return op(p, m) end; if m == "w" then fl[p] = "" else fl[p] = fl[p] or "" end; local open = true
      return { write = function(s) assert(open, "closed"); if W.used() + #s > cap then W.lost = W.lost + 1; error("Out of space", 0) end; fl[p] = fl[p] .. s; W.minFree = math.min(W.minFree, cap - W.used()) end, close = function() open = false end } end end
  function N.first(name)      -- the first flight, as the pilot has to do it
    if TUNED[name] then return TUNED[name] end; local W = Sim.new(Sim.loadCraft(name), { seed = 3 }); Sim.boot(W); for _ = 1, 10 do Sim.tick(W) end; W.H.cmd("takeoff"); for _ = 1, 4000 do Sim.tick(W); if W.H.M.phase == "AIR" then break end end
    assert(W.H.M.phase == "AIR" and W.H.K.tuned, name .. ": first flight did not end: " .. tostring(W.H.M.msg)); TUNED[name] = W.files["/hover_tune.txt"]; return TUNED[name] end
  local function link(W) W.lk = into(N.link, W.env, "hoverlink.lua")().init(W.H, radio(W.env)); W.H.link = W.lk; W.linkH = W.H; W.tm = {}; W.co2 = coroutine.create(W.lk.run); assert(coroutine.resume(W.co2)); if W.onlink then W.onlink(W) end end
  -- one aircraft: N.add("quad", { x =, z =, hdg = }, { id =, code =, rem =, rules =, terr =, pads =, new = true (first flight not done), nolink = true })
  function N.add(name, opt, s)
    s = s or {}; opt = opt or {}; opt.seed = opt.seed or 10 + #N.W; local W = Sim.new(type(name) == "table" and name or Sim.loadCraft(name), opt); W.id = s.id or #N.W + 1; dress(W.env, W.id, W)
    if not s.new and type(name) == "string" then W.files["/hover_tune.txt"] = N.first(name) end
    W.files["/hover_cfg.txt"] = Sim.ser({ terr = s.terr ~= false and (s.terr or 70) or nil, terrMargin = 10, pads = s.pads or {}, cruise = s.cruise })
    if s.code ~= false then W.files["/hover_link.txt"] = Sim.ser({ on = s.on ~= false, code = s.code or "TESTGROUP", name = s.name or "", rem = s.rem ~= false, rules = s.rules ~= false }) end
    Sim.boot(W); N.W[#N.W + 1] = W; if not s.nolink then link(W) end; W.s = s; return W
  end
  -- somebody else (tower, plane, player): N.ghost{ id =, name =, kind =, x =, y =, z =, vx =, ph =, gnd =, ap =, ty =, go = function(g, dt) }
  function N.ghost(g) local E = setmetatable({ textutils = {} }, { __index = _G }); E._ENV = E; dress(E, g.id, g); g.R = radio(E).new({ code = g.code or "TESTGROUP", name = g.name or "G" .. g.id, kind = g.kind or "plane", id = g.id }); g.acks = {}; g.next = 0; g.vx, g.vy, g.vz = g.vx or 0, g.vy or 0, g.vz or 0; N.G[#N.G + 1] = g; return g end
  function N.say(g) if g.x and g.kind ~= "tower" and g.kind ~= "remote" then local d = {}; for _, k in ipairs({ "x", "y", "z", "vx", "vy", "vz", "hdg", "ph", "gnd", "ap", "ty", "sp", "ln", "dest", "rwy", "on" }) do d[k] = g[k] end; g.R:send("pos", d) end end
  function N.order(g, id, what, a, ref) N.ref = (N.ref or 0) + 1; ref = ref or N.ref; assert(g.R:send("cmd", { to = id, ["do"] = what, a = a, ref = ref })); return ref end
  local function feed(W, ev) if W.co2 and coroutine.status(W.co2) ~= "dead" then local t = Sim.time and Sim.time(); local ok, e = coroutine.resume(W.co2, (unpack or table.unpack)(ev)); if t then W.cpu2 = (W.cpu2 or 0) + Sim.time() - t end; if not ok then W.linkErr = tostring(e); W.crash = W.crash or "radio loop: " .. W.linkErr end end end
  N.feed = feed
  function N.tick()
    N.t = N.t + 1; N.wall = N.wall + 0.05 * (1 + 0.1 * (N.R() - 0.5)); if N.each then N.each() end
    local A = N.air; N.air = {}; for _, m in ipairs(A) do
      for _, W in ipairs(N.W) do if W ~= m[1] and W.open and not W.noModem and not W.dark and N.R() >= N.loss then feed(W, { "modem_message", "top", 7447, 7447, copy(m[2]), m[1].x and sqrt((m[1].x - W.x) ^ 2 + (m[1].z - W.z) ^ 2) or 50 }) end end
      for _, g in ipairs(N.G) do if g ~= m[1] and g.open and not g.noModem and N.R() >= N.loss then local id, ty, d = g.R:receive({ "modem_message", "top", 7447, 7447, copy(m[2]), 50 })
        if id then g.heard = g.heard or {}; g.heard[id] = g.heard[id] or {}; g.heard[id][ty] = d; g.heard[id].n = (g.heard[id].n or 0) + (ty == "pos" and 1 or 0); if ty == "ack" and d.to == g.id then g.acks[d.ref] = d; g.nack = (g.nack or 0) + 1 end; if g.on then g.on(g, id, ty, d) end end end end end
    for _, g in ipairs(N.G) do if g.go then g.go(g, 0.05, N) end; if g.x then g.x, g.y, g.z = g.x + g.vx * 0.05, g.y + g.vy * 0.05, g.z + g.vz * 0.05 end; if not g.quiet and N.wall >= g.next then g.next = N.wall + (g.gnd and g.vx == 0 and g.vz == 0 and 5 or 1); N.say(g) end end
    for _, W in ipairs(N.W) do Sim.tick(W); if W.H ~= W.linkH and W.lk and not W.dark then link(W) end
      if not W.dark then local due = {}; for i, at in pairs(W.tm or {}) do if N.wall >= at then due[#due + 1] = i end end; table.sort(due); for _, i in ipairs(due) do W.tm[i] = nil; feed(W, { "timer", i }) end end end
    N.watch()
  end
  function N.flies(W) return W.y - W.gear - Sim.ground(W, W.x, W.z) > 1 end
  function N.watch()      -- how close they came: gap = the smallest distance between two hulls in the air; ggap: between one in the air and one on the ground
    local L = {}; for _, W in ipairs(N.W) do L[#L + 1] = { W.x, W.y, W.z, 0.5 * sqrt(W.c.size.length ^ 2 + W.c.size.span ^ 2), W.c.size.height, N.flies(W), "W" .. W.id } end
    for _, g in ipairs(N.G) do if g.x and g.kind ~= "remote" and g.kind ~= "tower" then L[#L + 1] = { g.x, g.y + 2, g.z, math.max(g.sp or 10, (g.ln or 20) / 2), 4, not g.gnd, g.name or "G" } end end
    for i = 1, #L do for j = i + 1, #L do local a, b = L[i], L[j]; if a[6] or b[6] then local h = sqrt((a[1] - b[1]) ^ 2 + (a[3] - b[3]) ^ 2); local v = math.abs(a[2] - b[2]); local gap = math.max(h - a[4] - b[4], v - (a[5] + b[5]) / 2)
      if not (a[6] and b[6]) then N.ggap = math.min(N.ggap or 1e9, gap) elseif not N.gap or gap < N.gap then N.gap = gap; N.gapAt = ("%s-%s at %.0f s, %.0f m apart, %.0f m in height"):format(a[7], b[7], N.t / 20, h, v) end
      if a[6] and b[6] and h < 60 and (not N.vgap or v < N.vgap) then N.vgap = v end end end end
  end
  function N.run(sec, stop) for i = 1, floor(sec * 20) do N.tick(); for _, W in ipairs(N.W) do if W.crash then return false end end; if stop and stop() then return true end end; return stop == nil end
  function N.bad() for _, W in ipairs(N.W) do if W.crash then return "CRASH W" .. W.id .. " " .. W.crash .. " (" .. tostring(W.H.M.msg) .. ")" end; if W.H.lastErr then return "program error " .. tostring(W.H.lastErr) end; if W.H.avoid == nil and W.lk then return "the traffic rule was switched off: " .. tostring(W.H.M.msg) end end end
  return N
end
