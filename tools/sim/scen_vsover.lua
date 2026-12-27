-- V/S on the page SELECT ALTITUDE: without OVERRIDE not beyond what is safe; with it warned, red, really flown and levelled off; the safe range stays on the screen
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot, has = T.tap, T.click, T.chk, T.shot, T.has; dofile("tools/sim/lib_air.lua")
local S = { t0 = 1000, duration = 3500, events = {} }; local st, tgt, V0, want, far, pk = 0, 0, 0, 0, 0, 0
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.cmd("rwy ends FAR 3000 -70000 3000 -72400 63"); if os.getenv("CURVE") then F.cmd("air use SERVER") end; F.cmd("dest FAR/36"); T.mc().setEasy(true); F.cmd("land flat") end }
local function plus(y) click(24, y) end
local function step(F, SIM, P, el)
  local M, FR, CFG = F.M, F.api.FR, F.CFG; F.FUEL.hydOk = true; F.FUEL.probed = true
  if tostring(M.msg):find("STALL") then S.stall = M.msg end
  if M.phase == "PARKED" and st == 0 and el > 12 and el > (S.go or 0) then S.go = el + 3; F.cmd("auto") end
  if st == 0 and M.phase == "AIR" and M.lat == "LNAV" and el > 60 and math.abs(F.S.vs) < 0.5 and F.S.ra > 60 and F.S.V > CFG.Vapp * 1.1 then st = 1; S.t = el; S.h0 = math.floor(SIM.y)
    F.cmd("ap alt " .. math.floor(F.S.y - F.S.ra + 80)) end
  if st == 1 and el > S.t + 60 and math.abs(F.S.vs) < 0.5 then st = 2; S.t = el
    -- down first would need height: up steeply
    local top = math.min(CFG.ceiling - 25, SIM.y + 300); F.cmd("ap alt " .. math.floor(top)); tgt = M.altSel; tap("FLY"); click(7, 15); shot("page off")
    local _, hi = FR.lim("rate"); for _ = 1, 40 do plus(12) end; chk("off: not beyond what is safe", M.rate and M.rate <= hi and T.toast():find("NOT SAFE"), tostring(M.rate) .. " of " .. hi .. " " .. T.toast()); chk("off: no safe range shown", not has("V/S 0.5"))
    FR.setRisk(true); shot("page on"); chk("on: safe range shown", has("V/S 0.5-") and has("FPA 0.5-") and has("safe Y"), T.mc().safeTxt("rate")); chk("on: not red yet", not FR.set.risk or M.rate <= hi)
    while M.rate + 1 <= hi do plus(12) end; plus(12); chk("on: warned first", T.toast():find("STALL") and T.toast():find("AGAIN = GO"), T.toast()); local r0 = M.rate; plus(12); chk("on: goes beyond", M.rate > r0, M.rate)
    V0 = F.S.V; want = math.floor(V0 * math.sin(math.rad(tonumber(os.getenv("UP")) or 12))); F.cmd("rate " .. want); shot("page red"); chk("beyond what is safe", M.rate > hi, M.rate .. " > " .. hi); pk = 0; S.hi = hi end
  if st == 2 then pk = math.max(pk, F.S.vs); far = math.max(far, SIM.y - tgt); if el > S.t + 10 and math.abs(SIM.y - tgt) < 3 and math.abs(F.S.vs) < 0.6 or el > S.t + 120 then
    chk("climbed that steeply", pk > S.hi * 1.15, ("%.1f of %d m/s, safe %.1f"):format(pk, want, S.hi)); chk("levelled off there", math.abs(SIM.y - tgt) < 4 and far < 10, ("%.1f, past it %.1f"):format(SIM.y - tgt, far))
    st = 3; S.t = el end end
  if st == 3 and el > S.t + 30 then st = 4; S.t = el; far, pk = 0, 0; F.cmd("ap alt " .. math.floor(F.S.y - F.S.ra + 60)); tgt = M.altSel
    local _, hi, _, HI = FR.lim("rate"); want = math.floor(F.S.V * math.sin(math.rad(tonumber(os.getenv("DN")) or 15))); F.cmd("rate " .. want); chk("sinking: other limit", want > hi and want <= HI, hi .. " " .. HI); S.hi = hi; chk("sinking: red", FR.lim("rate") and M.rate > hi, M.rate) end
  if st == 4 then pk = math.min(pk, F.S.vs); far = math.max(far, tgt - SIM.y); if el > S.t + 10 and math.abs(SIM.y - tgt) < 3 and math.abs(F.S.vs) < 0.6 or el > S.t + 120 then
    chk("sank that steeply", pk < -S.hi * 1.15, ("%.1f of %d m/s, safe %.1f"):format(pk, want, S.hi)); chk("levelled off there too", math.abs(SIM.y - tgt) < 4 and far < 12, ("%.1f, below it %.1f"):format(SIM.y - tgt, far))
    -- PRO: V/S with a sign and its own capture height
    F.cmd("ap alt " .. math.floor(SIM.y)); st = 5; S.t = el end end
  if st == 5 and el > S.t + 5 then st = 6; S.t = el; tgt = math.floor(math.min(CFG.ceiling - 25, SIM.y + 300)); far = 0; local MC = T.mc(); MC.setEasy(false); MC.key("FCU"); shot("pro FCU"); local l = table.concat(MC.dump(), "\n"); chk("PRO: safe range shown", l:find("%-%d+/%+%d+"), l:match("[^\n]*/%+[^\n]*")); MC.key("PERF"); shot("pro PERF"); MC.key("NEXT"); shot("pro PERF 2"); chk("PRO: approach page", not T.has("PAGE ERROR") and T.has("GS ANGLE")); MC.setEasy(true)
    F.cmd(("ap vs %d %d"):format(want, tgt)); chk("PRO: taken", M.vert == "VS" and M.vsSel == want, M.vsSel) end
  if st == 6 then far = math.max(far, SIM.y - tgt); if el > S.t + 60 then chk("PRO: levelled off", math.abs(SIM.y - tgt) < 5 and far < 12, ("%.1f, past it %.1f"):format(SIM.y - tgt, far))
    F.cmd("rate 15"); FR.setRisk(false); local _, hi = FR.lim("rate"); chk("off again: back inside", (M.rate or 0) <= hi, tostring(M.rate) .. " " .. hi); F.cmd("vnav"); st = 7 end end
  if st == 7 and M.phase == "PARKED" then st = 8; chk("landed", tostring(M.msg):find("ARRIVED FAR"), M.msg); chk("never stalled", not S.stall, S.stall); S.duration = el + 1 end
end
function S.every(...) if st < 0 then return end; local ok, e = xpcall(step, debug.traceback, ...); if not ok then st = -1; chk("no error", false, e) end end
function S.report(F, SIM) chk("finished", st == 8, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); return T.report(F, SIM) end
return S
