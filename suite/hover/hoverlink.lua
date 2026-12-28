-- Protopilot hover: the radio (needs pp_radio.lua). Aircraft with the same group code see each other and keep apart; a tower or a pocket remote may send this one
-- somewhere, only with REMOTE ALLOWED. local L = dofile("hoverlink.lua").init(H, dofile("pp_radio.lua")); H.link = L. Pages: see hoverui.lua. Settings: /hover_link.txt
local abs, min, max, sqrt, sin, cos, floor, rad, deg, fmt = math.abs, math.min, math.max, math.sqrt, math.sin, math.cos, math.floor, math.rad, math.deg, string.format
local atan2 = math.atan2 or math.atan
local L = { FILE = "/hover_link.txt" }
local H, S, M, K, X, radio, R
local C = { on = false, code = "", name = "", rem = false, rules = true }
local T, Q = {}, { refs = {}, nr = {} }      -- the others { [id] = { id, name, kind, p = last position, t = when } }; what this aircraft does because of them
L.C, L.T, L.Q = C, T, Q
local AIR, GND, KEEP = 10, 16, 600      -- seconds without a word after which one that flies / rolls does not count any more; one that stands is still there
local SEP, NEAR, WAIT = 30, 150, 60     -- metres in height from others that come nearer than NEAR; how far from the pad it waits
local function now() return os.epoch("utc") / 1000 end
local function round(v) return floor(v + 0.5) end
local function num(v, lim) if type(v) == "number" and v == v and abs(v) <= (lim or 3.2e7) then return v end end
local function word(s, n) return type(s) == "string" and s:upper():gsub("[^A-Z0-9_%-/ ]", ""):sub(1, n) or "" end
local DIR = { "NORTH", "NORTH-EAST", "EAST", "SOUTH-EAST", "SOUTH", "SOUTH-WEST", "WEST", "NORTH-WEST" }
local function dirOf(dx, dz) return DIR[floor((deg(atan2(dx, -dz)) % 360 + 22.5) / 45) % 8 + 1] end
local function dist(x, z) return sqrt((x - S.x) ^ 2 + (z - S.z) ^ 2) end
local function size() local s = H.craft and H.craft.size or {}; return 0.5 * sqrt((s.length or 8) ^ 2 + (s.span or 8) ^ 2) end      -- from its middle to the furthest corner
local function big(p) return min(max(p.sp, p.ln / 2), 80) end
local function groundAt() local g = M.land and (M.land.y or not M.land.unknown and M.land.guess) or nil; return g or ((H.ground() or M.y0 or S.y) - X.gear) end      -- height of the ground where it wants to land, as well as anybody knows

-- ---------------------------------------------------------------- settings ---
local function save() return H.save(L.FILE, C) end
function L.name() if C.name ~= "" then return C.name end
  local n = word(H.craft and H.craft.name or "", 40):gsub("[^A-Z0-9]", ""):sub(1, 8); return n ~= "" and n or "HOVER" .. os.getComputerID() % 1000 end
local function tune() if not C.on or C.code == "" then R:close(); return end; R:setup({ code = C.code, name = L.name(), kind = "hover" }) end
function L.setCode(s)      -- -> nil, or why not
  s = radio.clean(s); if #s < radio.MIN then return "AT LEAST " .. radio.MIN .. " LETTERS OR DIGITS: A SHORT CODE CAN BE GUESSED" end
  C.code, C.on = s, true; for k in pairs(T) do T[k] = nil end; tune(); save() end
function L.newCode() return L.setCode(radio.newCode()) end
function L.switch(on) C.on = on; tune(); save() end
function L.allow(on) C.rem = on; save() end
function L.keepApart(on) C.rules = on; save() end
function L.setName(s) C.name = word(s, 8):gsub("[^A-Z0-9]", ""); tune(); save() end
function L.ready() return C.on and R.on end
function L.status()
  if not C.on then return "OFF" end; if C.code == "" then return "NO CODE" end; if not R.on then return R.why or "OFF" end
  local n = 0; for _, q in pairs(R:peers()) do if now() - q.t < 30 then n = n + 1 end end; return n == 0 and "ON" or n .. " HEARD" end

-- ---------------------------------------------------------------- what the others are told ---
local function target()      -- name, x, z, height of the ground: where it is going
  if M.phase == "AIR" and M.mode == "RWY" and M.rw and M.leg ~= "OUT" then return M.rw.name, M.rw.x, M.rw.z end
  if M.phase == "AIR" and M.mode == "GOTO" and M.tx then return M.tname ~= "HERE" and M.tname or nil, M.tx, M.tz end
  if M.phase == "TAKEOFF" or M.phase == "TUNE" then local c, a = tostring(M.next or ""):match("^(%S+)%s+(%S+)"); local p, m; if c == "land" then p, m = H.place(a:upper()) elseif c == "route" then local w = M.route[tonumber(a) or 1]; if w then return w.name, w.x, w.z end end
    if p then return m, p.x, p.z end; if c == "landat" then local x, z, n = M.next:match("^%S+ (%S+) (%S+) %S+ ?(%S*)"); return n ~= "" and n or nil, tonumber(x), tonumber(z) end end
end
local function phase()
  if M.phase == "AIR" then if M.mode == "GOTO" and M.land and M.leg == "DESCEND" or M.mode == "RWY" and M.leg == "FINAL" then return "APPROACH" elseif Q.trip and M.mode == "HOLD" then return "HOLD" end end
  return M.phase end
local function movable() return C.rules and M.phase == "AIR" and M.mode == "GOTO" and M.leg ~= "DESCEND" and not X.anyDead and not Q.stuck end      -- the rule below may give it another height
function L.mine()
  local gnd = M.phase == "PARKED" or M.phase == "TAXI" or M.phase == "SETTLE" or M.phase == "TAKEOFF" and not X.lift; local s = H.craft and H.craft.size or {}; local function r1(v) return round(v * 10) / 10 end
  local p = { x = r1(S.x), y = r1(S.y - X.gear), z = r1(S.z), vx = r1(S.vx), vy = r1(S.vy), vz = r1(S.vz), hdg = round(S.hdg) % 360, ph = phase(), gnd = gnd or nil, rem = C.rem, ap = movable() or nil,
    sp = round((s.span or 8) / 2), ln = round(s.length or 8), ht = round(s.height or 6), un = L.said(), msg = tostring(M.msg or ""):sub(1, 40) }
  local hp = H.pads.HOME; if hp then p.hx, p.hz = round(hp.x), round(hp.z) end      -- "send it home"
  p.no = L.need and L.need() or nil      -- what still has to be done on board before the remote may send it
  local f = S.fuel; if f and f.endur and f.endur < 36000 then p.fuel = floor(f.endur / 60) end
  p.rt = H.pcF and H.pcF ~= 1 and round(H.pcF * 100) / 100 or nil      -- (eta and fuel are game time, the tower shows real time)
  local n, x, z = target(); local function lab(k) return k == "HOME" and L.name() .. " PAD" or word(k, 12) end      -- ("HOME" of one is not "HOME" of another)
  p.dest = n and lab(n) or nil; p.tx, p.tz = x and round(x), z and round(z)
  if gnd and not n then local h, d = H.nearest(); if h and d < 25 then n, x, z = h, H.pads[h].x, H.pads[h].z end end
  local pad = n and H.pads[n]; if pad then p.rwy, p.rx, p.rz, p.re = lab(n), round(pad.x), round(pad.z), pad.y and round(pad.y) end
  if not gnd then
    if M.mode == "GOTO" and M.phase == "AIR" then p.ty = round((M.leg == "DESCEND" and groundAt() or (Q.y or M.cy or S.y) - X.gear))
      local d = dist(M.tx, M.tz); p.dtg = round(d)
      if M.land then local v, a = min(Q.vm or X.lim.speed, M.vsel or 1e9), max(Q.am or 1, 0.1); local b = v * v / (1.2 * a)      -- as fast as the core flies: up to speed, on, and braking from b metres before
        local t = d > b and (d - b) / v + 1.67 * v / a + max(0, v - S.gs) / (2 * a) or 2 * sqrt(d / (1.2 * a)); if M.leg == "CRUISE" and S.t - (Q.crT or S.t) > 15 and S.gs > 0.5 then t = max(t, d / S.gs) end      -- (a weak one does not reach that)
        local top = M.leg == "DESCEND" and S.y or max(Q.y or M.cy or S.y, S.y); if M.leg == "DESCEND" then t = 0 end
        p.eta = round(t + max(0, top - S.y) / max(0.7 * X.lim.climb, 0.5) + max(0, top - X.gear - groundAt()) / max(0.6 * X.lim.sink, 0.3) + (M.land.y and 3 or 9)) end
    elseif M.hy then p.ty = round(M.hy - X.gear) end end
  return p
end

-- ---------------------------------------------------------------- the others ---
local function heard(id, q, d, at)      -- only numbers that can be true are kept
  local n = { x = num(d.x), y = num(d.y, 5000), z = num(d.z), vx = num(d.vx, 1000) or 0, vy = num(d.vy, 1000) or 0, vz = num(d.vz, 1000) or 0, hdg = num(d.hdg, 720) or 0, ty = num(d.ty, 5000), sp = num(d.sp, 500) or 10, ln = num(d.ln, 500) or 20, ht = num(d.ht, 200) or 6, un = type(d.un) == "string" and #d.un < 200 and d.un or nil,
    gnd = d.gnd == true, ap = d.ap == true, ph = word(d.ph, 9), dest = word(d.dest, 12) }
  if not (n.x and n.y and n.z) then return end
  if not T[id] then local c, old = 0, nil; for k, v in pairs(T) do c = c + 1; if not old or v.t < T[old].t then old = k end end; if c >= 60 then T[old] = nil end end
  T[id] = { id = id, name = q.name, kind = q.kind, p = n, t = min(at / 1000, now()) }
end
local function moving(p) return p.gnd and (p.vx ^ 2 + p.vz ^ 2 > 1 or p.ph == "TAKEOFF") end
local function counts(q) return now() - q.t < (not q.p.gnd and AIR or moving(q.p) and GND or KEEP) end
local function passes(p, age, x, z, ux, uz, secs)      -- how close it comes to a point that moves with (ux, uz), within secs -> metres, when
  local dx, dz, vx, vz = p.x + p.vx * age - x, p.z + p.vz * age - z, p.vx - ux, p.vz - uz; local v2 = vx * vx + vz * vz
  local t = v2 > 0.01 and max(0, min(secs, -(dx * vx + dz * vz) / v2)) or 0; return sqrt((dx + vx * t) ^ 2 + (dz + vz * t) ^ 2), t end
local function yAt(p, t) if not p.ty then return p.y + p.vy * min(t, 10) end; local d = p.ty - p.y; local v = max(d * p.vy > 0 and abs(p.vy) or 0, 3); return p.y + (d < 0 and -1 or 1) * min(abs(d), v * t) end
-- is there somebody at this place on the ground (height g)? -> why, who, "stand" | "move"
local function busy(x, z, g, land)
  local me, w, wq, wk = size(), nil, nil, nil
  for _, q in pairs(T) do if counts(q) then local p, age = q.p, min(now() - q.t, 5); local free = max(25, me + big(p) + 6)
    if p.gnd and not moving(p) then if land and sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2) < me + big(p) + 2 and abs(p.y - g) < 200 then w, wq, wk = w or q.name .. " STANDS THERE", wq or q, wk or "stand" end
    elseif abs(p.y - g) < 200 and passes(p, age, x, z, 0, 0, 10) < free then
      if p.gnd then w, wq, wk = q.name .. (p.ph == "TAKEOFF" and " TAKES OFF THERE" or " ROLLS THERE"), q, "move"
      elseif min(p.y, yAt(p, age + 10)) < g + 30 then
        local my = S.y - X.gear; local first = not land or p.y < my - 3 or p.y < my + 3 and q.id < R.id      -- two want to land here: the lower one goes first
        if first then w, wq, wk = q.name .. " FLIES THERE", q, "move" end end end end end
  return w, wq, wk
end
L.busy = busy
function L.onRwy(q)      -- is somebody on this runway (or about to roll onto it)? -> who
  if not L.ready() then return end; local a = rad(q.hdg); local w = 12 + size() / 2
  for _, o in pairs(T) do local p = o.p; if p.gnd and counts(o) and abs(p.y - (q.y or p.y)) < 20 then local dx, dz = p.x - q.x, p.z - q.z; local u, e = dx * sin(a) - dz * cos(a), dx * cos(a) + dz * sin(a); if u > -20 and u < q.len + 20 and abs(e) < w then return o.name end end end end
function L.gate()      -- before a takeoff -> why not. Who sits at the controls may tap once more and go; the radio may not
  if not L.ready() or not C.rules then return end
  local w = busy(S.x, S.z, S.y - X.gear); if not w then Q.gt = nil; return end
  if not Q.order and Q.gt and now() - Q.gt < 15 then Q.gt = nil; Q.forced = true; return end
  if not Q.order then Q.gt = now() end; return w .. (Q.order and "" or ". ONCE MORE = ANYWAY")
end
local function clear() Q.y, Q.why, Q.wx, Q.wz, Q.hi, Q.lo, Q.stop, Q.low, Q.clr, Q.stuck, Q.fzT, Q.off, Q.sx, Q.sz, Q.stopQ, X.wait = nil end
local function top() if not Q.topT or now() - Q.topT > 10 then Q.topT = now(); local ok, y = pcall(H.ceiling); Q.top = ok and y and y - 5 or 1e9 end; return Q.top end
local function waitAt(q)      -- a point beside the pad where nobody passes who comes from there
  local dx, dz = S.x - M.tx, S.z - M.tz; local d = sqrt(dx * dx + dz * dz); if d < 8 then dx, dz = S.x - q.p.x, S.z - q.p.z; d = sqrt(dx * dx + dz * dz) end
  if d < 1 then local h = rad(S.hdg); dx, dz, d = -sin(h), cos(h), 1 end
  Q.far = WAIT + size() + big(q.p); Q.wx, Q.wz = M.tx + dx / d * Q.far, M.tz + dz / d * Q.far end
function L.under(q, dy, ty, t)      -- who goes below: decided once for a meeting, and both come to the same answer (nearly the same height: the one that wants to go lower)
  local w = q.p.un and q.p.un:match("([%+%-])" .. tostring(R.id) .. ";"); local b = Q.und and Q.und[q.id]
  if w and (q.id < R.id or not b) and abs(dy) < 12 then Q.und = Q.und or {}; Q.und[q.id] = { v = w == "+", t = t }; return w == "+" end      -- (it has said so already; if they do not agree, the lower number is right)
  if b and t - b.t < 4 and (b.v and dy < 8 or not b.v and dy > -8) then b.t = t; return b.v end
  local v = dy < -0.5 or dy < 0.5 and q.id < R.id; if abs(dy) < 6 and q.p.ty and abs(q.p.ty - ty) > 8 then v = ty < q.p.ty end
  Q.und = Q.und or {}; Q.und[q.id] = { v = v, t = t }; return v
end
function L.said()      -- for the radio: "+3;-5;" = it stays above 3 and below 5
  local o, t = {}, now(); for id, b in pairs(Q.und or {}) do if t - b.t < 4 then o[#o + 1] = (b.v and "-" or "+") .. tostring(id) .. ";" end end; return #o > 0 and #o < 12 and table.concat(o) or nil
end
-- twice a second: another height, waiting or stopping. The rule is the plane's: the lower number keeps its height, unless the other one cannot move
function L.plan()
  Q.alert = nil; local t = now()
  for _, q in pairs(T) do local p = q.p; if M.phase == "AIR" and not p.gnd and counts(q) then local d, tc = passes(p, t - q.t, S.x, S.z, S.vx, S.vz, 10)
    if d < 60 and abs(yAt(p, t - q.t + tc) - (S.y - X.gear)) < 20 then local e = dist(p.x, p.z); if not Q.alert or e < Q.alertD then Q.alert, Q.alertD = fmt("TRAFFIC %s, %d M %s", q.name, round(e), dirOf(p.x - S.x, p.z - S.z)), e end end end end
  if not (C.rules and M.phase == "AIR" and M.mode == "GOTO" and M.tx) or X.anyDead then clear(); if M.phase == "PARKED" then Q.go = nil end; return end
  -- the pad: somebody is there
  local g = groundAt(); local h = S.y - X.gear - g; local d = dist(M.tx, M.tz)
  if M.land and not Q.go and not X.lowDone and d < 250 then local w, q, k = busy(M.tx, M.tz, g, true)
    if not w then for _, c in pairs(T) do local p = c.p; if counts(c) and not p.gnd and not p.ap and p.y < S.y - X.gear - 3 and p.y > g and sqrt((p.x - M.tx) ^ 2 + (p.z - M.tz) ^ 2) < max(25, size() + big(p) + 8) then w, q, k = c.name .. " IS RIGHT BELOW", c, "move" end end end
    if w and not (M.leg == "DESCEND" and h < 6 and k == "move") then      -- (so low it is safer on the ground)
      Q.busyT = t; if not Q.why then Q.why, Q.whyT = w, t; H.msg("WAITING: " .. w) end; Q.why = w
      if M.leg == "DESCEND" and h < 15 then Q.low = true elseif not Q.wx then Q.low = nil; if M.leg == "DESCEND" then M.leg = "CRUISE" end; waitAt(q) end end end
  if Q.why and t - (Q.busyT or 0) > 3 then Q.why, Q.wx, Q.wz, Q.low = nil, nil, nil, nil; H.msg("THE PLACE IS FREE") end; X.wait = Q.wx and true or nil
  -- 1. the height on the way: SEP away from the heights where the others want to be, as low as possible. 2. who comes near right now: stop, and do not climb or sink through its height
  local y, gs, me = S.y - X.gear, S.gs, size(); local cy = M.leg == "DESCEND" and g or (M.cy or S.y) - X.gear; local far = X.ship and 40 or 25; local L1, hit, fz, st, hiL, loL = {}, nil, nil, nil, nil, nil; local fl = (H.lineY() or M.cy or S.y) - X.gear
  local mine = { y = y, vy = S.vy, ty = M.leg == "DESCEND" and g or (Q.y and Q.y - X.gear or cy) }; local myH = (H.craft.size or {}).height or 6
  for _, q in pairs(T) do local p = q.p; local age = t - q.t
    if counts(q) and not p.gnd then local yields = not p.ap or q.id < R.id; local tall = min(15 + (myH + p.ht) / 2, SEP - 4)
      if M.leg ~= "DESCEND" then local a, b; for i = 0, far do local u = min(i, d / max(gs, 0.1)); if sqrt((p.x + p.vx * (age + i) - S.x - S.vx * u) ^ 2 + (p.z + p.vz * (age + i) - S.z - S.vz * u) ^ 2) < NEAR + 2 * i then a = a or i; b = i end end
        if a then local lo, hi; if p.ap and p.ty then lo, hi = p.ty, p.ty else for i = max(0, a - 2), b + 2, 2 do local v = yAt(p, age + i); lo, hi = min(lo or v, v), max(hi or v, v) end end      -- (one that does not move away: everywhere it will be meanwhile)
          local c = { lo = lo, hi = hi, y = yields, q = q }; L1[#L1 + 1] = c; local k = Q.y and 0 or 2; if yields and cy > lo - SEP + k and cy < hi + SEP - k then hit = hit or c end end end
      local r = max(25, me + big(p) + 8) + (t - (Q.nr[q.id] or 0) < 4 and 12 or 0); local dm, tc = passes(p, age, S.x, S.z, S.vx, S.vz, min(20, 6 + gs / max(Q.am or 1, 0.3))); local e = sqrt((p.x + p.vx * age - S.x) ^ 2 + (p.z + p.vz * age - S.z) ^ 2)
      if not st and M.leg ~= "DESCEND" and gs < 5 and e < r + 40 then local ax, az = (Q.wx or M.tx) - S.x, (Q.wz or M.tz) - S.z; local n = sqrt(ax * ax + az * az)      -- it stands or is slow: look along the way it is about to go, it is fast within two seconds
        if n > 4 then local v = min(Q.vm or 8, 10); local dn, tn = passes(p, age, S.x, S.z, ax / n * v, az / n * v, min(5, n / v)); local h0, h1 = p.y + p.vy * age - y, p.y + p.vy * (age + tn) - y - S.vy * tn
          if dn < r and dn < e - 2 and (min(abs(h0), abs(h1)) < tall - 1 or h0 * h1 < 0) then st = q; Q.nr[q.id] = t end end end      -- (clear in height already, not only by the time it gets there: near the other one "who is below stays below" stops the climb it counted on)
      if dm < r and (e < r or tc < 20) then if e < r or tc < 8 then Q.nr[q.id] = t end; local yp, py = yAt(p, age + tc), yAt(p, age); local below = L.under(q, y - py, mine.ty, t); local ty = below and min(mine.ty, py - tall) or max(mine.ty, py + tall)
        local late = tc < 3 + gs / max(Q.am or 1, 0.3); local ym = yAt({ y = y, vy = S.vy, ty = ty }, tc); if late then yp, ym = py + p.vy * tc, y + S.vy * tc end      -- time enough: as planned; else as it really goes right now
        if gs > 1 and dm < e - 2 and abs(yp - ym) < tall - 1 and (yields or late) then st = st or q end
        if Q.stL == q.id and t - Q.stLT < 2.5 and gs > 1 and dm < e - 2 and abs(py - y) < tall - 1 then st = st or q; Q.keep = true end      -- (the word to wait holds for a moment: it came and went, and in between it speeded up)
        if e < r or tc < 8 then if ty ~= mine.ty or abs(py - y) < tall then      -- whoever is below stays below, whoever is above stays above
          if below then hiL = min(hiL or 1e9, max(py - tall, min(y, fl))) else loL = max(loL or -1e9, py + tall) end; if ty ~= mine.ty and e < r then fz = (not fz or yields) and q or fz end end end end
    elseif counts(q) and M.leg ~= "DESCEND" and cy < p.y + 25 then      -- never low over one that stands or rolls
      local dx, dz = M.tx - S.x, M.tz - S.z; local k = max(0, min(((p.x - S.x) * dx + (p.z - S.z) * dz) / max(d, 1), d, 60 + 20 * gs)); local e = sqrt((S.x + dx / max(d, 1) * k - p.x) ^ 2 + (S.z + dz / max(d, 1) * k - p.z) ^ 2)
      if e < me + big(p) + 10 then local c = { q = q, lo = -1e9, hi = p.y + 25 - SEP, y = true }; L1[#L1 + 1] = c; hit = hit or c; if k < 60 and y < p.y + 15 then st = st or q end end end end
  Q.hi, Q.lo = hiL and hiL + X.gear, loL and loL + X.gear; if hiL and loL and loL > hiL then Q.hi, Q.lo = S.y, S.y end; Q.fzT = fz and (Q.fzT or t) or nil; Q.stop = nil; Q.off = nil
  if fz and t - Q.fzT > ((not fz.p.ap or fz.id < R.id) and 4 or 12) and not Q.wx then      -- each is in the way of the other: the one with the higher number moves aside, and if it does not, the other one
    if M.leg == "DESCEND" and fz.p.y < y then Q.why, Q.busyT, Q.whyT = fz.name .. " IS RIGHT BELOW", t, t; M.leg = "CRUISE"; waitAt(fz) elseif M.leg ~= "DESCEND" then if fz.p.vx ^ 2 + fz.p.vz ^ 2 > 9 then st = fz else Q.off = fz end end end
  if hit then Q.clr = nil; local cand = { cy, Q.y and Q.y - X.gear or nil }; local best, cost      -- (without a terrain line nobody knows how low is safe: then only upwards)
    for _, c in ipairs(L1) do cand[#cand + 1] = math.ceil(c.hi + SEP + 1); cand[#cand + 1] = floor(c.lo - SEP - 1) end
    local function free(v) for _, c in ipairs(L1) do if c.y and v > c.lo - SEP and v < c.hi + SEP then return false end end; return v >= fl end
    if Q.y and t - Q.yT < 20 and free(Q.y - X.gear) then cand = { Q.y - X.gear } end      -- (no hopping between two that are as good)
    for _, v in ipairs(cand) do if v >= fl and v <= top() - X.gear then local k = abs(v - cy) + 0.3 * abs(v - y) - (Q.y and v == Q.y - X.gear and 15 or 0); local ok = true
      for _, c in ipairs(L1) do if v > c.lo - SEP and v < c.hi + SEP then if c.y then ok = false else k = k + 40 end elseif y > c.hi and v < c.lo or y < c.lo and v > c.hi then k = k + 25 end end
      if ok and (not cost or k < cost) then best, cost = v, k end end end
    Q.stuck = not best or nil
    if best then local n = best + X.gear; if Q.y ~= n then local up = n > S.y; Q.y, Q.yT = n, t; H.msg(fmt("%s %s: %s TO Y %d", hit.q.p.gnd and "OVER" or "TRAFFIC", hit.q.name, up and "CLIMBING" or "DESCENDING", round(best))) end
    else st = st or hit.q end      -- no room above or below: it stands still until the other one is past
  else Q.stuck = nil; if Q.y then Q.clr = Q.clr or t; if t - Q.clr > 5 then Q.y, Q.clr = nil, nil; H.msg("CLEAR OF TRAFFIC") end end end
  if st and not Q.keep then Q.stL, Q.stLT = st.id, t end; Q.keep = nil
  if st then Q.stop = true; if Q.stopQ ~= st.id then Q.stopQ = st.id; H.msg("TRAFFIC " .. st.name .. ": WAITING") end elseif not Q.off then Q.stopQ, Q.sx, Q.sz = nil, nil, nil end
end
function L.avoid(T1, vmax, amax)      -- every frame, after the way was worked out
  Q.vm, Q.am = vmax, amax; Q.crT = M.leg == "CRUISE" and (Q.crT or S.t) or nil
  if M.phase ~= "AIR" or M.mode ~= "GOTO" or not C.rules then return end
  if Q.y and M.leg ~= "DESCEND" then T1.vy = H.climbTo(Q.y) end
  if Q.wx and M.leg ~= "DESCEND" then local d = dist(M.tx, M.tz)
    if d < Q.far + 8 then T1.vx, T1.vz = H.toward(Q.wx, Q.wz, min(vmax, 6), amax) else local v = sqrt(T1.vx ^ 2 + T1.vz ^ 2); local k = min(1, sqrt(1.2 * min(amax, 1.2) * (d - Q.far)) / max(v, 0.1)); T1.vx, T1.vz = T1.vx * k, T1.vz * k end end
  if Q.low and M.leg == "DESCEND" then T1.vy = max(T1.vy, 0) end
  if (Q.wx or Q.low) and now() - (Q.whyT or 0) < 300 then M.pgT = S.t end      -- (five minutes of waiting are no lack of progress)
  if Q.off then local p = Q.off.p; local e = max(dist(p.x, p.z), 0.5); local k = size() + big(p) + 35; Q.sx, Q.sz = p.x + (S.x - p.x) / e * k, p.z + (S.z - p.z) / e * k end      -- aside, away from it
  if (Q.stop or Q.off) and M.leg ~= "DESCEND" then local k = 1 + S.gs / (2.4 * max(amax, 0.2)); if not Q.sx then Q.sx, Q.sz = S.x + S.vx * k, S.z + S.vz * k end; T1.vx, T1.vz = H.toward(Q.sx, Q.sz, vmax, amax); M.pgT = S.t end
  if Q.hi then T1.vy = min(T1.vy, H.climbTo(Q.hi)) end; if Q.lo then T1.vy = max(T1.vy, H.climbTo(Q.lo)) end
end

-- ---------------------------------------------------------------- orders by radio ---
local function hands() return (M.mode == "STICK" or M.mode == "MAN") and M.phase == "AIR" or now() - (H.touchT or -99) < 10 end
local function unfit()      -- what forbids sending it on a way, whoever asks
  if M.phase == "EMERG" or X.anyDead then return "AN ENGINE FAILED: IT COMES DOWN" end
  if X.lowDone then return X.fadeOn and "ITS POWER IS FADING: IT LANDS" or "LOW FUEL: IT LANDS" end
  if M.phase == "TAXI" then return "IT IS TAXIING" elseif M.phase == "TUNE" then return "IT MAKES ITS TEST MOVEMENTS" elseif M.phase == "SETTLE" then return "IT IS JUST LANDING" end
  if M.phase == "PARKED" and not K.tuned then return "FIRST FLIGHT: SOMEBODY HAS TO BE ON BOARD" end
end
local NOTERR = "SAY FIRST ON BOARD HOW HIGH THE LAND IS (TUNE)"
local function mapped(x, z)      -- does the map show all of the way there, as wide as the core looks (the place itself first: one far off the map would take seconds)
  local T = H.HM; if not (T and T.map) then return false end
  local ok, all = pcall(function() local W = max(30, T.W()); local _, u = T.gnd(x, z, W); if u > 0 then return false end; local _, un = T.way(S.x, S.z, x, z, W, nil, 0); return un == 0 end); return ok and all end
local function sure(x, z)      -- does it know how high it must fly there? The pilot's terrain line, or a map that shows all of the way
  if H.lineY() or mapped(x, z) then return true end; return false, H.HM and H.HM.map and "ITS MAP DOES NOT SHOW ALL OF THAT WAY" or NOTERR end
function L.need() local a, b = M.phase == "PARKED" and not K.tuned, not H.lineY() and not (H.HM and H.HM.map)
  return a and b and "FIRST ON BOARD: SAY HOW HIGH THE LAND IS (TUNE), THEN ONE TEST FLIGHT" or a and "FIRST FLIGHT: SOMEBODY HAS TO BE ON BOARD" or b and NOTERR or nil end
local function low() return M.phase == "AIR" and M.mode == "GOTO" and M.leg == "DESCEND" and S.y - X.gear - groundAt() < 3 end
local function run(s, good)      -- one command of the core, without a second tap: what it says is the answer
  local e = H.cmd(s); if e and e ~= "AFTER THE TAKEOFF" then return false, e end; return true, (H.HM and H.HM.pend and "LOOKS FOR A WAY FIRST. " or "") .. good end
local function spot(x, z, from)      -- a free place beside the player, on the side the aircraft comes from
  local r = size() + 7; local a0 = atan2(S.z - z, S.x - x); if dist(x, z) < 1 then a0 = rad(S.hdg) + math.pi / 2 end
  for i = 0, 7 do local a = a0 + (i % 2 == 0 and 1 or -1) * math.ceil(i / 2) * math.pi / 4; local u, v = x + r * cos(a), z + r * sin(a); if not busy(u, v, from, true) then return u, v, r end end
end
local DO = {}
DO["goto"] = function(a, who)      -- to one of its pads, to a player (y = where that player stands: it lands beside), or to any spot
  local x, z, y = num(a.x), num(a.z), num(a.y, 2000); local e = unfit(); if e then return false, e end
  local n, p; if type(a.apt) == "string" then n = word(a.apt, 12); if n ~= "" then local ap = n:match("^[^/]+"); p, n = H.place(H.pads[n] and n or ap); n = n or ap end; if not p and not x then return false, "NO PAD " .. tostring(n) end; if p then x, z = p.x, p.z end end
  if not x or not z then return false, "WHERE TO?" end
  local known, why = sure(x, z); if not known then return false, why end      -- nobody looks out of the window
  if low() then return false, "TOO LATE: IT LANDS" end
  if not p and not y then local b = 150; for k, v in pairs(H.pads) do local d = sqrt((v.x - x) ^ 2 + (v.z - z) ^ 2); if d < b then n, p, b = k, v, d end end end      -- an airport is a large place: its own pad there is the right one
  local txt, r; if p then x, z, y = p.x, p.z, p.y; txt = "LANDS AT " .. n
  elseif y then local px, pz = x, z; if M.phase == "PARKED" and dist(x, z) < size() + 12 then return false, fmt("IT STANDS %d M FROM YOU ALREADY", round(dist(x, z))) end
    x, z, r = spot(px, pz, y); if not x then return false, "NO FREE PLACE BESIDE YOU" end; txt = fmt("LANDS %d M %s OF YOU: KEEP AWAY", round(r), dirOf(x - px, z - pz))
  else txt = fmt("LANDS AT %d %d", round(x), round(z)) end
  if M.phase == "PARKED" and dist(x, z) < 5 then return false, "IT IS THERE ALREADY" end
  if C.rules then local w, _, k = busy(x, z, y or S.y - X.gear, true); if w and k == "stand" then return false, w end end
  local cy = max(mapped(x, z) and -1e9 or H.cruiseY(), y and y + X.gear + 25 or -1e9); local c = H.ceiling(); if c and cy > c then return false, fmt("TOO HIGH FOR IT: ONLY UP TO Y %d", c) end
  local f = S.fuel; if f and f.endur and dist(x, z) / max(0.6 * (X.vc or X.lim.speed), 1) + 90 > f.endur then return false, "NOT ENOUGH FUEL FOR THAT WAY" end
  if M.phase == "PARKED" then txt = "TAKES OFF, " .. txt end
  if p then return run("land " .. n, txt) end
  local nm = who:gsub("[^A-Z0-9%-]", ""); return run(fmt("landat %.1f %.1f %s %s", x, z, y and fmt("%.0f", y) or "-", r and nm ~= "" and nm or "SPOT"), txt)
end
function DO.land(a, who)      -- at the nearest pad when it knows how high the land is, else right here
  if a.x or a.apt then return DO["goto"](a, who) end; if M.phase == "PARKED" or M.phase == "SETTLE" then return false, "IT IS ON THE GROUND" end
  if M.phase ~= "AIR" then return false, "NOT NOW: IT IS TAKING OFF" end; if M.mode == "GOTO" and M.land then if Q.why and not low() then return run("land", "LANDS WHERE IT WAITS") end; return true, "IT LANDS ALREADY" end
  local n, d = H.nearest(); local p = n and H.pads[n]; if p and not X.weak and d > 6 and d < 1500 and sure(p.x, p.z) and not busy(p.x, p.z, p.y or groundAt(), true) then return run("land " .. n, "LANDS AT " .. n) end
  return run("land", "LANDS WHERE IT IS")
end
function DO.takeoff()
  if M.phase ~= "PARKED" then return false, "IT FLIES ALREADY" end; local e = unfit(); if e then return false, e end; return run("takeoff 10", "TAKES OFF AND HOVERS") end
function DO.hold(a)
  if a.off then local q = Q.trip; if not q or M.phase ~= "AIR" then return false, "NOTHING TO FLY ON TO" end; local e = unfit(); if e then return false, e end
    H.goTo(q.x, q.z, q.land, q.ty, q.name); M.cy, M.route.on, M.idx = q.cy, q.on, q.idx; Q.trip = nil; H.saveState(); return true, "FLIES ON" .. (q.name and " TO " .. q.name or "") end
  if M.phase == "TAXI" then return run("abort", "STOPS") end; if M.phase == "PARKED" and M.stay then return run("stay off", "STAYS THERE") end; if M.phase == "PARKED" or M.phase == "SETTLE" then return false, "IT IS ON THE GROUND" end; if M.phase == "EMERG" or X.anyDead or X.lowDone then return false, (unfit()) end; if low() then return false, "TOO LATE: IT LANDS" end
  if M.phase == "TAKEOFF" then M.next = nil; return true, "IT HOVERS AFTER THE TAKEOFF" end
  local q = M.mode == "GOTO" and M.tname ~= "HERE" and { x = M.tx, z = M.tz, land = M.land, ty = M.ty, name = M.tname, cy = M.cy, on = M.route.on, idx = M.idx } or Q.trip
  local ok, w = run("hover", "HOVERS"); Q.trip = ok and q or nil; return ok, w
end
DO.stop = DO.hold
function DO.abort()
  if M.phase == "TAXI" or M.phase == "PARKED" and M.stay then return DO.hold({}) end; if M.phase == "PARKED" or M.phase == "SETTLE" then return false, "NOTHING TO CALL OFF" end
  if M.phase == "TAKEOFF" and not X.lift then return run("abort", "TAKEOFF CALLED OFF") end
  if M.phase == "AIR" and M.mode == "GOTO" and M.leg == "DESCEND" and not (X.anyDead or X.lowDone or low()) then return run("abort", "GOES UP AGAIN AND HOVERS") end
  return DO.hold({})
end
function DO.route() return false, "ROUTES ONLY ON BOARD" end
local function order(id, who, t)
  if t.to ~= R.id or type(t["do"]) ~= "string" then return end
  local ref = (type(t.ref) == "string" or type(t.ref) == "number") and t.ref or 0; local key = id .. ":" .. tostring(ref); local old = Q.refs[key]
  if not old then      -- (the same order again, because the answer got lost: done only once)
    local ok, txt; local d = t["do"]:lower(); local f = DO[d]
    if not C.rem then ok, txt = false, "REMOTE COMMANDS ARE NOT ALLOWED ON THIS AIRCRAFT"
    elseif not f then ok, txt = false, "UNKNOWN COMMAND" elseif not M.booted then ok, txt = false, "IT IS JUST STARTING"
    elseif hands() then ok, txt = false, "SOMEBODY SITS AT THE CONTROLS"
    else Q.order = true; local good, r, s = pcall(f, type(t.a) == "table" and t.a or {}, who); Q.order = nil
      if good then ok, txt = r == true, s or (r and "DONE" or "REFUSED") else ok, txt = false, "ERROR: " .. tostring(r):sub(1, 40) end
      H.msg(who .. ": " .. (d == "goto" and "GO TO" or d:upper()) .. (ok and "" or " REFUSED") .. ". " .. txt) end
    old = { t = now(), ok = ok, txt = tostring(txt):sub(1, 80) }; Q.refs[key] = old; for k, v in pairs(Q.refs) do if now() - v.t > 60 then Q.refs[k] = nil end end
    Q.sendT = nil
  end
  R:send("ack", { to = id, ref = ref, ok = old.ok, text = old.txt })
end

-- ---------------------------------------------------------------- the loop ---
function L.hear(ev)
  if not L.ready() then return end; local id, ty, t, _, at = R:receive(ev); if not id or type(t) ~= "table" then return end
  local q = R:peers()[id]; if ty == "pos" then heard(id, q, t, at) elseif ty == "cmd" then order(id, q.name, t) end end
function L.tick()      -- four times a second
  local t = now(); if not M.booted then return end
  if C.on and not R.on and C.code ~= "" and t - (Q.chkT or 0) > 5 then Q.chkT = t; R:check() end
  for k, q in pairs(T) do if t - q.t > KEEP then T[k] = nil; Q.nr[k] = nil end end
  if Q.trip and not (M.phase == "AIR" and M.mode == "HOLD") then Q.trip = nil end
  if not L.ready() then if next(T) then for k in pairs(T) do T[k] = nil end end; if Q.why or Q.y or Q.alert then clear(); Q.alert = nil end; return end
  local ph = phase(); local still = M.phase == "PARKED"
  if ph ~= Q.ph or not Q.sendT or t - Q.sendT >= (still and 5 or 1) then Q.ph, Q.sendT = ph, t; if R.name ~= L.name() then tune() end; R:send("pos", L.mine()) end
  if t - (Q.planT or 0) >= 0.5 then Q.planT = t; L.plan() end
  -- two started at the same moment: the lower number goes on
  if M.phase == "TAKEOFF" and not X.lift and C.rules and not Q.forced then local w, q = busy(S.x, S.z, S.y - X.gear); if w and (not q.p.gnd or q.p.ph ~= "TAKEOFF" or q.id < R.id) then H.cmd("abort"); H.msg("TAKEOFF CALLED OFF: " .. w) end end
  if M.phase == "PARKED" or M.phase == "AIR" then Q.forced = nil end
end
function L.run()
  local tm = os.startTimer(0.25)
  while true do local ev = { os.pullEvent() }
    if ev[1] == "modem_message" then L.hear(ev) elseif ev[1] == "timer" and ev[2] == tm then L.tick(); tm = os.startTimer(0.25) elseif (ev[1] == "peripheral" or ev[1] == "peripheral_detach") and C.on then R:check() end end
end
function L.others()      -- for the page and the map: nearest first
  local o, t = {}, now()
  for _, q in pairs(T) do local p = q.p; local d = dist(p.x, p.z); local on = counts(q)
    local w = not on and "SILENT" or ({ PARKED = "STANDS", CHECK = "STANDS", TAXI = "ROLLS", WAIT = "WAITS", TAKEOFF = "TAKES OFF", TUNE = "TEST FLIGHT", APPROACH = "LANDS", FLARE = "LANDS", ROLLOUT = "LANDED", SETTLE = "LANDED", HOLD = "WAITS", MANUAL = "BY HAND", EMERG = "EMERGENCY" })[p.ph] or p.dest ~= "" and "TO " .. p.dest or "FLIES"
    o[#o + 1] = { name = q.name, kind = q.kind, d = d, dir = dirOf(p.x - S.x, p.z - S.z), dy = not p.gnd and M.phase ~= "PARKED" and round(p.y - S.y + X.gear) or nil, w = w, on = on, gnd = p.gnd, x = p.x + p.vx * min(t - q.t, 3), z = p.z + p.vz * min(t - q.t, 3), hdg = p.hdg } end
  table.sort(o, function(a, b) return a.d < b.d end)
  for id, q in pairs(R:peers()) do if not T[id] and t - q.t < 120 and (q.kind == "tower" or q.kind == "remote") then o[#o + 1] = { name = q.name, kind = q.kind, w = q.kind == "tower" and "TOWER" or "REMOTE", on = true } end end
  return o
end
function L.localCmd(s)      -- somebody on board decides again while it waits: "land" once more = go down anyway
  local c = tostring(s):match("^%s*(%S+)"); if c == "land" and Q.why then Q.go = true elseif c ~= "land" then Q.go = nil end end
function L.init(h, rd)
  H, radio = h, rd; S, M, K, X = H.S, H.M, H.K, H._X
  local c = H.load(L.FILE, {}); for k, v in pairs(C) do if type(c[k]) == type(v) then C[k] = c[k] end end
  R = radio.new({ code = C.on and C.code or "", name = "HOVER", kind = "hover" }); L.R = R; if not C.on then R:close() end
  H.gate, H.avoid = L.gate, L.avoid
  H.far = function() return Q.order and true or false end      -- (OVERRIDE is for whoever sits in it)
  local cmd = H.cmd; H.cmd = function(s) if not Q.order then L.localCmd(s) end; return cmd(s) end
  return L
end
return L
