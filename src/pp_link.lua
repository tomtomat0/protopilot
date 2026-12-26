-- Protopilot add-on: radio link. Aircraft with the same group code see each other, keep apart, wait for each other at the runway, share
-- airports, and may be sent somewhere by a tower or a pocket computer (only with REMOTE ALLOWED). Messages: see /pp_radio.lua.
-- It never touches the controls: everything goes through F.cmd, as if a player had tapped it. Whoever sits at the controls wins: any command that did
-- not come from here ends what this file was doing. Radio lost = the flight goes on as planned.
local m = { title = "RADIO LINK" }
local abs, max, min, floor, sqrt, sin, cos, rad, deg = math.abs, math.max, math.min, math.floor, math.sqrt, math.sin, math.cos, math.rad, math.deg
local fmt = string.format
local F, S, M, NAV, PLAN, APT, CFG, FR, A, radio, R
local C = { on = false, code = "", name = "", rem = false, rules = true }      -- /link.txt
local T, O, Q = {}, {}, {}      -- the others { [id] = { id, name, kind, p = last pos, t = when } }, airports offered, what this aircraft does because of the others
local P = { pg = 0 }      -- the page
local own, cap, lastMsg = 0, nil, ""
local STALE, GHOST, SEP, NEARV, DT, N, KEEP = 8, 45, 40, 30, 2, 20, 3600      -- s without radio; s for which a silent one in the air is still kept clear of, where it must be if it flew straight on; metres kept in height, metres that count as too close; looks ahead N steps of DT seconds; s for which one that went silent on a runway still counts (when no player is near, its computer sleeps)
m.lim = { gate = 4500, stack = 6500, gap = 120, ga = 25 }      -- metres before the final begins where it is decided; metres for each one circling; s between two landings; s before the touchdown to go round

local function now() return os.epoch("utc") / 1000 end
local function round(v) return floor(v + 0.5) end
local function wrap(a) return (a + 180) % 360 - 180 end
local function num(v, lim) return type(v) == "number" and v == v and abs(v) <= (lim or 3.1e7) and v or nil end
local function word(s, n) return (type(s) == "string" and s:upper():gsub("[^%w%-/ .:,<>+]", "") or ""):sub(1, n) end
local function say(s) if s ~= Q.said or now() - (Q.saidT or 0) > 60 then Q.said, Q.saidT = s, now(); A.msg(s) end end
local function act(line) own = own + 1; local ok, e = pcall(F.cmd, line); own = own - 1; if not ok then error(e, 0) end end
local function save()
  pcall(function() local f = fs.open("/link.txt.tmp", "w"); f.write(textutils.serialize(C)); f.close(); if fs.exists("/link.txt") then fs.delete("/link.txt") end; fs.move("/link.txt.tmp", "/link.txt") end) end
local function myName() return C.name ~= "" and C.name or "PP-" .. (R and R.id or 0) end
local function tune()      -- the radio as it is set now
  if not radio then return end
  if not R then R = radio.new{ code = C.on and C.code or "", name = "PP", kind = "plane" } end
  R:setup{ code = C.on and C.code or "", name = myName() }; if not C.on then R:close() end
  m.R = R; Q.sent = nil
end

-- ---------------------------------------------------------------- runways: by place and direction, never by name ---
local function strip(id) local r = id and APT[id]; return r and { id = id, x = r.x, z = r.z, crs = r.crs, len = r.len or 1000, y = r.elev or 63, rw = r } or nil end
local function along(w, x, z) local c = rad(w.crs); local dx, dz = sin(c), -cos(c); return (x - w.x) * dx + (z - w.z) * dz, (x - w.x) * -dz + (z - w.z) * dx end      -- metres behind the threshold, metres right of the middle
local function same(w, p)      -- does p land on / leave from runway w? 1 = the same way, -1 = the other way
  if not p.rx then return end
  local dc = abs(wrap(p.rcrs - w.crs)); if dc > 12 and dc < 168 then return end
  local a, l = along(w, p.rx, p.rz); local s = dc < 90 and 1 or -1; local b = a + s * (p.rlen or 1000)
  if abs(l) < 60 and max(a, b) > -200 and min(a, b) < w.len + 200 then return s end
end
local function movable()      -- may the autopilot be told another height now?
  if not (M.phase == "AIR" and M.ap and (M.vert == "VNAV" or M.vert == "ALT") and M.lat ~= "MAN") or M.liftT or M.gaT or FR.em or FR.clb or FR.back or (FR.deadN or 0) > 0 or FR.drill or S.ra < 30 or not C.rules or now() < (Q.quiet or 0) then return false end
  local Rt, i = F.ROUTE(); local k = M.lat == "LNAV" and Rt[i] and Rt[i].kind
  return not ((k == "faf" or k == "rwy") and APT[PLAN.dest or ""] and (Q.dtg or 1e9) < A.APP(APT[PLAN.dest]).fafDist + 2000)
end
local function toGo()      -- metres along the route to the touchdown, nil when it is not on the way to a landing
  if M.phase == "FLARE" or M.phase == "APPROACH" then return max(0, NAV.dtg or 0) end
  if M.phase ~= "AIR" or not M.ap or M.lat ~= "LNAV" or not APT[PLAN.dest or ""] then return end
  local Rt, i = F.ROUTE(); if not Rt or not Rt[i] or Rt[#Rt].kind ~= "rwy" then return end
  local d, x, z = 0, S.x, S.z; for k = i, #Rt do d = d + sqrt((Rt[k].x - x) ^ 2 + (Rt[k].z - z) ^ 2); x, z = Rt[k].x, Rt[k].z end; return d
end
local function under() return A.rwyUnder(20, 90) end
local function mine()      -- what the others are told, and what this aircraft counts itself as in every rule
  local ph = M.phase; if Q.pend and S.onGround then ph = "WAIT" elseif ph == "AIR" and M.hold then ph = "HOLD" end
  local G = CFG.geom or {}; local p = { x = round(S.x * 10) / 10, y = round(S.y * 10) / 10, z = round(S.z * 10) / 10, vx = round(S.vx * 10) / 10, vy = round(S.vy * 10) / 10, vz = round(S.vz * 10) / 10,
    hdg = round(S.hdg), ph = ph, gnd = S.onGround and true or nil, dest = PLAN.dest, rem = C.rem or nil, sp = round(CFG.halfSpan or 20), ln = round((G.nose or 20) + (G.tail or 20)), fuel = FR.fuel and FR.fuel.endur and FR.fuel.endur < 36000 and floor(FR.fuel.endur / 60) or nil, msg = tostring(M.msg or ""):sub(1, 40) }
  local w
  Q.dtg = nil
  if S.onGround then w = strip((under())); if w then p.on = true end
  else
    p.w = abs(S.roll) > 4 and abs(S.roll) < 60 and round(deg((S.grav or 11) * math.tan(rad(S.roll)) / max(S.V, 20)) * 10) / 10 or nil      -- degrees a second it turns
    local d = toGo(); if d then Q.dtg = d; w = strip(PLAN.dest); p.dtg, p.eta = round(d), round(d / max(S.gs, 30)); pcall(function() p.eta = round(FR.timeTo(d)) end); p.cl = Q.cl; p.hs = Q.hold and Q.hs end
    p.ap = movable() or nil; p.co = C.rules and 1 or nil      -- (co: knows the rule "one climbs, one descends")
    local o, t = {}, now(); for k, b in pairs(Q.ra or {}) do if t - b.t < 4 and #o < 6 then o[#o + 1] = fmt("%s%d:%d;", b.below and "-" or "+", k, b.mid) end end; p.ra = o[1] and table.concat(o) or nil
    if Q.res then p.ty = Q.res.y or round(S.y) elseif M.phase == "APPROACH" or M.phase == "FLARE" then p.ty = w and round(w.y + (CFG.gearOffset or 0))
    elseif M.vert == "ALT" then p.ty = M.altSel elseif M.vert == "VNAV" then local h = NAV.hTgt or S.y; if h < S.y - 8 and w and not M.hold then h = min(h, A.APP(w.rw).fafAlt or h) end; p.ty = round(h) end
  end
  p.rt = FR.pcF and FR.pcF ~= 1 and round(FR.pcF * 100) / 100 or nil      -- real seconds in a second of the game: eta and fuel are game time, the tower shows real time
  if w then p.rwy, p.rx, p.rz, p.rcrs, p.rlen, p.re = w.id, w.x, w.z, w.crs, w.len, w.y end
  return p
end

-- ---------------------------------------------------------------- who is where ---
local function heard(id, q, p, at)      -- a position arrived: only numbers that can be true are kept
  local n = {}
  for _, k in ipairs({ "x", "y", "z" }) do n[k] = num(p[k]); if not n[k] then return end end
  for _, k in ipairs({ "vx", "vy", "vz" }) do n[k] = num(p[k], 1000) or 0 end
  n.hdg, n.w, n.ty, n.dtg, n.eta, n.hs = num(p.hdg, 720) or 0, num(p.w, 40), num(p.ty, 5000), num(p.dtg), num(p.eta, 1e6), num(p.hs, 1e11)
  if num(p.rx) and num(p.rz) and num(p.rcrs, 720) then n.rx, n.rz, n.rcrs, n.rlen, n.re = p.rx, p.rz, p.rcrs, num(p.rlen, 1e5) or 1000, num(p.re, 5000) end
  n.sp, n.ln = min(num(p.sp, 500) or 20, 80), min(num(p.ln, 500) or 40, 160)
  n.gnd, n.on, n.ap, n.cl, n.ph, n.dest = p.gnd == true, p.on == true, p.ap == true, num(p.cl, 1e11), word(p.ph, 9), word(p.dest, 12)
  n.co = p.co == 1; if type(p.ra) == "string" and #p.ra < 120 and R then local a, b = p.ra:match("([%+%-])" .. tostring(R.id) .. ":(%-?%d+);"); if a then n.ra = { above = a == "+", mid = num(tonumber(b), 5000) } end end      -- (what it says about this aircraft)
  local t = T[id] or { id = id }; if t.ign and (not n.gnd or (n.x - t.ign.x) ^ 2 + (n.z - t.ign.z) ^ 2 > 900) then t.ign = nil end      -- (told to ignore one that stands: until it moves)
  if not n.gnd or n.vx ^ 2 + n.vz ^ 2 > 9 then t.mv = now() end
  t.name, t.kind, t.p, t.t = q.name, q.kind, n, min(at / 1000, now()); T[id] = t
end
local function lost(q) return now() - q.t > (q.p.gnd and 16 or STALE) end      -- (on the ground it speaks every 5 s only)
-- everybody who stands or rolls on runway w, or may stand there: { q, a = metres behind the threshold, h = half its length, v = speed in the landing direction }.
-- By the real sizes: a wing that reaches into the way of this one's wing counts, an aircraft parked clear of it does not
local function onStrip(w)
  local L, c, sp = {}, rad(w.crs), CFG.halfSpan or 20
  for _, q in pairs(T) do local p, age = q.p, now() - q.t
    if not q.ign then
      if p.gnd and age < KEEP and abs(p.y - w.y) < 60 then
        local a, l = along(w, p.x, p.z); local d = rad(p.hdg - w.crs); local e, h = p.sp * abs(cos(d)) + p.ln / 2 * abs(sin(d)), p.ln / 2 * abs(cos(d)) + p.sp * abs(sin(d))
        local v = p.vx * sin(c) - p.vz * cos(c); if age > 16 then if abs(v) > 8 then h = h + 400; a = a + (v > 0 and 400 or -400) end; v = 0 end      -- (silent since it rolled: somewhere further on)
        if abs(l) < e + sp * 0.9 + 2 and a + h > -250 and a - h < w.len + 100 then L[#L + 1] = { q = q, a = a, h = h, v = v, near = abs(l) > 20 } end
      elseif not p.gnd and age > STALE and age < KEEP and (p.ph == "APPROACH" or p.ph == "FLARE") and (p.eta or 99) < 60 and same(w, p) then L[#L + 1] = { q = q, a = w.len / 2, h = w.len, v = 0, gone = true } end      -- its radio stopped on short final: it may stand anywhere on the runway
    end end
  return L
end
local function why(o) return o.gone and o.q.name .. " LANDED THERE, NO RADIO" or o.near and o.q.name .. " STANDS TOO CLOSE TO THE RUNWAY" or abs(o.v) > 3 and o.q.name .. " ROLLS ON THE RUNWAY" or o.q.name .. " STANDS ON THE RUNWAY" end
local function stopGap() return max(60, 4 * (CFG.Vapp or 60)) end
local function ldgBlock(w, eta)      -- the one that is in the way of a landing on w, nil = there is room to stop before it
  -- (somebody standing far down the runway: only with plenty of room. Real test 24 Dec 2026: it needed 460 m, floated on for once and rolled into the one standing 539 m down)
  local a = A.APP(w.rw); local n = a.short and a.needS or a.need or 1500; n = n + max(120, 0.35 * n) + stopGap()
  for _, o in ipairs(onStrip(w)) do
    if o.q.p.ph == "TAKEOFF" and o.v > 25 and (eta or 0) > 14 then      -- gone before we are there
    elseif o.v < -3 or o.a - o.h < n then return o end end
end
local function towards(q, w, a0)      -- taking off towards this one, from another runway further on in the same line
  local p = q.p; if not p.gnd or p.ph ~= "TAKEOFF" or q.ign or now() - q.t > 16 then return false end
  local a, l = along(w, p.x, p.z); return a - a0 > 0 and a - a0 < 9000 and abs(l) < 300 and abs(wrap(p.hdg - w.crs)) > 140
end
local function toBlock()      -- why a takeoff has to wait
  local id, rw = under(); local w = strip(id) or { x = S.x, z = S.z, crs = S.hdg, len = 2500, y = S.y - (CFG.gearOffset or 0) }; local a0 = along(w, S.x, S.z)
  local need = 1100; pcall(function() need = A.toNeedMin(w.y) end); need = need + 400
  for _, o in ipairs(onStrip(w)) do local r = o.a - a0
    if o.q.p.ph == "TAKEOFF" and o.v > 3 and r > 0 then return o.q.name .. " IS TAKING OFF AHEAD" elseif o.q.p.ph == "TAKEOFF" and o.v < -3 and r > 0 then return o.q.name .. " IS TAKING OFF TOWARDS US"
    elseif r > 0 and (r - o.h < need or o.v < -3) or r <= 0 and o.v > 8 then return why(o) end end
  for _, q in pairs(T) do local p = q.p
    if not p.gnd and not lost(q) and not q.ign then
      local s = same(w, p); local e = p.eta and max(0, p.eta - (now() - q.t))
      if s and e and not p.hs and p.ph ~= "HOLD" and p.dtg < 15000 and e < (s < 0 and 110 or id and 50 or 75) then return fmt("%s LANDS HERE IN %d S", q.name, round(e)) end
      local a, l = along(w, p.x + p.vx * (now() - q.t), p.z + p.vz * (now() - q.t)); local r = a - a0
      if r > -300 and r < 2500 and abs(l) < 300 and p.y < w.y + 250 and abs(wrap(deg(math.atan2(p.vx, -p.vz)) - w.crs)) < 40 then return q.name .. " HAS JUST LEFT AHEAD" end
      if r > 0 and r < 8000 and abs(l) < 300 and p.y < w.y + 250 and abs(wrap(deg(math.atan2(p.vx, -p.vz)) - w.crs)) > 140 then return q.name .. " COMES TOWARDS US" end      -- (low, from another runway ahead)
    elseif towards(q, w, a0) then return q.name .. " IS TAKING OFF TOWARDS US"
    end end
end

-- ---------------------------------------------------------------- apart in the air ---
local X, Z = {}, {}      -- the way of this aircraft over the next 40 s
local function trace(x, z, trk, gs, w, lim, fx, fz) for i = 0, N do fx[i], fz[i] = x, z; if w and i * DT < lim then trk = trk + w * DT end; local c = rad(trk); x, z = x + gs * DT * sin(c), z - gs * DT * cos(c) end end
local function yAt(y, vy, ty, t) if not ty then return y + vy * min(t, 10) end; local d = ty - y; local v = max(d * vy > 0 and abs(vy) or 0, 6); return y + (d < 0 and -1 or 1) * min(abs(d), v * t) end
local U, V = {}, {}
local function meet(q)      -- comes q near within 40 s, seen from above? { t1, t2 = first and last second, lo, hi = its heights then, d = metres at the closest, tc }
  local p, age = q.p, now() - q.t; local gs = sqrt(p.vx ^ 2 + p.vz ^ 2)
  local x, z = p.x + p.vx * age, p.z + p.vz * age
  if (x - S.x) ^ 2 + (z - S.z) ^ 2 > ((gs + S.gs) * N * DT + 600) ^ 2 then return end
  trace(x, z, deg(math.atan2(p.vx, -p.vz)), gs, p.w, p.ph == "HOLD" and 99 or 10, U, V)
  local r; local ax, az = U[0] - X[0], V[0] - Z[0]
  for i = 1, N do
    local bx, bz = U[i] - X[i], V[i] - Z[i]; local ex, ez = bx - ax, bz - az; local k = max(0, min(1, -(ax * ex + az * ez) / max(ex * ex + ez * ez, 1e-6))); local d = sqrt((ax + k * ex) ^ 2 + (az + k * ez) ^ 2); local t = (i - 1 + k) * DT
    if not r or d < r.d then r = r or { q = q }; r.d, r.tc = d, t end
    if d < (300 + 5 * t) * (Q.res and 1.7 or 1) + 8 * max(age - 3, 0) then r.t1 = r.t1 or t; r.t2 = t end
    ax, az = bx, bz
  end
  if not r.t1 then return end; r.oy = p.y + p.vy * age
  for t = max(0, r.t1 - 2), r.t2 + 2, DT do local y = yAt(p.y + p.vy * age, p.vy, p.ty, t); r.lo, r.hi = min(r.lo or y, y), max(r.hi or y, y) end
  return r
end
local function close(c, ty, v)      -- closer than v metres in height at any time while c is near, when this one goes to ty
  local p, age = c.q.p, now() - c.q.t
  for t = c.t1, c.t2, DT do if abs(yAt(S.y, S.vs, ty, t) - yAt(p.y + p.vy * age, p.vy, p.ty, t)) < v then return true end end
end
local function room() local f = S.y - S.ra + 50; pcall(function() f = max(f, FR.terrFloor() or -1e9, FR.mapFloor() or -1e9, (FR.aptFloor()) or -1e9) end); return f, min(CFG.ceiling or 230, A.AIR and A.AIR.ceil or 1e9) - 12 end
-- Two that can both move share the work, like TCAS: one stays above or climbs, the other below or descends, each half of the way. Who does what is settled once
-- for a meeting and told by radio; if they do not agree, the lower number is right. Neither leaves what is safe for itself (terrain line, map, ceiling): what one
-- of them cannot do, the other one does
local function share(c, plan, fl, top)
  local q, p, t = c.q, c.q.p, now(); Q.ra = Q.ra or {}; local b = Q.ra[q.id]; if b and t - b.t > 6 then b = nil end
  local w = p.ra; if w and w.mid and (not b or q.id < R.id) then if not b or b.below ~= w.above or b.mid ~= w.mid then b = { below = w.above, mid = w.mid, t0 = b and b.t0 or t } end end
  if not b then
    local age = t - q.t; local tm = max(c.t1, min(c.t2, c.tc or c.t1)); local a, o = yAt(S.y, S.vs, Q.res and Q.res.y or plan, tm), yAt(p.y + p.vy * age, p.vy, p.ty, tm); local dy, dp = S.y - (p.y + p.vy * age), a - o
    local below = R.id < q.id; if abs(dy) > 6 then below = dy < 0 elseif abs(dp) > 6 then below = dp < 0 end      -- whoever is higher stays higher; the same height: the higher number climbs
    local mid = (a + o) / 2; if below then mid = max(mid, fl + SEP / 2) else mid = min(mid, top - SEP / 2) end
    b = { below = below, mid = round(mid), t0 = t } end
  b.t = t; Q.ra[q.id] = b
  -- how far: half of the way; all of it when the other one stops earlier or does nothing
  local lim = b.below and floor(b.mid - SEP / 2) or math.ceil(b.mid + SEP / 2); local oy = p.ty or p.y
  if p.ra or t - b.t0 > 3 then if b.below then lim = min(lim, max(floor(oy - SEP), lim - SEP)) else lim = max(lim, min(math.ceil(oy + SEP), lim + SEP)) end end
  local can = b.below and max(lim, math.ceil(fl)) or min(lim, floor(top))
  c.sh = { below = b.below, lim = can, short = can ~= lim and (p.ra or t - b.t0 > 3) and (b.below and can > oy - NEARV + 4 or not b.below and can < oy + NEARV - 4) }      -- short: not even that is enough, only a turn helps
end
local function back(say_)      -- to the planned height and way again
  local r = Q.res; Q.res = nil; if not r or M.phase ~= "AIR" then return end
  if r.h and M.lat == "HDG" and M.hdgSel == r.h then act(r.old and "ap hdg " .. r.old or "lnav") end
  if r.y and M.vert == "ALT" and M.altSel == r.y then act(r.alt and "ap alt " .. r.alt or "ap vnav") end
  if say_ and not r.quiet then say("CLEAR OF TRAFFIC") end
end
local function avoid()
  local r = Q.res
  if r then      -- somebody chose something else on board: that counts
    if r.h and not (M.lat == "HDG" and M.hdgSel == r.h) then r.h = nil end
    if r.y and not (M.vert == "ALT" and M.altSel == r.y) then r.y = nil end
    if M.phase ~= "AIR" or not (r.h or r.y) then Q.res = nil; r = nil end end
  if S.onGround or M.phase == "TAKEOFF" or M.phase == "FLARE" then return end
  local L, K, near = {}, {}, nil
  trace(S.x, S.z, S.trk, S.gs, abs(S.roll) > 4 and deg((S.grav or 11) * math.tan(rad(max(-60, min(60, S.roll)))) / max(S.V, 20)) or nil, M.hold and 99 or 10, X, Z)
  if r and r.h then trace(S.x, S.z, r.t0h, S.gs, nil, 0, X, Z) end      -- (would the old way be free again?)
  local can = movable() or r ~= nil and C.rules
  local plan = r and r.plan or M.vert == "ALT" and M.altSel or M.vert == "VNAV" and NAV.hTgt or S.y; local id = R.id
  for k, q in pairs(T) do if not q.p.gnd and not q.ign and now() - q.t < GHOST and q.p.ph ~= "FLARE" then local c = meet(q)
    if c then
      -- the rule, the same on both sides: the lower number keeps its height, unless the other one cannot move
      local yields = not q.p.ap or k < id
      if q.p.ap and q.p.co and can and (now() - q.t < 4 or q.p.ra or r and Q.ra and Q.ra[k]) then yields, c.co = true, true end      -- (both know the rule: both move, and keep to it when the radio stops meanwhile)
      if not yields and (r and r.q == k or c.t1 < 12 and close(c, plan, 20)) then yields, c.low = true, now() - q.t > 3 end      -- it should have moved and does not: it may not hear us. When it is silent: only downwards, because it goes up by itself
      K[#K + 1] = c; c.y = yields; if yields then L[#L + 1] = c end
      if c.t1 < 25 and close(c, r and r.y or plan, 25) and (not near or c.t1 < near.t1) then near = c end
    end end end
  Q.near = near
  if near and not r and (not can or #L == 0) and near.t1 < 15 and near.d < 250 and now() - (Q.clT or 0) > 5 then Q.clT = now(); say(fmt("TRAFFIC %s CLOSE, %d M", near.q.name, round(near.d))) end
  if not can then if r then back() end; return end
  if r and r.y then local fl, top = room()      -- the ground (or its line) has come up meanwhile: out of there at once, whatever the other one does. It hears of it and makes room
    if r.y < fl - 4 and r.y < top then act("ap alt " .. min(math.ceil(fl) + 4, floor(top))); r.y, r.up, r.quiet = M.altSel, true, nil; say(fmt("TRAFFIC %s: CLIMBING TO %d", T[r.q] and T[r.q].name or "", r.y)) end end
  local hit; for _, c in ipairs(L) do if close(c, plan, r and SEP - 4 or NEARV) then hit = hit or c end end
  if r and r.h then if not hit and now() - r.t > 6 then back(true) end; return end
  if not hit then if r and now() - r.t > 5 then back(true) end; return end
  -- a height that is free of all of them: the nearest one, not through the height of another on the way
  local fl, top = room(); local best, cost; for _, c in ipairs(L) do if c.co then share(c, plan, fl, top) end end
  local cand = { r and r.y or nil }; for _, c in ipairs(L) do if c.sh then cand[#cand + 1] = c.sh.lim end cand[#cand + 1] = round(c.hi + SEP); cand[#cand + 1] = round(c.lo - SEP) end
  for i, y in ipairs(cand) do if y >= fl and y <= top then
    local k = abs(y - S.y) + (y < S.y and 5 or 0) - (r and y == r.y and 30 or 0); local ok = true
    for _, c in ipairs(K) do if c.sh then if c.sh.short or c.sh.below and y > c.sh.lim + 3 or not c.sh.below and y < c.sh.lim - 3 then ok = false end
      elseif not c.y and c.t1 > 15 then k = k + (y > c.lo - SEP + 3 and y < c.hi + SEP - 3 and 40 or 0)      -- (it will give way to us)
      elseif y > c.lo - SEP + 3 and y < c.hi + SEP - 3 or c.t1 < 12 and (S.y > c.oy + 5 and y < c.lo or S.y < c.oy - 5 and y > c.hi) then ok = false      -- (never through the height of one that is close: nobody climbs or sinks as soon and as fast as worked out here)
      elseif (S.y > c.hi and y < c.lo or S.y < c.lo and y > c.hi) and c.t1 < 20 then k = k + 80 end end
    if y > S.y + 5 and hit.low then ok = false end
    if ok and (not cost or k < cost) then best, cost = y, k end end end
  local n = hit.q.name
  if best then
    if r and r.y == best then return end
    if r and r.y and r.q == hit.q.id and r.up == not (best > S.y) and abs(best - S.y) > 8 then local bad      -- "climb" and two seconds later "descend" because of the same one: only when the first height is not good enough any more
      for _, c in ipairs(L) do if c.sh and (c.sh.below and r.y > c.sh.lim + 3 or not c.sh.below and r.y < c.sh.lim - 3) or not c.sh and close(c, r.y, 20) then bad = true end end; if not bad then return end end
    Q.res = { y = best, t = now(), alt = r and r.alt or not r and M.vert == "ALT" and M.altSel or nil, plan = r and r.plan or plan, q = hit.q.id }
    local up = best > S.y; local lev = abs(best - S.y) < 8 or (up and best < plan - 5 or not up and best > plan + 5) and not (r and r.up == not up)      -- (it only stops earlier than planned; after "climbing" the way down is said as such)
    act("ap alt " .. best); Q.res.y = M.altSel; if r then Q.res.up = r.up end
    if abs(best - plan) < 6 and (not r or r.quiet or lev) then Q.res.quiet = not r or r.quiet else if not lev then Q.res.up = up end; say(fmt("TRAFFIC %s: %s %d", n, lev and "LEVEL AT" or up and "CLIMBING TO" or "DESCENDING TO", best)) end; return      -- (quiet: it has no room itself and leaves it to the other one)
  end
  if hit.sh and R.id < hit.q.id and hit.t1 > 12 and now() - hit.q.t < 4 then return end      -- (neither has room: only the higher number turns, else both would come back into each other's way)
  -- no room above or below (thin air over high land, or another one is there): round it, to the side where it stays further away
  if r and not close(hit, r.y or plan, 25) then local free = true; for _, c in ipairs(L) do if close(c, r.y or plan, 25) then free = false end end; if free then return end end
  if M.hold or M.lat ~= "LNAV" and M.lat ~= "HDG" then say("TRAFFIC " .. n .. " CLOSE, NO ROOM"); return end
  local bh, bd = nil, hit.d
  for _, h in ipairs({ 25, -25, 45, -45 }) do trace(S.x, S.z, S.trk + h, S.gs, nil, 0, X, Z); local d = 1e9; for _, c in ipairs(L) do local e = meet(c.q); d = min(d, e and e.d or 700) end
    if d > bd + 50 and (not bh or bd < 600) then bh, bd = h, d end end
  if bh then local old = M.lat == "HDG" and M.hdgSel or nil; act("ap hdg " .. round(S.trk + bh) % 360); r = r or { plan = plan }; r.h, r.old, r.t0h, r.t, r.q = M.hdgSel, old, S.trk, now(), hit.q.id; r.quiet = nil; Q.res = r; say("TRAFFIC " .. n .. ": TURNING " .. (bh > 0 and "RIGHT" or "LEFT")) end
end

-- ---------------------------------------------------------------- one after the other to the runway ---
local function rank(p) return (p.ph == "APPROACH" or p.ph == "FLARE") and 0 or p.cl and 1 or p.hs and 2 or 3 end
local function before(p, i, q, j)      -- lands p (number i) before q (number j)? The same answer on both sides
  local a, b = rank(p), rank(q); if a ~= b then return a < b end
  local f = a == 1 and "cl" or a == 2 and "hs" or "eta"; local u, v = p[f] or 0, q[f] or 0      -- cleared: who was cleared first; circling: who came first. (Exact, without "about the same": else three could wait for each other)
  if u ~= v then return u < v end; return i < j
end
local function circleLeg() local Rt, i = F.ROUTE(); return Rt and Rt[i] and Rt[i] == Q.hold end
local function queue(me)
  FR.rwStop = nil
  local w = me.rx and Q.dtg and strip(PLAN.dest); if Q.dest ~= PLAN.dest then Q.dest, Q.ovr, Q.cl, Q.hold, Q.hs = PLAN.dest, nil, nil, nil, nil end
  if Q.hold and not circleLeg() then      -- the circle is over: flown out of it as told, or the pilot ended it
    if not Q.cl then Q.ovr = true end; Q.hold, Q.hs = nil, nil end
  if not w or not C.rules then Q.cl = nil; Q.txt = nil; return end
  local eta = me.eta or 999
  if M.phase == "FLARE" then      -- floating on towards somebody further down: his place is the end of the runway for us (the flight computer goes round in time)
    local e; for _, o in ipairs(onStrip(w)) do if not (o.q.p.ph == "TAKEOFF" and o.v > 25) and o.a > -(NAV.distThr or 0) then e = min(e or 1e9, o.a - o.h - stopGap()) end end; FR.rwStop = e; return
  end
  if M.phase == "APPROACH" then
    local t = max(0, (NAV.distThr or Q.dtg)) / max(S.gs, 30); local o
    if t < m.lim.ga and not (FR.fuel and FR.fuel.low and (FR.fuel.endur or 999) < 240) then o = ldgBlock(w, t); if o then act("ga"); say("GOING AROUND: " .. why(o)) end end
    if not o and t < 60 then for k, q in pairs(T) do local p = q.p; if not p.gnd and not q.ign and not lost(q) and same(w, p) and rank(p) == 0 and before(p, k, me, R.id) and eta - (p.eta or 0) < 35 then act("ga"); say("GOING AROUND: " .. q.name .. " LANDS JUST AHEAD"); break end end end
    -- somebody on the way to another runway comes across the final: who can still climb or sink out of the way does it; two landings: the later one goes round
    if M.phase == "APPROACH" and S.ra > 25 then for k, q in pairs(T) do local p = q.p
      if not p.gnd and not q.ign and not lost(q) and not same(w, p) then local c = meet(q)
        if c and c.d < 130 and c.tc < (p.ap and 11 or 26) and close(c, w.y, 30) and (rank(p) ~= 0 or before(p, k, me, R.id)) then act("ga"); say("GOING AROUND: " .. q.name .. " IN THE WAY"); break end end end end
    if M.phase ~= "APPROACH" then Q.cl = nil end; return
  end
  if M.phase ~= "AIR" or M.liftT or M.gaT then if M.gaT then Q.cl = nil end; return end
  local ah, first, wait = 0, nil, nil
  for k, q in pairs(T) do local p = q.p
    if not p.gnd and not q.ign and not lost(q) and p.dtg and same(w, p) and (p.ph ~= "HOLD" or p.hs or p.cl) and before(p, k, me, R.id) then
      if p.hs then ah = ah + 1 end; if p.hs or eta - (p.eta or 0) < m.lim.gap then first = first or q; if before(p, k, first.p, first.id) then first = q end end end end
  local a = A.APP(w.rw); local o = not first and ldgBlock(w); if o and eta > 60 and now() - (o.q.mv or 0) < 45 then o = nil end      -- (it has just landed and will drive off)
  wait = first and "BEHIND " .. first.name or o and why(o)
  if first and Q.cl and now() - Q.cl > 5 and eta - (first.p.eta or 0) > m.lim.gap / 2 then wait = nil end      -- cleared is cleared, unless two were at the same moment
  if FR.fuel and FR.fuel.low or Q.ovr then wait = nil end
  if Q.hold then
    if M.hold and Q.hold.hold.legT > 20 then act("hold leg 20") end
    if wait then Q.txt = "CIRCLING: " .. wait elseif not Q.cl then Q.cl = floor(now()); Q.hs = nil; Q.txt = nil; if not (M.hold and M.holdExit) then act("hold exit") end; say("RUNWAY FREE: GOING IN") end
    if wait and Q.cl and M.hold then Q.cl = nil; Q.hs = Q.h0; if M.holdExit then act("hold resume") end end
    return
  end
  local Rt, i = F.ROUTE(); local k = Rt[i] and Rt[i].kind
  if Q.dtg > a.ifDist + m.lim.gate + ah * m.lim.stack or k == "ma" and not (Rt[i].name == "MA4" or Rt[i].name == "MA3") then Q.txt = wait and "NEXT: " .. wait or nil; return end
  if not wait then Q.cl = Q.cl or floor(now()); Q.txt = nil; return end
  if Q.dtg < a.fafDist + 1500 or M.hold then return end      -- too late to circle: the approach decides (go-around in time)
  if Q.res then back() end
  Q.cl = nil; act("hold here"); local R2, i2 = F.ROUTE()
  if R2[i2] and R2[i2].kind == "hold" and R2[i2].name == "CIRCLE" then Q.hold, Q.h0 = R2[i2], floor(now()); Q.hold.link = true; Q.hs = Q.h0; Q.txt = "CIRCLING: " .. wait; say(Q.txt .. (o and o.v == 0 and ". DIVERT OR LINK > TAP IT" or "")) end
end

-- ---------------------------------------------------------------- the ground: waiting for a free runway ---
local GO = { auto = true, to = true, takeoff = true }
local function depart()
  if M.phase == "TAKEOFF" and S.onGround and C.rules and not M.rotate and FR.canStop() then      -- just begun, and now somebody is in the way
    local w = strip((under())); if w then local a0 = along(w, S.x, S.z)
      for _, o in ipairs(onStrip(w)) do local r = o.a - a0; if r - o.h > 5 * S.V + 90 and (o.q.p.ph == "TAKEOFF" and o.v < 1 and abs(wrap(o.q.p.hdg - w.crs)) > 90 and o.q.id < R.id or o.q.p.ph ~= "TAKEOFF" and not o.gone and (r - o.h < 1000 or o.v < -3)) then act("rto"); say("TAKEOFF STOPPED: " .. why(o)); break end end
      if M.phase == "TAKEOFF" then for k, q in pairs(T) do if k < R.id and towards(q, w, a0) then act("rto"); say("TAKEOFF STOPPED: " .. q.name .. " IS TAKING OFF TOWARDS US"); break end end end end end      -- (both began in the same second: the lower number goes)
  local g = Q.pend; if not g then return end
  if not S.onGround or (M.phase ~= "PARKED" and M.phase ~= "TAXI") or S.V > 3 or now() - g.t > 900 or PLAN.dest ~= g.dest then Q.pend = nil; return end
  local b = C.rules and R.on and toBlock()
  if b then g.free = nil; g.why = b; if now() - (g.said or 0) > 30 then g.said = now(); say("WAITING: " .. b) end
  elseif not g.free then g.free = now() elseif now() - g.free > 3 then Q.pend = nil; A.msg("RUNWAY FREE: TAKING OFF"); act(g.line) end
end
function m.veto(what)
  if what ~= "takeoff" or not (R and R.on and C.rules) then return end
  local b = toBlock(); local a = Q.ask; Q.ask = nil
  if not b then return end
  if a and now() - a.t < 0.5 then Q.pend = { line = a.line, t = now(), said = now(), dest = PLAN.dest, why = b }; Q.sent = nil; return "WAITING: " .. b end
  if FR.lg and FR.lg.left then return "STILL WAITING: " .. b end      -- (the start by itself between two landings waits up to 90 s on words that begin like this)
  return "TRAFFIC, " .. b
end

-- ---------------------------------------------------------------- commands by radio ---
local function parked()      -- what the TAKE OFF button checks, without "again = go"
  if M.phase ~= "PARKED" or S.V > 0.5 then return "NOT PARKED" end
  if not F.FUEL.hydOk then return "THE CONTROLS HAVE NO POWER" end
  if not (FR.terr and FR.terr.kind) then return "SAY FIRST ON BOARD HOW HIGH THE LAND IS" end
  if not under() then return "NOT ON A RUNWAY" end
  if next(FR.keysNow and FR.keysNow() or {}) then return "SOMEBODY IS AT THE CONTROLS" end
end
local function start()      -- a takeoff by radio: only when nothing at all speaks against it
  local e = parked(); if e then return false, e end
  if not PLAN.dest then return false, "NO DESTINATION" end
  local n = FR.noUse(PLAN.dest); if n then return false, n end
  if FR.unk(PLAN.dest) then return false, "HILLS BEFORE " .. PLAN.dest .. "? SAY SO ON BOARD FIRST" end
  local w = FR.toDry(); if w and not w:find("^TRAFFIC") and not w:find("^STILL WAIT") then return false, w end
  if FR.lg and FR.lg.left then act("leg stop") end
  act("auto"); return M.phase == "TAKEOFF" or Q.pend ~= nil
end
local function find(a)      -- the runway meant by { apt = } or { x =, z = }
  if type(a.apt) == "string" then local n = word(a.apt, 12); local id = APT[n] and n or FR.bestRwy(n); if not id or not APT[id] then return nil, "NO RUNWAY AT " .. n end; return id end
  local x, z = num(a.x), num(a.z); if not x or not z then return nil, "WHERE TO?" end
  local b, bd; for id, r in pairs(APT) do if not r.tmp then local w = strip(id); local s, l = along(w, x, z); local d = sqrt(max(-s, s - w.len, 0) ^ 2 + l * l); if not bd or d < bd then b, bd = r.apt or id:match("^[^/]+"), d end end end
  if not b or bd > 1500 then return nil, fmt("NO RUNWAY WITHIN 1500 M OF %d %d: A PLANE CANNOT LAND THERE", round(x), round(z)) end
  return FR.bestRwy(b)
end
local function hands() return not S.onGround and (not M.ap or M.lat == "MAN" or M.vert == "MAN") or (A.now or now)() - (FR.keyT or -99) < 10 end
local function goTo(id, wps, wait)      -- a new destination, as a tap on it does; parked: and takes off
  local r = APT[id]; local e = FR.noUse(id) or FR.thin(r); if e then return false, e end
  if S.onGround then if M.phase ~= "PARKED" then return false, "NOT WHILE IT IS ROLLING" end
    if not wps and FR.aptOf((under())) == r.apt then return false, "IT IS AT " .. tostring(r.apt) .. " ALREADY" end
    if not wait then local q = parked(); if q then return false, q end end
  elseif M.phase == "FLARE" or M.phase == "APPROACH" then if PLAN.dest == id then return true, "LANDING THERE ALREADY" end; if S.ra < 60 or M.phase == "FLARE" then return false, "TOO LATE: IT LANDS" end; act("ga")
  elseif M.phase ~= "AIR" or M.liftT then return false, "NOT NOW: IT IS TAKING OFF" end
  if #FR.legs() > 0 then act("leg clr") end
  if FR.lg and FR.lg.left then act("leg stop") end
  act("wp clr"); for i, w in ipairs(wps or {}) do act(fmt("wp add %s %d %d%s", w.n or "R" .. i, round(w.x), round(w.z), w.y and fmt(" %d @", round(w.y)) or "")) end
  act("dest " .. id); if PLAN.dest ~= id then return false end
  local d, x, z = 0, S.x, S.z; for _, w in ipairs(wps or {}) do d = d + sqrt((w.x - x) ^ 2 + (w.z - z) ^ 2); x, z = w.x, w.z end; act("crz " .. FR.autoCrz(d + sqrt((r.x - x) ^ 2 + (r.z - z) ^ 2), r))
  if not S.onGround then act("reroute 1"); act("auto"); return M.lat == "LNAV", "FLYING TO " .. id end
  if wait then return true, "PLAN SET: " .. id end
  return start()
end
local DO = {}
DO["goto"] = function(a) local id, e = find(a); if not id then return false, e end; return goTo(id) end
function DO.land(a) if a.apt or a.x then return DO["goto"](a) end; if S.onGround then return false, "IT IS ON THE GROUND" end; local id = FR.pick(); if not id then return false, "NO RUNWAY IT CAN USE" end; return goTo(id) end
function DO.route(a)
  local id, e = find(a); if not id then return false, e end; if type(a.wps) ~= "table" or #a.wps > 8 then return false, "ROUTE: UP TO 8 POINTS" end; local W = {}
  for i, w in ipairs(a.wps) do local x, z = num(type(w) == "table" and w.x), num(type(w) == "table" and w.z); if not x or not z then return false, "ROUTE: POINT " .. i .. " IS WRONG" end; W[i] = { x = x, z = z, y = num(w.y, 2000), n = word(w.n, 6):gsub("[^%w]", "") }; if W[i].n == "" then W[i].n = nil end end
  return goTo(id, W, true)
end
function DO.takeoff() if not S.onGround then return false, "IT FLIES ALREADY" end; return start() end
function DO.hold(a)
  if S.onGround then return false, "IT IS ON THE GROUND" end
  if a.off then act("hold exit"); return not M.hold or M.holdExit == true end
  act("hold here"); local Rt, i = F.ROUTE(); return Rt[i] ~= nil and Rt[i].kind == "hold"
end
function DO.abort()
  if Q.pend then Q.pend = nil; A.msg("TAKEOFF CALLED OFF"); return true end
  if FR.lg and FR.lg.left then act("leg stop"); return true, "IT STAYS WHERE IT IS" end
  if M.phase == "TAKEOFF" then act("rto"); return M.phase == "ROLLOUT" end
  if M.phase == "APPROACH" then act("ga"); return M.phase == "AIR" end
  return false, M.phase == "FLARE" and "TOO LATE: IT LANDS" or "NOTHING TO CALL OFF"
end
function DO.stop() if not S.onGround then if M.phase == "APPROACH" then return false, "IT LANDS: ABORT = GO AROUND" end; return DO.hold({}) end
  if Q.pend or FR.lg and FR.lg.left or M.phase == "TAKEOFF" then return DO.abort() end; if M.phase == "TAXI" then act("park") end; return true, "IT STANDS" end
local function remote(id, who, t)
  if t.to ~= R.id or type(t["do"]) ~= "string" then return end
  local ref = (type(t.ref) == "string" or type(t.ref) == "number") and t.ref or 0; local key = id .. ":" .. tostring(ref)
  Q.refs = Q.refs or {}; local old = Q.refs[key]
  if not old then      -- (the same order again, because the answer got lost: done only once)
    local ok, txt; local d = t["do"]:lower(); local f = DO[d]; local a = type(t.a) == "table" and t.a or {}
    if not C.rem then ok, txt = false, "REMOTE COMMANDS ARE NOT ALLOWED ON THIS AIRCRAFT"
    elseif not f then ok, txt = false, "UNKNOWN COMMAND"
    elseif hands() then ok, txt = false, "SOMEBODY FLIES IT BY HAND"
    elseif FR.em then ok, txt = false, "EMERGENCY: IT LANDS STRAIGHT AHEAD"
    else
      back(); cap = {}; local good, r, s = pcall(f, a); if good then ok, txt = r == true, s else ok, txt = false, "ERROR: " .. tostring(r):sub(1, 40) end
      txt = txt or cap[#cap] or (ok and "DONE" or "REFUSED"); cap = nil
      A.msg(who .. ": " .. d:upper() .. (ok and "" or " REFUSED")); if ok then M.msg = txt end
    end
    old = { t = now(), ok = ok, txt = tostring(txt):sub(1, 80) }; Q.refs[key] = old; for k, v in pairs(Q.refs) do if now() - v.t > 60 then Q.refs[k] = nil end end
  end
  R:send("ack", { to = id, ref = ref, ok = old.ok, text = old.txt })
end

-- ---------------------------------------------------------------- airports to share ---
local function list() local L = {}
  for id, r in pairs(APT) do if r.ex and r.apt and not r.tmp and #r.apt <= 6 then local o = FR.oppRwy(id); if not o or id < o then L[#L + 1] = { i = id:match("/(.+)$"), j = o and o:match("/(.+)$"), n = r.apt, x1 = r.x, z1 = r.z, x2 = r.ex, z2 = r.ez, y = r.elev, y2 = r.elev2 } end end end
  table.sort(L, function(a, b) return a.n < b.n end); return L end
local function share(to) local L, n = list(), 0; if not R.on then return R.why end; for i = 1, #L, 12 do local q = {}; for k = i, min(i + 11, #L) do q[#q + 1] = L[k] end; if R:send("apt", { list = q, to = to }) then n = n + #q end end; return n > 0 and n .. " RUNWAYS SENT" or "NO RUNWAY TO SEND" end
local function known(o) for _, r in pairs(APT) do if r.ex and FR.sameRwy(r, o.x1, o.z1, o.x2, o.z2) and ((r.x - o.x1) ^ 2 + (r.z - o.z1) ^ 2 < 3600 and (r.ex - o.x2) ^ 2 + (r.ez - o.z2) ^ 2 < 3600 or (r.x - o.x2) ^ 2 + (r.z - o.z2) ^ 2 < 3600 and (r.ex - o.x1) ^ 2 + (r.ez - o.z1) ^ 2 < 3600) then return true end end end
local function offers(who, d)
  if type(d.list) ~= "table" then return end; local n = 0
  for i = 1, min(#d.list, 12) do local a = d.list[i]
    local o = type(a) == "table" and { from = who, n = word(a.n, 6):gsub("[^A-Z0-9]", ""), x1 = num(a.x1), z1 = num(a.z1), x2 = num(a.x2), z2 = num(a.z2), y = num(a.y, 2000), y2 = num(a.y2, 2000) }
    if o and o.n ~= "" and o.x1 and o.z1 and o.x2 and o.z2 and o.y then local l = sqrt((o.x1 - o.x2) ^ 2 + (o.z1 - o.z2) ^ 2); o.len = round(l)
      local dup = known(o); for _, q in ipairs(O) do if abs(q.x1 - o.x1) + abs(q.z1 - o.z1) < 60 and FR.sameRwy({ x = q.x1, z = q.z1, ex = q.x2, ez = q.z2, crs = deg(math.atan2(q.x2 - q.x1, q.z1 - q.z2)) }, o.x1, o.z1, o.x2, o.z2) then dup = true end end
      if l >= 100 and l <= 20000 and not dup and #O < 60 then O[#O + 1] = o; n = n + 1 end end end
  if n > 0 then say(who .. " OFFERS " .. n .. " RUNWAYS: LINK > AIRPORTS") end
end
local function take(o)      -- after a tap. A name that is used elsewhere gets a number
  if known(o) then return o.n .. " IS SAVED ALREADY" end
  local n, i = o.n, 1;
  local function used(s) for id, r in pairs(APT) do if (r.apt or id:match("^[^/]+")) == s then if (r.x - o.x1) ^ 2 + (r.z - o.z1) ^ 2 > 9e6 then return true end; if FR.sameRwy(r, o.x1, o.z1, o.x2, o.z2) then return true end end end end
  while used(n) and i < 99 do i = i + 1; n = o.n:sub(1, 6 - #tostring(i)) .. i end
  local ok, e = A.saveRwyEnds(n, o.x1, o.z1, o.x2, o.z2, o.y, nil, o.y2); return ok and "RUNWAY " .. ok .. " SAVED" or tostring(e)
end

-- A tower that is new, or was silent for 10 minutes, gets the runways once by itself: it knows none of its own. Each aircraft waits its own 2 to 9 s
local TW, twAt, twLast = {}, nil, nil
local function greet(t)
  for id, q in pairs(R:peers()) do if q.kind == "tower" then
    if (not TW[id] or q.t - TW[id] > 600) and t - q.t < 60 then twAt = twAt or t + 2 + os.getComputerID() % 8 end; TW[id] = q.t end end
  if twAt and t >= twAt then twAt = nil; if not twLast or t - twLast > 60 then twLast = t; share() end end
end
-- ---------------------------------------------------------------- the thread ---
local function tick()
  local t = now()
  for k, q in pairs(T) do if t - q.t > (q.p.rx and KEEP or 900) then T[k] = nil end end
  local me = mine()
  if R.on then
    local key = me.ph .. tostring(me.gnd) .. tostring(me.on) .. tostring(me.cl) .. tostring(me.hs ~= nil) .. tostring(me.ap) .. tostring(Q.res and Q.res.y)
    if not Q.sent or t - Q.sent >= (me.gnd and M.phase ~= "TAKEOFF" and S.V < 3 and 5 or 0.95) or key ~= Q.key then Q.sent, Q.key = t, key; R:send("pos", me) end
    greet(t)
  end
  if not R.on and not Q.res and not Q.hold and not Q.pend then return end
  if M.phase == "PARKED" then Q.ovr = nil end
  avoid(); queue(me); depart()
end
function m.loop()
  Q.res = nil
  local tm = os.startTimer(0.5)
  while true do
    local e, a, b, c, d, f = os.pullEvent()
    if e == "timer" and a == tm then
      tm = os.startTimer(R and R.on and 0.5 or 1)
      if R then
        if C.on and not R.on and now() - (Q.chk or 0) > 5 then Q.chk = now(); R:check() end
        if R.on or next(Q) then local ok, x = pcall(tick); if not ok then back(); if Q.hold and M.hold then act("hold exit") end; Q = {}; m.Q = Q; error(x, 0) end end      -- (whatever goes wrong here: the flight goes on as planned)
      end
    elseif e == "modem_message" and R then
      local id, ty, t, _, at = R:receive({ e, a, b, c, d, f })
      if id then local q = R:peers()[id]
        if ty == "pos" then if q.at.pos == at / 1000 then heard(id, q, t, at) end elseif ty == "cmd" then remote(id, q.name, t) elseif ty == "apt" then if t.to == nil or t.to == R.id then offers(q.name, t) end
        elseif ty == "ask" and t.to == R.id and now() - (Q.askT or -99) > 5 then Q.askT = now(); share(id) end end      -- (the tower or the remote wants to know where it can be sent)
    elseif (e == "peripheral" or e == "peripheral_detach") and R and C.on then R:check() end
  end
end
function m.init(FMS)
  F = FMS; S, M, NAV, PLAN, APT, CFG, A = F.S, F.M, F.NAV, F.PLAN, F.AIRPORTS, F.CFG, F.api; FR = A.FR; math.atan2 = math.atan2 or math.atan
  local ok, t = pcall(function() local f = fs.open("/link.txt", "r"); local t = textutils.unserialize(f.readAll()); f.close(); return t end)
  if ok and type(t) == "table" then for k, v in pairs(C) do if type(t[k]) == type(v) then C[k] = t[k] end end end
  local f, e = loadfile("/pp_radio.lua", nil, _ENV); if f then local ok2, r = pcall(f); if ok2 then radio = r else e = r end end
  if not radio then m.err = "FILE pp_radio.lua: " .. tostring(e) end
  tune(); m.C, m.T, m.Q, m.O, m.DO = C, T, Q, O, DO
end
function m.note(s) s = tostring(s); lastMsg = s; if cap then cap[#cap + 1] = s end end
-- Any command that did not come from this file: the pilot (or another add-on) decides. What was being done because of the traffic ends
local STEER = { ap = 1, man = 1, lnav = 1, vnav = 1, dir = 1, reroute = 1, hold = 1, level = 1, divert = 1, auto = 1, ga = 1, crz = 1 }
local function setCode(c)
  c = radio and radio.clean(c) or ""; if #c < (radio and radio.MIN or 8) then return "AT LEAST 8 LETTERS OR DIGITS: A SHORT CODE CAN BE GUESSED" end
  C.code = c; C.on = true; for k in pairs(T) do T[k] = nil end; tune(); save(); return "GROUP CODE SAVED. RADIO " .. (R.on and "ON" or "OFF: " .. tostring(R.why)) end
function m.cmd(c, a, line)
  if c == "link" then local s, v = (a[2] or ""):lower(), a[3]; local on = v ~= "off"
    if s == "on" or s == "off" then C.on = s == "on"; tune(); save(); A.msg(R and R.on and "RADIO ON" or "RADIO OFF" .. (C.on and R and R.why and ": " .. R.why or ""))
    elseif s == "code" then A.msg(setCode(v or "")) elseif s == "new" then A.msg(radio and setCode(radio.newCode()) and "GROUP CODE " .. C.code)
    elseif s == "name" then C.name = word(v or "", 10):gsub("[^%w%-]", ""); tune(); save(); A.msg("NAME " .. myName())
    elseif s == "remote" then C.rem = on; save(); A.msg("REMOTE COMMANDS " .. (on and "ALLOWED" or "NOT ALLOWED"))
    elseif s == "traffic" then C.rules = on; save(); A.msg("TRAFFIC RULES " .. (on and "ON" or "OFF")) elseif s == "share" then A.msg(R and share() or "NO RADIO")
    elseif s == "stop" then Q.pend = nil; A.msg("TAKEOFF CALLED OFF") else A.msg("LINK: ON OFF CODE NAME REMOTE TRAFFIC SHARE") end
    return true end
  if GO[c] and S.onGround and a[2] ~= "force" then Q.ask = { line = line, t = now() } end
  if own > 0 then return end
  if Q.pend and not GO[c] then Q.pend = nil end
  if STEER[c] and not S.onGround then
    if Q.res and (c == "ap" and a[2] ~= "hdg" or c == "vnav" or c == "man" or c == "level") then Q.quiet = now() + 30; Q.res = nil end      -- (its height is chosen on board now)
    if Q.hold and c ~= "ap" and c ~= "crz" and not (c == "hold" and a[2] ~= "exit") then Q.ovr = true; Q.hold, Q.hs = nil, nil end
  end
end
function m.status() if m.err then return "NO FILE" end; if not C.on or not R then return "OFF" end; if not R.on then return R.why end; local n = 0; for _, q in pairs(T) do if not lost(q) then n = n + 1 end end; return n == 0 and "ON" or n .. " HEARD" end

-- ---------------------------------------------------------------- the page ---
local FONT = "EHVHHUHUHUFGGGFUHHHUVGUGVVGUGGFGJHEHHVHHE444E722ICHISIHGGGGVHRLHHHPLJHEHHHEUHUGGEHLIDUHUIHFGE1UV4444HHHHEHHHA4HHLRHHA4AHHA444V248VEJLPE4C44EU1EGVU1E1UIIV22VGU1UEGUHEV1244EHEHEEHF1E"
local function big(t, k, s, x, y)      -- letters of 5 by 5
  for i = 1, #s do local n = ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):find(s:sub(i, i), 1, true)
    for r = 1, 5 do local v = tonumber(FONT:sub(n * 5 - 5 + r, n * 5 - 5 + r), 32); for c = 0, 4 do if floor(v / 2 ^ (4 - c)) % 2 == 1 then k.tx(t, x + (i - 1) * 6 + c, y + r - 1, " ", colors.white, i % 2 == 1 and colors.white or colors.cyan) end end end end
end
local function km(d) return d < 1000 and round(d) .. " m" or fmt(d < 9950 and "%.1f km" or "%.0f km", d / 1000) end
local function doing(q) local p = q.p; local d = p.dest ~= "" and p.dest:match("^[^/]+") or ""
  if lost(q) then return "SILENT " .. min(99, floor((now() - q.t) / 60)) .. "min", colors.red end
  if q.ign then return "IGNORED", colors.orange end
  local w = ({ PARKED = p.on and "ON RUNWAY" or "PARKED", CHECK = "PARKED", TAXI = "TAXI", WAIT = "WAITING", TAKEOFF = "TAKEOFF", HOLD = "CIRCLING", APPROACH = "LANDS " .. d, FLARE = "LANDS " .. d, ROLLOUT = "LANDED", MANUAL = "TAXI" })[p.ph]
  return w or d ~= "" and "TO " .. d or "FLYING", (p.ph == "PARKED" or p.ph == "TAXI") and colors.lightGray or colors.white end
local function go(v) return function() P.v = v; P.pg = 0; P.f = nil end end
local PG = {}
function m.page(t, k)
  k.EZ.extF = nil
  k.tx(t, 2, 3, ({ code = "GROUP CODE", name = "NAME", type = "GROUP CODE", apt = "AIRPORTS" })[P.v or ""] or "RADIO LINK", colors.cyan, colors.black)
  if m.err then k.tx(t, 2, 5, m.err:sub(1, 24), colors.red, colors.black); k.bottom(t, { { "BACK", colors.gray, nil, function() k.EZ.scr = "ext" end } }); return end
  PG[P.v or "main"](t, k)
end
function PG.main(t, k)
  local tx, btn = k.tx, k.btn; local st = m.status(); tx(t, 26 - #st, 3, st, R.on and colors.lime or C.on and colors.orange or colors.lightGray, colors.black)
  if C.code == "" then
    tx(t, 2, 5, "All aircraft with the", colors.lightGray, colors.black); tx(t, 2, 6, "same code see each other", colors.lightGray); tx(t, 2, 7, "and keep apart.", colors.lightGray)
    btn(t, 2, 9, 25, 11, "NEW CODE", colors.green, colors.white, function() setCode(radio.newCode()); P.v = "code"; return "TYPE THIS CODE INTO THE OTHER COMPUTERS" end)
    btn(t, 2, 13, 25, 14, "TYPE THE GROUP'S CODE", colors.blue, colors.white, go("type"))
    k.bottom(t, { { "BACK", colors.gray, nil, function() k.EZ.scr = "ext" end } }); return
  end
  btn(t, 2, 4, 13, 4, "CODE " .. C.code:sub(1, 3) .. "..", colors.blue, colors.white, go("code")); btn(t, 15, 4, 25, 4, myName(), colors.blue, colors.white, go("name"))
  btn(t, 2, 6, 13, 6, C.on and "RADIO ON" or "RADIO OFF", C.on and colors.green or colors.gray, colors.white, function() C.on = not C.on; tune(); save(); return C.on and (R.on and "RADIO ON" or R.why == "NO MODEM" and "PUT AN ENDER MODEM ON THE COMPUTER" or R.why) or "RADIO OFF: NOTHING IS SENT" end)
  btn(t, 15, 6, 25, 6, C.rules and "RULES ON" or "RULES OFF", C.rules and colors.green or colors.gray, colors.white, function() C.rules = not C.rules; save(); return C.rules and "KEEPS APART FROM THE OTHERS BY ITSELF" or "TRAFFIC IS ONLY SHOWN. YOU KEEP APART" end)
  btn(t, 2, 8, 25, 8, C.rem and "REMOTE ALLOWED" or k.arm and P.ra and now() - P.ra < 4 and "TAP AGAIN" or "REMOTE NOT ALLOWED", C.rem and colors.green or colors.gray, colors.white, function()
    if C.rem then C.rem = false elseif k.arm("rem") then C.rem = true else P.ra = now(); return "THE GROUP COULD SEND THIS AIRCRAFT AWAY. TAP AGAIN" end; save(); return C.rem and "TOWER AND REMOTE MAY SEND THIS AIRCRAFT" or "ONLY YOU DECIDE" end)
  local s = Q.pend and "WAITING: " .. Q.pend.why or Q.txt; if s then tx(t, 2, 9, s:sub(1, 25), colors.orange, colors.black) end
  local L = {}; for _, q in pairs(T) do L[#L + 1] = q; q.d = sqrt((q.p.x - S.x) ^ 2 + (q.p.z - S.z) ^ 2) end; table.sort(L, function(a, b) return a.d < b.d end)
  local per = 6; P.pg = max(0, min(P.pg, math.ceil(#L / per) - 1))
  if #L == 0 then tx(t, 2, 11, R.on and "Nobody heard yet." or R.why == "NO MODEM" and "Put an ENDER MODEM on" or "", colors.lightGray, colors.black); if not R.on and R.why == "NO MODEM" then tx(t, 2, 12, "this computer.", colors.lightGray) end end
  for i = 1, per do local q = L[P.pg * per + i]; if q then local y = 9 + i; local w, c = doing(q); local h = round(q.p.y - S.y)
    btn(t, 2, y, 25, y, "", colors.black, colors.white, function() if q.ign then q.ign = nil; return q.name .. " COUNTS AGAIN" end
      if not q.p.gnd then return q.name .. " FLIES: IT ALWAYS COUNTS" end; if P.ig ~= q.id or now() - (P.igT or 0) > 5 then P.ig, P.igT = q.id, now(); return "IGNORE " .. q.name .. " WHERE IT STANDS? TAP AGAIN" end; q.ign = { x = q.p.x, z = q.p.z }; return q.name .. " IS IGNORED UNTIL IT MOVES" end)
    tx(t, 2, y, q.name:sub(1, 7), c == colors.red and c or colors.cyan, colors.black); local dd = km(q.d); tx(t, 16 - #dd, y, dd, colors.lightGray); tx(t, 17, y, (not q.p.gnd and not S.onGround and not lost(q) and (h >= 0 and "+" or "") .. h .. " " or ""):sub(1, 5) .. w:sub(1, 9), c) end end
  k.bottom(t, { { "BACK", colors.gray, nil, function() k.EZ.scr = "ext" end }, #L > per and { "MORE", colors.blue, nil, function() P.pg = (P.pg + 1) % math.ceil(#L / per) end } or { #O > 0 and "AIRPORTS " .. #O or "AIRPORTS", #O > 0 and colors.green or colors.blue, nil, go("apt") }, Q.pend and { "DON'T GO", colors.red, nil, function() Q.pend = nil; return "IT STAYS UNTIL YOU TAP TAKE OFF" end } or nil })
end
function PG.code(t, k)
  k.tx(t, 2, 4, "Type it into the others:", colors.lightGray, colors.black); local c = C.code
  if #c <= 8 then big(t, k, c:sub(1, 4), 2, 5); big(t, k, c:sub(5), 2, 11) else k.tx(t, 2, 6, "(without the gaps)", colors.lightGray, colors.black) end
  k.tx(t, 2, #c <= 8 and 10 or 8, (c:gsub("....", "%0 ")), colors.yellow, colors.black)
  k.bottom(t, { { "BACK", colors.gray, nil, go() }, { "NEW CODE", colors.green, nil, function() if not k.arm("nc") then return "THE OLD CODE STOPS WORKING HERE. TAP AGAIN" end; setCode(radio.newCode()); return "TYPE IT INTO ALL THE OTHERS TOO" end }, { "TYPE ONE", colors.blue, nil, go("type") } })
end
local function entry(t, k, mx, done, hint)      -- letters and digits: the usual keys if this version offers them (EZ.extF), else keys of its own
  local E = k.EZ; P.f = P.f or { name = P.v == "name" and myName():gsub("%W", "") or "", focus = "name", fresh = "name", max = mx, scr = E.scr }; local f = P.f; E.extF = f; local std = E.typing and E.typing() == f
  if std then k.EZ.fld(t, f, "name", 2, 5, mx + 1); k.tx(t, 2, 7, hint, colors.lightGray, colors.black); k.tx(t, 2, 9, "Type it, or tap the", colors.lightGray); k.tx(t, 2, 10, "field for the keys.", colors.lightGray)
  else
    k.fill(t, 13, 3, 25, 3, colors.gray); k.tx(t, 13, 3, f.name .. "_", colors.white, colors.gray); k.tx(t, 2, 4, hint, colors.lightGray, colors.black)
    local s = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    for i = 1, 36 do local c, x, y = s:sub(i, i), 2 + (i - 1) % 8 * 3, 5 + floor((i - 1) / 8) * 2; k.btn(t, x, y, x + 2, y + 1, c, ((i - 1) % 8 + floor((i - 1) / 8)) % 2 == 0 and colors.gray or colors.blue, colors.white, function() if f.fresh then f.name = ""; f.fresh = nil end; if #f.name < mx then f.name = f.name .. c end end) end
    k.btn(t, 15, 13, 25, 14, "DELETE", colors.brown, colors.white, function() f.fresh = nil; f.name = f.name:sub(1, -2) end)
  end
  k.bottom(t, { { "BACK", colors.gray, nil, go() }, { "SAVE", colors.green, nil, function() local e, ok = done(f.name); if ok then go()() end; return e end } })
end
PG["type"] = function(t, k) entry(t, k, 12, function(s) local e = setCode(s); return e, e:find("^GROUP") ~= nil end, "8 or more letters/digits") end
function PG.name(t, k) entry(t, k, 8, function(s) C.name = word(s, 8); tune(); save(); return "THE OTHERS SEE " .. myName(), true end, "How the others see you") end
function PG.apt(t, k)
  for i = #O, 1, -1 do if known(O[i]) then table.remove(O, i) end end
  if #O == 0 then k.tx(t, 2, 5, "Nobody offers a runway", colors.lightGray, colors.black); k.tx(t, 2, 6, "you do not have.", colors.lightGray); k.tx(t, 2, 8, "SHARE MINE sends yours", colors.lightGray); k.tx(t, 2, 9, "to all in the group.", colors.lightGray) end
  local per = 5; P.pg = max(0, min(P.pg, math.ceil(#O / per) - 1))
  for i = 1, per do local o = O[P.pg * per + i]; if o then local y = 3 + i * 2; k.tx(t, 2, y, fmt("%s, %d m", o.n, o.len), colors.white, colors.black); k.tx(t, 2, y + 1, ("from " .. o.from .. ", " .. km(sqrt((o.x1 - S.x) ^ 2 + (o.z1 - S.z) ^ 2))):sub(1, 18), colors.lightGray); k.btn(t, 21, y, 25, y, "ADD", colors.green, colors.white, function() return take(o) end) end end
  k.bottom(t, { { "BACK", colors.gray, nil, go() }, { "SHARE MINE", colors.blue, nil, share }, #O > per and { "MORE", colors.blue, nil, function() P.pg = (P.pg + 1) % math.ceil(#O / per) end } or nil })
end
return m
