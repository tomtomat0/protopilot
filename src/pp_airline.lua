-- AIRLINE: the aircraft flies a line by itself, again and again: A > B > C > A, with stops for boarding or cargo.
-- An add-on of Protopilot (/pp_airline.lua). It never touches controls or thrust: every flight is the usual "dest" + "auto", every check is the one the
-- flight computer has for further landings (FR.legWhy: self-test, runway ahead, fuel, hills, vetoes of the other add-ons), and it never says "go anyway".
-- /airline.txt: { stops = { { a = airport, w = "t" | "r" | "go", s = seconds, side = redstone side, turn = compass bearing of the free side } }, rep = rounds
-- (0 = for ever), out = side of the door signal, pulse, tw/tl = metres a turn round takes aside / along, run = the rotation }, written at changes only.
-- run.st: "stop" stands at stop run.at (0 = somewhere else) and goes to run.to | "fly" on the way to run.to | "wait" paused, run.why | "end" all rounds flown
local m = { title = "AIRLINE" }
local FILE, SIDES = "/airline.txt", { "left", "right", "front", "back", "top", "bottom" }
local TIMES, REPS, COMP = { 30, 60, 120, 180, 300, 600, 900, 1200, 1800, 2700, 3600 }, { 0, 1, 2, 3, 5, 10, 20, 50 }, { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
local F, S, M, PLAN, FR, AP, API
local A = { stops = {}, rep = 0 }
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local boot, lastT, cd, roll, held, hands, retry, chkT, chkW, outNow, pulseT, fixed, stillT, seen, rto      -- of this run of the program only
local ui = { i = 1 }

local function now() return os.epoch("utc") / 1000 end
local function wrap(d) return (d + 180) % 360 - 180 end
local function mmss(s) s = max(0, floor(s + 0.5)); return ("%d:%02d"):format(floor(s / 60), s % 60) end
local function say(s, warn) API.msg("AIRLINE" .. (warn and "! " or ": ") .. s) end
local function save()
  pcall(function()
    local f = fs.open(FILE .. ".tmp", "w"); f.write(textutils.serialize(A)); f.close()
    if fs.exists(FILE) then fs.delete(FILE) end; fs.move(FILE .. ".tmp", FILE)
  end)
end
local function load_()
  for _, p in ipairs({ FILE, FILE .. ".tmp" }) do
    local ok, t = pcall(function() local f = fs.open(p, "r"); local s = f.readAll(); f.close(); return textutils.unserialize(s) end)
    if ok and type(t) == "table" and type(t.stops) == "table" then
      local l = {}; for _, s in ipairs(t.stops) do if type(s) == "table" and type(s.a) == "string" then s.w = (s.w == "r" and s.side or s.w == "go") and s.w or "t"; s.s = tonumber(s.s) or 60; l[#l + 1] = s end end
      t.stops, t.rep = l, tonumber(t.rep) or 0
      local r = t.run; if type(r) ~= "table" or not l[r.to or 0] or #l < 2 or r.at ~= 0 and not l[r.at or -1] then t.run = nil end
      A = t; return
    end
  end
end

-- ===== the line =====
local function len() local n = #A.stops; if n > 2 and A.stops[n].a == A.stops[1].a then n = n - 1 end; return n end      -- (A B C A typed out: the last one is the first one)
local function nextOf(i) return i % len() + 1 end
local function no(i) return "PP" .. 100 + (i > 0 and i or len()) end      -- one number for each leg, as in a timetable
local function here()      -- the airport it stands at
  local id = FR.rwyUnder(40, 181); if id then return FR.aptOf(id) end
  local b, bd; for k, r in pairs(AP) do if not r.tmp then local d = (r.x - S.x) ^ 2 + (r.z - S.z) ^ 2; if d < 2.25e6 and (not bd or d < bd) then b, bd = FR.aptOf(k), d end end end
  return b
end
local function kg() return FR.st.kg and FR.st.kg[2] or S.mass end
local function setDest(keep)      -- the next stop becomes the destination, as if it had been picked on the screen
  local R = A.run; local a = A.stops[R.to].a
  if FR.lg and FR.lg.left then F.cmd("leg stop") end; if PLAN.legs then F.cmd("leg clr") end
  if keep and FR.aptOf(PLAN.dest) == a then return end
  local id = FR.bestRwy(a); if not id then return end
  local r = AP[id]; if #PLAN.wps > 0 then F.cmd("wp clr") end
  F.cmd("dest " .. id); F.cmd("crz " .. FR.autoCrz(math.sqrt((r.x - S.x) ^ 2 + (r.z - S.z) ^ 2), r))
end
local function atStop(at, secs, keep)      -- it stands: boarding begins
  local R, t = A.run, now(); local s = A.stops[at]
  R.st, R.at, R.to, R.why, R.go, R.sig, R.open, R.turns = "stop", at, at > 0 and nextOf(at) or R.to, nil, nil, nil, nil, nil
  R.t0, R.due = t, t + max(30, secs or s and s.w == "t" and s.s or 30); R.sch = nil
  cd, roll, held, retry, chkT, R.try = nil, nil, nil, nil, nil, nil; setDest(keep); save()
end
local function pause(why, at)
  local R = A.run; R.st, R.why, R.at, R.pz = "wait", why, at or R.at, nil; cd, roll, held = nil, nil, nil; save(); say("PAUSED: " .. why, true)
end

local function input(s) local ok, v = pcall(redstone.getInput, s.side); return ok and v end

-- ===== may it leave? =====
local function fuel()      -- seconds the fuel lasts, seconds it must last: the flight and a fifth, and five minutes (less than that is FUEL LOW in the air)
  local tot, burn, id, U, n, lo = FR.fuelAll(), FR.fuelB() or A.bk == FR.fuelKey() and A.burn, PLAN.dest, F.FUEL, #(F.CFG.engines or {}), nil
  local k = FR.fuelKey(); if not (tot and burn and burn > 0 and AP[id]) or API.LEARN.fed and (API.LEARN.bk or "own") == k and not (FR.ft and FR.ft.b) then return end      -- (fed: the tanks are filled up in flight)
  if k ~= "own" then return tot / burn, 1.2 * FR.timeTo(FR.wayTo(id)) + 300 end
  for i = 1, n do local e = U.e[i]; if e then lo = min(lo or e, e) end end      -- each engine has a tank of its own: the emptiest one counts, not the sum (one ran dry with 15000 mB in the other)
  return min(tot, lo and n * lo + (U.tanks and #U.tanks > 0 and U.total or 0) or tot) / burn, 1.2 * FR.timeTo(FR.wayTo(id)) + 300
end
local function touched() return next(FR.keysNow()) and "HANDS ON THE CONTROLS" or (API.LV and (API.LV.state or 0) > 0) and "THRUST LEVER IS NOT AT ZERO" or nil end
-- metres of runway it wants. Another aircraft has learned that from a few takeoffs only: some more, for nobody is looking (with 409 m ahead and 352 needed the takeoff was called off)
local function need() local n = API.toNeedMin(); return floor(n + (F.CFG.profile and min(n / 4, 100) or 0)) end
local function check()
  local R = A.run; local a = A.stops[R.to].a
  local w = touched(); if w then return w end
  if not AP[PLAN.dest] then return "NO RUNWAY AT " .. a end
  local have, want = fuel(); if have and have < want then return ("REFUEL NEEDED: HAS %d MIN, NEEDS %d"):format(floor(FR.rt(have) / 60), math.ceil(FR.rt(want) / 60)) end
  w = FR.legWhy(); local _, _, rem = FR.rwyUnder(15, 15)
  if not w and rem and rem < need() then w = "RUNWAY AHEAD TOO SHORT" end
  if w then
    if w:find("^FUEL") or w:find("HAS NO FUEL") then return "REFUEL NEEDED: " .. w end
    if w:find("^RUNWAY AHEAD TOO") then return ("RUNWAY AHEAD TOO SHORT: %d m, NEEDS %d m"):format(floor(rem or 0), need()) end
    if w:find("NOT KNOWN$") and R.turns then return "THE TURN WAS NOT FINISHED: ROLL IT ONTO THE RUNWAY" end
    return w
  end
  local k = kg(); if R.kg and k and FR.st.kg and (k / R.kg > 1.03 or k / R.kg < 0.985) then return "PLANE WAS CHANGED" end      -- something broke off in the landing (the self-test keeps the weight of now)
end
-- The runway ahead will not do: true = turning round once or twice may help. Only where the player has said which side is free. What a turn takes is not
-- known before the first one: then the least it can be, and after the first one it looks again
local function room(two)      -- enough runway after turning once (two: after turning, rolling back and turning again)?
  local id, rw, rem = FR.rwyUnder(15, 15); if not (rw and rw.len) then return end
  local lost, nd, o = A.tl or 100, need() + 15, FR.oppRwy(id); o = o and AP[o].app
  if two then return rw.len - lost - (A.tw or 40) / 2 - 20 >= nd end
  return rw.len - rem - lost >= nd and not (o and o.noTo)
end
local function turns(w)
  local s = A.stops[A.run.at]; if not (s and s.turn) or (A.run.turns or 0) >= 2 then return end
  if w:find("^RUNWAY AHEAD TOO") then return room() or room(true) end
  return (w:find("^NO TAKEOFF ALLOWED") or w:find("^THE HILL AHEAD")) and room()
end
local function lat(rw) local c = math.rad(rw.crs); return (S.x - rw.x) * math.cos(c) + (S.z - rw.z) * math.sin(c) end
local function turn()
  local b = A.stops[A.run.at].turn; F.cmd("drive go"); if not FR.drv then return end
  F.cmd("drive " .. (wrap(b - S.hdg) > 0 and 1 or -1)); F.cmd("drive turn")
  roll.st, roll.t, roll.go, roll.x, roll.z, roll.w, roll.c = "turn", now(), now(), S.x, S.z, 0, math.rad(S.hdg)
end
local function rollTick(t)
  local R, D, q = A.run, FR.drv, roll      -- (the thrust lever shows the thrust of the rolling, it says nothing here; a hand on it ends the drive)
  if next(FR.keysNow()) then hands = t; F.cmd("drive stop"); roll = nil; R.turns = 9; save(); return end
  if t - q.t > 400 then F.cmd("drive stop"); roll = nil; return end
  if D and t - q.go > 15 then q.go = t; F.cmd("drive go") end      -- (it stops by itself after 30 s)
  if q.st == "turn" then
    q.w = max(q.w, abs(lat(q.rw))); if D and (D.turn or D.line) then return end
    if FR.rwyUnder(15, 15) then A.tw, A.tl = floor(q.w + 0.5), floor(max(20, (q.x - S.x) * math.sin(q.c) - (q.z - S.z) * math.cos(q.c)) + 0.5) end      -- what this aircraft needs, for the next time
    -- lined up the other way: is that enough? Else back to the beginning and once more
    local id, rw, rem = FR.rwyUnder(15, 15); local ap = id and AP[id].app
    if D and not q.two and rem and (rem < need() + 15 or ap and ap.noTo) and rw.len - (A.tl or 100) - (A.tw or 40) / 2 - 20 >= need() + 15 then q.two, q.st, q.go = true, "back", 0 else q.st = "stop" end
  elseif q.st == "back" then
    local _, rw, rem = FR.rwyUnder(60, 30); if not D then roll = nil; return end
    if not rem or rem <= max((A.tw or 190) / 2 + 20, rw.len - (A.tl or 320) - 1.3 * need()) then turn() end
  elseif M.phase == "PARKED" and S.V < 0.2 then roll = nil; R.due = max(R.due, t + 30); save() end
end

-- ===== the signal for doors and cargo loaders =====
local function out(on) if A.out and outNow ~= on then outNow = on; pcall(redstone.setOutput, A.out, on) end end
local function doors(open)      -- steady: on while it boards. pulse: one short signal when it opens, one when it closes
  local R = A.run
  if A.pulse then if R and open ~= (R.open or false) then R.open = open or nil; pulseT = now() + 1; save() end; out(pulseT ~= nil and now() < pulseT)
  else out(open) end
end

-- ===== standing, flying =====
local function depart(t)
  local R = A.run; local d = R.sch and max(0, t - R.sch) or 0; if d < 5 then d = 0 end
  R.f = FR.fuelAll(); R.st, R.from, R.t1, R.kg, R.dl, R.dt, R.dw = "fly", FR.aptOf(FR.rwyUnder(40, 40)) or "", t, kg(), d, (R.dt or 0) + d, d > 0 and R.dw or nil
  R.air, R.no, R.hand, R.sink, R.side = nil, nil, nil, nil, nil; cd, held, seen, rto = nil, nil, nil, nil; save()
end
local function standTick(t, gap)
  local R = A.run; local s, a = A.stops[R.at], A.stops[R.to].a
  if not S.onGround or M.phase == "TAKEOFF" then      -- somebody tapped TAKE OFF
    if FR.aptOf(PLAN.dest) == a then depart(t) else pause("YOU FLEW SOMEWHERE ELSE") end; return end
  if gap > 3 then R.due = R.due + gap end      -- the game stood still: so did the clock
  if roll then doors(false); return rollTick(t) end
  if M.phase ~= "PARKED" or S.V > 0.5 then held, cd = M.phase == "CHECK" and "CONTROLS CHECK" or "THE PLANE IS MOVING", nil; R.due = max(R.due, t + 15); doors(false); return end
  if PLAN.dest and AP[PLAN.dest] and FR.aptOf(PLAN.dest) ~= a then return pause("YOU PICKED " .. FR.aptOf(PLAN.dest)) end
  if #FR.legs() > 0 then return pause("YOU ADDED FURTHER LANDINGS") end
  if touched() then hands = t end
  if s and s.w == "r" and not R.sig and input(s) then R.sig = true; save() end
  if not chkT or t >= chkT or cd then chkT = t + 2; chkW = check() end
  local w, tn = chkW, nil; if w and t > R.t0 + 4 and not cd then tn = turns(w); if not tn and s and s.turn and w:find("TOO SHORT") then w = w .. ". TURNING ROUND DOES NOT HELP" end end
  -- (a little later than the landing, when the plane stands and knows its parts: turning round comes before the doors open)
  if tn then doors(false); local _, rw = FR.rwyUnder(15, 15); roll = { rw = rw, t = t }; R.turns = (R.turns or 0) + 1; save(); say("TURNING ROUND ON THE RUNWAY", true); turn(); if not FR.drv then roll = nil end; return end
  local met = R.go or (not s or s.w == "t") and t >= R.due - 10 or s and s.w == "r" and R.sig
  if hands and t - hands < 10 then w = w or "HANDS ON THE CONTROLS" end
  if retry and t < retry then w = w or held end
  if met and not R.sch then R.sch = (R.go or R.sig) and t + 10 or max(R.due, t) end      -- the time it should leave by the timetable
  held = w; if w and met then R.dw = w end
  if not met or w then
    if cd then cd = nil; say("NOT YET: " .. w, true) end
    doors(true); return
  end
  if not cd then cd = max(t + 10, (R.go or s and s.w ~= "t") and 0 or R.due); say(("%s TO %s TAKES OFF IN %d SECONDS"):format(no(R.at), a, floor(cd - t + 0.5)), true) end
  if gap > 3 then cd = max(cd, t + 10) end
  doors(cd - t > 5)
  if t < cd then return end
  cd = nil; F.cmd("auto")
  if M.phase == "TAKEOFF" then return depart(t) end
  R.try = (R.try or 0) + 1; retry = t + min(30 * 2 ^ (R.try - 1), 300); held = tostring(M.msg):gsub(" *%(?AGAIN.*$", ""); R.dw = held; say("NOT YET: " .. held, true)      -- refused after all: later, and later still
end
local function arrived(t)
  local R, T, h = A.run, FR.last, here(); local want = A.stops[R.to].a; local why
  local sink, side = T and T.sink or R.sink or seen, max(T and T.side or R.side or 0, FR.roX or 0); local at = R.to
  if h ~= want then
    why = h and "LANDED AT " .. h .. ", NOT AT " .. want or "LANDED OUTSIDE AN AIRPORT"
    at = 0; for i = 1, len() do local k = (R.to + i - 2) % len() + 1; if h and at == 0 and A.stops[k].a == h then at = k end end
  end
  if R.no then why = R.no .. (why and ". " .. why or "") elseif why then elseif R.hand then why = "YOU LANDED IT YOURSELF" elseif not sink and not (boot and R.t1 < boot) then why = "THE LANDING WAS NOT MEASURED"      -- (it touched down while the computer was off: then the self-test and the weight have to say that all is well)
  elseif (sink or 0) >= 3 then why = "HARD LANDING: CHECK THE PLANE" elseif side > 12 then why = "LANDED FAR FROM THE MIDDLE" end
  local f = FR.fuelAll(); if f and R.f and R.f > f and t > R.t1 then A.burn, A.bk = (R.f - f) / (t - R.t1), FR.fuelKey() end      -- (used when the flight computer has learned none: flights of a minute)
  R.n = (R.n or 0) + 1; if at == R.i0 and h == want then if R.pos then R.pos = nil else R.r = (R.r or 0) + 1 end end
  if at > 0 then R.to = nextOf(at) end; R.at = at
  if why then pause(why)
  elseif #FR.legs() > 0 or FR.lg then pause("YOU ADDED FURTHER LANDINGS")
  elseif A.rep > 0 and (R.r or 0) >= A.rep then R.st = "end"; save(); say("LAST FLIGHT DONE: " .. R.r .. (R.r == 1 and " ROUND" or " ROUNDS"))
  elseif R.pz then pause("AS YOU ASKED")
  else atStop(at); say(("WELCOME TO %s. NEXT %s TO %s"):format(h, no(at), A.stops[R.to].a)) end
end
local function flyTick(t)
  local R = A.run; if FR.wasAir then return end      -- (the world is still loading)
  if not S.onGround and (M.phase == "AIR" or M.phase == "APPROACH" or M.phase == "FLARE") then
    local ch; if not R.air then R.air = true; ch = true end
    local n = (FR.deadN or 0) > 0 and "AN ENGINE STOPPED IN FLIGHT" or FR.lgNo
    if n and n ~= R.no and not n:find("MORE THAN ONE TRY") then R.no = n; ch = true end
    -- after a restart the flight computer goes on by itself, but not when it was off for long or its note is gone
    if boot and t - boot > 12 and not fixed then fixed = true
      if not M.auto and M.ap and M.lat == "HDG" and M.phase == "AIR" and not next(FR.keysNow()) and AP[PLAN.dest] then F.cmd("auto"); say("FLYING ON TO " .. A.stops[R.to].a) end end
    if not (boot and t - boot < 15) and R.hand ~= (not M.auto or nil) then R.hand = not M.auto or nil; ch = true end
    if ch then save() end
  end
  local T = FR.trip or FR.last; if R.air and T and T.sink and (R.sink or -1) < T.sink then R.sink, R.side = T.sink, T.side; save() end
  if M.phase ~= "PARKED" or not S.onGround or S.V > 0.5 then stillT = nil; return end
  stillT = stillT or t; if t - stillT < 1.5 then return end; stillT = nil
  if R.air then arrived(t)
  elseif boot and R.t1 < boot then atStop(R.at, 60, true); say("RESTARTED: " .. no(R.at) .. " TRIES AGAIN", true)      -- the computer went off in the takeoff roll
  else pause(rto or "THE TAKEOFF WAS STOPPED") end
end
local function tick(t, gap)
  local R = A.run
  if not R or not M.booted then doors(false); return end
  if R.st == "stop" then standTick(t, gap) elseif R.st == "fly" then doors(false); flyTick(t)
  else doors(M.phase == "PARKED" and S.onGround) end
end

-- ===== orders: buttons and typed commands =====
local DO = {}
function DO.start()
  local n = len(); if A.run then return "THE AIRLINE IS RUNNING" end
  if n < 2 or n == 2 and A.stops[1].a == A.stops[2].a then return "ADD TWO DIFFERENT AIRPORTS FIRST" end
  for i = 1, n do local a = A.stops[i].a; local id = FR.bestRwy(a); if not id then return "NO RUNWAY AT " .. a end; local w = FR.noUse(id); if w then return w end
    -- (it landed there and then stood for ever: "RUNWAY AHEAD IS NOT KNOWN", half a world away)
    if not (AP[id] and AP[id].len) then return "HOW LONG IS THE RUNWAY AT " .. a .. "? SET IT IN AIRPORTS" end end
  local h, air = here(), not S.onGround
  if M.phase == "TAKEOFF" or M.phase == "ROLLOUT" or M.phase == "FLARE" then return "NOT NOW: TRY AGAIN IN A MOMENT" end
  local x; for i = n, 1, -1 do if A.stops[i].a == (air and FR.aptOf(PLAN.dest) or not air and h) then x = i end end
  if air and not (x and M.auto) then return "START IT ON THE GROUND, OR ON THE WAY TO A STOP" end
  A.run = { i0 = x or 1, pos = air or not x or nil, r = 0, n = 0, dt = 0, to = air and x or 1, at = 0 }
  if air then A.run.st, A.run.t1 = "fly", now(); A.run.air = true; save() else atStop(x or 0, nil, true) end
  boot = nil; say("STARTED")
end
function DO.go()
  local R = A.run; if not R then return "START IT FIRST" end
  if R.st == "fly" then return "IT IS FLYING" end; if roll then return "IT IS TURNING ROUND" end
  if R.st == "wait" or R.st == "end" then return DO.resume() end
  R.go = true; R.sch = nil; retry = nil; chkT = nil; save(); return held and "NOT YET: " .. held or "TAKES OFF IN 10 SECONDS"
end
function DO.more() local R = A.run; if not R or R.st ~= "stop" or roll then return "ONLY AT A STOP" end
  if cd then cd = cd + 60 end; R.due, R.sch = max(R.due, now()) + 60, nil; if not cd then R.go = nil end; save(); return "ONE MINUTE MORE" end
function DO.pause()
  local R = A.run; if not R or R.st == "wait" or R.st == "end" then return "IT WAITS ALREADY" end
  if R.st == "stop" then if roll then F.cmd("drive stop") end; pause("AS YOU ASKED"); return end
  R.pz = not R.pz or nil; save(); return R.pz and "IT STAYS AFTER THIS LANDING" or "IT GOES ON AFTER THIS LANDING"
end
function DO.resume()
  local R = A.run; if not R or R.st ~= "wait" and R.st ~= "end" then return "IT IS NOT PAUSED" end
  if M.phase ~= "PARKED" or not S.onGround then return "ONLY WHEN IT STANDS" end
  local h, at = here(), 0; if R.st == "end" then R.r = 0 end
  for i = 0, len() - 1 do local k = (max(R.at, 1) + i - 1) % len() + 1; if at == 0 and A.stops[k].a == h then at = k end end
  R.kg = nil; atStop(at, 30, true); say("GOES ON")
end
function DO.stop()
  if not A.run then return "IT IS NOT RUNNING" end
  if roll then F.cmd("drive stop") end; local fly = A.run.st == "fly" and A.stops[A.run.to].a
  A.run, cd, roll, held = nil, nil, nil, nil; doors(false); save(); return fly and "AIRLINE OFF. THIS FLIGHT STILL LANDS AT " .. fly or "AIRLINE OFF: IT STAYS HERE"
end
local function edit(f) return function(...) if A.run then return "STOP THE AIRLINE FIRST" end; local r = f(...); save(); return r end end
DO.add = edit(function(a)
  a = tostring(a or ""):upper(); if not FR.bestRwy(a) then return "NO RUNWAY AT " .. a end; if #A.stops >= 8 then return "EIGHT STOPS ARE THE MOST" end
  if #A.stops > 0 and A.stops[#A.stops].a == a then return "IT IS THERE ALREADY" end; A.stops[#A.stops + 1] = { a = a, w = "t", s = 60 } end)
DO.del = edit(function(i) table.remove(A.stops, tonumber(i) or 0); for k = #A.stops, 2, -1 do if A.stops[k].a == A.stops[k - 1].a then table.remove(A.stops, k) end end end)
DO.up = edit(function(i) i = tonumber(i) or 0; if i > 1 and A.stops[i] then A.stops[i], A.stops[i - 1] = A.stops[i - 1], A.stops[i]
  for k = 2, #A.stops do if A.stops[k].a == A.stops[k - 1].a then A.stops[i], A.stops[i - 1] = A.stops[i - 1], A.stops[i]; return "TWICE THE SAME IN A ROW" end end end end)
DO.clr = edit(function() A.stops = {} end)
DO.rounds = edit(function(n) A.rep = max(0, floor(tonumber(n) or 0)) end)
DO.wait = edit(function(i, v)      -- seconds | go | a side
  local s = A.stops[tonumber(i) or 0]; if not s then return "WHICH STOP?" end; v = tostring(v or ""):lower()
  if tonumber(v) then s.w, s.s = "t", min(max(floor(tonumber(v)), 30), 3600) elseif v == "go" then s.w = "go"
  else for _, d in ipairs(SIDES) do if d == v then if d == A.out then return "THE DOOR SIGNAL IS ON THAT SIDE" end; s.w, s.side = "r", d; return end end; return "SECONDS, GO, OR A SIDE" end end)
DO.turn = edit(function(i, b) local s = A.stops[tonumber(i) or 0]; if s then s.turn = tonumber(b) and tonumber(b) % 360 or nil end end)
DO.out = edit(function(d, p) out(false); outNow = nil; A.out = nil; for _, x in ipairs(SIDES) do if x == d then A.out = d end end
  for _, s in ipairs(A.stops) do if s.w == "r" and s.side == A.out then A.out = nil; return "A STOP WAITS FOR A SIGNAL THERE" end end; A.pulse = p == "pulse" or nil end)

function m.init(f)
  F, S, M, PLAN, AP, API = f, f.S, f.M, f.PLAN, f.AIRPORTS, f.api; FR = API.FR; boot = now(); load_()
  table.insert(FR.WORDS, 1, { "^AIRLINE! (.+)", 2, "%1" }); table.insert(FR.WORDS, 2, { "^AIRLINE: (.+)", 1, "%1" })
  local R = A.run; if R and R.st == "stop" then R.due = max(R.due or 0, boot + 30); R.t0 = R.t0 or boot; R.turns = R.turns and R.turns - 1 end      -- (the turn it was in did not count)
end
function m.loop()
  while true do
    local t = now(); local gap = t - (lastT or t); lastT = t; tick(t, gap)
    local R = A.run; local s = R and R.st == "stop" and not R.sig and A.stops[R.at]
    if s and s.w == "r" then for _ = 1, 5 do sleep(0.1); if input(s) then R.sig = true; save(); break end end      -- (a button gives its signal for a second or less)
    else sleep(not R and F.api.FR.idling and 2 or 0.5) end
  end
end
function m.cmd(c, a)      -- airline start | go | more | pause | resume | stop | add APT | del N | up N | clr | wait N SECONDS/go/SIDE | turn N BEARING/off | rounds N | out SIDE/off [pulse]
  if c ~= "airline" then return end
  local f = DO[a[2] or ""]; local r = "? airline " .. tostring(a[2]); if f then r = f(a[3], a[4]) end
  if r then say(r) end; return true
end
function m.note(s) local v = tostring(s):match("^TOUCHDOWN ([%d.]+) m/s"); if v then seen = tonumber(v) end
  local h = FR and FR.hist[#FR.hist]; if h and (tostring(s):find("^RTO") or tostring(s):find("^TAKEOFF REJ")) then rto = h.w end end      -- (after a restart in the flare nothing else tells how hard it was)
function m.rename(old, new) for i = #A.stops, 1, -1 do if A.stops[i].a == old and new then A.stops[i].a = new end end; save() end
function m.held() return A.run and (held or A.run.why) end      -- why it does not leave
function m.left() return cd and cd - now() end      -- seconds to the takeoff while it counts down
function m.status()
  local R = A.run; if not R then return "off" end; local a = A.stops[R.to].a
  return (R.st == "fly" and "TO " .. a or R.st == "wait" and "PAUSED" or R.st == "end" and "DONE" or roll and "TURNS" or held and "HELD" or "NEXT " .. a):sub(1, 11)
end

-- ===== the page =====
local T, K, BK, W, G, GR, OR, LI, BL = nil, nil, colors.black, colors.white, colors.lightGray, colors.gray, colors.orange, colors.green, colors.blue
local function tx(x, y, s, c, bg) K.tx(T, x, y, s, c or W, bg or BK) end
local function bt(x, y, x2, l, on, fn) K.btn(T, x, y, x2, y, l, on == true and LI or on or GR, W, fn) end      -- on: true = lit, or a colour
local function foot(to, b, c) K.bottom(T, { { "BACK", GR, nil, function() if to then K.EZ.scr = to else ui.p = nil end end }, b, c }) end
local function step(y, l, v, f) tx(2, y, l, G); bt(10, y, 12, "-", nil, function() return f(-1) end); tx(14, y, v); bt(23, y, 25, "+", nil, function() return f(1) end) end
local function text(y, s, c, n)
  local l = ""; for w in (s .. " "):gmatch("(%S+)%s") do if #l + #w > 23 then tx(2, y, l, c); y = y + 1; n = n - 1; l = ""; if n < 1 then return end end; l = l .. (l == "" and "" or " ") .. w end; tx(2, y, l, c)
end
local function condTxt(s) return s.w == "go" and "GO tap" or s.w == "r" and "signal" or s.s < 60 and s.s .. " s" or floor(s.s / 60) .. " min" end
local function pick(l, v, d, round)      -- the next one in a list
  local k = 1; for i, x in ipairs(l) do if x == v or not round and x < v then k = i end end; k = k + d; return l[round and (k - 1) % #l + 1 or min(max(k, 1), #l)] end
local function side() return (A.tw or 190) + floor(F.CFG.halfSpan or 20) end      -- metres beside the runway a turn takes
local function pageRun()
  local R, t = A.run, now(); local a, s, run, fly = A.stops[R.to].a, A.stops[R.at], R.st == "stop", R.st == "fly"
  tx(2, 3, ((run or fly) and no(R.at) .. " " .. (run and s and s.a .. "\26" or "TO ") .. a or "NEXT " .. a):sub(1, 24), colors.cyan)
  local h, c, sub = "HELD", colors.yellow, held
  if fly then h, c = R.air and "LANDS IN " .. mmss(FR.rt(FR.timeTo(F.NAV.dtg or 0))) or "TAKING OFF", colors.lime; sub = R.no or R.hand and "YOU FLY IT YOURSELF" or FR.aptOf(PLAN.dest) ~= a and "YOU PICKED ANOTHER AIRPORT" or nil
  elseif R.st == "wait" then h, c, sub = "PAUSED", OR, R.why elseif not run then h, sub = "LAST FLIGHT DONE", nil
  elseif roll then h, sub = "TURNING ROUND", "for more runway ahead" elseif cd then h, c = "TAKES OFF IN " .. mmss(cd - t), OR
  elseif not R.go and s and s.w == "go" then h = "WAITS FOR YOUR GO" elseif not R.go and s and s.w == "r" and not R.sig then h = "WAITS FOR SIGNAL " .. s.side:upper()
  elseif t < R.due - 10 and not R.go then h = "LEAVES IN " .. mmss(R.due - t) end
  tx(2, 5, h, c); if sub then text(6, sub, OR, 3) end
  tx(2, 9, ("Flights %d  Rounds %d%s"):format(R.n, R.r, A.rep > 0 and " of " .. A.rep or ""))
  local late = run and R.sch and t - R.sch or 0; local bad = late > 5 or R.dl and R.dl > 0
  tx(2, 10, late > 5 and "Late " .. mmss(late) or bad and "Left " .. mmss(R.dl) .. " late, all " .. mmss(R.dt) or "On time" .. (R.dt > 0 and ", before " .. mmss(R.dt) or ""), bad and OR or G)
  local have, need = fuel(); if have and not fly then tx(2, 11, ("Fuel %d min, needs %d"):format(floor(FR.rt(have) / 60), math.ceil(FR.rt(need) / 60)), have < need and colors.red or G) elseif not FR.fuelAll() then tx(2, 11, "No fuel report: enough", G) end
  local l, i = "Then", R.to; for _ = 2, len() do i = nextOf(i); l = l .. " " .. A.stops[i].a end; tx(2, 12, l:sub(1, 24), G)
  if run or fly then bt(2, 14, 25, run and "PAUSE HERE" or R.pz and "STAYS AFTER THIS LANDING" or "PAUSE AFTER THIS LANDING", R.pz, DO.pause) end
  if run then bt(2, 15, 12, "+ 1 MIN", BL, DO.more) end
  local Q = FR.st      -- cargo made it heavier: only a player can say that this is all right
  if not fly and Q.chg == "WEIGHT" and #Q.bad == 0 and Q.kg and Q.kg[1] then bt(14, 15, 25, ("%+d%% IS OK"):format(floor((Q.kg[2] / Q.kg[1] - 1) * 100 + 0.5)), OR, function()
    if not K.arm("alkg") then return "ONLY THE CARGO? HEAVIER NEEDS MORE RUNWAY. TAP AGAIN" end; F.cmd("parts ok"); R.kg = nil end) end
  foot("ext", { run and "GO NOW" or fly and "FLYING" or "CONTINUE", fly and GR or LI, nil, DO.go },
    { "STOP NOW", colors.red, nil, function() if not K.arm("alstop") then return "ENDS THE AIRLINE. TAP AGAIN" end; return DO.stop() end })
end
local function pageList()
  tx(2, 3, "AIRLINE", colors.cyan)
  for i, s in ipairs(A.stops) do local y = 3 + i
    bt(2, y, 19, "", nil, function() ui.p, ui.i = "stop", i end); K.EZ.hits[#K.EZ.hits][6] = "STOP " .. i
    tx(3, y, i .. " " .. s.a, (AP[FR.bestRwy(s.a) or ""] or {}).len and W or colors.red, GR); local c = condTxt(s); tx(19 - #c, y, c, colors.yellow, GR)
    bt(21, y, 22, "\30", BL, function() return DO.up(i) end); bt(24, y, 25, "X", colors.red, function() return DO.del(i) end)
  end
  if #A.stops == 0 then text(5, "Pick two or more airports. The plane flies from one to the next by itself and waits at each.", G, 6) end
  bt(2, 13, 25, "+ ADD STOP", BL, function() ui.p = "add"; K.EZ.pg = 0 end)
  step(14, "Rounds", A.rep == 0 and "forever" or A.rep == 1 and "once" or A.rep .. "", function(d) return DO.rounds(pick(REPS, A.rep, d)) end)
  bt(2, 15, 25, "DOOR SIGNAL: " .. (A.out or "off"):upper(), nil, function() ui.p = "out" end)
  foot("ext", { "START", #A.stops > 1 and LI or GR, nil, function() if #A.stops > 1 and not K.arm("alstart") then return FR.fuelAll() and "IT TAKES OFF BY ITSELF AGAIN AND AGAIN. TAP AGAIN" or "FUEL IS NOT MEASURED: LOOK AFTER IT. TAP AGAIN" end; return DO.start() end })
end
local function pageStop()
  local i = ui.i; local s = A.stops[i]; if not s then ui.p = nil; return pageList() end
  tx(2, 3, "STOP " .. i .. ": " .. s.a, colors.cyan); tx(2, 4, "It leaves", G)
  local function sig(d) local v = s.side or SIDES[6]; if d == 0 and s.side and v ~= A.out then return DO.wait(i, v) end; repeat v = pick(SIDES, v, d < 0 and -1 or 1, true) until v ~= A.out; return DO.wait(i, v) end
  bt(2, 5, 8, "TIME", s.w == "t", function() return DO.wait(i, s.s) end); bt(10, 5, 17, "SIGNAL", s.w == "r", function() return sig(0) end); bt(19, 5, 25, "GO TAP", s.w == "go", function() return DO.wait(i, "go") end)
  if s.w == "t" then step(7, "after", condTxt(s), function(d) return DO.wait(i, pick(TIMES, s.s, d)) end)
  elseif s.w == "r" then step(7, "signal", s.side, sig); tx(2, 8, "of this computer: " .. (input(s) and "on" or "off"), G) else tx(2, 7, "when you tap GO NOW.", G) end
  local r = AP[FR.bestRwy(s.a) or ""]; if r then
    tx(2, 10, "Too short to go on: turn?", G); bt(2, 11, 8, "STAY", not s.turn, function() return DO.turn(i) end)
    for n = 0, 1 do local b = floor(r.crs + 90 + 180 * n + 0.5) % 360; bt(10 + 9 * n, 11, 16 + 9 * n, COMP[floor((b + 22.5) / 45) % 8 + 1] .. " SIDE", s.turn and abs(wrap(s.turn - b)) < 90, function()
      if not K.arm("alt" .. n) then return "FLAT AND FREE, " .. side() .. " m BESIDE IT? TAP AGAIN" end; return DO.turn(i, b) end) end
    text(12, s.turn and "It turns round there: " .. side() .. " m beside the runway must be flat and free." or "It waits until you turn it round.", G, 3)
  end
  foot()
end
local function pageAdd()
  tx(2, 3, "ADD A STOP", colors.cyan); local L, seen, last, E = {}, {}, A.stops[#A.stops], K.EZ
  for id, r in pairs(AP) do local a = FR.aptOf(id); if not (r.tmp or seen[a] or last and last.a == a) then seen[a] = true; L[#L + 1] = a end end; table.sort(L)
  local n = max(math.ceil(#L / 10) - 1, 0); E.pg = min(E.pg or 0, n)
  if n > 0 then bt(18, 3, 20, "\30", nil, function() E.pg = max(E.pg - 1, 0) end); bt(22, 3, 24, "\31", nil, function() E.pg = E.pg + 1 end) end
  for i = 1, 10 do local a = L[E.pg * 10 + i]; if a then local bad = FR.noUse(FR.bestRwy(a)); bt(2, 4 + i, 25, a, bad and colors.red, function() if bad then return bad end; ui.p = nil; return DO.add(a) end) end end
  if #L == 0 then text(5, "No other airport is saved: AIRPORTS > NEW RUNWAY.", G, 3) end
  foot()
end
local function pageOut()
  tx(2, 3, "DOOR SIGNAL", colors.cyan); local L = { "off", table.unpack(SIDES) }; local p = A.pulse and "pulse"
  step(5, "side", A.out or "off", function(d) return DO.out(pick(L, A.out or "off", d, true), p) end)
  bt(2, 7, 12, "STEADY", not p, function() return DO.out(A.out) end); bt(14, 7, 25, "PULSE", p and true, function() return DO.out(A.out, "pulse") end)
  text(9, p and "One short signal when it stands, and one 5 s before it leaves." or "On while it stands at a stop, off 5 s before it leaves.", G, 5)
  foot()
end
function m.page(t, k) T, K = t, k; if A.run then ui.p = nil; return pageRun() end; return (ui.p == "stop" and pageStop or ui.p == "add" and pageAdd or ui.p == "out" and pageOut or pageList)() end
return m
