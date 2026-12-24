-- one thing that goes wrong or is asked for on the line HOME > TEST > FAR > HOME (CASE=...). Each case says what must have happened after it
local L = dofile("tools/sim/scen_airline_lib.lua"); local E = os.getenv; local C = E("CASE") or "signal"
local S = { t0 = 1000, duration = tonumber(E("DUR") or 6000), events = {} }; local st, T0 = 0, 0
local chk = L.chk
-- TANKS=1 STORE=mB: what is in the storage tank at the start (0: the engines have only their own tanks)
function S.init(SIM, P) L.init(SIM, P, tonumber(E("ALONG"))); if E("STORE") then SIM.tank[1] = tonumber(E("STORE")) end end
S.events[1] = { t = 1, fn = function(F) L.world(F); L.setup(F, 30, C == "signal" and "back" or C == "gotap" and "go" or 60, 30, 0); F.cmd("airline out right" .. (C == "pulse" and " pulse" or "")); F.cmd("airline start"); chk("started", L.run()) end }
local function R() return L.run() or {} end
local function go(n, el) st = n; T0 = el end
local function finish(el) S.duration = math.min(S.duration, el + 0.1); st = 99 end
local function page() L.page(); L.T.shot(C .. " " .. st) end
local K = {}      -- what happens; st 0 = before it
-- waits for the signal however long; a short pulse of a button is enough
function K.signal(F, SIM, el)
  if st == 0 and #L.ld == 1 then go(1, el) end
  if st == 1 and el > T0 + 900 then chk("waited 15 min for the signal", #L.to == 1 and R().st == "stop"); page(); chk("page says so", L.T.has("WAITS FOR SIGNAL BACK")); L.rs.on.back = true; go(2, el) end
  if st == 2 and el > T0 + 0.15 then L.rs.on.back = false; go(3, el) end
  if st == 3 and #L.to == 2 then chk("left 10 s after a 0.2 s pulse", el - T0 < 13, ("%.1f"):format(el - T0)); go(4, el) end
  if st == 4 and #L.ld == 4 then go(5, el) end      -- the second time: the signal is there before it lands? no: it must wait again
  if st == 5 and el > T0 + 120 then chk("waits again at the second visit", #L.to == 4 and L.ld[4].at == "TEST", #L.to); finish(el) end
end
function K.gotap(F, SIM, el)
  if st == 0 and #L.ld == 1 then go(1, el) end
  if st == 1 and el > T0 + 600 then chk("waited 10 min for the tap", #L.to == 1); L.page(); chk("page says so", L.T.has("WAITS FOR YOUR GO")); L.T.tap("GO NOW"); L.T.shot("after GO NOW"); go(2, el) end
  if st == 2 and #L.to == 2 then chk("left 10 s after the tap", el - T0 < 13 and el - T0 > 9, el - T0); finish(el) end
end
function K.pulse(F, SIM, el)
  if #L.ld == 1 and #L.to == 2 then local n, w = 0, {}; for _, o in ipairs(L.outs) do if o[1] > L.ld[1].t - 1 and o[3] then n = n + 1; w[n] = ("%.0f"):format(o[1] - L.ld[1].t) end end; chk("one pulse open, one closed", n == 2 and L.to[2].t - L.ld[1].t - w[2] < 7, table.concat(w, " ") .. " of " .. math.floor(L.to[2].t - L.ld[1].t)); finish(el) end
end
-- a hand on the typewriter while it wants to go; then on the thrust lever's place: taxi by hand; then let go
function K.hands(F, SIM, el)
  if not F.CFG.typewriter then if st == 0 then chk("(no keyboard on this aircraft: nothing to test)", true); finish(el) end; return end
  if st == 0 and #L.ld == 1 then go(1, el) end
  if st == 1 and el > T0 + 50 then SIM.keys[200] = true; go(2, el); S.n = #L.to end      -- pressed in the last seconds
  if st == 2 and el > T0 + 120 then chk("no takeoff with a key held", #L.to == S.n); page(); chk("page says so", L.T.has("HANDS ON THE CONTROLS")); SIM.keys = {}; go(3, el) end
  if st == 3 and #L.to > S.n then chk("goes 20 s after letting go", el - T0 > 18 and el - T0 < 26, el - T0); go(4, el) end
  if st == 4 and #L.ld == 2 then go(5, el) end
  if st == 5 and el > T0 + 15 then F.cmd("man"); go(6, el); S.n = #L.to end
  if st == 6 and el > T0 + 200 then chk("no takeoff while in manual", #L.to == S.n); F.cmd("park"); go(7, el) end
  if st == 7 and #L.to > S.n then chk("goes on after PARK", el - T0 > 10, el - T0); finish(el) end
end
function K.lever(F, SIM, el)      -- somebody pushes the thrust lever at the stop (level 5 of 15), and pulls it back after 20 s. (A lever that is set gives thrust: the plane rolls, the pilot drives. LEN=2400: it needs the runway ahead)
  if st == 0 and #L.ld == 1 then if not SIM.lever then chk("(no lever on this aircraft: nothing to test)", true); finish(el); return end; go(1, el) end
  if st == 1 and el > T0 + 50 then SIM.lever.state = tonumber(E("LV") or 1); go(2, el); S.n = #L.to; S.a = #L.autos end
  if st == 2 and el > T0 + 20 then chk("no takeoff with the lever set", #L.to == S.n and #L.autos == S.a, F.M.phase); S.why = tostring(F.api.FR.ao.mods.airline.held()); chk("says why", S.why:find("LEVER") or S.why:find("MOVING") or S.why:find("HANDS"), S.why); SIM.lever.state = 0; go(3, el) end
  if st == 3 and #L.to > S.n then chk("goes on after the lever is back", el - T0 > 18, el - T0); finish(el) end
end
-- in flight somebody picks another airport / flies and lands it by hand is not simulated: autopilot off and on again
function K.divert(F, SIM, el)
  if st == 0 and #L.to == 2 and el > L.to[2].t + 60 then F.cmd("divert HOME/18"); go(1, el) end      -- on the way to FAR
  if st == 1 and el > T0 + 5 then page(); go(2, el) end
  if st == 2 and #L.ld == 2 then go(3, el) end
  if st == 3 and el > T0 + 300 then chk("paused after the diversion", R().st == "wait" and #L.to == 2 and L.ld[2].at == "HOME", R().why); page(); L.T.tap("CONTINUE"); go(4, el) end
  if st == 4 and #L.to == 3 then chk("CONTINUE: on from HOME", L.to[3].at == "HOME" and L.to[3].to == "TEST", L.to[3].to); finish(el) end
end
function K.apoff(F, SIM, el)
  if st == 0 and #L.to == 2 and el > L.to[2].t + 60 then F.cmd("ap hdg 100"); F.cmd("ap alt 150"); go(1, el) end
  if st == 1 and el > T0 + 60 then F.cmd("auto"); go(2, el) end
  if st == 2 and #L.ld == 2 then go(3, el) end
  if st == 3 and #L.to == 3 then chk("goes on after a normal landing", L.ld[2].at == "FAR" and L.to[3].to == "HOME"); finish(el) end
end
function K.pause(F, SIM, el)
  if st == 0 and #L.to == 1 and el > L.to[1].t + 60 then L.page(); L.T.tap("PAUSE AFTER THIS LANDING"); L.T.shot("pause armed"); go(1, el) end
  if st == 1 and #L.ld == 1 then go(2, el) end
  if st == 2 and el > T0 + 400 then chk("stays after this landing", #L.to == 1 and R().st == "wait", R().why); page(); chk("doors open", L.rs.out.right); L.T.tap("CONTINUE"); go(3, el) end
  if st == 3 and #L.to == 2 then chk("goes on after CONTINUE", L.to[2].to == "FAR"); go(4, el) end
  if st == 4 and el > T0 + 60 then L.page(); L.T.tap("STOP NOW"); L.T.tap("STOP NOW"); go(5, el); chk("rotation over", not L.run(), L.T.toast()) end
  if st == 5 and #L.ld == 2 then go(6, el) end
  if st == 6 and el > T0 + 300 then chk("landed at FAR and stays", L.ld[2].at == "FAR" and #L.to == 2); chk("door signal off", not L.rs.out.right); finish(el) end
end
-- another add-on says no (runway occupied), twice; then a refusal that only the takeoff itself brings up
function K.veto(F, SIM, el)
  local X = F.api.FR.ao; if not X.mods.link then X.mods.link = { veto = function(w) S.asked = (S.asked or 0) + 1; return S.veto end }; table.insert(X.list, 1, "link") end
  if st == 0 and #L.ld == 1 then S.veto = "RUNWAY IN USE BY PP-7"; S.w0 = L.saves; go(1, el) end
  if st == 1 and el > T0 + 400 then chk("does not go while refused", #L.to == 1 and #L.autos == 1); page(); chk("page says why", L.T.has("RUNWAY IN USE BY PP-7")); chk("nothing written while it waits", L.saves - S.w0 <= 3, L.saves - S.w0); S.veto = nil; go(2, el) end
  if st == 2 and #L.to == 2 then chk("goes 10 s after it is free", el - T0 < 15, el - T0); page(); chk("page: it left late", L.T.has("late")); go(3, el) end
  -- the check says yes, the takeoff no: tries again after 30 s, 60 s, 120 s ...
  if st == 3 and #L.ld == 2 then go(4, el); S.a = #L.autos; local dry = F.api.FR.toDry; F.api.FR.toDry = function() S.dry = true; local w = dry(); S.dry = nil; return w end
    X.mods.link.veto = function() if st == 4 and not S.dry then return "RUNWAY IN USE BY PP-9" end end end
  if st == 4 and el > T0 + 420 then local g = {}; for i = S.a + 1, #L.autos do g[#g + 1] = math.floor(L.autos[i][1] - T0) end; chk("tries seldom, not in a loop", #g >= 3 and #g <= 5 and #L.to == 2, table.concat(g, " ")); go(5, el) end
  if st == 5 and #L.to == 3 then chk("goes when the refusal is over", true, el - T0); finish(el) end
end
-- one engine stops in the climb
function K.engine(F, SIM, el)
  if st == 0 and #L.to == 2 and el > L.to[2].t + (tonumber(E("ENGT")) or 60) then SIM.engDead[1] = true; go(1, el) end
  if st == 1 and F.M.phase == "PARKED" and el > T0 + 30 then SIM.engDead = {}; go(2, el) end
  if st == 2 and el > T0 + 300 then chk("paused after an engine failure", R().st == "wait" and #L.to == 2, R().why); page(); chk("page says ENGINE", L.T.has("ENGINE")); finish(el) end
end
-- it stops only for ten seconds and runs again: it lands normally at FAR, and still asks first
function K.engine2(F, SIM, el)
  if st == 0 and #L.to == 2 and el > L.to[2].t + (tonumber(E("ENGT")) or 60) then SIM.engDead[1] = true; go(1, el) end
  if st == 1 and el > T0 + 6 then SIM.engDead = {}; go(2, el) end
  if st == 2 and F.M.phase == "PARKED" and el > T0 + 30 then go(3, el) end
  if st == 3 and el > T0 + 300 then chk("paused after an engine failure", R().st == "wait" and #L.to == 2, tostring(R().why) .. " at " .. tostring(L.ld[2] and L.ld[2].at)); finish(el) end
end
function K.rto(F, SIM, el)      -- an engine gives nothing in the takeoff roll
  if st == 0 and #L.to == 2 and F.S.V > 20 then SIM.engDead[1] = true; go(1, el) end
  if st == 1 and F.M.phase == "PARKED" then SIM.engDead = {}; go(2, el) end
  if st == 2 and el > T0 + 300 then chk("paused after the stopped takeoff", R().st == "wait" and #L.to == 2, R().why); finish(el) end
end
function K.hard(F, SIM, el)
  if st == 0 and #L.to == 2 and F.M.phase == "FLARE" and F.S.ra < 1.2 then SIM.vy = -3.6; go(1, el) end
  if st == 1 and #L.ld == 2 then go(2, el) end
  if st == 2 and el > T0 + 300 then chk("paused after a hard landing", R().st == "wait" and #L.to == 2, ("%s, sink %.1f"):format(tostring(R().why), SIM.maxVsTd)); page(); chk("page says HARD LANDING", L.T.has("HARD LANDING")); finish(el) end
end
-- FUEL0 mB in each engine, BURN mB/s at full power: the tanks run low on the way round; at the stop somebody fills up after a while
function K.fuel(F, SIM, el)
  local f = math.floor(SIM.fuelOf(1))
  if F.M.phase ~= S.ph then S.ph = F.M.phase; L.add(("fuel %d, learned burn %s"):format(f, tostring(F.api.LEARN.burn))) end
  if st == 0 and (R().st == "stop" or R().st == "wait") and #L.ld > 0 and el > L.ld[#L.ld].t + 200 then chk("waits for fuel at a stop", R().st == "stop" and #L.to == #L.ld, tostring(R().st) .. " " .. tostring(R().why) .. (" with %d mB after %d flights"):format(f, #L.ld)); page(); chk("page says REFUEL NEEDED", L.T.has("REFUEL NEEDED")); S.n = #L.to; go(1, el) end
  if st == 1 and el > T0 + 600 then chk("still waits, no try", #L.to == S.n and #L.autos == S.n, #L.autos); for i = 1, 2 do SIM.fuel[i] = 27000 end; S.fill = el; go(2, el) end
  if st == 2 and #L.to > S.n then chk("goes on by itself when filled up", el - T0 < 60, el - T0); finish(el) end
  if #L.ld > 0 and not SIM.onGround and (F.api.FR.fuel or {}).low and not S.low then S.low = true; chk("never low on fuel once the consumption is known", false, "flight " .. #L.to) end
end
function K.weight(F, SIM, el)      -- cargo makes it 6 % heavier: only a player can say that it is all right
  if st == 0 and #L.ld == 1 and el > L.ld[1].t + 30 then P.mass = P.mass * 1.06; go(1, el) end
  if st == 1 and el > T0 + 300 then chk("waits: weight changed", #L.to == 1 and R().st == "stop"); page(); L.T.tap("+6% IS OK"); L.T.tap("+6% IS OK"); L.T.shot("weight noted"); go(2, el) end
  if st == 2 and #L.to == 2 then chk("goes on after the tap", true, el - T0); finish(el) end
end
function K.part(F, SIM, el)      -- the self-test finds that something is missing
  local FR = F.api.FR
  if st == 0 and #L.ld == 1 and el > L.ld[1].t + 40 then local gt = SIM.PRgetType; S.bad = true; go(1, el) end
  if S.bad and st == 1 then FR.st.bad = { { id = "RUDDER", kind = "bearing" } }; FR.st.s = "PROBLEM"; FR.st.next = 1e9 end
  if st == 1 and el > T0 + 300 then chk("waits: part missing", #L.to == 1 and #L.autos == 1); page(); chk("page says RUDDER", L.T.has("RUDDER IS MISSING")); FR.st.bad = {}; FR.st.next = 0; go(2, el) end
  if st == 2 and #L.to == 2 then chk("goes on when it is back", true, el - T0); finish(el) end
end
function S.every(F, SIM, P, el) if not F then return end; L.tick(F, SIM, el); K[C](F, SIM, el) end
function S.report(F, SIM) chk("case finished", st == 99, st .. " " .. tostring(R().st) .. " " .. tostring(R().why)); return L.report(F, SIM) end
return S
