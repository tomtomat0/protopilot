-- Protopilot add-on: head-up display. On HUD glasses (mod "HUD Glasses CC": a HUD Modem next to the computer or on a wired modem) it is
-- drawn over the view, on an ordinary monitor (page HUD) as primary flight display with sky and ground.
-- Everything is worked out in units of a dot: a character is 6 wide and 9 high. Thin lines are the characters macron, - and _ at three heights.
local m = { title = "HUD" }
local F, S, M, FR, CFG, NAV
local floor, abs, max, min, sin, cos, rad, deg, atan2, sqrt = math.floor, math.abs, math.max, math.min, math.sin, math.cos, math.rad, math.deg, math.atan2, math.sqrt
local fmt, sub, rep = string.format, string.sub, string.rep
local set = { on = true, lay = "AUTO", edge = "shadow", mon = nil }
local LAY = { AUTO = "MINIMAL", MINIMAL = "NORMAL", NORMAL = "LANDING", LANDING = "AUTO" }
local EDGE = { none = "shadow", shadow = "outline", outline = "none" }
local PAL = { [16] = 0xFFD040, [32] = 0x50FF80, [2] = 0xFFA020, [4] = 0xFF70FF, [512] = 0x50E8FF, [16384] = 0xF03030, [2048] = 0x2F7FC8, [4096] = 0x7A5026, [128] = 0x38404A }
local function round(v) return floor(v + 0.5) end
local function wrap(a) return (a + 180) % 360 - 180 end
local function clamp(v, a, b) return v < a and a or v > b and b or v end

-- ---------------------------------------------------------------- canvas ---
local W, H, C, G, B, glass, mix = 0, 0, {}, {}, {}, true, {}
local x1, x2, y1, y2 = 1, 1, 1, 1      -- the middle part: horizon, ladder and runway stay inside
local X0, Y0 = 0, 0      -- its centre in dots
local function put(x, y, s, fg, bg)
  local c, g, b = C[y], G[y], B[y]; if not c then return end
  for i = 1, #s do local k = x + i - 1; if k >= 1 and k <= W then c[k] = sub(s, i, i); g[k] = fg; if bg then b[k] = bg end end end
end
local function dot(x, y, s, fg) if x >= x1 and x <= x2 and y >= y1 and y <= y2 then C[y][x] = s; G[y][x] = fg; local k = mix[y * 512 + x]; if k then B[y][x] = k end end end
local function line(ax, ay, bx, by, fg, gap)      -- dots from the centre, down = more
  if abs(bx - ax) * 1.5 >= abs(by - ay) then      -- flat: one character in each column
    if bx < ax then ax, ay, bx, by = bx, by, ax, ay end
    if bx - ax < 1 then return end; local k = (by - ay) / (bx - ax)
    for c = max(x1, floor((ax + X0) / 6) + 1), min(x2, floor((bx + X0) / 6)) do
      if not gap or c % gap ~= 0 then
        local y = ay + k * (c * 6 - 3 - X0 - ax) + Y0; local r = floor(y / 9); local f = y - r * 9; if f >= 8 then r, f = r + 1, 0 end
        dot(c, r + 1, abs(k) > 0.7 and (k < 0 and "/" or "\\") or f < 1.7 and "\175" or f < 5 and "-" or "_", fg)
      end
    end
  else
    if by < ay then ax, ay, bx, by = bx, by, ax, ay end; local k = (bx - ax) / (by - ay)
    for r = max(y1, floor((ay + Y0) / 9) + 1), min(y2, floor((by + Y0) / 9)) do
      if not gap or r % gap ~= 0 then dot(floor((ax + k * (r * 9 - 4.5 - Y0 - ay) + X0) / 6) + 1, r, abs(k) < 0.3 and "|" or k > 0 and "\\" or "/", fg) end
    end
  end
end

-- ------------------------------------------------------- what it displays ---
local sc, cr, sr = 7, 1, 0      -- dots a degree; cosine and sine of the bank
local function at(az, el)      -- a direction (degrees right of and above the horizon straight ahead) -> dots from the centre
  local x, y = az * sc, (el - S.pitch) * sc; return x * cr - y * sr, -(x * sr + y * cr)
end
local function sky()      -- monitor: blue above, brown below, the edge in sixths of a character
  local ex, ey = -sr / sc, -cr / sc      -- how the angle above the horizon changes with each dot to the right and down
  local lim = (abs(ex) * 3 + abs(ey) * 4.5)
  for y = y1, y2 do
    local e = S.pitch + (y * 9 - 4.5 - Y0) * ey + (x1 * 6 - 3 - X0) * ex; local b = B[y]
    for x = x1, x2 do
      if e > lim then b[x] = "b" elseif e < -lim then b[x] = "c"
      else
        local n, p = 0, 1; mix[y * 512 + x] = e > 0 and "b" or "c"
        for r = -1, 1 do for q = -1.5, 1.5, 3 do if e + q * ex + r * 3 * ey > 0 then n = n + p end; p = p * 2 end end
        if n >= 32 then C[y][x], G[y][x], b[x] = string.char(128 + 63 - n), "c", "b" else C[y][x], G[y][x], b[x] = string.char(128 + n), "b", "c" end
      end
      e = e + ex * 6
    end
  end
end
local function ladder(fg, every, half)
  if glass then local a, b = at(-60, 0); local c, d = at(60, 0); line(a, b, c, d, fg) end
  local n0 = floor(S.pitch / every + 0.5)
  for n = n0 - 4, n0 + 4 do local el = n * every
    if n ~= 0 and abs(el) <= 85 and abs(el - S.pitch) < 12 then
      for s = -1, 1, 2 do
        local ax, ay = at(s * half * 0.45, el); local bx, by = at(s * half, el); line(ax, ay, bx, by, fg, el < 0 and 2 or nil)
        local tx, ty = at(s * (half + 1.6), el); local t = tostring(abs(el)); local x, y = floor((tx + X0) / 6) + 1, floor((ty + Y0) / 9) + 1
        if x > x1 and x < x2 - 1 and y >= y1 and y <= y2 then for i = 1, #t do dot(x + i - 1, y, sub(t, i, i), fg) end end
      end
    end
  end
end
local function bank(fg, hi, ml)      -- 10, 20, 30 and 45 degrees; the pointer stays with the sky
  local r = (Y0 - y1 * 9 + 4)
  for _, a in ipairs({ -45, -30, -20, -10, 0, 10, 20, 30, 45 }) do local q = rad(a); dot(floor((r * sin(q) + X0) / 6) + 1, floor((Y0 - r * cos(q)) / 9) + 1, a == 0 and "\31" or "\7", fg) end
  if ml and ml.B0 and FR.mp("bank") then for _, a in ipairs({ -ml.B1, -ml.B0, ml.B0, ml.B1 }) do local q = rad(clamp(a, -67, 67)); dot(floor((r * sin(q) + X0) / 6) + 1, floor((Y0 - r * cos(q)) / 9) + 1, "=", abs(a) == ml.B1 and "1" or "2") end end      -- (how far it banks by hand: let go, and with the key held)
  local q = rad(clamp(-S.roll, -60, 60)); r = r - 9; dot(floor((r * sin(q) + X0) / 6) + 1, floor((Y0 - r * cos(q)) / 9) + 1, "\30", abs(S.roll) > (CFG.maxBank or 25) + 8 and "1" or hi)
end
local function runway(r, fg)      -- its outline where it lies, seen from here
  local h = rad(S.hdg); local sh, ch = sin(h), cos(h); local c = rad(r.crs); local dx, dz = sin(c), -cos(c); local len, e0 = r.len or 1000, r.elev or S.y - S.ra - CFG.gearOffset
  local function see(l, w)      -- l along, w across -> forward, right, height
    local px, pz = r.x + dx * l - dz * w - S.x, r.z + dz * l + dx * w - S.z; return px * sh - pz * ch, px * ch + pz * sh, e0 + ((r.elev2 or e0) - e0) * clamp(l / len, 0, 1) - S.y
  end
  local function edge(l0, w0, l1, w1, gap)
    local f0, g0, h0 = see(l0, w0); local f1, g1, h1 = see(l1, w1); if f0 < 4 and f1 < 4 then return end
    if f0 < 4 then local k = (4 - f0) / (f1 - f0); f0, g0, h0 = 4, g0 + (g1 - g0) * k, h0 + (h1 - h0) * k elseif f1 < 4 then local k = (4 - f1) / (f0 - f1); f1, g1, h1 = 4, g1 + (g0 - g1) * k, h1 + (h0 - h1) * k end
    local ax, ay = at(deg(atan2(g0, f0)), deg(atan2(h0, sqrt(f0 * f0 + g0 * g0)))); local bx, by = at(deg(atan2(g1, f1)), deg(atan2(h1, sqrt(f1 * f1 + g1 * g1)))); line(ax, ay, bx, by, fg, gap)
  end
  local f, g, h2 = see(0, 0)
  if f > 900 then local x, y = at(deg(atan2(g, f)), deg(atan2(h2, f))); dot(floor((x + X0) / 6) + 1, floor((y + Y0) / 9) + 1, "\30", fg); return end      -- far away: a mark where it begins
  local w = 14; edge(0, -w, len, -w); edge(0, w, len, w); edge(0, -w, 0, w); edge(len, -w, len, w); edge(0, 0, len, 0, 2)
end
local function tape(x, side, v, step, lab, top, bot, my, fg, lo, hi)      -- side 1: figures left of the scale. Everything past lo and hi is hatched
  local tx = side > 0 and x + 4 or x
  for y = top, bot do
    local a = v + (my - y + 0.5) * step; local n = floor(a / lab) * lab; local f = (a - n) / step
    if lo and a - step < lo or hi and a > hi then put(tx, y, "\127", "e") elseif f < 1 then
      put(tx, y, f > 0.66 and "\175" or f > 0.33 and "-" or "_", fg); if n >= 0 or side < 0 then put(side > 0 and x or x + 1, y, fmt(side > 0 and "%4d" or "%-4d", n), fg) end
    elseif floor(a / lab * 2) ~= floor((a - step) / lab * 2) then put(tx, y, "-", fg) end
  end
end
local acc, vOld, tOld, slow, slowT = 0, 0, 0, {}, -9
local function ready(t)      -- what changes slowly is looked up once a second
  local dt = t - tOld; if dt > 0 and dt < 1 then acc = acc + ((S.V - vOld) / dt - acc) * min(dt / 0.8, 1) else acc = 0 end; vOld, tOld = S.V, t
  if t - slowT > 1 or t < slowT then
    slowT = t; slow.vs = FR.vAt(CFG.alphaProt or 15); local d = F.PLAN.dest and F.AIRPORTS[F.PLAN.dest]; slow.rw = d; slow.vr = CFG.Vr * FR.vk()
  end
end
local function dist(d) return d >= 1000 and fmt("%.1fkm", d / 1000) or fmt("%dm", floor(d / 10) * 10) end
local function draw(lay)
  local ph = M.phase; local gnd = S.onGround
  local id, hd, hoff, hup = nil; if FR.mlDev then id, hd, hoff, hup = FR.mlDev() end; local ml = FR.mlOn and FR.mlOn() and not gnd and FR.ml or nil      -- (flown by hand; id: lined up with that runway)
  if lay == "AUTO" then lay = id and hd < 4000 and "LANDING" or (ph == "PARKED" or ph == "TAXI" or ph == "CHECK") and glass and "MINIMAL" or (ph == "APPROACH" or ph == "FLARE" or ph == "ROLLOUT") and "LANDING" or "NORMAL" end
  if W < 34 or H < 16 then lay = "MINIMAL" end
  local fg, hi = glass and "5" or "0", glass and "0" or "4"; local none = glass and " " or "f"
  for y = 1, H do local c, g, b = C[y] or {}, G[y] or {}, B[y] or {}; C[y], G[y], B[y] = c, g, b; for x = 1, W do c[x], g[x], b[x] = " ", fg, none end end
  local tp = lay == "NORMAL" and 1 or 0; local cx, cy = floor((W + 1) / 2), floor(H * 0.47)
  x1, x2, y1, y2 = (tp > 0 or not glass) and 8 or 2, (tp > 0 or not glass) and W - 7 or W - 1, 3, H - 3; if W < 44 and not glass then x1, x2 = 6, W - 5 end
  X0, Y0 = cx * 6 - 3, cy * 9 - 4.5; sc = H * 9 / (lay == "LANDING" and 24 or 34); cr, sr = cos(rad(S.roll)), sin(rad(S.roll))
  mix = {}; if not glass then sky() end
  local min_ = lay == "MINIMAL"; local rw = slow.rw; local app = ph == "APPROACH" or ph == "FLARE"
  -- horizon, ladder, runway, where it flies to
  if not min_ then
    ladder(fg, 5, W < 50 and 5 or 7); if lay == "NORMAL" or ml then bank(fg, hi, ml) end; if ph == "TAKEOFF" or ph == "ROLLOUT" then local r = M.roRw or FR.rwyUnder and select(2, FR.rwyUnder()); if type(r) == "table" and r.crs and r.x then runway(r, hi) end elseif id then runway(ml.rw, hi) elseif rw and (app or M.lat == "LOC") then runway(rw, hi) end
  end
  if S.V > 15 and not gnd then
    local x, y = at(clamp(wrap(S.trk - S.hdg), -20, 20), S.fpa); x, y = floor((x + X0) / 6) + 1, floor((y + Y0) / 9) + 1; x, y = clamp(x, x1 + 2, x2 - 2), clamp(y, y1, y2)
    dot(x - 2, y, "-", hi); dot(x - 1, y, "(", hi); dot(x, y, "\183", hi); dot(x + 1, y, ")", hi); dot(x + 2, y, "-", hi)
  end
  for _, q in ipairs({ { -5, "-" }, { -4, "-" }, { -3, "\172" }, { 3, "\172" }, { 4, "-" }, { 5, "-" } }) do if not min_ then put(cx + q[1], cy, q[1] == 3 and "\28" or q[2], glass and fg or "4") end end
  -- by hand: where the path goes when he lets go now, and where the autopilot would steer on the way in
  if ml and not min_ then
    local function mk(a, e, c, col) local x, y = at(a, e); x, y = floor((x + X0) / 6) + 1, floor((y + Y0) / 9) + 1; put(clamp(x, x1 + 1, x2 - 1), clamp(y, y1, y2), c, col) end
    local tr = clamp(wrap(S.trk - S.hdg), -20, 20); mk(tr, M.fpaT or S.fpa, "\4", "2")
    if id and hd > 0 then local g = deg(atan2(-(hup + max(hd + 200, 0) * 0.0524), max(hd + 200, 100))); mk(clamp(wrap(ml.rw.crs - clamp(hoff * 57.3 / max(5 * S.V, 60), -12, 12) - S.hdg), -20, 20), clamp(g, -6, 2), "+", hi) end
  end
  -- speed and height
  local v, y = fmt("%3d", round(S.V)), fmt("%4d", round(S.y)); local vsel = M.athr == "SPD" and not gnd and M.spdSel; local hsel = M.ap and (NAV.hTgt and (M.vert == "VNAV" or M.vert == "GS") and NAV.hTgt or M.vert == "ALT" and M.altSel) or nil
  local lowV = not gnd and S.V < slow.vs * 1.06; local vc = lowV and "e" or fg; local vsT = fmt("%s%.1f", S.vs >= 0.05 and "\24" or S.vs <= -0.05 and "\25" or " ", abs(S.vs))
  local big = tp > 0 or not glass and not min_
  if big then
    local n = W < 44 and 2 or 0; local ty, by = 4, H - 4; local rx = W - 5 + (n > 0 and 1 or 0)
    tape(1 - (n > 0 and 1 or 0), 1, S.V, 2, 10, ty, by, cy, fg, gnd and 0 or slow.vs, CFG.Vmo); tape(rx, -1, S.y, 5, 20, ty, by, cy, fg, S.y - max(S.ra, 0) + 0.5)
    if vsel then local r = clamp(cy + round((S.V - vsel) / 2), ty, by); put(6 - (n > 0 and 1 or 0), r, "\17", "2"); put(1, 3, fmt("%4d", round(vsel)), "2") end
    if hsel then local r = clamp(cy + round((S.y - hsel) / 5), ty, by); put(rx - 1, r, "\16", "2"); put(rx + 1, 3, fmt("%-4d", round(hsel)), "2") end
    local a = clamp(round(acc * 5 / 2), -6, 6); for i = a > 0 and 1 or a, a > 0 and a or -1 do put(6 - (n > 0 and 1 or 0), cy - i, "|", hi) end      -- where the speed will be in 5 s
    if gnd and ph == "TAKEOFF" then local r = cy + round((S.V - slow.vr) / 2); if r >= ty and r <= by then put(6, r, "R", "9") end end
    put(1, cy, " " .. v .. " ", glass and "f" or "f", vc); put(rx, cy, fmt(" %-4d", round(S.y)), "f", fg)
    put(1, by + 1, "GS" .. fmt("%4d", round(S.gs)), fg); put(W - 5, by + 1, vsT, S.vs < -8 and "1" or fg)
  elseif not min_ then      -- landing on glass: figures close to the middle, the view stays free
    local o = min(floor(W / 2) - 6, 17); put(cx - o - 4, cy, " " .. v .. " ", "f", vc); put(cx + o, cy, " " .. y .. " ", "f", fg)
    if vsel then put(cx - o - 3, cy - 1, fmt("%3d", round(vsel)), "2") end; if hsel then put(cx + o + 1, cy - 1, fmt("%4d", round(hsel)), "2") end
    put(cx + o + 1, cy + 1, vsT, S.vs < -8 and "1" or fg)
  end
  -- heading
  local hy = H - 1; local crs = M.lat == "HDG" and M.hdgSel or (M.lat == "LNAV" or M.lat == "LOC") and NAV.crs or nil
  if not min_ then
    local w = min(floor((x2 - x1) / 2), 26); local k = 6 / sc
    for x = -w, w do local a = S.hdg + x * k; local n = floor((a + k / 2) / 5) * 5
      if a - k / 2 < n then put(cx + x, hy - 1, n % 10 == 0 and "|" or "'", fg); if n % 10 == 0 and abs(x) > 4 then put(cx + x - 1, hy, fmt("%02d", n % 360 / 10), fg) end end end
    if crs then local x = clamp(round(wrap(crs - S.hdg) / k), -w, w); put(cx + x, hy - 1, "\4", "2") end
    put(cx - 2, hy, fmt(" %03d ", round(S.hdg) % 360), "f", fg)
  end
  -- deviation from the runway line and from the glide path: two marks = 1.5 and 0.8 degrees, near the runway 24 and 7 m
  if (app or id) and not min_ or lay == "LANDING" and M.lat == "LOC" then
    local d = max(id and hd or NAV.distThr or NAV.dtg or 0, 0); local ly, lx = y2, big and x2 - 1 or min(cx + 25, x2 - 1)
    local ox, oy = clamp(-(id and hoff or NAV.xtk or 0) / max(d * 0.026, 24), -1.2, 1.2), clamp((id and hup or NAV.gsDev or 0) / max(d * 0.014, 7), -1.2, 1.2)
    for i = -2, 2 do put(cx + i * 5, ly, i == 0 and "|" or "\7", fg); put(lx, cy + i * 3, i == 0 and "-" or "\7", fg) end
    put(cx + round(ox * 10), ly, "\4", abs(ox) > 1 and "1" or "2"); if ph == "APPROACH" or id then put(lx, cy + round(oy * 6), "\4", abs(oy) > 1 and "1" or "2") end
  end
  if (S.ra < 150 or app) and not gnd then local s = fmt(" %d ", max(round(S.ra), 0)); put(cx - floor(#s / 2), min_ and cy + 2 or y2 - 2, s, S.ra < 20 and app and "f" or hi, S.ra < 20 and app and "4" or nil) end
  local rem = gnd and (ph == "TAKEOFF" or ph == "ROLLOUT") and NAV.rwyRem; if rem and rem > 0 then local s = "RWY " .. dist(rem); put(cx - floor(#s / 2), cy + 3, s, rem < 300 and "1" or hi) end
  if ml and not min_ then local o = FR.mlOff(); if #o > 0 then local s = " OFF: " .. table.concat(o, " ") .. " "; s = #s > W - 4 and " " .. #o .. " PROTECTIONS OFF " or s; put(floor((W - #s) / 2) + 1, y1, s, "0", "e") end end
  -- modes, warnings, next point
  local seg = { M.athr == "OFF" and "MAN THR" or M.athr, M.lat, M.vert, M.ap and "AP" or "AP OFF" }
  if min_ then
    put(2, H, fmt(W < 48 and "%s %03d\176%s %s" or "%s M/S \183 HDG %03d \183 ALT%s \183 VS%s", v, round(S.hdg) % 360, y, vsT), vc)
  else local w = min(floor((W - 4) / 4), 11); local x = cx - w * 2; for i, s in ipairs(seg) do local a = i == 4 and not M.ap and not gnd; put(x + (i - 1) * w + floor((w - #s) / 2), 1, s, a and "1" or fg, not glass and "7" or nil) end end
  local s, lv = FR.say()
  if s and (lv > 1 or not min_ or gnd) then s = " " .. s .. " "; if #s > W then s = sub(s, 1, W) end; put(floor((W - #s) / 2) + 1, 2, s, lv == 3 and "0" or lv == 2 and "f" or fg, lv == 3 and "e" or lv == 2 and "1" or nil) end
  local n = NAV.wpName or ""; local to = (app and NAV.distThr and max(NAV.distThr, 0)) or NAV.wpDist or 0
  if min_ and W < 66 then elseif n ~= "" and not gnd and M.lat ~= "MAN" and M.lat ~= "HDG" then
    local q = to / max(S.gs, 5); s = fmt("\26%s %s %d:%02d", app and tostring(F.PLAN.dest or n) or n, dist(to), floor(q / 60), floor(q % 60)); put(W - #s, H, s, glass and "2" or "9")
  elseif gnd and F.PLAN.dest and not (ph == "ROLLOUT") then s = "\26" .. F.PLAN.dest; put(W - #s, H, s, glass and "2" or "9") end
  if not min_ then put(2, H, fmt("THR%4d%%%s", round(F.thr() * 100), (F.api.flap() or 0) > 0 and " FLAPS " .. F.api.flap() or ""), fg) end
end

-- --------------------------------------------------------------- displays ---
local gl, mon, monN, gN, gW, monG = nil, nil, nil, 0, nil, nil      -- glasses, monitor and its name, people who wear them
m.st = { frames = 0, sent = 0, rows = 0 }
local function send(t, old)      -- only the lines that changed; false = the display is gone
  local n = 0
  for y = 1, H do
    local a, f, b = table.concat(C[y], "", 1, W), table.concat(G[y], "", 1, W), table.concat(B[y], "", 1, W); local k = a .. f .. b
    if old[y] ~= k then t.setCursorPos(1, y); t.blit(a, f, b); old[y] = k; n = n + 1 end
  end
  local s = m.st; s.frames = s.frames + 1; if n > 0 then s.sent = s.sent + 1; s.rows = s.rows + n end
end
local function show(o, isGlass)
  local w, h = (o.m or o.t).getSize(); if o.m and w == o.mw and h == o.mh then w, h = o.t.getSize() elseif o.m then error("resized", 0) end; if type(w) ~= "number" then error("gone", 0) end
  if w ~= o.w or h ~= o.h then o.w, o.h, o.old = w, h, {}
    if o.t.setTextShadow and isGlass then pcall(o.t.setTextShadow, set.edge) end
    o.t.setCursorBlink(false); o.t.setBackgroundColour(isGlass and 0 or colors.black); o.t.clear(); for c, v in pairs(PAL) do o.t.setPaletteColour(c, v) end end
  W, H, glass = w, h, isGlass; draw(set.lay); send(o.t, o.old)
end
local function wipe(o, isGlass) if o then pcall(function() if isGlass then o.t.setBackgroundColour(0) else o.t.setBackgroundColour(colors.black); for c in pairs(PAL) do o.t.setPaletteColour(c, term.nativePaletteColour(c)) end end; o.t.clear() end) end end
local function find()
  local ok, p = pcall(peripheral.find, "hud_glasses"); p = ok and p or nil; if not p then gl = nil elseif not gl then gl = { t = p } end
  if set.mon ~= monN or monG ~= FR.monGen then wipe(mon); mon, monN, monG = nil, set.mon, FR.monGen; FR.monHud = nil; FR.monNew = true end
  if set.mon and not mon then
    local ok2, q = pcall(function() local t = peripheral.wrap(set.mon); if not t or not t.setTextScale then return end
      t.setTextScale(0.5); local a, b = t.getSize(); local s = 0.5; while s < 5 and floor(a * 0.5 / (s + 0.5)) >= 50 and floor(b * 0.5 / (s + 0.5)) >= 20 do s = s + 0.5 end; t.setTextScale(s)
      local W0, H0 = round(a * 0.046875 + 0.3125), round(b * 0.0703125 + 0.3125); FR.monHud = { nm = set.mon, W = W0, H = H0 }; local e = FR.monEdge(set.mon, W0, H0); if not e then return { t = t } end
      s = FR.monScale(W0, H0, 50, 20, e) or 0.5; t.setTextScale(s); t.setBackgroundColour(colors.black); t.clear(); local x, y, w, h = FR.monArea(W0, H0, s, e); local mw, mh = t.getSize()      -- (blocks cover a part of it)
      return { t = window.create(t, x + 1, y + 1, w, h, true), m = t, mw = mw, mh = mh } end)
    mon = ok2 and q or nil
  end
end
local function save()      -- (written beside it first: on a full disk the old settings stay)
  local p = "/hud.txt"; if not pcall(function() local f = fs.open(p .. ".tmp", "w"); f.write(textutils.serialize(set)); f.close(); if fs.exists(p) then fs.delete(p) end; fs.move(p .. ".tmp", p) end) then pcall(fs.delete, p .. ".tmp") end
end
function m.monitors()      -- those it can have: not the touch display
  local T, L = {}, {}; for _, r in ipairs(FR.mons or {}) do if r.touch then T[r.nm] = true end end
  local ok, N = pcall(peripheral.getNames); for _, n in ipairs(ok and N or {}) do if peripheral.getType(n) == "monitor" and not T[n] then L[#L + 1] = n end end; table.sort(L); return L
end
function m.init(f)
  F = f; S, M, FR, CFG, NAV = F.S, F.M, F.api.FR, F.CFG, F.NAV
  pcall(function() local h = fs.open("/hud.txt", "r"); local t = textutils.unserialize(h.readAll()); h.close(); set.on = t.on ~= false; set.mon = type(t.mon) == "string" and t.mon or nil; set.lay = LAY[t.lay] and t.lay or "AUTO"; set.edge = EDGE[t.edge] and t.edge or "shadow" end)
  local old = FR.monAdd; FR.monAdd = function(L, nm, w) if nm == set.mon then return end return old(L, nm, w) end      -- this monitor is not drawn on by the flight computer
end
function m.loop()
  local scan, seen = -99, -99
  while true do
    local t = os.epoch("utc") / 1000
    if t - scan > 4 or t < scan or set.mon ~= monN then scan = t; find() end
    if gl or mon then ready(t) end
    if gl then
      if t - seen > 1 or t < seen then seen = t; if gl.t.getOwnerCount then local ok, n = pcall(gl.t.getOwnerCount); gW = ok and n or nil else gW = nil end end
      if not set.on then if not gl.off then wipe(gl, true); gl.off, gl.w = true, nil end
      elseif gW ~= 0 then gl.off = nil; if not pcall(show, gl, true) then gl = nil end end      -- (nobody wears them: nothing to do)
    end
    if mon and not pcall(show, mon, false) then mon = nil end
    sleep(not (gl or mon) and 1 or M.phase == "PARKED" and 0.5 or 0.2)
  end
end
function m.status() return gl and (not set.on and "OFF" or gW == 0 and "NOT WORN" or "ON") or mon and "MONITOR" or "NO GLASSES" end
function m.cmd(c, a)
  if c ~= "hud" then return end
  local w = tostring(a[2]); if w == "on" or w == "off" then set.on = w == "on" elseif LAY[w:upper()] then set.lay = w:upper() elseif w == "monitor" then set.mon = a[3] ~= "off" and a[3] or nil end
  save(); F.api.msg("HUD: " .. m.status()); return true
end
function m.page(t, kit)
  local tx, btn, K = kit.tx, kit.btn, colors
  tx(t, 2, 3, "HEAD-UP DISPLAY", K.cyan, K.black)
  tx(t, 2, 4, gl and (gW == 0 and "PUT THE GLASSES ON" or "Glasses connected") or "NO HUD MODEM FOUND", gl and K.lightGray or K.orange, K.black)
  btn(t, 2, 6, 12, 7, set.on and "GLASSES ON" or "OFF", set.on and K.green or K.gray, K.white, function() set.on = not set.on; save() end)
  btn(t, 14, 6, 25, 7, "EDGE " .. set.edge:sub(1, 7):upper(), K.blue, K.white, function() set.edge = EDGE[set.edge]; save(); if gl then gl.w = nil end end)
  tx(t, 2, 9, "Layout", K.lightGray, K.black); btn(t, 10, 9, 25, 10, set.lay, K.blue, K.white, function() set.lay = LAY[set.lay]; save() end)
  tx(t, 2, 12, "Monitor", K.lightGray, K.black)
  btn(t, 10, 12, 25, 13, set.mon and set.mon:upper() or "NONE", set.mon and K.green or K.gray, K.white, function()
    local L = m.monitors(); if #L == 0 then return "NO FREE MONITOR FOUND" end
    local i = 0; for k, n in ipairs(L) do if n == set.mon then i = k end end; set.mon = L[i + 1]; save() end)
  if set.mon and not mon then tx(t, 2, 15, "THIS MONITOR IS MISSING", K.orange, K.black) end
  kit.bottom(t, { { "BACK", K.gray, nil, function() kit.EZ.scr = "ext" end } })
end
m.PAL = PAL
return m
