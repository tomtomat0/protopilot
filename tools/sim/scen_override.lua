-- OVERRIDE (MORE > EXTRAS): off by itself everything is refused as before; on: a warning, and the second tap does it. Taps only
local W = dofile("tools/sim/walklib.lua"); local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot = T.tap, T.chk, T.shot
local S = { t0 = 1000, duration = 2400, events = {} }; local st, t0, ga, maxB, minV, top = 0, 0, 0, 0, 999, 0
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends FAR 0 -60000 0 -62000 63"); F.cmd("rwy ends CITY 0 -26000 0 " .. -26000 - (tonumber(os.getenv("LEN")) or 480) .. " 63") end }
local function look(n) shot(n); W.look(T.mc(), n) end
local function nxt(n, el) st, t0 = n, el end
local function say(n, s) chk(n, T.toast():find(s, 1, true), T.toast()) end
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; local M, PLAN, FR = F.M, F.PLAN, F.api.FR; local vMin = FR.vMin and FR.vMin() or 0
  if tostring(M.msg):find("GO AROUND") and not S.g then S.g = M.msg; ga = ga + 1 end
  if st == 0 and el > 3 then
    -- off: as always
    chk("off by itself", not FR.set.risk); tap("FLY TO CITY"); say("off: too short is refused", "TOO SHORT"); tap("FLY TO CITY"); chk("off: the second time too", PLAN.dest == nil, PLAN.dest)
    F.cmd("bank 50"); chk("off: bank stays inside", F.CFG.maxBank <= 30, F.CFG.maxBank); chk("off: speed", FR.setFly("vCrz", 20):find("SPEED") and FR.set.vCrz >= FR.spdLo(), FR.set.vCrz); FR.setFly("vCrz", nil); F.cmd("bank auto")
    tap("MORE"); tap("MORE"); if not T.has("Override") then tap("EXTRAS") end; look("extras"); tap("OVERRIDE"); look("override page"); tap("OVERRIDE SWITCH"); say("asks first", "TAP AGAIN"); chk("still off", not FR.set.risk); tap("OVERRIDE SWITCH"); say("on", "OVERRIDE ON"); chk("is on", FR.set.risk); look("extras on")
    nxt(1, el)
  elseif st == 1 then
    tap("BACK"); tap("BACK"); tap("FLY"); if T.has("CHANGE") then tap("CHANGE") end
    tap("FLY TO CITY"); say("on: warns", "AGAIN = GO"); chk("not yet", PLAN.dest == nil, PLAN.dest); look("warned"); tap("FLY TO CITY"); chk("second tap: goes there", tostring(PLAN.dest):find("^CITY"), PLAN.dest); chk("counts as landable", not F.api.APP(F.AIRPORTS[PLAN.dest]).tooShort)
    -- values: one warning, then as far as wanted
    tap("PERF"); look("perf"); F.cmd("bank 40"); chk("bank: warns", tostring(M.msg):find("AGAIN = GO"), M.msg); F.cmd("bank 40"); chk("bank: done", F.CFG.maxBank == 40, F.CFG.maxBank)
    local e = FR.setFly("Vr", 20); chk("beyond the outermost end: never", e:find("NOT EVEN"), e)
    F.cmd("vmo 300"); F.cmd("vmo 300"); chk("VMO", F.CFG.Vmo == 300, F.CFG.Vmo); F.cmd("vmo auto")
    tap("FLY"); tap("\16 TAKE OFF"); tap("TAP AGAIN"); if M.phase ~= "TAKEOFF" then print("GO: " .. tostring(M.msg)); tap("GO ANYWAY") end; chk("takes off", M.phase == "TAKEOFF", M.msg); nxt(2, el)
  elseif st == 2 and M.phase == "AIR" and SIM.y > 105 and el > t0 + 40 then
    F.cmd("ap hdg 180"); nxt(3, el)
  elseif st == 3 then maxB = math.max(maxB, math.abs(F.S.roll)); if el > t0 + 25 then chk("really banks 40", maxB > 34, ("%.0f"):format(maxB)); F.cmd("bank auto"); F.cmd("ap hdg 0"); nxt(4, el) end
  elseif st == 4 and el > t0 + 40 then S.want = math.floor(FR.spdLo() * 0.92); F.cmd("spd " .. S.want); chk("slow: warns", tostring(M.msg):find("AGAIN = GO"), M.msg); chk("slow: not yet", M.spdSel ~= S.want, M.spdSel); F.cmd("spd " .. S.want); chk("slow: done", M.spdSel == S.want, M.spdSel); S.vm = FR.spdLo(); nxt(5, el)
  elseif st == 5 then minV = math.min(minV, F.S.V); if el > t0 + 45 then chk("really flies slower than it should", minV < S.vm - 1.5, ("%.1f of %.1f, wanted %d"):format(minV, S.vm, S.want)); F.cmd("spd managed"); nxt(6, el) end
  elseif st == 6 and el > t0 + 25 then local c = F.CFG.ceiling; tap("FLY"); F.cmd("ap alt " .. math.floor(c + 40)); S.c = c; nxt(7, el)
  elseif st == 7 then top = math.max(top, SIM.y); if el > t0 + 60 then chk("climbs above its ceiling, or as far as it can", top > S.c - 9, ("%.0f of %.0f"):format(top, S.c)); F.cmd("auto"); F.cmd("vnav"); F.cmd("lnav"); nxt(8, el) end
  elseif st == 8 and M.phase == "PARKED" and el > t0 + 60 then local r = F.AIRPORTS[PLAN.dest]; chk("landed there", SIM.z < -25900 and SIM.z > -27200, ("%.0f"):format(SIM.z)); chk("without going around", not S.g, S.g)
    -- off again: everything back inside
    F.cmd("bank 45"); F.cmd("bank 45"); FR.setFly("vCrz", 30); FR.setFly("vCrz", 30); chk("set again", F.CFG.maxBank == 45 and FR.set.vCrz == 30, F.CFG.maxBank .. " " .. tostring(FR.set.vCrz))
    F.cmd("override off"); chk("off: normal limits", not FR.set.risk and F.CFG.maxBank <= 30 and FR.set.vCrz >= FR.spdLo(), F.CFG.maxBank .. " " .. tostring(FR.set.vCrz)); chk("off: the runway counts as short again", F.api.APP(r).tooShort, r.len); nxt(9, el) end
end
function S.report(F, SIM) chk("came to the end", st == 9, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); chk("readable", #W.warn == 0, table.concat(W.warn, "|"):sub(1, 600)); return T.report(F, SIM) end
return S
