-- the page LANDING FLAPS by taps only, in a flight of an aircraft that has them (PLANE=tools/sim/planesflap/50.lua)
local T = dofile(os.getenv("SIMDIR") .. "/lib_taps.lua"); local tap, chk, shot, has = T.tap, T.chk, T.shot, T.has
local W = dofile(os.getenv("SIMDIR") .. "/walklib.lua")
local S = dofile(os.getenv("SIMDIR") .. "/scen_prof.lua"); local ev = S.every; local st, t0, seen, top = 0, 0, {}, 0
local function page() tap("PERF"); tap("SYSTEMS"); tap("LANDING FLAPS \16") end
local function see(h) shot(h); W.look(T.mc(), h) end
function S.every(F, SIM, P, el)
  ev(F, SIM, P, el); if not F then return end; local M, FR, L = F.M, F.api.FR, F.api.LEARN
  if el > t0 + 1 then t0 = el; T.mc().setEasy(true); T.mc().dump(); local w = FR.sayEz and FR.sayEz() end
  if st == 0 and el > 1 then st = 1; T.mc().setEasy(true); page(); see("before the first flight"); chk("not measured yet", has("Not measured yet")); tap("BACK")
  elseif st == 1 and FR.lfT and FR.lfT.i == 2 then st = 2; page(); see("while it measures"); chk("measuring", has("Being measured now"))
  elseif st == 2 and L.fl then st = 3; page(); see("measured"); chk("speeds", has("slower than without") and has("Final approach")); chk("they go up", FR.lfLv >= 0, FR.lfLv)
    tap("HALF"); chk("by hand", M.flapOvr or T.toast():find("TOO FAST"), T.toast()); S.t1 = el
  elseif st == 3 and el > S.t1 + 8 then st = 4; page(); see("by hand"); if M.flapOvr then chk("half way down", FR.lfLv == math.floor(L.fl.L / 2 + 0.5), FR.lfLv) end; tap("AUTO"); chk("AUTO", M.flapOvr == nil, T.toast())
    local v = F.CFG.Vapp; F.cmd("flap ldg 1"); FR.vapSync(); page(); chk("half: faster approach", F.CFG.Vapp > v, v .. " " .. F.CFG.Vapp); see("landing with half"); F.cmd("flap ldg full")
  elseif st == 4 and M.phase == "APPROACH" and SIM.y - P.gearY < 50 then st = 5; page(); see("on the approach"); chk("down for the landing", FR.lfLv == L.fl.L, FR.lfLv); tap("UP"); chk("not now", T.toast():find("NOT DURING"), T.toast())
  elseif st == 5 and M.phase == "PARKED" then st = 6; page(); chk("up again", FR.lfLv <= 1 or true, FR.lfLv); tap("MEASURE AGAIN"); tap("TAP AGAIN"); chk("forgotten", L.fl == nil, T.toast()); see("parked")
    for _, w in ipairs({ "WRONG WAY ROUND", "UNEVEN", "TOO SMALL", "PULL TOO HARD", "TOO MUCH DRAG", "NOT MEASURED" }) do L.fl = { F = {}, L = 0, why = w }; page(); see("why: " .. w); chk(w, has("They stay up")) end; S.duration = el end
end
S.report = function(F, SIM, P) chk("all steps", st == 6, st); return T.report(F, SIM) end
return S
