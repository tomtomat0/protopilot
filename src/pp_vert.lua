-- Protopilot, aircraft that fly on wings and can also take off and land straight up (like a Harrier).
-- The plane program (fms.lua) flies, exactly as in any plane. While the engines carry the aircraft, this file lets the hover core (hover.lua) fly instead:
--   takeoff:  straight up, nose to the way, faster until the wings carry it  ->  the plane autopilot goes on as after a liftoff from a runway
--   landing:  the plane autopilot flies its normal approach to the landing pad ->  in time before it the engines take over, brake, and set it down
-- Needs /craft.txt (the lift engines) beside /aircraft.txt. On any other aircraft this file is not there, and nothing in fms.lua asks for it.
local FR, F, U = ...
local S, M, CFG, PLAN, APT = F.S, F.M, F.CFG, F.PLAN, F.AIRPORTS
local abs, min, max, sqrt, rad, deg, sin, cos = math.abs, math.min, math.max, math.sqrt, math.rad, math.deg, math.sin, math.cos
local atan2 = math.atan2 or math.atan
local fmt, floor = string.format, math.floor
local function clamp(v, a, b) return v < a and a or v > b and b or v end
local function wrap(a) return (a + 180) % 360 - 180 end
local function brg(x, z) return deg(atan2(x - S.x, -(z - S.z))) % 360 end
local msg = F.api.msg
local V = { on = nil }      -- on: nil = the plane flies (or stands), else what the engines are doing: UP, TURN, GO (takeoff), IN, DOWN (landing), HOLD
local H, X, HS, HM
function V.boot(H0)
  H = H0; V.H = H; X, HS, HM = H._X, H.S, H.M
  H.HM.boot = function() end      -- (the terrain map is the plane program's business: it plans the ways)
  local own = H.load; H.load = function(p, d) local t = own(p, d); if p == "/hover_cfg.txt" and t then t.terr = nil end; return t end
end
function V.began()      -- after H.boot: was it on its engines when the computer stopped, or on its wings?
  local r = H.load("/hover_state.txt"); local ph = r and r.phase
  if HM.phase == "PARKED" then return end
  if not F.api.LEARN.flown then V.lrn = true end      -- (the wings were not measured to the end)
  if not ph or ph == "PARKED" then HM.phase = "PARKED"; return end
  if HM.mode == "GOTO" and HM.land then V.on, V.p = "IN", V.pad(HM.tname) elseif HM.mode == "VEL" then V.on, V.crs, V.tT, V.y0 = "GO", HM.vh, S.clk or 0, HS.y - 5 else V.on, V.tT = "TURN", S.clk or 0; if HM.mode == "MAN" then V.on = "MAN" end end
end
function V.start(H0)      -- called once, when the plane program has loaded
  V.boot(H0); H.boot(); FR.vt = V; V.began()
  if not U.THRS.scale and not FR.prop then local t = V.pushes(); if t then F.api.thrApply(t / max(#U.ENG, 1) / 14580) end end      -- (it never rolls at full power, where a plane weighs its engines)
  -- what watches the engines and the tail of a plane has nothing to say while the engines carry it
  for _, k in ipairs({ "engTick", "fadeTick", "thrProbe", "tailWatch", "legTick", "tryTick" }) do local f = FR[k]; if f then FR[k] = function(...) if not V.on then return f(...) end end end end
end
local function off() for k in pairs(U.rs) do U.rs[k] = nil end; for i in pairs(U.thr) do U.thr[i] = -1 end end      -- (whatever was sent last does not count any more: send it all again)
function V.wake()      -- the computer came back while the engines carried it: they go on
  if not V.on then return end
  local y = V.gnd(); if y then U.set("g", y) end; M.phase = "VERT"; M.lat, M.vert, M.athr = "VERT", "UP", "OFF"; M.ap = true; FR.rsAt = nil; FR.wasAir = nil
  local r = U.load("/resume.txt", nil); if r and r.on and r.dest == PLAN.dest then M.auto = true end
end
function V.go(force, dry)      -- TAKE OFF
  local e = V.takeoff(force, dry); if e or dry then return e end
  FR.lg, FR.lgAuto, FR.lgNo, FR.lgRun = nil, nil, nil, true
  U.set("d", { x = S.x, z = S.z, crs = S.hdg, elev = U.set() }); M.depHill = nil; M.toWarnT = nil; M.toForce = force; U.zero(); U.I.v.i = 0; FR.missN = FR.missN and 1; FR.miss0 = FR.missN; FR.appC = nil
  M.spdSelMode = false; M.hold = nil; M.desCap = nil; M.fpaS = nil; M.toPos = nil; M.toT = F.api.now()
  for i in pairs(U.thr) do U.thr[i] = -1 end; U.set("t", 0)
end
function V.fly()      -- the wings carry it now: from here on as after a liftoff
  off(); U.zero(); U.I.v.i = 0.9 * CFG.thrK; U.set("d", { x = S.x, z = S.z, crs = S.trk or S.hdg, elev = U.set() })
  M.phase = "AIR"; M.lat = "RWY"; M.vert = "FPA"; M.fpaSel = CFG.climbFpa; M.fpaS = S.fpa; M.athr = "TOGA"; M.spdSel = CFG.V2 + 4; M.liftT = F.api.now(); M.ap = true; U.push(CFG.thrTOGA)
  msg("ON THE WINGS")
end
function V.park(why)      -- it stands on the ground again
  off(); U.set("g", S.y - CFG.gearOffset); M.td = nil; M.arr = not why or nil; M.roMsg = why; FR.roEnd()
end
local function sense(y, t) if t then U.set("t", t) end; if y then U.set("g", y); S.ra = S.y - CFG.gearOffset - y end; return U.set() end      -- (ground height and thrust, for the plane program's screens)
function V.slow()      -- on the wings, full power, and still getting too slow for them (an engine that pushes has stopped): the lift engines take over and it lands
  if (M.phase == "AIR" or M.phase == "APPROACH") and M.ap and not M.liftT and S.V < 0.86 * FR.vMin() and F.thr() > 0.95 * min(1, CFG.thrTOGA) and S.ra > 15 then V.sl = V.sl or S.clk else V.sl = nil end
  if not V.sl or S.clk - V.sl < 5 then return end
  V.sl = nil; if V.stop() then return end
  local p = V.pad(PLAN.dest); if p and (p.x - S.x) ^ 2 + (p.z - S.z) ^ 2 < 3000 ^ 2 then M.auto = true; V.land(p); msg("TOO SLOW FOR THE WINGS: LANDING AT " .. PLAN.dest) else V.back(); msg("TOO SLOW FOR THE WINGS: LANDING") end
end
function V.pushes() local t = 0; for _, a in ipairs(H.craft.act or {}) do if ((a.dir or {}).f or 0) > 0.7 then t = t + (a.max or 0) end end; return t > 0 and t or nil end      -- what all engines that push ahead give, as /craft.txt says
function V.gnd() return HM.land and HM.land.y or HM.y0 and HM.y0 - CFG.gearOffset or nil end
-- The speed at which the plane takes over: the wings carry it with something to spare
function V.vGo() return max(FR.vMin() * 1.06, ((FR.first or V.lrn) and 1.25 or 1.12) * (X.Vs or 0), CFG.V2 * FR.vk() * 0.98) end
function V.limits()      -- the hover core flies up to that speed, no faster
  local v = V.vGo() * 1.1; if abs((X.lim.speed or 0) - v) > 1 then H.C.lim.speed = v; X.lim.speed = v; X.limV = true; H.recap(true) end
end
function V.say() local m = HM.msg; if m ~= V.said then V.said = m; if m and m ~= "" and not (V.mute and V.mute[m]) then msg(m) end end end
V.mute = { ["TAKEOFF"] = true, ["COMPUTER RESTARTED: FLYING ON"] = true }
-- ---------------------------------------------------------------- takeoff ---
function V.pad(id) local r = id and APT[id]; return r and r.pad and r or nil end
function V.mode()      -- how it takes off here: "up" or "roll"
  local w = FR.set.vto; if w == "up" or w == "roll" then return w end
  local id, _, rem = FR.rwyUnder(15, 30); if id and FR.toPick(rem) then return "roll" end; return "up" end
function V.wants() return H and V.mode() == "up" end
function V.takeoff(force, dry)
  H.readMass(); H.plan(); H.recap(true); local r = H.check()
  if not r.ok and not (force and r.why) then return r.why, true end
  if dry then return end
  V.limits(); HM.phase = "PARKED"; HM.route = {}; HM.msg = ""; V.said = ""
  local e = H.takeoff(V.high(), nil); if e then return e, true end
  V.on = "UP"; V.t0 = S.clk; V.x0, V.z0 = S.x, S.z; V.home = { x = S.x, z = S.z, y = sense() }; M.phase = "VERT"; M.lat, M.vert = "VERT", "UP"; M.athr = "OFF"; M.ap = true
  msg("TAKEOFF STRAIGHT UP")
end
function V.high() return clamp(CFG.gearOffset * 2 + 6, 12, 40) end
function V.way()      -- where the nose has to point: along the way to the first point of the route
  local w = PLAN.wps[1]; if M.auto and w then return brg(w.x, w.z) end
  local d = M.auto and PLAN.dest and APT[PLAN.dest]; if d then return brg(d.x, d.z) end
  return S.hdg end
-- ---------------------------------------------------------------- landing ---
function V.aim(p, q)      -- the way in to a pad: straight from where it comes, whatever direction that is
  local ph = M.phase; if ph == "APPROACH" or ph == "FLARE" or ph == "VERT" and V.on == "IN" or p.way then p.crs = p.way or p.crs; return end
  local x, z = q and q.x or S.x, q and q.z or S.z; local d = sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2)
  if d > 60 then p.crs = floor(deg(atan2(p.x - x, -(p.z - z))) % 360 + 0.5) % 360 elseif not p.crs then p.crs = floor(S.hdg + 0.5) % 360 end
end
function V.add(apt, x, z, y, hdg)      -- a new landing pad at an airport -> its name
  if not apt or #apt == 0 or #apt > 6 or apt:find("/") then return nil, "FORMAT ERROR" end
  local n, id = 1, apt .. "/P1"; while APT[id] do n = n + 1; id = apt .. "/P" .. n end
  APT[id] = { x = floor(x + 0.5), z = floor(z + 0.5), elev = y, crs = floor((hdg or 0) + 0.5) % 360, hdg = hdg and floor(hdg + 0.5) % 360 or nil, apt = apt, pad = true }; F.api.saveApts(); return id
end
function V.brake()      -- metres it needs to stop from the speed it has now
  local v = S.gs or S.V; local g = HS.grav or 11; local a = 0.6 * (0.45 * g * math.tan(X.tiltMax or 0.2) + 0.3 * max((X.caps or {}).back or 0, 0.5)) + 0.5 * ((H.craft.drag or {}).f or 0) * S.press * v / max(HS.mass, 1)
  return v * v / (2 * max(a, 0.8)) + 3 * v end
function V.near()      -- on the final to a pad: time to let the engines take over?
  local ph = M.phase; if ph ~= "APPROACH" and ph ~= "FLARE" then return end
  local p = V.pad(PLAN.dest); if not p then return end
  local d = sqrt((p.x - S.x) ^ 2 + (p.z - S.z) ^ 2); return (d < V.brake() or S.ra < 25) and p or nil end
function V.enter()      -- from the wings to the engines, in the air
  if FR.clearOut then FR.clearOut() end
  HM.route = {}; HM.msg = ""; V.said = ""
  local th = F.thr(); for _, o in ipairs(H.A) do o.was = o.dir[1] > 0.7 and #o.tl == 0 and th or 0 end
  H.frame0(); X.caps = H.caps(HS.press); H.recap()
  H.resume({ phase = "AIR", mode = "HOLD", hx = S.x, hz = S.z, hy = S.y, hh = S.hdg, y0 = (sense() or S.y - 30) + CFG.gearOffset }); H.wake()
end
function V.land(p)
  V.limits(); V.enter(); H.goTo(p.x, p.z, { y = p.elev, hdg = p.hdg }, nil, PLAN.dest); V.dest = PLAN.dest; HM.leg = "CRUISE"; HM.cy = max(p.elev + CFG.gearOffset + V.high(), min(S.y, p.elev + CFG.gearOffset + 60)); HM.legD = 1000
  V.on = "IN"; V.p = p; M.phase = "VERT"; M.lat, M.vert, M.athr = "VERT", "DOWN", "OFF"; msg("ENGINES TAKE OVER: LANDING STRAIGHT DOWN")
end
function V.down()      -- it stands
  local p = V.pad(PLAN.dest); local d = p and sqrt((S.x - p.x) ^ 2 + (S.z - p.z) ^ 2) or 1e9
  if d < 15 then FR.tripTouch(V.snk or 0); if FR.trip then FR.trip.side = d end end; V.snk = nil      -- (how it landed: for the logbook, and before it flies on by itself)
  V.on = nil; V.p = nil; for _, s in ipairs({ "pitch", "roll", "yaw" }) do F.surf[s] = 0 end
  V.park(d >= 15 and "LANDED" or nil); if CFG.profile and FR.lrn and not F.api.LEARN.flown then F.api.LEARN.flown = true end
end
-- ---------------------------------------------------------------- every tick ---
function V.power() local a, b = 0, 0; for _, o in ipairs(H.A) do a, b = a + abs(o.cmd or 0) * o.max, b + o.max end; return b > 0 and a / b or 0 end      -- (for the screen)
function V.reads(fns) if not V.on and M.phase ~= "PARKED" and HS.n % 20 ~= 0 then HS.n = HS.n + 1; return end; H.reads(fns); local p = X.pending; X.pending = {}; for i = 1, #p do fns[#fns + 1] = p[i] end end
function V.step(control)
  local ok, e = pcall(V.hand); if not ok then V.err(e) end
  if not V.on then
    local p = V.near(); if p then V.land(p) else V.slow(); if not V.on then return control() end end end
  X.go = V.on == "GO" or nil
  M.phase = "VERT"; M.ap = true; sense(V.p and V.p.elev, V.power())
  ok, e = pcall(H.frame); if not ok then V.err(e) end
  ok, e = pcall(V.next); if not ok then V.err(e) end      -- (whatever goes wrong there: the hover core goes on holding it up)
end
function V.err(e) if H.lastErr ~= e then H.lastErr = e; msg("CTRL ERR " .. tostring(e)) end end
function V.next()
  local b = (V.on == "IN" or V.on == "DOWN" or V.on == "UP") and S.ra < 8 and 1 or 0; if b ~= V.brk then V.brk = b; U.brk(b) end      -- (it must not roll away while the engines still carry a part of it)
  V.say(); FR.resumeTick(); U.surf("pitch", 0); U.surf("roll", 0); U.surf("yaw", 0)
  local on, ph = V.on, HM.phase
  if ph == "PARKED" then
    if on == "UP" or on == "TURN" or on == "GO" or HM.refused then V.on = nil; V.park(HM.refused or HM.msg) else V.down() end; return end
  if ph ~= "AIR" then return end
  V.snk = max(-S.vs, (V.snk or 0) - 3 * S.dt)
  if (on == "IN" or on == "DOWN") and HM.leg == "DESCEND" and abs(S.vs) < 0.25 and (FR.wow.raw == true or X.anyDead) then      -- it is told to sink and does not: it stands (with a dead engine it leaned, rolled on over the ground and never knew)
    V.sN = (V.sN or 0) + S.dt; if V.sN > 1.5 then V.sN = nil; H.touchdown(); return end
  else V.sN = nil end
  if (on == "IN" or on == "DOWN") and HM.leg == "DESCEND" and abs(S.vs) < 0.4 then V.lN2 = (V.lN2 or 0) + S.dt; if V.lN2 > 5 then V.lN2 = nil; H.touchdown(); return end else V.lN2 = nil end      -- (the same without any sign of the ground: five seconds of no sinking)
  if on == "UP" and V.byHand and S.y > HM.y0 + 3 then V.byHand = nil; H.manOn(); V.on = "MAN"; return end
  if on == "DOWN" and HM.leg == "CRUISE" and S.gs < 2 and HM.land and HM.land.free then V.sT = V.sT or S.clk; if S.clk - V.sT > 15 then V.sT = nil; HM.tx, HM.tz = S.x, S.z; HM.leg = "DESCEND" end else V.sT = nil end      -- it may land anywhere and stands still beside the spot (an engine is dead and nobody noticed): down here
  if on ~= "UP" then V.uT = nil else V.uT = V.uT or S.clk end
  if on == "UP" and S.clk - V.uT > 25 then V.uT = nil; msg("IT DOES NOT CLIMB: LANDING"); V.back()      -- (an engine died while it still stood half on its wheels: the hover core cannot tell)
  elseif on == "UP" and S.y < HM.y0 + V.high() - 2 then HM.hy = max(HM.hy or 0, HM.y0 + V.high())
  elseif on == "UP" then V.on = "TURN"; HM.mode = "HOLD"; HM.hh = V.way(); V.tT = S.clk
  elseif on == "TURN" then HM.hh = V.way(); if abs(wrap(HM.hh - S.hdg)) < 6 or S.clk - V.tT > 25 then V.on = "GO"; V.crs = HM.hh; HM.mode = "VEL"; HM.vh = V.crs; HM.vsel = V.vGo() * 1.1; HM.hy = S.y; V.tT = S.clk; V.y0 = S.y; V.lN = nil; msg("ON TO THE WINGS") end
  elseif on == "GO" and HM.mode ~= "VEL" or on ~= "GO" and HM.mode == "MAN" and on ~= "MAN" then V.on = HM.mode == "MAN" and "MAN" or "DOWN"; M.auto = false      -- (an engine stopped: the hover core lands; or the pilot has taken it)
  elseif on == "IN" and HM.tname ~= V.dest then V.on = "DOWN"; V.p = nil; M.auto = false      -- (an engine stopped: the hover core has picked its own place to land)
  elseif on == "IN" and PLAN.dest ~= V.dest and HM.leg ~= "DESCEND" then V.away("ANOTHER DESTINATION")
  elseif on == "HOLD" then if V.stp and S.gs < 9 then V.stp = nil; HM.hx, HM.hz = S.x + HS.vx * 1.2, S.z + HS.vz * 1.2 end      -- (slow enough: here, not where it might have stopped at the latest)
  elseif on == "MAN" then
    if HM.mode ~= "MAN" then V.on = HM.mode == "GOTO" and "DOWN" or "HOLD" else HM.man.top = V.vGo() * 1.1; local own = X.got[6] - X.pa[6]; V.own = own; if S.V >= V.vGo() and own < 0.25 * HS.grav and S.vs > -1.5 then V.n = (V.n or 0) + 1 else V.n = 0 end; if V.n >= 8 then V.wings(own); FR.manual(true) end end
  elseif on == "GO" then
    HM.hy = max(HM.hy, min(V.y0 + (S.clk - V.tT) * 1.5, V.y0 + 25)); V.limits(); HM.vsel = V.vGo() * 1.1
    local own = X.got[6] - X.pa[6]; V.own = own      -- what the engines still carry (m/s2)
    V.learn(own)
    if S.V >= V.vGo() and own < 0.25 * HS.grav and S.vs > -1.5 then V.n = (V.n or 0) + 1 else V.n = 0 end
    if V.n >= 8 then V.wings(own); return end
    if S.V > (V.vb or 0) + 1 then V.vb, V.vbT = S.V, S.clk elseif S.clk - max(V.vbT or 0, V.tT) > 45 then V.vb = nil; msg("NOT FAST ENOUGH FOR THE WINGS: LANDING"); V.back() end      -- (an engine that pushes has stopped, or they are too weak)
  end
end
function V.back()      -- down again: where it took off, if that is near, else here
  local h = V.home; if h and (h.x - S.x) ^ 2 + (h.z - S.z) ^ 2 > 1500 ^ 2 then h = nil end
  V.on = "DOWN"; V.p = nil; M.auto = false; H.goTo(h and h.x or S.x, h and h.z or S.z, { free = true, guess = h and h.y or sense() }, nil, "HERE")
end
function V.away(why)      -- no landing: climb and back onto the wings
  if HM.phase ~= "AIR" then return "NOT NOW" end
  V.p = nil; HM.land = nil; HM.mode = "HOLD"; HM.hx, HM.hz = S.x, S.z; HM.hy = S.y + 10; HM.hh = S.hdg; V.on = "TURN"; V.tT = S.clk; if why then msg(why .. ": CLIMBING AWAY") end
end
function V.stop()      -- from the wings into the hover, here
  if V.on then HM.route.on = nil; if HM.phase == "AIR" then H.holdHere(S.y); V.on = "HOLD"; V.p = nil; M.auto = false; msg("HOVERING") end; return end
  if S.onGround or M.phase ~= "AIR" and M.phase ~= "APPROACH" and M.phase ~= "FLARE" then return "ONLY IN THE AIR" end
  local by = not M.ap; V.limits(); V.enter(); local b, h = V.brake(), rad(S.trk or S.hdg); HM.hx, HM.hz = S.x + b * sin(h), S.z - b * cos(h); V.stp = true; V.on = "HOLD"; M.phase = "VERT"; M.lat, M.vert, M.athr = "VERT", "HOLD", "OFF"; M.auto = false; msg("HOVERING"); if by then H.manOn(); V.on = "MAN" end
end
function V.cmd(c, a)
  if c == "vto" then local w = a[2]; if w == "up" or w == "roll" or w == "auto" then FR.set.vto = w ~= "auto" and w or nil; U.save("/apset.txt", FR.set) end; msg("TAKEOFF: " .. (({ up = "ALWAYS STRAIGHT UP", roll = "ALWAYS ON THE RUNWAY" })[FR.set.vto or ""] or "RUNWAY IF IT IS ON ONE, ELSE STRAIGHT UP")); return true
  elseif c == "pad" and a[2] then      -- pad NAME (here) | pad NAME X Z Y | pad NAME del
    local n = a[2]:upper(); if a[3] == "del" then if V.pad(n) then APT[n] = nil; F.api.saveApts(); msg(n .. " DELETED") else msg("NO PAD " .. n) end; return true end
    local x, z, y = tonumber(a[3]), tonumber(a[4]), tonumber(a[5]); if x and not (z and y) then msg("PAD NAME X Z Y"); return true end
    if not x and not S.onGround then msg("STAND ON IT, OR PAD NAME X Z Y"); return true end
    local id, e = V.add(n, x or S.x, z or S.z, y or sense(), not x and S.hdg or nil); msg(id and "PAD " .. id .. " SAVED" or e); return true
  elseif c == "hover" then local e = V.stop(); if e then msg(e) end; return true end
  if not V.on then return end
  if c == "ga" then local e = V.away("GO AROUND"); if e then msg(e) end; return true
  elseif c == "auto" or c == "to" or c == "takeoff" then if V.on == "HOLD" or V.on == "MAN" or V.on == "DOWN" then if HM.phase == "AIR" then M.auto = c == "auto" and (PLAN.dest or #PLAN.wps > 0) and true or false; HM.mode = "HOLD"; HM.land = nil; H.holdHere(S.y + 3); V.on = "TURN"; V.tT = S.clk end end; return true
  elseif c == "land" and not a[2] or c == "landhere" then if HM.phase == "AIR" then H.goTo(S.x, S.z, { free = true, guess = sense() }, nil, "HERE"); V.on = "DOWN"; M.auto = false; msg("LANDING HERE") end; return true
  elseif c == "man" then if a[2] == "off" then H.holdHere(S.y); V.on = "HOLD" else H.manOn(); V.on = "MAN"; M.auto = false end; return true end
end
function V.learn(own)      -- never flown: what do the wings carry? All the weight, and what lifts it faster and faster, less what the engines carry; the newer the more it counts, over about 6 seconds (single seconds say something else at every angle, and the speed it has to reach jumped up and down with them)
  local vz = V.vz; V.vz = S.vs; if not (FR.first or V.lrn) or not vz then return end
  local x = max(S.press, 0.3) * S.V * (CFG.liftA + CFG.liftB * sin(rad(S.alpha))); local l = S.grav + (S.vs - vz) / max(S.dt, 0.05) - own
  if S.V < 0.6 * X.Vs or x <= 0 or abs(S.q) > 6 then return end
  local q, k = V.lN or { 0, 0, 0 }, max(0.8, 1 - S.dt / 6); V.lN = q; q[1], q[2], q[3] = q[1] + 1, q[2] * k + l * S.mass, q[3] * k + x
  if q[1] >= 20 then q[1] = 0; if q[2] > 0 then V.N0 = V.N0 or F.api.LEARN.NP and F.api.LEARN.NP[12] or q[2] / q[3]; FR.setLift(max(min(q[2] / q[3], 1.7 * V.N0), 0.6 * V.N0)); V.known = true; V.limits(); HM.vsel = V.vGo() * 1.1 end end
end
function V.wings(own)      -- the wings carry it: the plane goes on
  V.on = nil; V.n = 0
  if FR.first or V.lrn then FR.first, V.lrn = nil, nil; FR.vLO = S.V end
  HM.land = nil; HM.mode = "HOLD"; if HS.n % 100 == 0 then HS.n = HS.n + 1 end
  for _, o in ipairs(H.A) do for _, t in ipairs(o.tl) do t.cmd = clamp(0, t.lo, t.hi) end; if o.dir[1] > 0.7 and o.out then o.out.last = 0 end end      -- (the engines that push now belong to the plane: no "off" for them)
  HM.phase = "PARKED"; H.commit(true); H.saveState(); V.fly()
end
-- ---------------------------------------------------------------- by hand ---
-- MANUAL on, standing, thrust off: hold S and it lifts straight off. In the hover S / W up and down, A / D turn, R / F faster and slower, SPACE stop. Fast enough it is on its wings, and flown like a plane
function V.hand()
  local o; local d = FR.keysNow(); for n in pairs(H.MKEY) do if d[keys[n]] then o = o or {}; o[n] = true end end; H.tw = o or {}
  if V.on or not (FR.mn and o and o.s and S.onGround and S.V < 1 and (M.thrMan or 0) < 0.05 and (M.phase == "PARKED" or M.phase == "MANUAL")) or FR.set.vto == "roll" then V.hs = nil; return end
  V.hs = V.hs or S.clk; if S.clk - V.hs < 1 then return end
  V.hs = nil; local e = V.takeoff(true); if e then msg(e); V.hs = S.clk + 5 else V.byHand = true end
end
-- ---------------------------------------------------------------- screens (EASY). k: the drawing tools of mcdu.lua ---
local SAY = { UP = "GOING UP", TURN = "TURNING", GO = "ON TO THE WINGS", IN = "LANDING", DOWN = "LANDING", HOLD = "HOVERING", MAN = "YOU ARE FLYING" }
function V.word() return V.on and (SAY[V.on] .. (V.on == "IN" and " AT " .. tostring(V.dest) or "")) or nil end
local function fly(t, k)
  local tx, c = k.tx, colors; tx(t, 2, 3, V.word():sub(1, 24), c.cyan, c.black)
  tx(t, 2, 5, "HEIGHT", c.lightGray, c.black); tx(t, 10, 5, fmt("%d m", floor(max(S.ra, 0) + 0.5)), c.white)
  tx(t, 2, 6, "SPEED", c.lightGray); tx(t, 10, 6, fmt("%d m/s", floor(S.V + 0.5)), c.white)
  if V.on == "GO" or V.on == "MAN" then k.bar(t, 2, 7, 24, S.V / max(V.vGo(), 1), c.lime, c.gray); tx(t, 2, 8, fmt("wings carry it at %d m/s", floor(V.vGo() + 0.5)), c.lightGray, c.black)
  elseif V.on == "IN" and V.p then tx(t, 2, 7, "PAD", c.lightGray); tx(t, 10, 7, fmt("%d m away", floor(sqrt((V.p.x - S.x) ^ 2 + (V.p.z - S.z) ^ 2) + 0.5)), c.white) end
  tx(t, 2, 10, "LIFT", c.lightGray, c.black); k.bar(t, 10, 10, 16, V.power(), V.power() > 0.92 and c.orange or c.lime, c.gray)
  if #(H.deadList or {}) > 0 then tx(t, 2, 11, ("! ENGINE " .. H.deadList[1] .. " STOPPED"):sub(1, 24), c.red, c.black) end
  if V.on == "MAN" then tx(t, 2, 12, "S/W", c.orange, c.black); tx(t, 6, 12, "up / down", c.white); tx(t, 2, 13, "A/D", c.orange); tx(t, 6, 13, "turn", c.white); tx(t, 2, 14, "R/F", c.orange); tx(t, 6, 14, "faster / slower", c.white); tx(t, 2, 15, "SPACE", c.orange); tx(t, 8, 15, "stop", c.white) end
  local w, b = V.on, {}
  local function cmd(s, say) return function() F.cmd(s); return say end end
  if HM.phase ~= "AIR" then tx(t, 2, 13, HM.phase == "TUNE" and "First flight: it moves" or "", c.lightGray, c.black); tx(t, 2, 14, HM.phase == "TUNE" and "a little to learn itself." or "", c.lightGray); return end
  if w == "IN" then b[1] = { k.EZ.vA and S.clk - k.EZ.vA < 8 and "TAP AGAIN" or "GO AROUND", c.brown, nil, function() if k.arm("vga") then F.cmd("ga"); return "CLIMBS AND TRIES AGAIN" end; return "NO LANDING? TAP AGAIN" end } end
  if w ~= "HOLD" and w ~= "MAN" then b[#b + 1] = { "HOVER", c.purple, c.black, cmd("hover", "IT STANDS STILL IN THE AIR") } end
  if w == "HOLD" or w == "MAN" or w == "DOWN" then b[#b + 1] = { "FLY ON", c.green, nil, cmd(PLAN.dest and "auto" or "to") } end
  if w ~= "IN" and w ~= "DOWN" then b[#b + 1] = { "LAND HERE", c.blue, nil, function() if k.arm("vlh") then F.cmd("land"); return end; return "STRAIGHT DOWN HERE? TAP AGAIN" end } end
  if FR.hands() then b[#b + 1] = { w == "MAN" and "MANUAL ON" or "MANUAL", w == "MAN" and c.green or c.gray, nil, cmd(w == "MAN" and "man off" or "man") } end
  k.bottom(t, b)
end
local function form(t, k)      -- a landing pad: EZ.vp = { apt, id }
  local E, tx, c = k.EZ, k.tx, colors; local q = E.vp; local r = q.id and APT[q.id]; if q.id and not r then E.scr = q.back; return end
  if not q.f then
    q.f = { name = q.apt or "", x = "", z = "", y = "", focus = q.apt and "x" or "name", scr = "vpad" }; local f = q.f
    if r then f.x, f.z, f.y = tostring(r.x), tostring(r.z), tostring(floor(r.elev + 0.5)); q.hdg = r.hdg
    elseif S.onGround then f.x, f.z, f.y = tostring(floor(S.x + 0.5)), tostring(floor(S.z + 0.5)), tostring(floor((sense() or S.y - CFG.gearOffset) + 0.5)) end
  end
  local f = q.f; E.extF = f
  tx(t, 2, 3, r and "PAD " .. q.id or "NEW LANDING PAD", c.cyan, c.black)
  tx(t, 2, 5, "Airport", c.lightGray); if r or q.apt then tx(t, 11, 5, q.apt or r.apt, c.white) else E.fld(t, f, "name", 11, 5, 8) end
  tx(t, 2, 7, "Middle X", c.lightGray, c.black); E.fld(t, f, "x", 11, 7, 8); tx(t, 2, 8, "       Z", c.lightGray, c.black); E.fld(t, f, "z", 11, 8, 8)
  tx(t, 2, 10, "Ground Y", c.lightGray, c.black); E.fld(t, f, "y", 11, 10, 8); tx(t, 20, 10, "(F3)", c.lightGray, c.black)
  tx(t, 2, 12, "Nose to", c.lightGray, c.black); k.btn(t, 11, 12, 25, 12, q.hdg and fmt("%03d", q.hdg % 360) or "ANY WAY", c.blue, c.white, function() local h = q.hdg and q.hdg + 45 or 0; q.hdg = h < 360 and h or nil end)
  if S.onGround then k.btn(t, 2, 14, 25, 14, "WHERE IT STANDS NOW", c.gray, c.white, function() f.x, f.z, f.y = tostring(floor(S.x + 0.5)), tostring(floor(S.z + 0.5)), tostring(floor((sense() or S.y - CFG.gearOffset) + 0.5)) end) end
  local function close() E.extF, E.vp = nil, nil; E.scr = q.back end
  local b = { { "BACK", c.gray, nil, close } }
  if r then b[2] = { "DELETE", c.red, nil, function()
      if PLAN.dest == q.id and M.phase ~= "PARKED" then return "YOU ARE FLYING THERE - PICK ANOTHER ONE FIRST" end
      if not k.arm("vpd") then return "DELETE PAD " .. q.id .. "? TAP AGAIN" end
      if PLAN.dest == q.id then PLAN.dest = nil; F.api.savePlan() end; APT[q.id] = nil; F.api.saveApts(); close(); return "PAD DELETED" end } end
  b[#b + 1] = { "SAVE", c.green, nil, function()
    local x, z, y = tonumber(f.x), tonumber(f.z), tonumber(f.y); local n = q.apt or r and r.apt or f.name
    if not n:match("^%w+$") or #n > 6 then return "GIVE THE AIRPORT A NAME (UP TO 6 LETTERS)" end
    if not (x and z) then return "TYPE X AND Z OF THE MIDDLE" end; if not y then f.focus = "y"; return "TYPE THE GROUND Y THERE (F3)" end
    if r then r.x, r.z, r.elev, r.hdg = x, z, y, q.hdg; F.api.saveApts(); if PLAN.dest == q.id then F.api.replan() end; close(); return "SAVED PAD" end
    for i, p in pairs(APT) do if p.pad and (p.x - x) ^ 2 + (p.z - z) ^ 2 < 25 then return "PAD " .. i .. " IS THERE ALREADY" end end
    local id, e = V.add(n, x, z, y, q.hdg); if not id then return e end; close(); E.aptN = n; return "SAVED PAD " .. id end }
  k.bottom(t, b)
end
local function way(t, k)      -- how it takes off and what HOLD does
  local tx, c, E = k.tx, colors, k.EZ; tx(t, 2, 3, "TAKEOFF", c.cyan, c.black)
  for i, q in ipairs({ { nil, "AUTO", "runway if it is on one," , "else straight up" }, { "up", "STRAIGHT UP", "always, no runway", "needed" }, { "roll", "ON THE RUNWAY", "always like a plane,", "saves fuel" } }) do
    local y = 1 + i * 4; local on = FR.set.vto == q[1]; k.btn(t, 2, y, 25, y, q[2], on and c.green or c.gray, c.white, function() F.cmd("vto " .. (q[1] or "auto")); E.scr = nil; return tostring(M.msg) end)
    tx(t, 3, y + 1, q[3], c.lightGray, c.black); tx(t, 3, y + 2, q[4], c.lightGray) end
  k.bottom(t, { { "BACK", c.gray, nil, function() E.scr = nil end } })
end
local function stay(t, k)
  local tx, c, E = k.tx, colors, k.EZ; tx(t, 2, 3, "WAIT HERE", c.cyan, c.black)
  k.btn(t, 2, 5, 25, 6, "FLY CIRCLES", c.purple, c.black, function() E.scr = nil; F.cmd("hold here ask"); return tostring(M.msg) end); tx(t, 2, 7, "on the wings", c.lightGray, c.black)
  k.btn(t, 2, 10, 25, 11, "HOVER", c.purple, c.black, function() E.scr = nil; F.cmd("hover"); return tostring(M.msg) end); tx(t, 2, 12, "stands still in the air,", c.lightGray, c.black); tx(t, 2, 13, "needs much more fuel", c.lightGray)
  k.bottom(t, { { "BACK", c.gray, nil, function() E.scr = nil end } })
end
function V.page(t, k, scr, tab)      -- true: this page was drawn here
  if scr == "vpad" and k.EZ.vp then form(t, k) elseif scr == "vto" then way(t, k) elseif scr == "vhold" then stay(t, k) elseif V.on and not scr and tab == "fly" then fly(t, k) else return false end
  return true
end
return V
