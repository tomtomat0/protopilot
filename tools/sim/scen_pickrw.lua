-- DIVERT (and DESTINATION?) > RWY: the player chooses the runway, not only the airport. Taps only; it really lands on the chosen one
local W = dofile("tools/sim/walklib.lua"); local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot = T.tap, T.chk, T.shot
local S = { t0 = 1000, duration = 2400, events = {} }; local st, t0 = 0, 0
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends FAR 0 -40000 0 -42000 63")
  for i, l in ipairs({ 2000, 2000, 2000, 300 }) do local x = 6000 + i * 150; F.cmd(("rwy ends CITY %d -16000 %d %d 63"):format(x, x, -16000 - l)) end; F.cmd("rwy ends CITY 9000 -15000 11000 -15000 63") end }
local function look(n) shot(n); W.look(T.mc(), n) end
local function names(F) local L = {}; for k, r in pairs(F.AIRPORTS) do if r.apt == "CITY" then L[#L + 1] = k end end; table.sort(L); return table.concat(L, " ") end
local function rw(n) T.mc().dump(); for _ = 1, 4 do if T.has("Runway " .. n .. " ") then break end; tap("\31") end; tap("RUNWAY " .. n) end
local function nxt(n, el) st, t0 = n, el end
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; local M, PLAN = F.M, F.PLAN
  if st == 0 and el > 3 then
    print(names(F)); look("destination"); tap("RWY CITY"); look("runways on the ground"); chk("best one is marked", T.has("BEST")); chk("says it is too short", T.has("too short"))
    tap("BACK"); chk("back to the list", T.has("DESTINATION"), T.mc().easyState().scr); tap("RWY CITY"); rw("18L"); chk("ground: chosen", PLAN.dest == "CITY/18L", PLAN.dest)
    tap("CHANGE"); tap("FLY TO FAR"); chk("one tap on the airport still does", PLAN.dest == "FAR/36", PLAN.dest); tap("\16 TAKE OFF"); tap("TAP AGAIN"); chk("takes off", M.phase == "TAKEOFF", M.msg); nxt(1, el)
  elseif st == 1 and M.phase == "AIR" and SIM.y > 160 then
    F.cmd("wp add X 500 -30000"); tap("DIVERT"); look("divert"); tap("RWY CITY"); look("divert runways")
    local short; for k, r in pairs(F.AIRPORTS) do if r.apt == "CITY" and r.len < 500 then short = k:match("/(.+)") end end; local was = PLAN.dest; rw(short); chk("too short is refused, with the reason", PLAN.dest == was and T.toast():find("TOO SHORT"), T.toast())
    rw("36R"); chk("diverts to that runway", PLAN.dest == "CITY/36R", PLAN.dest); chk("says so", T.toast():find("RUNWAY 36R"), T.toast()); shot("diverted"); nxt(2, el)
  elseif st == 2 and el > t0 + 5 then local R = F.ROUTE(); local e = R[#R]; local r = F.AIRPORTS["CITY/36R"]; chk("the way leads to it", math.abs(e.x - r.x) < 1 and math.abs(e.z - r.z) < 1, e.x .. " " .. e.z)
    -- the same airport, another runway: the waypoints stay
    F.cmd("wp add MID 3000 -9000"); PLAN.wps[1] = PLAN.wps[1] or { x = 3000, z = -9000, name = "MID", id = 77 }; local n = #PLAN.wps; tap("DIVERT"); tap("RWY CITY"); rw("18R"); chk("another runway there", PLAN.dest == "CITY/18R" and #PLAN.wps == n and n > 0, tostring(PLAN.dest) .. " wps " .. #PLAN.wps .. "/" .. n)
    tap("DIVERT"); tap("RWY CITY"); rw("18R"); chk("the same again", T.toast():find("WHERE IT LANDS NOW"), T.toast()); tap("BACK"); tap("BACK"); PLAN.wps = {}; F.cmd("reroute 1"); nxt(2.5, el)
  elseif st == 2.5 and el > t0 + 3 then tap("HOLD HERE"); nxt(3, el)
  elseif st == 3 and (M.hold or el > t0 + 150) then local R, k = F.ROUTE(); local L = {}; for i, w in ipairs(R) do L[#L + 1] = tostring(w.kind) end; chk("is holding", M.hold, tostring(M.msg) .. " leg " .. tostring(k) .. " " .. table.concat(L, ",") .. " " .. M.lat .. " " .. M.phase); tap("DIVERT"); tap("RWY CITY"); rw("36L"); chk("leaves the hold for it", not M.hold and PLAN.dest == "CITY/36L", tostring(PLAN.dest) .. " " .. tostring(M.hold)); nxt(4, el)
  elseif st == 4 and M.phase == "PARKED" and el > t0 + 60 then local r = F.AIRPORTS["CITY/36L"]; chk("landed on the chosen one", math.abs(SIM.x - r.x) < 20 and SIM.z < r.z and SIM.z > r.ez, ("%.0f %.0f, runway at %.0f"):format(SIM.x, SIM.z, r.x)); chk("soft", SIM.maxVsTd < 3, SIM.maxVsTd); S.duration = el + 1; nxt(5, el) end
end
function S.report(F, SIM) chk("came to the end", st == 5, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); chk("readable", #W.warn == 0, table.concat(W.warn, "|"):sub(1, 600)); return T.report(F, SIM) end
return S
