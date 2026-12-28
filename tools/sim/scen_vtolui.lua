-- A Harrier-like VTOL flown with taps only: saves pads, takes off straight up, hovers, flies by hand, goes on, goes around, lands on a pad
local T = dofile(os.getenv("SIMDIR") .. "/lib_taps.lua"); local tap, chk, look = T.tap, T.chk, T.shot
local S = { t0 = 1000, duration = 900, events = {} }
function S.init(SIM) SIM.y = P.gearY; SIM.th = 0; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local function typ(s) for i = 1, #s do T.mc().char(s:sub(i, i)) end end
local st, t0, V = 0, 0, nil
local function nx(el) st = st + 1; t0 = el end
local function step(F, SIM, P, el)
  F.FUEL.hydOk = true; local M, FR = F.M, F.api.FR; V = FR.vt; if not V then return end
  if st == 0 and el > 3 then
    look("start"); chk("offers a pad", T.has("SAVE LANDING PAD")); tap("SAVE LANDING PAD"); look("pad form"); typ("HOME"); tap("SAVE"); chk("home saved", F.AIRPORTS["HOME/P1"], T.toast())
    tap("AIRPORTS"); look("airports"); F.cmd("pad CITY 0 -9000 63"); F.cmd("rwy ends CITY 200 -9000 200 -10500 63"); tap("AIRPORTS"); look("airports2")
    F.api.FR.terr.kind = F.api.FR.terr.kind or "flat"; tap("FLY"); look("pick"); tap("RWY CITY"); look("pick rw"); chk("pad listed", T.has("Pad P1")); tap("RUNWAY P1"); look("ready"); chk("pad chosen", F.PLAN.dest == "CITY/P1", F.PLAN.dest)
    chk("says straight up", T.has("straight up")); tap("TAKEOFF WAY"); look("way"); tap("STRAIGHT UP"); chk("always up", FR.set.vto == "up"); tap("TAKEOFF WAY"); tap("AUTO"); chk("auto", FR.set.vto == nil); nx(el)
  elseif st == 1 and el > t0 + 2 then tap("\16 TAKE OFF"); tap("TAP AGAIN"); nx(el)
  elseif st == 2 and el > t0 + 6 then look("going up"); chk("goes up", V.on == "UP", M.msg); nx(el)
  elseif st == 3 and V.on == "GO" and SIM.V > 25 then look("wings"); nx(el)
  elseif st == 4 and M.phase == "AIR" and el > t0 + 60 then look("flying"); tap("HOLD HERE"); look("wait"); tap("HOVER"); chk("hovers", V.on == "HOLD", M.msg); nx(el)
  elseif st == 5 and el > t0 + 25 then look("hover"); chk("stands still", SIM.V < 3, SIM.V)
    for _, b in ipairs({ "MAP", "FPLN", "AIRPORTS", "PERF", "PLANE", "MORE", "FLY" }) do tap(b) end
    T.mc().setEasy(false); for _, pg in ipairs({ "FPLN", "PERF", "PROG", "INIT", "DATA", "FCU", "DIR" }) do T.mc().key(pg); T.mc().dump() end; look("pro"); T.mc().setEasy(true)
    tap("MANUAL"); chk("by hand", V.on == "MAN", V.on); nx(el)
  elseif st == 6 then SIM.keys = el < t0 + 60 and { [keys.r] = true } or {}
    if el > t0 + 4 and not S.a then S.a = true; look("manual hover") end
    if not V.on then look("manual wings"); chk("by hand onto the wings", not M.ap and M.phase == "AIR", M.phase); SIM.keys = {}; nx(el) elseif el > t0 + 90 then chk("by hand onto the wings", false, SIM.V); st = 99 end
  elseif st == 7 and el > t0 + 8 then tap("MANUAL ON"); chk("autopilot on again", M.ap, M.msg); nx(el)
  elseif st == 8 and V.on == "IN" and el > t0 + 5 then look("landing"); tap("GO AROUND"); tap("GO AROUND"); chk("goes around", V.on == "TURN", V.on); nx(el)
  elseif st == 9 and M.phase == "PARKED" then look("parked"); chk("on the pad", (SIM.x ^ 2 + (SIM.z + 9000) ^ 2) < 9, SIM.x .. " " .. SIM.z); tap("AIRPORTS"); look("airports3"); nx(el)
  elseif st == 10 then F.cmd("man on"); F.cmd("man on"); chk("manual on the ground", FR.mn, M.msg); nx(el)
  elseif st == 11 then SIM.keys = el > t0 + 2 and el < t0 + 9 and { [keys.s] = true } or {}
    if el > t0 + 12 then look("lifted by hand"); chk("lifted by hand", V.on == "MAN" and SIM.y > 69, tostring(V.on) .. SIM.y); SIM.keys = { [keys.w] = true }; nx(el) end
  elseif st == 12 and M.phase == "PARKED" or st == 12 and el > t0 + 60 then chk("down by hand", M.phase == "PARKED", M.phase .. " " .. tostring(V.on)); SIM.keys = {}; S.duration = 0; st = 13 end
end
function S.every(F, SIM, P, el) local ok, e = pcall(step, F, SIM, P, el); if not ok then chk("no error in the test", false, e); S.duration = 0 end end
function S.report(F, SIM) chk("came to the end", st == 13, st .. " " .. F.M.phase .. " " .. tostring(V and V.on) .. " " .. tostring(F.M.msg)); chk("touchdowns soft", SIM.maxVsTd < 1.5, SIM.maxVsTd); if V and V.H.lastErr then chk("no error", false, V.H.lastErr) end; return T.report(F, SIM) end
return S
